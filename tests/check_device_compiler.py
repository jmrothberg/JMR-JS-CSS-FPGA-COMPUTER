"""Execute the boot-disk compiler chain on the machine model, then run its output on RTL."""
import os
import sys
import base64
import subprocess
import tempfile
import zlib
from itertools import product
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
from functional_model.jsb_format import ProgramImage
from hardware_model.js_vm import JsHwVm
from runtime.backend import parse_status_kv
from runtime.sim_backend import SimBackend
from tools.lower_ku5p import prepare_script
from tools.selfhost import self_compile
from tools.card_runtime import libraries, native_table
from functional_model.bytecode import Op


def compile_device(title, html):
    if "--source-stages" not in sys.argv:
        return self_compile(title, html)
    result = subprocess.run(["node", str(ROOT / "tests/device_stages.cjs")], input=html.encode(),
                            capture_output=True, timeout=60)
    if result.returncode:
        raise RuntimeError(result.stderr.decode())
    return result.stdout


def exercise(title, script, expected_globals, pixels=None, *, linked=False, required_natives=()):
    marker = "<!-- jmr-toolbox: resident-v2 -->" if linked else ""
    image = ProgramImage(compile_device(title, marker + "<html><script>" + script + "</script></html>"))
    if required_natives:
        chunk = image.decode()
        calls = [chunk.names[op[1]] for op in chunk.code if op[0] == Op.CALL_NATIVE]
        assert set(required_natives) <= set(calls), (title, calls)
        assert not any(name.startswith("_ku_math") for name in chunk.names)
    model = JsHwVm()
    model.load_image(image)
    assert not model.error, model.error
    sim = SimBackend()
    try:
        assert sim._use_rtl and sim.available
        if linked:
            # As in check_media_release, Finder must first install the resident
            # Toolbox. A cold PROGSTART correctly rejects a linked program.
            from sim.finder_driver import FinderDriver
            sim._rpc("KEY 20")
            FinderDriver(sim).wait_for(9)
            with tempfile.NamedTemporaryFile(suffix=".JSH") as binary:
                binary.write(image.data)
                binary.flush()
                assert sim._rpc("JSHLOAD " + binary.name).startswith("OK")
        else:
            sim._program_image = image.data
            assert sim._stream_program_image().startswith("OK")
        for _ in range(1500):
            sim._rpc("TICKN 1000")
            state = parse_status_kv(sim._rpc("VMSTAT?"))
            assert not state["fault"], (title, state["fault"], state["fsite"], state["ip"])
            if state["sname"] == "S_IDLE":
                break
        else:
            raise RuntimeError(state)
        for name, expected in expected_globals.items():
            slot = image.var_names.index(name)
            assert model.globals[name] == expected, (name, model.globals[name])
            actual = parse_status_kv(sim._rpc(f"VVARPEEK {slot}"))
            assert actual["valid"] and int(actual["v"], 16) == model._value_vars[slot], (name, actual)
        if pixels:
            bank = base64.b64decode(sim._rpc("FBBANK? 1").split(" ", 3)[3])
            for (x,y), rgb in pixels.items():
                offset = y*800+x
                assert bank[offset] == model.canvas.back[offset], (x,y)
                assert model.canvas.palette[bank[offset]] == rgb, (x,y,model.canvas.palette[bank[offset]])
        stage = "source stages" if "--source-stages" in sys.argv else "compiled stages"
        print(f"PASS {title}: {stage}, KU5P model and RTL")
    finally:
        sim.shutdown()


RAW = '''var signed=new Int32Array(100);signed.fill(-9);signed[64]=2147483648;
var unsigned=new Uint32Array(signed),heights=new Float32Array(2);heights[1]=0.25;
var ok=signed[64]===-2147483648 && unsigned[64]===2147483648 &&
       unsigned[99]===4294967287 && heights[1]===0.25;
var old=unsigned[64]++;unsigned[64]+=2;var changed=unsigned[64];'''
BUFFER_VALUES = {"ok":True, "old":2147483648, "changed":2147483651}
INK = '''var ctx=document.getElementById("c").getContext("2d");
var grad=ctx.createLinearGradient(50,0,54,0);
grad.addColorStop(0,"hsl(0,100%,50%)");grad.addColorStop(1,"hsl(240,100%,50%)");
ctx.fillStyle=grad;ctx.fillRect(50,27,4,1);
ctx.fillStyle="rgba(0,0,255,0.5)";ctx.fillRect(50,27,1,1);
var ink=[],red=255;ink[0]="rgb("+red+",0,0)";ctx.fillStyle=ink[0];ctx.fillRect(50,28,2,1);
ctx.globalAlpha=0.5;ctx.fillStyle="#0000ff";ctx.fillRect(51,28,1,1);var ready=42;'''
INK_PIXELS = {(50,27):(128,0,128), (51,27):(191,0,64), (53,27):(0,0,255),
              (50,28):(255,0,0), (51,28):(128,0,128)}
