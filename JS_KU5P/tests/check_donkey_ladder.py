"""Hold Up while entering Donkey Kong's first ladder with ground force still active."""
import os
import shutil
import tempfile
from pathlib import Path
import sys

root=Path(__file__).resolve().parents[1]
sys.path.insert(0,str(root))
from tools.compile_js import compile_html_text, encode_html_chunk
from functional_model.jsb_format import ProgramImage
from hardware_model.js_vm import value_unpack_number
from runtime.sim_backend import SimBackend
from runtime.backend import parse_status_kv

def check(work):
    card=work/"card.img"
    shutil.copy(root/"build/development.img",card)
    os.environ["JMR_CARD_IMG"]=str(card)
    path=root/"storage/CBDNKF.HTML"
    source=path.read_text()
    # Place Mario on the first ladder with the entry force intact. Only start
    # updating once the real Up listener fires, like entering with Up held.
    start=source.index("function update(timestamp)")
    end=source.index("tbSessionProgram(",start)
    source=source[:start]+"""
var probeY=596,probeTicks=0;
game.mario.x=1130;game.mario.y=596;
function ladderFrame(){
 if(game.mario.keys.w.pressed){
  for(var step=0;step<16;step++){game.updateMario(16);probeTicks++;}
  probeY=game.mario.y;
 }
 tbSessionFrame(ladderFrame);
}
tbSessionFrame(ladderFrame);
"""+source[end:]
    title=work/"LADDER.JSH"
    title.write_bytes(encode_html_chunk(compile_html_text(source,source_path=path)))
    names=ProgramImage(title.read_bytes()).var_names
    sim=SimBackend()
    try:
        sim._rpc("KEY 20")
        for _ in range(1000):
            sim._rpc("TICKN 10000")
            if "rom=1" in sim._rpc("SYS?") and "role=9 " in sim._rpc("WINDOW?"):break
        assert sim._rpc("JSHLOAD "+str(title)).startswith("OK")
        def settle():
            for _ in range(100):
                sim._rpc("FRAME 2000000")
                kv=parse_status_kv(sim._rpc("VMSTAT?"));assert not kv["fault"],kv
                if kv["sname"]=="S_WAIT_FRAME" and not kv["fcap"]:return
            raise AssertionError(kv)
        def peek(name):
            return value_unpack_number(int(sim._rpc(f"VVARPEEK {names.index(name)}").split("v=0x")[1],16))
        settle();sim._rpc("KEYEVT 38 1 0")
        for _ in range(26):settle()
        ticks,y=peek("probeTicks"),peek("probeY")
        assert ticks>=400 and 520<=y<=523,(ticks,y)
        print(f"PASS Up-arrow event: Mario reached the upper girder from y=596 at {y:.2f} in {ticks:.0f} updates")
    finally:sim.shutdown()

if __name__=="__main__":
    with tempfile.TemporaryDirectory() as tmp:check(Path(tmp))
