"""Qualify the expanded KU5P name table on the model and Verilated VM."""

import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))

from functional_model.jsb_format import ProgramImage
from hardware_model.js_vm import JsHwVm, value_unpack_number
from runtime.backend import parse_status_kv
from runtime.sim_backend import SimBackend
from tools.compile_js import compile_html_text, encode_html_chunk

FRAMES = 128
STATIC_LITERALS = 1050


def fixture(static_count=STATIC_LITERALS):
    literals = "\n".join(f'anchor = "static-{i:04d}";' for i in range(static_count))
    # Direct simulator loads have no card-mounted resident Toolbox.
    source = f"""
    <script>
    var anchor="", first="", last="", frames=0, verified=0;
    {literals}
    function nextFrame() {{
        var current="tick:" + frames;
        if(frames===0) first=current;
        if(strByte(current,current.length-1)===48+frames%10 &&
           current!==last && strByte(first,5)===48 &&
           strByte(anchor,anchor.length-1)==={48 + (static_count - 1) % 10}) verified++;
        last=current;
        frames++;
        if(frames<{FRAMES}) requestAnimationFrame(nextFrame);
    }}
    requestAnimationFrame(nextFrame);
    </script>"""
    return ProgramImage(encode_html_chunk(compile_html_text(source)))


def check_model(image):
    model = JsHwVm()
    model.load_image(image)
    assert model.error is None, model.error
    for _ in range(FRAMES):
        model.frame_tick()
        assert model.error is None, model.error
    assert model.globals["frames"] == model.globals["verified"] == FRAMES, model.checkpoint()


def check_rtl(image):
    sim = SimBackend()
    try:
        assert sim._use_rtl and sim.available
        sim._program_image = image.data
        assert sim._stream_program_image().startswith("OK")
        slots = [image.var_names.index(name) for name in ("frames", "verified")]
        for _ in range(FRAMES + 10):
            sim._rpc("FRAME 1000000")
            state = parse_status_kv(sim._rpc("VMSTAT?"))
            assert not state["fault"], state
            values = []
            for slot in slots:
                peek = parse_status_kv(sim._rpc(f"VVARPEEK {slot}"))
                values.append(value_unpack_number(int(peek["v"], 16)) if peek["valid"] else 0)
            if values[0] == FRAMES:
                break
        assert values == [FRAMES, FRAMES], values
    finally:
        sim.shutdown()


if __name__ == "__main__":
    image = fixture()
    assert image.names.index(f"static-{STATIC_LITERALS - 1:04d}") >= 1024
    check_model(image)
    check_rtl(image)
    print(f"PASS {len(image.names)} static names and {FRAMES} frames creating new strings")
