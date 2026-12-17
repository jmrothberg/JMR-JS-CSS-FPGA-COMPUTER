"""Replay a jump against the unchanged on-card game in the Verilated KU5P."""
import os
from pathlib import Path
import re
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
from functional_model.jsb_format import ProgramImage
from hardware_model.js_vm import value_payload, value_unpack_number
from runtime.backend import parse_status_kv
from runtime.sim_backend import SimBackend
from tools.make_sd_image import open_volume


def replay(title):
    image = ProgramImage(title.read_bytes())
    state_slot = image.var_names.index("state")
    sim = SimBackend()

    def fields(handle):
        raw = sim._rpc(f"OBJPEEK {value_payload(handle)}")
        return {image.names[int(key)]: int(bits, 16)
                for key, bits in re.findall(r"k=(\d+) v=([a-f0-9]+)", raw)}

    def advance():
        sim._rpc("FRAME")
        status = parse_status_kv(sim._rpc("VMSTAT?"))
        assert not status["fault"], (status["ip"], status["fsite"])
        assert status["sname"] == "S_WAIT_FRAME" and status["raf"], status["sname"]
        state = fields(int(sim._rpc(f"VVARPEEK {state_slot}").split("v=0x")[1], 16))
        player = fields(state["player"])
        return tuple(value_unpack_number(v) for v in
                     (state["timeMs"], player["y"], player["vy"], player["landT"]))

    try:
        assert sim._rpc("JSHLOAD " + str(title)).startswith("OK")
        clock, ground, _, _ = advance()
        sim._rpc("KEYEVT 32 1 32")
        rising = falling = landed = False
        for i in range(75):
            if i == 2:
                sim._rpc("KEYEVT 32 0 0")
            now, y, vy, dust = advance()
            assert now > clock, "game loop stopped advancing"
            clock = now
            if not rising and y > ground and vy > 0:
                rising = True
                print("PASS takeoff", flush=True)
            if rising and not falling and vy < 0:
                falling = True
                print("PASS descent", flush=True)
            if falling and y == ground and vy == 0 and dust > 0:
                landed = True
            if landed and dust == 0:
                assert y == ground and vy == 0
                print("PASS landing and continued play after dust cleared", flush=True)
                return
        raise AssertionError((rising, falling, landed))
    finally:
        sim.shutdown()


if __name__ == "__main__":
    disk = Path(os.environ.get("JMR_CARD_IMG") or ROOT / "build/development.img")
    with tempfile.TemporaryDirectory() as tmp:
        binary = Path(tmp) / "SUPERMAR.JSH"
        binary.write_bytes(open_volume(disk).read_file(binary.name))
        replay(binary)
