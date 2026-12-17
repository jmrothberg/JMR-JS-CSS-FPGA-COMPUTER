"""Run the shared scan converter on both the KU5P model and the full CPU."""
import base64
import os
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from functional_model.canvas_source import extended_canvas
from functional_model.jsb_format import ProgramImage
from hardware_model.js_vm import JsHwVm
from runtime.backend import parse_status_kv
from runtime.sim_backend import SimBackend
from tools.compile_js import compile_html_text, encode_html_chunk

SOURCE = """<canvas width="800" height="600"></canvas>
<script data-ku5p-canvas>
var c=document.getElementById("c").getContext("2d");
c.fillStyle=2;
c.beginPath();c.moveTo(16,24);c.lineTo(64,24);c.lineTo(80,40);c.lineTo(0,40);
c.closePath();c.fill();
c.fillStyle=3;
c.beginPath();c.moveTo(18,44);c.lineTo(12,56);c.lineTo(75,56);c.lineTo(63,44);
c.fill();
c.fillStyle=4;
c.beginPath();c.moveTo(4,60);c.lineTo(84,60);c.lineTo(81,89);
c.lineTo(21,96);c.lineTo(2,84);c.closePath();c.rect(20,65,30,10);c.fill("evenodd");
c.strokeStyle=5;c.lineWidth=3;
c.beginPath();c.moveTo(8,100);c.lineTo(65,125);c.lineTo(80,103);c.stroke();
var css="rgba(200,200,200,0.35)";
c.fillStyle=css;
if(c.fillStyle!==css)runtimeFault(5);
c.fillRect(4,140,12,8);
var channel=200;
c.fillStyle="rgba("+channel+",200,200,0.35)";
c.fillRect(24,140,12,8);
</script>"""


def check():
    lowered = extended_canvas(SOURCE.split("<script data-ku5p-canvas>")[1].split("</script>")[0], explicit=True)
    assert 'if(value==="rgba(200,200,200,0.35)")return 1506330824;' in lowered
    data = encode_html_chunk(compile_html_text(SOURCE))
    model = JsHwVm()
    model.load_image(ProgramImage(data))
    assert not model.error, model.error
    expected = model.canvas.back
    for x, y, ink in [(41, 35, 2), (8, 24, 0), (40, 51, 3), (7, 70, 4),
                      (28, 70, 0), (43, 90, 4), (37, 113, 5), (74, 111, 5)]:
        assert expected[800*y+x] == ink, (x, y, expected[800*y+x])
    assert expected[143*800+8] == expected[143*800+28]
    sim = SimBackend()
    try:
        assert sim._use_rtl and sim.available
        sim._program_image = data
        assert sim._stream_program_image().startswith("OK")
        for _ in range(100):
            sim._rpc("TICKN 1000")
            state = parse_status_kv(sim._rpc("VMSTAT?"))
            assert not state["fault"], state
            if state["sname"] == "S_IDLE":
                break
        else:
            raise AssertionError(state)
        pixels = base64.b64decode(sim._rpc("FBBANK? 1").split(" ", 3)[3])
        assert len(pixels) == 800*600
        for y in range(22, 150):
            assert pixels[y*800:(y+1)*800] == expected[y*800:(y+1)*800], y
    finally:
        sim.shutdown()
    print("PASS both quad orientations, compound fill and diagonal strokes on RTL")


if __name__ == "__main__":
    os.environ.pop("JMR_SIM_HOST", None)
    check()