LOOKUPS = '''var s=Math.sin,m=Math.max;function foo(x){return m(s(x),3);}
var a=foo(0),b=Math.hypot(3,Math.pow(2,2)),clock=performance.now()===Date.now();
var table={};function store(x,v){var k=x|0;if(v)table[k]=v;return table[k];}
store(1023,7);store(1024,6);store(-1,5);
var last=store(1023,0),outside=store(1024,0),negative=store(-1,0);'''
LOOKUP_VALUES = {"a":3, "b":5, "clock":True, "last":7, "outside":6, "negative":5}
LOCAL = '''function f(Math,performance){return Math.sin(1)+performance.now();}
var obj={sin:function(v){return v+2;},now:function(){return 42;}};
var result=f(obj,obj);'''
ALPHA = '''var ctx=document.getElementById("c").getContext("2d");
ctx.fillStyle="#ff0000";ctx.fillRect(51,28,1,1);
ctx.globalAlpha=0.5;ctx.fillStyle="#0000ff";ctx.fillRect(51,28,1,1);'''


if __name__ == "__main__":
    os.environ.pop("JMR_SIM_HOST", None)
    # Each stage derives the library selection from the same prefix length.
    stages = [(ROOT / "storage" / f"{name}.HTML").read_text() for name in ("COMPILER","COMPIL2")]
    assert native_table() in stages[1]
    lengths = [(0,10927,18459,20308), (0,13018), (0,10462)]
    for bit, (name, data) in zip((32,64,128), libraries(), strict=True):
        assert (ROOT / "storage" / name).read_bytes() == data, name
        assert f'runtimeRead("{name}",{len(data)},{zlib.crc32(data)},' in stages[0], name
        assert all(f"b&{bit}?{len(data)}:0" in stage for stage in stages), name
        lengths.append((0,len(data)))
    signatures = [sum(parts) for parts in product(*lengths)]
    assert len(signatures) == len(set(signatures))
    exercise("KUCHECK", """
        var a=~1^(3<<4), b=-1>>>31, c=2&3===2;
        var d=Math.imul(4294967295,4294967295), e=Math.clz32(4);
        var f=Number.isSafeInteger(9007199254740991);
    """, {"a": -50, "b": 1, "c": 0, "d": 1, "e": 29, "f": True})
    source = '"use ku5p 1"; function f(x=18){throw x;}var result=0;try{f();}catch(e){result=e+1;}'
    exercise("KUVER", prepare_script(source), {"result": 19})
    try:
        compile_device("KUVER", "<html><script>" + source + "</script></html>")
    except RuntimeError as error:
        assert "LOWERJS" in str(error), error
    else:
        raise AssertionError("unsupported versioned exceptions were accepted")
    print("PASS standalone compiler diagnoses unsupported versioned exceptions")
    from check_game_collections import GRID, VALUES
    exercise("GRID", prepare_script(GRID), VALUES)
    # No host translation in these cases: Finder receives the original source.
    exercise("RAWGRID", GRID, VALUES)
    exercise("RAWBUF", RAW, BUFFER_VALUES)
    exercise("VERBUF", '"use ku5p 1";' + RAW, BUFFER_VALUES)
    exercise("KUMATH", LOOKUPS, LOOKUP_VALUES,
             required_natives=("Math.sin", "Math.max", "Math.pow", "Math.hypot"))
    exercise("NATTEST", """
        var h=Math.hypot;
        var a=Math.sin(0),b=Math.cos(0),c=h(2,3,6);
        var x=Math.abs(c-7)<1e-10;
        var y=Math.abs(Math.exp(Math.log(2))-2)<1e-10;
        var n=h(),v=h(-12),z=Number.isSafeInteger(v);
    """, dict(a=0,b=1,x=True,y=True,n=0,v=12,z=True),
             required_natives=("Math.sin", "Math.cos", "Math.hypot", "Math.exp",
                               "Math.log", "Number.isSafeInteger"))
    exercise("KUINK", INK, {"ready":42}, INK_PIXELS)
    exercise("KUALPHA", ALPHA, {}, {(51,28):(128,0,128)})
    exercise("KULOCAL", LOCAL, {"result":45})
    exercise("KUMIX", RAW + INK + LOOKUPS, {**BUFFER_VALUES, **LOOKUP_VALUES, "ready":42},
             INK_PIXELS, linked=True)
    local = "function f(Math){return Math.sin(1);}"
    assert prepare_script(local) == local
