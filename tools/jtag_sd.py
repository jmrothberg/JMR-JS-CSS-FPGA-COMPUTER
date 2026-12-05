"""Sector I/O to the Rev C microSD through the FT2232 and FPGA USER1 register."""
import binascii
import time
from contextlib import contextmanager
from pyftdi.ftdi import Ftdi

IDCODE = 0x04A62093
URL = "ftdi://ftdi:2232h/1"  # MPSSE interface A on the owner's cable


def tms(value, bits, last=0, read=False):
    op = Ftdi.RW_BITS_TMS_PVE_NVE if read else Ftdi.WRITE_BITS_TMS_NVE
    return bytes((op, bits - 1, value | last << 7))


def scan_command(payload, bits, instruction=False):
    """Start and end in Run-Test/Idle. The final data bit exits Shift."""
    command = bytearray(tms(3, 4) if instruction else tms(1, 3))
    whole, extra = divmod(bits - 1, 8)
    if whole:
        command.extend((Ftdi.RW_BYTES_PVE_NVE_LSB, (whole-1) & 255, (whole-1) >> 8))
        command.extend(payload[:whole])
    if extra:
        command.extend((Ftdi.RW_BITS_PVE_NVE_LSB, extra-1, payload[whole]))
    command.extend(tms(1, 1, (payload[whole] >> extra) & 1, read=True))
    command.extend(tms(1, 2))
    return command


def unpack_scan(raw, bits):
    whole, extra = divmod(bits-1, 8)
    last = (raw[whole] >> (8-extra)) if extra else 0
    return raw[:whole] + bytes((last | ((raw[-1] >> 7) << extra),))


