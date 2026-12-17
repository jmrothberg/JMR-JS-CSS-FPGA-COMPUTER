"""Check the display contract on import and exercise Finder from the actual card."""
import os
from pathlib import Path
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))

from hardware_model.js_vm import JsHwVm
from tools.compile_js import native_game
from tools.make_sd_image import card_name_83, compile_sidecars, finder_labels, open_volume


def check_format():
    declaration = "tbSessionProperty(ctx, 0, 8);"
    for width, height, viewport in [(640, 400, 0), (640, 480, 2), (800, 600, 1), (800, 600, 2)]:
        html = (f'<canvas width="{width}" height="{height}"></canvas>'
                f'<script>{declaration}tbSessionProperty(ctx, 1, {viewport});</script>')
        try:
            compile_sidecars([("OLD.HTM", html.encode())])
        except ValueError as exc:
            assert "800x600" in str(exc), exc
        else:
            raise AssertionError((width, height, viewport))
    assert not native_game(f'<script data-host="chrome">{declaration}</script>'
                           f'<script>/* {declaration} */ var s="{declaration}";</script>')
    duplicate = b'<script>tbSessionProperty(c,2,"Example|About")</script>'
    assert not finder_labels([("A.HTM", duplicate), ("B.HTM", duplicate)])
    assert finder_labels([("A.HTM", duplicate)]) == b"\x05A.HTM\x07Example"


def check_desktop(volume, folder):
    for name, _ in volume.list_root_info():
        (folder/name).write_bytes(volume.read_file(name))
    for source in (ROOT/"storage").glob("*.HTML"):
        if native_game(source.read_text()):
            assert (folder/card_name_83(source.with_suffix(".JSH").name)).is_file(), source
    labels = (folder/"CARD.SYS").read_bytes()[40:]
    assert b"2DFANTA2.HTM\rFantasy Chess" in labels
    machine = JsHwVm(storage_root=folder)
    machine.step_budget = float("inf")
    machine.load_blob((folder/"FINDER.JSH").read_bytes())

    def frame():
        machine.frame_tick()
        assert not machine.error, machine.error

    def click(x, y):
        for button in (1, 0):
            machine.input.set_mouse(x, y, button)
            frame()

    frame()  # Read directory and saved positions.
    frame()  # First paint.
    pixels = machine.canvas.back
    assert {0, 78, 82, 255} <= set(pixels) and len(set(pixels)) > 8
    square = 100*800 + 650
    assert pixels[square] == pixels[square+801] != pixels[square+1] == pixels[square+800]
    stripes = [pixels[y*800+150] for y in range(51, 62)]
    assert all(a != b for a, b in zip(stripes, stripes[1:])), stripes
    original = bytes(pixels)
    click(78, 118)
    assert bytes(machine.canvas.back) != original
    click(756, 545)
    click(756, 545)
    for _ in range(12):
        frame()
    # A second window has taken focus and the Disk title is now inactive.
    assert len({machine.canvas.back[y*800+150] for y in range(51, 62)}) == 1
    click(62, 56)
    assert [machine.canvas.back[y*800+150] for y in range(51, 62)] == stripes


if __name__ == "__main__":
    check_format()
    with tempfile.TemporaryDirectory() as tmp:
        check_desktop(open_volume(Path(os.environ.get("JMR_CARD_IMG") or ROOT/"build/development.img")), Path(tmp))
    print("PASS native display, game imports, Finder captions, stipple, selection and window activation")
