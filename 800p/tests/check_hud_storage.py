"""Exercise disposable Canvas text, retained handles and both independent limits."""
from pathlib import Path
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
from functional_model.bytecode import Op
from functional_model.jsb_format import ProgramImage, PROGRAM_MAX_NAMES, PROGRAM_NAME_BYTES
from hardware_model.js_vm import JsHwVm, value_unpack_number
from runtime.backend import parse_status_kv
from runtime.sim_backend import SimBackend
from tools.compile_js import compile_html_text, encode_html_chunk


def compile_test(source):
    return compile_html_text('<canvas id="c" width="800" height="600"></canvas><script>' + source + '</script>')


def execute(image, expected, *, drain_boot=False):
    model = JsHwVm()
    model.load_image(image)
    assert not model.error, model.error
    for name, value in expected.items():
        assert model.globals[name] == value, (name, model.globals[name])
    sim = SimBackend()
    try:
        assert sim._use_rtl and sim.available
        # Let the boot loader drain before writing code RAM. Otherwise the
        # startup disk transfer can overwrite a long-running test mid-draw.
        if drain_boot:
            with tempfile.NamedTemporaryFile(suffix=".JSH") as file:
                file.write(image.data)
                file.flush()
                assert sim._rpc("JSHLOAD " + file.name).startswith("OK")
        else:
            sim._program_image = image.data
            assert sim._stream_program_image().startswith("OK")
        for _ in range(2000):
            sim._rpc("FRAME 1000000")
            status = parse_status_kv(sim._rpc("VMSTAT?"))
            assert not status["fault"], (status["fsite"], status["ip"], status["fault"])
            if status["sname"] in ("S_IDLE", "S_DONE"):
                break
        else:
            raise AssertionError(status)
        for name, value in expected.items():
            slot = image.var_names.index(name)
            peek = parse_status_kv(sim._rpc(f"VVARPEEK {slot}"))
            assert peek["valid"] and value_unpack_number(int(peek["v"], 16)) == value, (name, peek)
        return parse_status_kv(sim._rpc("IDS?"))["names_n"]
    finally:
        sim.shutdown()


def hud(count):
    # More distinct labels and cumulative bytes than either permanent budget.
    source = """
    var ctx=document.getElementById("c").getContext("2d");
    var seed=42, saved="Keep"+seed, box={}, list=[saved];
    box[saved]=saved;
    var score=0, verified=0;
    function draw(){
        ctx.fillText("SCORE AND TIME IN THE CURRENT ROUND " + score.toFixed(0), 32, 56);
    }
    for(score=0;score<COUNT;score++)draw();
    score=0;draw();
    if(list[0]===saved && box[saved]===saved && saved.length===6 &&
       strByte(saved,0)===75 && strByte(saved,1)===101 && strByte(saved,2)===101 &&
       strByte(saved,3)===112 && strByte(saved,4)===52 && strByte(saved,5)===50) verified=1;
    """.replace("COUNT", str(count))
    chunk = compile_test(source)
    assert sum(ins[0] == Op.TEXT_MARK for ins in chunk.code) == 1
    image = ProgramImage(encode_html_chunk(chunk))
    names = execute(image, {"verified": 1, "score": 0}, drain_boot=True)
    assert names <= len(image.names) + 10, (names, len(image.names))
    print(f"PASS {count} HUD draws, restart, retained variable, array, object and key", flush=True)


def boundaries():
    # Padding symbols have no globals. The last three keys must never alias.
    chunk = compile_test('var obj={},result=0;obj.low=3;obj.high=7;obj.last=11;result=obj.low+obj.high+obj.last;')
    old = chunk.names[:]
    names = [name for name in old if name not in ("low","high","last")]
    names += [f"pad{i}" for i in range(PROGRAM_MAX_NAMES-len(names))]
    names[1023], names[1024], names[2047] = "low","high","last"
    chunk.names = names
    for i,(op,*args) in enumerate(chunk.code):
        if op in (Op.LOAD_VAR, Op.STORE_VAR, Op.LET_VAR, Op.GET_PROP, Op.SET_PROP, Op.CALL_NATIVE, Op.CALL_METHOD):
            args[0]=names.index(old[args[0]])
            chunk.code[i]=(op,*args)
    image = ProgramImage(encode_html_chunk(chunk))
    assert len(image.names)==PROGRAM_MAX_NAMES
    execute(image, {"result":21})
    chunk.names.append("overflow")
    try:
        encode_html_chunk(chunk)
    except ValueError as error:
        assert "name count 2049" in str(error), error
    else:
        raise AssertionError("accepted excess names")
    chunk.names.pop()
    chunk.names[1020] += "x"*(PROGRAM_NAME_BYTES-sum(len(n.encode()) for n in chunk.names))
    image = ProgramImage(encode_html_chunk(chunk))
    execute(image, {"result":21})
    chunk.names[1020] += "y"
    try:
        encode_html_chunk(chunk)
    except ValueError as error:
        assert "name bytes 61441" in str(error), error
    else:
        raise AssertionError("accepted excess bytes")
    print("PASS independent name and byte limits, property indexes 1023, 1024, 2047", flush=True)


def live_limits():
    for resource in ("names", "bytes"):
        chunk = compile_test('var a="left",b="right",c=a+b;')
        image = ProgramImage(encode_html_chunk(chunk))
        if resource == "names":
            chunk.names.extend(f"pad{i}" for i in range(PROGRAM_MAX_NAMES - len(image.names)))
        else:
            chunk.names.append("x" * (PROGRAM_NAME_BYTES - sum(len(n.encode()) for n in image.names)))
        image = ProgramImage(encode_html_chunk(chunk))
        model = JsHwVm()
        model.load_image(image)
        assert model.error and ("overflow" if resource == "names" else "NAME_BYTES") in str(model.error), model.error
        assert tuple(model._value_strings) == tuple(image.names)
        sim = SimBackend()
        try:
            sim._program_image = image.data
            assert sim._stream_program_image().startswith("OK")
            for _ in range(8):
                sim._rpc("FRAME 1000000")
                status = parse_status_kv(sim._rpc("VMSTAT?"))
                if status["fault"]:
                    break
            assert status["fault"] == 3 and status["fsite"] == 15163, (status["fault"], status["fsite"])
            assert parse_status_kv(sim._rpc("IDS?"))["names_n"] == len(image.names)
        finally:
            sim.shutdown()
    print("PASS runtime exhaustion rejects new strings without wrapping", flush=True)


def dynamic_rgb():
    from functional_model.canvas_source import extended_canvas
    source = """
    var ctx=document.getElementById("c").getContext("2d");
    var i=0;
    while(i<256){
        ctx.fillStyle="rgb("+i+","+Math.min(255,i+20)+",0)";
        ctx.fillRect(30,30,1,1);
        i++;
    }
    """
    lowered = extended_canvas(source, explicit=True)
    assert "_ku_rgb(" in lowered
    for read in ["ctx.fillStyle", "ctx['fillStyle']"]:
        assert "_ku_rgb(" not in extended_canvas(source + "var saved=" + read + ";", explicit=True)
    html = '<canvas id="c" width="800" height="600"></canvas><script data-ku5p-canvas>' + source + '</script>'
    image = ProgramImage(encode_html_chunk(compile_html_text(html)))
    assert execute(image, {"i": 256}) < len(image.names) + 16
    print("PASS dynamic RGB draws and observable style readback", flush=True)


if __name__ == "__main__":
    dynamic_rgb()
    live_limits()
    boundaries()
    hud(2049)
