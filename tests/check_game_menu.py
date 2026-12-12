"""Exercise the public mouse path on installed games on the KU5P model."""
from pathlib import Path
import os
import sys

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
from hardware_model.js_vm import JsHwVm
from tools.make_sd_image import open_volume


def frame(machine):
    machine.frame_tick()
    assert not machine.error, machine.error


def mouse(machine, x, y, buttons):
    machine.input.set_mouse(x, y, buttons)
    frame(machine)


def check(volume):
    boxes = JsHwVm()
    boxes.load_blob(volume.read_file("BOXES.JSH"))
    frame(boxes)
    # The changing frame counter is at the foot of the screen.
    before = bytes(boxes.canvas.back[:100*800])
    count = boxes.globals["n"]
    mouse(boxes, 50, 10, 1)
    assert boxes.globals["_tbMenu"] == 0
    assert bytes(boxes.canvas.back[22*800:50*800]) != before[22*800:50*800]
    frame(boxes)
    assert boxes.globals["n"] == count
    mouse(boxes, 500, 120, 0)
    assert boxes.globals["_tbMenu"] == -1 and boxes.globals["n"] > count
    assert bytes(boxes.canvas.back[:100*800]) == before

    chess = JsHwVm()
    chess.load_blob(volume.read_file("2DFANTA2.JSH"))
    frame(chess)
    # H2 is in the right-hand portion of the chessboard.
    x, y = 265 + 7*54, 72 + 6*54
    cursor_pixel = y*800 + x + 10
    before = chess.canvas.back[cursor_pixel]
    menu = bytes(chess.canvas.back[:22*800])
    mouse(chess, x+27, y+27, 1)
    mouse(chess, x+27, y+27, 0)
    assert chess.canvas.back[cursor_pixel] != before
    assert bytes(chess.canvas.back[:22*800]) == menu
    print("PASS File menu pauses and restores the game; mouse selects H2 on the native board")

    field = JsHwVm()
    field.step_budget = float("inf")
    field.load_blob(volume.read_file("CBFLDF.JSH"))
    frame(field)
    assert field.globals['pathN'] == 26
    assert field.globals['cbOn'], "Field background exceeds the cache"
    x, y = 10*24 + 12, 40 + 11*24 + 12

    def tower():
        return b"".join(field.canvas.back[r*800+x-9:r*800+x+9] for r in range(y-9, y+9))

    mouse(field, x, y, 0)
    before = tower()
    mouse(field, x, y, 1)
    mouse(field, x, y, 0)
    assert field.globals['pathN'] == 28
    assert tower() != before
    mouse(field, x, y, 2)
    mouse(field, x, y, 0)
    assert field.globals['pathN'] == 26
    assert tower() == before
    print("PASS Field Run places and sells a tower, reroutes and restores the path")


if __name__ == "__main__":
    check(open_volume(Path(os.environ.get("JMR_CARD_IMG") or ROOT / "build/development.img")))
