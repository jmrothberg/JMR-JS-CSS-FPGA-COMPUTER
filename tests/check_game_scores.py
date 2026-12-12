"""Score writes must survive optimization, a disk write and a fresh game load."""
import os
from pathlib import Path
import shutil
import sys
import tempfile
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
from functional_model.bytecode import Op
from functional_model.jsb_format import ProgramImage
from hardware_model.js_vm import JsHwVm
from tools.compile_js import compile_html_text, encode_html_chunk
from tools.make_sd_image import open_volume


def run(blob):
    machine = JsHwVm()
    machine.step_budget = float("inf")
    machine.load_blob(blob)
    assert not machine.error, machine.error
    machine.frame_tick()
    assert not machine.error, machine.error
    return machine


def check(disk):
    # Start clean even when testing a disk that already contains a personal best.
    volume = open_volume(disk)
    for name in ("PREFSA.SYS", "PREFSB.SYS"):
        if name in volume.catalog():
            volume.delete_file(name)
    disk.write_bytes(bytes(volume.card.image))
    games = {"CBMRDOF": 100, "ASTEROID": 1450}
    for game in games:
        # These games only use getItem/setItem on the global storage object.
        # A raw method call here is an unlinked copy from the inliner.
        image = ProgramImage(volume.read_file(game + ".JSH"))
        for op in image.decode().code:
            if op[0] == Op.CALL_METHOD:
                assert image.names[op[1]] not in ("getItem", "setItem"), game

    # Tiny helper called inside another function used to get copied before
    # localStorage relocation. Write on two separate launches, then read via
    # the installed games, including their text-to-number conversion.
    for key, value in (("MRDO_HI", 100), ("ASTEROID_HI", 1450)):
        src = f"""<canvas width="800" height="600"></canvas><script>
        var done=0;
        function save(){{localStorage.setItem("{key}","{value}");}}
        function finish(){{save(); done=1;}}
        finish();
        </script>"""
        vm = run(encode_html_chunk(compile_html_text(src)))
        assert vm.globals["done"] == 1
    for game, value in games.items():
        vm = run(open_volume(disk).read_file(game + ".JSH"))
        assert vm.globals["hi"] == value, (game, vm.globals["hi"])
        print("PASS", game, "score reload", value, flush=True)


if __name__ == "__main__":
    source = Path(os.environ.get("JMR_CARD_IMG") or ROOT / "build/development.img")
    with tempfile.TemporaryDirectory() as tmp:
        target = Path(tmp) / "scores.img"
        shutil.copyfile(source, target)
        with patch.dict(os.environ, JMR_CARD_IMG=str(target)):
            check(target)
