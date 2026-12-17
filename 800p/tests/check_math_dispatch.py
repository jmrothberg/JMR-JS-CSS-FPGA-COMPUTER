"""Check game math through the compiler, CPU dispatch and return stack on RTL."""
import math
import os

from check_vm import compare
from functional_model.compiler import compile_source
from functional_model.bytecode import Op
from functional_model.jsb_format import ProgramImage

# Exercise back-to-back operations, nested calls and reads through the value stack.
# The reference identities tolerate the final binary64 rounding of the trig unit.
SAMPLE = """
function hill(i) {
  var a = i * 2 * Math.PI / 720;
  return (Math.sin(i * Math.PI / 180) * 620 + Math.sin(i * 0.043) * 260) *
         (0.5 - 0.5 * Math.cos(a));
}
var angles = [0, -0.0, -Math.PI / 2, 0.043, 0.006, 0.125, 1.75, 6.283, -31, 720, 1e-310, 1e20];
var ok = true;
for(var i=0;i<angles.length;i++) {
  var a=angles[i], x=Math.cos(a), y=Math.sin(a);
  if (!(Math.abs(x*x+y*y-1)<1e-12)) ok=false;
  if (!(Math.abs(Math.hypot(x*400,y*400)-400)<1e-9)) ok=false;
  if (!(Math.abs(Math.sin(Math.atan2(y,x))-y)<1e-12)) ok=false;
}
var rangeOK = Math.abs(Math.hypot(3e200,4e200)/1e200-5)<1e-12;
var stackOK = Math.abs(7+Math.cos(0)*Math.sin(Math.PI/2)+Math.hypot(3,4)-13)<1e-12;
var hillsOK = Math.abs(hill(0))<1e-9 && Math.abs(hill(90)-(H90))<1e-9 && Math.abs(hill(719)-(H719))<1e-9;
var order=0;
function record(x){order=order*10+x;return x*1e200;}
var large=Math.hypot(record(2),record(3),record(6),);
var multiOK=Math.abs(large/1e200-7)<1e-12 && Math.hypot()===0 && Math.hypot(-9)===9;
var done = 1;
"""


def check():
    def hill(i):
        rise = math.sin(i * math.pi / 180) * 620 + math.sin(i * .043) * 260
        return rise * (.5 - .5 * math.cos(i * 2 * math.pi / 720))

    # Versioned source must reach the very same hardware vocabulary.
    versioned = '"use ku5p 1";var a=Math.sin(0), b=Math.hypot(2,3,6);'
    image = ProgramImage.from_chunk(compile_source(versioned)).decode()
    calls = [image.names[o[1]] for o in image.code if o[0] == Op.CALL_NATIVE]
    assert "Math.sin" in calls and calls.count("Math.hypot") == 2, calls
    assert not any(name.startswith("_ku_math") for name in image.names)

    code = SAMPLE.replace("H90", str(hill(90))).replace("H719", str(hill(719)))
    chunk = ProgramImage.from_chunk(compile_source(code)).decode()
    natives = {chunk.names[op[1]] for op in chunk.code if op[0] == Op.CALL_NATIVE}
    assert {"Math.sin", "Math.cos", "Math.hypot", "Math.atan2"} <= natives
    compare(code, {"ok": True, "rangeOK": True, "stackOK": True, "hillsOK": True,
                   "multiOK": True, "order": 236, "done": 1})
    print("PASS game angles, nested math, large hypot and hill projection on RTL")


if __name__ == "__main__":
    os.environ.pop("JMR_SIM_HOST", None)
    check()
