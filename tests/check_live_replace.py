"""Replace a running game through the GUI simulator's direct-image interface."""

import os
import shutil
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
from runtime.backend import parse_status_kv
from runtime.sim_backend import SimBackend
from tools.make_sd_image import open_volume


def run(work):
    card = work / "card.img"
    shutil.copyfile(Path(os.environ.get("JMR_CARD_IMG") or ROOT / "build/development.img"), card)
    os.environ["JMR_CARD_IMG"] = str(card)
    os.environ.pop("JMR_SIM_HOST", None)
    volume = open_volume(card)
    sim = SimBackend()
    try:
        sim._rpc("KEY 20")
        for _ in range(600):
            sim._rpc("TICKN 10000")
            if "rom=1" in sim._rpc("SYS?") and "role=9 " in sim._rpc("WINDOW?"):
                break
        else:
            raise AssertionError("The simulator did not install the resident Toolbox")

        for name in ("CBDNKF.JSH", "INVF.JSH"):
            path = work / name
            path.write_bytes(volume.read_file(name))
            assert sim._rpc("JSHLOAD " + str(path)).startswith("OK")
            for frame in range(12):
                if frame in (2, 6):
                    key = 13 if frame == 2 else 32
                    sim._rpc(f"KEYEVT {key} 1 {key}")
                if frame in (3, 7):
                    sim._rpc(f"KEYEVT {key} 0 0")
                for _ in range(80):
                    sim._rpc("FRAME 2000000")
                    state = parse_status_kv(sim._rpc("VMSTAT?"))
                    assert not state["fault"], (name, frame, state)
                    if state["sname"] == "S_WAIT_FRAME" and not state["fcap"]:
                        break
                else:
                    raise AssertionError((name, frame, state))
        print("PASS direct replacement of running Donkey Kong with Space Invaders")
    finally:
        sim.shutdown()


if __name__ == "__main__":
    with tempfile.TemporaryDirectory() as scratch:
        run(Path(scratch))