class JtagSD:
    initialised = False

    def __init__(self):
        self.ftdi = Ftdi()
        self.block_addressed = False

    def exchange(self, stream, size):
        self.ftdi.write_data(stream + bytes((Ftdi.SEND_IMMEDIATE,)))
        reply = bytes(self.ftdi.read_data_bytes(size, attempt=100))
        if len(reply) != size:
            raise IOError(f"Short FT2232 reply ({len(reply)} of {size} bytes)")
        return reply

    def connect(self):
        self.ftdi.open_mpsse_from_url(URL, direction=0x0b, initial=0x08,
                                     frequency=500_000, latency=1)
        self.ftdi.write_data(tms(0x1f, 6))  # reset TAP, then idle: IDCODE
        raw = self.exchange(scan_command(bytes(4), 32), 5)
        ident = int.from_bytes(unpack_scan(raw, 32), 'little')
        if (ident & 0x0fffffff) != IDCODE:
            raise IOError(f"Expected KU5P on FT2232 channel A, got ID {ident:08x}")
        self.exchange(scan_command(bytes((2,)), 6, instruction=True), 2)
        self.command(0)  # Check signature before sending a changing command.

    def packets(self, commands):
        stream = bytearray()
        for op, data in commands:
            frame = data.ljust(32, b'\xff')[::-1] + bytes((op, len(data), 0x35, 0x4b))
            stream.extend(scan_command(frame, 288))
            if data:
                # Two TCKs for each SD bit. Leave the controller in Idle.
                clocks = 2*len(data)-1
                stream.extend((Ftdi.CLK_BYTES_NO_DATA, clocks, 0))
        raw = self.exchange(stream, 37*len(commands))
        replies = []
        for i in range(0, len(raw), 37):
            frame = unpack_scan(raw[i:i+37], 288)
            if frame[33:] != b'\x01\x35\x4b':
                raise IOError("KU5P F8 bridge signature missing. Load the F8 bitstream.")
            if frame[32] & 1:
                raise IOError("JTAG SPI command still busy")
            replies.append(frame)
        return replies

    def command(self, op):
        return self.packets([(op, b'')])[0][32]

    def transfer(self, data):
        result = bytearray()
        for start in range(0, len(data), 512):
            group = data[start:start+512]
            chunks = [group[i:i+32] for i in range(0, len(group), 32)]
            replies = self.packets([(5, part) for part in chunks] + [(0, b'')])
            for part, frame in zip(chunks, replies[1:]):
                result.extend(frame[:len(part)][::-1])
        return bytes(result)

    def acquire(self):
        self.command(1)
        deadline = time.monotonic()+5
        while time.monotonic() < deadline:
            if self.command(0) & 2:
                return
            time.sleep(.02)
        self.command(2)
        raise IOError("Return to Finder and finish any open save before sending files")

    def release(self):
        self.command(4)
        self.command(2)
        for _ in range(20):
            if not self.command(0) & 2:
                return
        raise IOError("KU5P did not release the card")

    @contextmanager
    def selected(self):
        self.command(3)
        try:
            yield
        finally:
            self.command(4)
            self.transfer(b'\xff')

    def response(self, accept, timeout, what):
        end = time.monotonic()+timeout
        while time.monotonic() < end:
            byte = self.transfer(b'\xff')[0]
            if accept(byte):
                return byte
        raise IOError(f"microSD timed out waiting for {what}")

    def sd_cmd(self, op, arg=0):
        crc = 0x95 if op == 0 else 0x87 if op == 8 else 1
        self.transfer(bytes((0x40 | op,))+arg.to_bytes(4,'big')+bytes((crc,)))
        return self.response(lambda b: b < 128, .5, f"CMD{op}")

    def simple(self, op, arg=0):
        with self.selected():
            return self.sd_cmd(op, arg)

    def init(self):
        self.ftdi.set_frequency(500_000)
        self.command(4)
        self.transfer(b'\xff'*12)
        if self.simple(0) != 1:
            raise IOError("microSD did not enter SPI idle")
        with self.selected():
            r = self.sd_cmd(8, 0x1aa)
            if r != 1 or self.transfer(b'\xff'*4)[-2:] != b'\x01\xaa':
                raise IOError("Expected a v2 SD card responding to CMD8")
        end = time.monotonic()+3
        while True:
            if self.simple(55) in (0,1) and self.simple(41, 1<<30)==0:
                break
            if time.monotonic() >= end:
                raise IOError("microSD did not finish initialization")
        with self.selected():
            if self.sd_cmd(58):
                raise IOError("CMD58 failed")
            self.block_addressed = bool(self.transfer(b'\xff'*4)[0] & 64)
        if not self.block_addressed and self.simple(16,512):
            raise IOError("Card rejected 512-byte sectors")
        self.ftdi.set_frequency(8_000_000)
        self.initialised = True

    def address(self, lba):
        return lba if self.block_addressed else lba*512

    def read_block(self, lba):
        with self.selected():
            if self.sd_cmd(17, self.address(lba)):
                raise IOError(f"Card rejected read of sector {lba}")
            token = self.response(lambda b: b != 255, 1, "read token")
            if token != 0xfe:
                raise IOError(f"microSD read token {token:02x} at sector {lba}")
            packet = self.transfer(b'\xff'*514)
            data = packet[:512]
            if binascii.crc_hqx(data, 0) != int.from_bytes(packet[512:], 'big'):
                raise IOError(f"Read CRC mismatch at sector {lba}")
            return data

    def write_block(self, lba, data):
        if len(data) != 512:
            raise ValueError("Expected one complete sector")
        with self.selected():
            if self.sd_cmd(24, self.address(lba)):
                raise IOError(f"Card rejected write to sector {lba}")
            self.transfer(b'\xff\xfe'+data+binascii.crc_hqx(data, 0).to_bytes(2,'big'))
            result = self.response(lambda b: b != 255, .5, "write response")
            if result & 31 != 5:
                raise IOError(f"Card write response {result:02x} at sector {lba}")
            self.response(lambda b: b == 255, 3, "card programming")
        with self.selected():
            if self.sd_cmd(13) or self.transfer(b'\xff') != b'\x00':
                raise IOError(f"Card programming error at sector {lba}")
