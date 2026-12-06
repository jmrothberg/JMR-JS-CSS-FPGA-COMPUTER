"""Execute the boot-disk compiler chain on the machine model, then run its output on RTL."""
import os
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
from functional_model.jsb_format import ProgramImage
from functional_model.modern_source import lower_source
from hardware_model.js_vm import JsHwVm
from runtime.backend import parse_status_kv
from runtime.sim_backend import SimBackend
from tools.selfhost import self_compile


def exercise(title, script, expected_globals):
    image = ProgramImage(self_compile(title, "<html><script>" + script + "</script></html>"))
    model = JsHwVm()
    model.load_image(image)
    assert not model.error, model.error
    sim = SimBackend()
    try:
        sim._program_image = image.data
        assert sim._stream_program_image().startswith("OK")
        for _ in range(1500):
            sim._rpc("TICKN 1000")
            state = parse_status_kv(sim._rpc("VMSTAT?"))
            assert not state["fault"], state
            if state["sname"] == "S_IDLE":
                break
        else:
            raise RuntimeError(state)
        for name, expected in expected_globals.items():
            slot = image.var_names.index(name)
            assert model.globals[name] == expected, (name, model.globals[name])
            actual = parse_status_kv(sim._rpc(f"VVARPEEK {slot}"))
            assert actual["valid"] and int(actual["v"], 16) == model._value_vars[slot], (name, actual)
        print(f"PASS on-machine compiler, standard library and Verilated execution ({image.n_ops} instructions)")
    finally:
        sim.shutdown()


if __name__ == "__main__":
    os.environ.pop("JMR_SIM_HOST", None)
    exercise("KUCHECK", """
        var a=~1^(3<<4), b=-1>>>31, c=2&3===2;
        var d=Math.imul(4294967295,4294967295), e=Math.clz32(4);
        var f=Number.isSafeInteger(9007199254740991);
    """, {"a": -50, "b": 1, "c": 0, "d": 1, "e": 29, "f": True})
    source = '"use ku5p 1"; function f(x=18){throw x;}var result=0;try{f();}catch(e){result=e+1;}'
    exercise("KUVER", lower_source(source), {"result": 19})
    try:
        self_compile("KUVER", "<html><script>" + source + "</script></html>")
    except RuntimeError as error:
        assert "LOWERJS" in str(error), error
    else:
        raise AssertionError("unprocessed version directive was accepted")
    print("PASS standalone compiler diagnoses an unprocessed KU5P source")
    from check_game_collections import GRID, VALUES
    try:
        self_compile("RAWBUF", "<script>var b=new Uint8Array(130);b[128]=42;</script>")
    except RuntimeError as error:
        assert "LOWERJS" in str(error), error
    else:
        raise AssertionError("raw buffer was silently compiled as an ordinary object")
    exercise("GRID", lower_source(GRID), VALUES)
