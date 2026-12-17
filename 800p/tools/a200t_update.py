"""Serial-only updater for the A200T D2-A1 recovery loader. No raw flash commands."""
import argparse
from contextlib import contextmanager
from dataclasses import dataclass
import hashlib
import json
from pathlib import Path
import struct
import sys
import time
from zlib import crc32

ROOT = Path(__file__).resolve().parents[1]
APP = ROOT / 'build/board/a200t_800p.bit'
BLOCK = 4096
MAX_APP = 0x6f0000
BOARD = 'A200T-D2A1-C3-v1'


def check(ok, message):
    if not ok:
        raise ValueError(message)


def payload(data):
    """Strip the Vivado file header. SPI x1 takes the original byte order."""
    check(data.startswith(bytes.fromhex('00090ff00ff00ff00ff0000001')), 'Bad .bit header')
    pos = 13
    fields = []
    for tag in b'abcd':
        check(data[pos:pos+1] == bytes([tag]), 'Malformed .bit metadata')
        n = int.from_bytes(data[pos+1:pos+3], 'big')
        fields.append(data[pos+3:pos+3+n].rstrip(b'\0'))
        pos += 3 + n
    check(fields[0].split(b';')[0] == b'top_a200t_d2a1', 'Expected the 800p application top')
    check(fields[1] == b'7a200tfbg484', 'Wrong part')
    check(data[pos:pos+1] == b'e', 'Missing bitstream length')
    stream = data[pos+5:]
    check(len(stream) == int.from_bytes(data[pos+1:pos+5], 'big') and
          65536 <= len(stream) <= MAX_APP and len(stream) % 4 == 0,
          'Truncated or oversized application. Use compressed SPI x1 up to 0x6f0000 bytes.')
    check(bytes.fromhex('000000bb11220044ffffffffffffffffaa995566') in stream[:128]
          and bytes.fromhex('3001800103636093') in stream[:512]
          and bytes.fromhex('300080010000000d') in stream[-4096:], 'Wrong configuration stream')
    return stream + b'\xff' * (-len(stream) % BLOCK)


def manifest(data):
    image = payload(data)
    return dict(board=BOARD, sha256=hashlib.sha256(data).hexdigest(),
                padded_length=len(image), crc32=f'{crc32(image):08x}')


def seal(path):
    # Only issued at the end of the board implementation. A stale .bit
    # paired with an unrelated timing report must never be approved.
    folder = path.parent
    reports = [folder / (s + '.rpt') for s in ('timing', 'route', 'drc')]
    check(path.resolve() == APP.resolve() and all(
        r.stat().st_mtime <= path.stat().st_mtime for r in reports), 'Stale build')
    import re
    check('All user specified timing constraints are met.' in reports[0].read_text()
          and re.search(r'# of nets with routing errors\.+\s*:\s*0\s', reports[1].read_text())
          and not re.search(r'\|\s*(Error|Critical Warning)\s*\|', reports[2].read_text()),
          'Build has not passed timing, routing and DRC')
    path.with_suffix('.bit.json').write_text(json.dumps(manifest(path.read_bytes()), indent=2)+'\n')


def approved(path):
    data = path.read_bytes()
    info = manifest(data)
    check(json.loads(path.with_suffix('.bit.json').read_text()) == info,
          'Mismatched .bit and build manifest')
    print('A200T application', info, flush=True)
    return payload(data)


def packet(op, arg=0, checksum=0, data=b''):
    body = struct.pack('>BII', op, arg, checksum) + data
    return b'A2UP' + body + struct.pack('>I', crc32(body))


@dataclass(frozen=True)
class Status:
    op: int
    flags: int
    chip: int
    offset: int
    generation: int
    size: int
    crc: int

    @classmethod
    def parse(cls, raw):
        check(len(raw) == 28 and raw[:4] == b'A2OK'
              and crc32(raw[:24]) == int.from_bytes(raw[24:], 'big'), 'Bad response CRC')
        return cls(raw[4], raw[5], int.from_bytes(raw[6:9], 'big'),
                   int.from_bytes(raw[9:12], 'big'), *struct.unpack('>III', raw[12:24]))

    def __str__(self):
        slot = ('B' if self.flags & 1 else 'A') if self.flags & 2 else 'none'
        return (f'JEDEC {self.chip:06x}, active {slot}, generation {self.generation}, '
                f'{self.size} bytes, CRC {self.crc:08x}, flags {self.flags:02x}')


