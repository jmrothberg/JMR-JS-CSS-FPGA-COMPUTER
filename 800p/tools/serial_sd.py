"""A200T F8 maintenance over C3 microUSB. Never open the programming cable."""
import binascii
from contextlib import contextmanager
import os
import time
import serial
from serial.tools import list_ports


def console_port():
    location = os.getenv("A200T_CONSOLE_USB_PORT", "9-1") + ":1.1"
    ports = [p.device for p in list_ports.comports()
             if (p.vid, p.pid, p.location) == (0x0403, 0x6010, location)]
    if len(ports) != 1:
        raise IOError(f"Expected one FT2232 console on {location}. Set A200T_CONSOLE_USB_PORT.")
    return ports[0]


class SerialSD:
    initialised = False
    port = None

    def connect(self):
        self.port = serial.Serial(console_port(), 115200, timeout=.75,
                                  write_timeout=2, exclusive=True)

    def close(self):
        if self.port is not None:
            self.port.close()

    def acquire(self):
        self.port.reset_input_buffer()
        self.port.write(bytes.fromhex("f5 4a 4d 52 38 46 38 fd"))
        if not self.port.read_until(b"\xa8",size=256).endswith(b"\xa8"):
            raise IOError("No A200T maintenance reply. Check the 800p firmware, "
                          "console port, PC console jumper and idle Finder.")

    def command(self, op):
        self.port.write(bytes([op]))
        if self.port.read(1) != bytes([op | 128]):
            raise IOError("Unexpected microUSB maintenance response")

    def release(self):
        self.command(4)
        self.command(2)

    def transfer(self, data):
        result = bytearray()
        for off in range(0,len(data),512):
            block = data[off:off+512]
            packet = bytearray()
            for i in range(0,len(block),32):
                chunk = block[i:i+32]
                packet.append(127+len(chunk))
                packet.extend(chunk)
            self.port.write(packet)
            reply = self.port.read(len(block))
            if len(reply) != len(block):
                raise IOError("Short microUSB SPI reply")
            result.extend(reply)
        return bytes(result)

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

