"""Drive a simulated Finder through the same keyboard, mouse and file records as the GUI."""
import base64
import re
import struct
from runtime.backend import parse_status_kv


class FinderDriver:
    def __init__(self, sim):
        self.rpc = sim._rpc

    def vm(self):
        state = parse_status_kv(self.rpc("VMSTAT?"))
        assert not state.get("fault"), state
        return state

    def role(self):
        return int(re.search(r"role=(\d+)", self.rpc("WINDOW?")).group(1))

    def settle(self, frames=2):
        for _ in range(frames):
            for _ in range(40):
                self.rpc("FRAME 20000000")
                state = self.vm()
                if state.get("sname") in ("S_DONE", "S_IDLE") or (
                        state.get("sname") == "S_WAIT_FRAME" and not state.get("fcap")):
                    break
            else:
                raise AssertionError(("frame timeout", state))

    def click(self, x, y):
        for button in (1, 0):
            self.rpc(f"MOUSE {x} {y} {button}")
            self.settle()

    def tap(self, code, text=0):
        self.rpc(f"KEYEVT {code} 1 {text}")
        self.settle(2)
        self.rpc(f"KEYEVT {code} 0 0")
        self.settle(2)

    def wait_for(self, want, polls=400):
        for _ in range(polls):
            self.rpc("TICKN 1000")
            self.rpc("FRAME 2000000")
            if self.role() == want and self.vm().get("sname") not in ("S_IDLE", "S_DONE"):
                self.settle(4)
                return
        raise AssertionError(("timeout waiting for role", want, self.rpc("WINDOW?"), self.rpc("STATUS?")))

    def arena(self, addr, n):
        out = b""
        while n > 0:
            if addr < 73728:
                base, take = 3747840 + addr, min(n, 73728 - addr)
            else:
                base, take = 3887104 + addr - 73728, n
            reply = self.rpc(f"SRAMDUMP {base} {take}")
            out += base64.b64decode(reply.split(" ", 3)[3])
            addr, n = addr + take, n - take
        return out

    def finder_slot(self, name):
        count = self.arena(16386, 1)[0]
        table = self.arena(8192, count * 32)
        for s in range(count):
            rec = table[s * 32:s * 32 + 32]
            if rec[0] == len(name) and rec[1:1 + len(name)] == name.encode():
                return rec
        return None

    def disk_window(self):
        wins = self.arena(16896, 128)
        for w in range(8):
            rec = wins[w * 16:w * 16 + 16]
            if rec[0] and rec[1] == 0 and rec[2] == 0:
                return w, rec
        raise AssertionError("no disk window")

    def open_icon(self, name):
        for _ in range(30):
            rec = self.finder_slot(name)
            assert rec is not None, f"{name} is not in Finder's table"
            w, win = self.disk_window()
            x, y, ww, wh = struct.unpack("<HHHH", win[5:13])
            ix = x - win[14] * 16 + 2 + struct.unpack("<H", rec[22:24])[0]
            iy = y + 48 + struct.unpack("<H", rec[24:26])[0] - win[4] * 16
            if y + 52 <= iy and iy + 40 <= y + wh - 16 and x <= ix and ix + 32 <= x + ww - 16:
                self.click(ix + 16, iy + 16)
                self.click(ix + 16, iy + 16)
                return
            if iy + 40 > y + wh - 16:
                self.click(x + ww - 8, y + wh - 36)
            elif iy < y + 52:
                self.click(x + ww - 8, y + 70)
            else:
                raise AssertionError((name, "icon is off to the side", ix, iy))
        raise AssertionError((name, "could not scroll to the icon"))
