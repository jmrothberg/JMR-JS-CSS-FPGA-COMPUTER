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
from runtime.backend import parse_status_kv
from sim.finder_driver import FinderDriver
from game_scene import check_scene
from functional_model.jsb_format import read_artx
from tools.make_sd_image import open_volume

GAMES = ("2DFANTA2","ASTEROI9","ASTEROID","AURORA","BOMBFAST","BOXES","BOXES2","CBCENTIP",
         "CBDNKF","CBFLDF","CBMKBA","CBMKCA","CBMRDOF","CBPACFAS","DOOM","DOOM3DFI",
         "GAUNT","INVF","JOYDEMO","MINDCRFT","MISSILE","OUTRUN63","PRINCEB",
         "QUAKE","RIDGERAC","SNDDEMO","STARWARS","SUPERMAR","TANK")


def run(work, titles):
    card = work / "card.img"
    shutil.copyfile(os.environ.get("JMR_CARD_IMG") or ROOT / "build/development.img", card)
    os.environ["JMR_CARD_IMG"] = str(card)
    os.environ.pop("JMR_SIM_HOST", None)
    volume = open_volume(card)
    sim = SimBackend()
    desktop = FinderDriver(sim)
    try:
        assert sim._use_rtl and sim.available
        sim._rpc("KEY 20")
        desktop.wait_for(9)
        for name in titles:
            palette = read_artx(volume.read_file("CBPACFAS.ART"))[0] if name=="CBPACFAS" else None
            desktop.open_icon(name + ".HTM")
            for _ in range(1500):
                sim._rpc("TICKN 1000")
                sim._rpc("FRAME 2000000")
                state = desktop.vm()
                if desktop.role() in (6, 8) and state["sname"] == "S_WAIT_FRAME":
                    break
            else:
                raise AssertionError((name, "failed to open from Finder", desktop.role(), state))
            menu = None
            pictures = set()
            colors = set()
            before = parse_status_kv(sim._rpc("CACHESTAT?"))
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
                    bar = pixels[:22*800]
                    assert len(set(bar)) >= 2, (name, "missing menu")
                    if menu is not None:
                        assert bar == menu, (name, "game overwrote menu")
                    menu = bar
                    view = pixels[22*800:]
                    # Sample the displayed bank on consecutive frames. A cache
                    # restore can erase a sprite here even if the draw bank is fine.
                    if frame == 9 or name in ("CBPACFAS", "CBMRDOF"):
                        check_scene(name, pixels, palette)
                    pictures.add(view)
                    colors.update(view)
            assert len(colors) >= 2, (name, "blank game area", colors)
            after = parse_status_kv(sim._rpc("CACHESTAT?"))
            active, edges, bursts = (int(after[key])-int(before[key]) for key in ("active", "edges", "bursts"))
            if edges:
                print(f"{name} {active} active fabric clocks, {bursts} slot transfers, "
                      f"{100*(active/(2*edges)-1):.2f}% added by VM clock holds", flush=True)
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
