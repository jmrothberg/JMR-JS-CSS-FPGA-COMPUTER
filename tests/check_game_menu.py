"""Exercise the public mouse path on two installed games on the KU5P model."""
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
    # H2 is in the enlarged right-hand portion of the chessboard.
    x, y = 200 + 7*54, 28 + 6*54
    cursor_pixel = int(y * 578 / 480 + 22)*800 + int(x * 1.25) + 10
    before = chess.canvas.back[cursor_pixel]
    menu = bytes(chess.canvas.back[:22*800])
    mouse(chess, int((x+27)*1.25), int((y+27)*578/480)+22, 1)
    mouse(chess, int((x+27)*1.25), int((y+27)*578/480)+22, 0)
    assert chess.canvas.back[cursor_pixel] != before
    assert bytes(chess.canvas.back[:22*800]) == menu
    print("PASS File menu pauses and restores the game; mouse selects H2 on the expanded board")


if __name__ == "__main__":
    check(open_volume(Path(os.environ.get("JMR_CARD_IMG") or ROOT / "build/development.img")))