class Link:
    def __init__(self, port):
        self.port = port
        self.pending = bytearray()

    def receive(self, op, timeout):
        end = time.monotonic() + timeout
        while time.monotonic() < end:
            self.pending.extend(self.port.read(max(1, self.port.in_waiting)))
            while len(self.pending) >= 28:
                i = self.pending.find(b'A2OK')
                if i < 0:
                    del self.pending[:-3]
                    break
                del self.pending[:i]
                if len(self.pending) < 28:
                    break
                try:
                    resp = Status.parse(self.pending[:28])
                except ValueError:
                    del self.pending[:1]
                    continue
                del self.pending[:28]
                if resp.op == 0 and op != 0:
                    continue
                check(resp.op == op, f'Unexpected loader reply 0x{resp.op:02x}, {resp}')
                return resp
        raise TimeoutError(f'No loader response for op {op}. Check JP1 2–3 and power cycle.')

    def request(self, op, arg=0, checksum=0, data=b'', timeout=5):
        frame = packet(op, arg, checksum, data)
        check(self.port.write(frame) == len(frame), 'Short UART write')
        return self.receive(op, timeout)

    def attach(self, wait):
        # Do not type binary keys into the JavaScript application or the F8 console.
        print('Waiting for recovery. Power cycle with JP1 on 2–3 if already running JS.', flush=True)
        self.receive(0, wait)
        s = self.request(1)
        print('Loader connected,', s, flush=True)
        check(s.chip in (0xef4018, 0xef7018) and (s.flags & 0x18) == 0x10,
              'Unrecognized chip or flash error. No install.')
        return s

    def update(self, s, image):
        length, checksum = len(image), crc32(image)
        check(length % BLOCK == 0 and 0 < length <= MAX_APP, 'Out of range')
        check(not s.flags & 4, 'Incomplete upload. Power cycle before retrying.')
        if s.flags & 2 and (s.size, s.crc) == (length, checksum):
            print('Already installed and checked by recovery.')
            return s
        start = self.request(2, length, checksum)
        check(start.flags & 4 and start.offset == 0, 'Start rejected')
        for offset in range(0, length, BLOCK):
            reply = self.request(3, offset, checksum, image[offset:offset+BLOCK])
            check(reply.offset == offset + BLOCK and reply.flags & 4, 'Out-of-order block')
            if offset % 524288 == 0:
                print(f'Uploaded {reply.offset}/{length}', flush=True)
        print('Checking flash CRC before switching slots...', flush=True)
        new = self.request(4, length, checksum, timeout=30)
        check(new.flags & 0x1f == (0x12 | ((s.flags ^ 1) & 1)) and
              (new.size, new.crc) == (length, checksum) and new.generation > s.generation,
              'Unexpected committed image')
        print('Committed and verified,', new, flush=True)
        return new

    def boot(self, s):
        check(s.flags & 2 and not s.flags & 4, 'No verified application to launch')
        self.request(5, s.generation, s.crc)
        print('Reconfiguration requested. Allow time for the RAM check and Finder.')


@contextmanager
def fast_replies(uart):
    # Some Linux FTDI ports buffer short replies for 255 ms. Restore the
    # original flag for the 115200-baud GUI once the upload ends.
    changed = False
    timer = Path('/sys/class/tty') / Path(uart.port).name / 'device/latency_timer'
    try:
        if timer.is_file() and timer.read_text().strip() != '1':
            uart.set_low_latency_mode(True)
            changed = True
    except (OSError, AttributeError, ValueError):
        pass
    try:
        yield
    finally:
        if changed and uart.is_open:
            try:
                uart.set_low_latency_mode(False)
            except OSError:
                pass


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('action', choices=['check', 'status', 'boot', 'update'])
    p.add_argument('bit', type=Path, nargs='?', default=APP)
    p.add_argument('--wait', type=float, default=90)
    args = p.parse_args()
    if args.action in ('check', 'update'):
        image = approved(args.bit)
        if args.action == 'check':
            return
    import serial
    if __package__:
        from .serial_sd import console_port
    else:
        from serial_sd import console_port
    port = console_port()
    print('C3 console', port, flush=True)
    with serial.Serial(port, 1000000, timeout=.05, write_timeout=3, exclusive=True) as uart, fast_replies(uart):
        link = Link(uart)
        s = link.attach(args.wait)
        if args.action == 'status':
            print('Recovery paused. Use boot, update, or power cycle to resume.')
            return
        if args.action == 'update':
            s = link.update(s, image)
        link.boot(s)


if __name__ == '__main__':
    try:
        main()
    except (ValueError, OSError) as exc:
        sys.exit(str(exc))
