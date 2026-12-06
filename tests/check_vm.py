"""Execute a serialized program on the Python hardware model and Verilated core."""
import os
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
from functional_model.bytecode import Chunk, Op
from functional_model.compiler import compile_source
from functional_model.jsb_format import ProgramImage
from hardware_model.js_vm import JsHwVm
from runtime.sim_backend import SimBackend
from runtime.backend import parse_status_kv


def compare(source, expected_globals=None, *, stop_state="S_IDLE"):
    chunk = compile_source(source) if isinstance(source, str) else source
    image = ProgramImage.from_chunk(chunk, v2=True, value64=True)
    model = JsHwVm()
    model.load_image(image)
    expected = model.checkpoint()
    assert expected["error_code"] == 0, expected
    sim = SimBackend()
    try:
        assert sim._use_rtl and sim.available
        sim._program_image = image.data
        assert sim._stream_program_image().startswith("OK")
        for _ in range(1500):
            sim._rpc("TICKN 1000")
            state = parse_status_kv(sim._rpc("VMSTAT?"))
            assert not state.get("fault"), state
            if state["sname"] == stop_state:
                break
        else:
            raise AssertionError(state)
        result = sim._rpc("CHECKPOINT?")
        fields = dict(field.split("=", 1) for field in result.split()[1:])
        if expected_globals is None:
            assert fields["vars"] == format(expected["vars"], "x"), (fields, expected)
        else:
            for name, value in expected_globals.items():
                slot = image.var_names.index(name)
                reply = sim._rpc(f"VVARPEEK {slot}")
                bits = int(reply.split("v=0x")[1], 16)
                assert model.globals[name] == value
                assert bits == model._value_vars[slot], (name, reply, model.globals[name])
        assert int(fields["error"]) == 0
    finally:
        sim.shutdown()


if __name__ == "__main__":
    os.environ.pop("JMR_SIM_HOST", None)
    compare("var a=-1>>>0; var b=2&3===2; var c=~1^(3<<4); var d=-33>>2; var e=1<<33;")
    print("PASS native shifts, XOR, NOT and precedence")
    compare("var a=Number.isSafeInteger(9007199254740991); var b=Number.isNaN(0/0); var c=Number.isFinite('1');", {"a": True, "b": True, "c": False})
    print("PASS Number predicates")

    # Execute fetches on both sides of the new 40-Kword bank boundary.
    code = [(Op.JUMP, 40949)] + [(Op.RETURN,)] * 40948
    code += [(Op.LOAD_CONST, 0), (Op.STORE_VAR, 0), (Op.JUMP, 40960)]
    code += [(Op.RETURN,)] * (40960 - len(code))
    code += [(Op.LOAD_VAR, 0), (Op.LOAD_CONST, 1), (Op.ADD,), (Op.STORE_VAR, 0)]
    compare(Chunk(code=code, consts=[40, 2], names=["answer"]), {"answer": 42})
    print("PASS instruction fetch above the A200T program limit")
    compare("var bank=[];for(var i=0;i<20;i++){var row=[];for(var j=0;j<34;j++){row.push(i+j);}bank.push(row);}var last=bank[19][33];",
            {"last":52})
    print("PASS twenty simultaneously live promoted arrays")
    compare("var a=Math.imul(4294967295,4294967295);var b=Math.imul(2147483648,3);"
            "var c=Math.clz32('4');var d=Math.clz32(0);var e=Math.clz32(-1);",
            {"a":1,"b":-2147483648,"c":29,"d":32,"e":0})
    print("PASS 32-bit multiplication and leading zero count")

    compare("var bank=[];for(var i=0;i<127;i++){var row=[];row[33]=i;bank.push(row);}"
            "var a=bank[0][33];var b=bank[126][33];", {"a": 0, "b": 126})
    print("PASS all 128 live promoted arrays")
    literals = "".join('s="' + f"{i:03d}" + "a"*180 + '";' for i in range(205))
    compare('var s="";' + literals + 'var c=strByte("Z",0);', {"c": 90})
    print("PASS name byte lookup beyond 32 KiB")

    names = [f"g{i:04d}" for i in range(1024)]
    code = []
    for slot in range(1024):
        code += [(Op.LOAD_CONST, 0), (Op.STORE_VAR, slot)]
    code += [(Op.LOAD_VAR, 1023), (Op.LOAD_CONST, 0), (Op.ADD,), (Op.STORE_VAR, 512)]
    compare(Chunk(code=code, consts=[21], names=names), {"g1023":21,"g0512":42})
    print("PASS load and store of globals through slot 1023")
    compare("var cap=toolbox(0,0,0,0);var end=16777215;"
            "var filled=toolbox(15,end-1,4660,2);var high=toolbox(14,end,43776,2);"
            "var low=toolbox(14,end,205,1);var actual=toolbox(13,end,0,0);"
            "var truncated=toolbox(15,end,0,2);var preserved=toolbox(13,end-1,0,0);"
            "var past=toolbox(13,16777216,0,0);var badMask=toolbox(14,end,11,0);",
            {"cap":98303,"filled":2,"high":1,"low":1,"actual":43981,
             "truncated":-1,"preserved":4660,"past":-1,"badMask":-1})
    print("PASS masked bytes, fill, physical last word and invalid heap spans")
