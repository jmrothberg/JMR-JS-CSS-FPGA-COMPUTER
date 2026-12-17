"""Exercise KU5P name binding and check every installed program's trailer."""
import os
from pathlib import Path
import re
import sys

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
from functional_model.jsb_format import ProgramImage, _LOADER_HASHES, _LOADER_NAMES, _name_hash
from hardware_model.js_vm import JsHwVm
from tools.compile_js import compile_html_text, encode_html_chunk
from tools.make_sd_image import open_volume


def check_contract():
    rtl = (ROOT / "rtl/engines/jmr_js_vm.sv").read_text()
    hooks = {int(h) for h in re.findall(r"== 16'd(\d+)\)\s*id_", rtl)}
    hooks.update(range(46080, 46090))
    hooks.update(range(52303, 52309))
    assert hooks == set(_LOADER_HASHES), hooks.symmetric_difference(_LOADER_HASHES)
    assert len(_LOADER_HASHES) == len(_LOADER_NAMES)
    assert _name_hash("sfxGhostEat") == _name_hash("fillStyle")
    assert _name_hash("steerIn") == _name_hash("now")
    assert _name_hash("mtype") == _name_hash("height")


def check_program(image):
    # RTL loads each native ID from the last matching hash in trailer order.
    bound = {_name_hash(n): n for n in image.names}
    for hook in _LOADER_NAMES:
        if hook in image.names:
            assert bound[_name_hash(hook)] == hook, (hook, bound[_name_hash(hook)])


def check_compiler():
    source = """<canvas width="800" height="600"></canvas><script>
    var c=document.getElementById('c').getContext('2d');
    c.fillStyle='#ffff00';
    var sfxGhostEat=3;
    var $sfxGhostEat=4;
    c.fillRect(0,22,sfxGhostEat+$sfxGhostEat,2);
    </script>"""
    chunk = compile_html_text(source)
    blob = encode_html_chunk(chunk)
    assert encode_html_chunk(chunk) == blob
    check_program(ProgramImage(blob))
    vm = JsHwVm()
    vm.load_blob(blob)
    assert not vm.error, vm.error
    row = vm.canvas.back[22*800:22*800+8]
    assert row[0] and row[:7] == row[:1]*7 and not row[7], row
    try:
        encode_html_chunk(compile_html_text(source.replace("var sfxGhostEat=3;", 'var m="sfxGhostEat"; var sfxGhostEat=3;')))
    except ValueError as exc:
        assert "sfxGhostEat" in str(exc) and "fillStyle" in str(exc)
    else:
        raise AssertionError("a visible string must never be silently renamed")


if __name__ == "__main__":
    check_contract()
    check_compiler()
    volume = open_volume(Path(os.environ.get("JMR_CARD_IMG") or ROOT/"build/development.img"))
    for filename, _ in volume.list_root_info():
        if filename.endswith(".JSH"):
            check_program(ProgramImage(volume.read_file(filename)))
    print("PASS native dispatch names, variable aliases, literal safety and disk programs")
