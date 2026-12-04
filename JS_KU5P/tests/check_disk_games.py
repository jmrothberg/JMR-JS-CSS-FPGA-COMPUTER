"""Boot the disk Toolbox and exercise the installed game images with real RTL."""

import base64
import os
import shutil
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
from runtime.sim_backend import SimBackend
from sim.finder_driver import FinderDriver

GAMES = ("CBPACFAS", "CBCENTIP", "CBMRDOF", "CBFLDF", "CBMKBA", "CBMKCA", "CBDNKF", "INVF")


def run(work, titles):
    card = work / "card.img"
    shutil.copyfile(ROOT / "build/development.img", card)
    os.environ["JMR_CARD_IMG"] = str(card)
    os.environ.pop("JMR_SIM_HOST", None)
    sim = SimBackend()
    desktop = FinderDriver(sim)
    try:
        assert sim._use_rtl and sim.available
        sim._rpc("KEY 20")
        desktop.wait_for(9)
        for name in titles:
            desktop.open_icon(name + ".HTM")
            for _ in range(1500):
                sim._rpc("TICKN 1000")
                sim._rpc("FRAME 2000000")
                state = desktop.vm()
                if desktop.role() in (6, 8) and state["sname"] == "S_WAIT_FRAME":
                    break
            else:
                raise AssertionError((name, "failed to open from Finder", desktop.role(), state))
            pictures = set()
            colors = set()
            for frame in range(12):
                if frame in (2, 6):
                    key = 13 if frame == 2 else 32
                    sim._rpc(f"KEYEVT {key} 1 {key}")
                if frame in (3, 7):
                    sim._rpc(f"KEYEVT {key} 0 0")
                desktop.settle(1)
                if frame >= 7:
                    _, width, height, encoded = sim._rpc("FB?").split(" ", 3)
                    assert (width, height) == ("800", "600"), (width, height)
                    pixels = base64.b64decode(encoded)
                    assert len(pixels) == 800 * 600
                    view = b"".join(pixels[y*800+80:y*800+720] for y in range(100, 520))
                    pictures.add(view)
                    colors.update(view)
            assert len(colors) >= 2, (name, "blank game area", colors)
            print(f"PASS {name}: 12 RTL frames, {len(colors)} colors, {len(pictures)} distinct sampled images", flush=True)
            sim._rpc("KEY 1b")
            desktop.wait_for(9)
    finally:
        sim.shutdown()


if __name__ == "__main__":
    titles = sys.argv[1:] or GAMES
    assert all(title in GAMES for title in titles)
    with tempfile.TemporaryDirectory() as directory:
        run(Path(directory), titles)
