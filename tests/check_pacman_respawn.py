"""Draw a ghost over the maze and trigger a lost life. Check the vacated pixels in RTL.

The disposable test image uses the installed game's rendering, update, death and
respawn paths. Only the start state and trigger frame are controlled.
Pass a checkout path to exercise another board with its own compiler and RTL.
"""
import base64
import os
from pathlib import Path
import shutil
import sys
import tempfile

root = Path(sys.argv[1]).resolve() if len(sys.argv)>1 else Path(__file__).resolve().parents[1]
sys.path.insert(0,str(root))
from functional_model.jsb_format import ProgramImage
from runtime.backend import parse_status_kv
from runtime.sim_backend import SimBackend
from tools.compile_js import compile_html_text, encode_html_chunk
from hardware_model.js_vm import value_unpack_number

def run(work):
    card = root / "build/development.img" if (root/"board").is_dir() else root/"card.img"
    shutil.copyfile(card,work/"card.img")
    os.environ["JMR_CARD_IMG"]=str(work/"card.img")
    path=root/"storage/CBPACFAST.HTML"
    source=path.read_text().replace("var _pacCacheW=", "var probeFrame=0; var _pacCacheW=")
    source=source.replace("game.init();", "game.init(); game.setStage(1); _titleGone=1;")
    source=source.replace("var mi, ii, map, item;", """
        var mi, ii, map, item;
        probeFrame++;
        if(probeFrame<=4) stage.status=2;
        if(probeFrame==2){
            for(ii=0;ii<stage.items.length;ii++){
                item=stage.items[ii];
                if(item.type==2){item.x=240;item.y=160;break;}
            }
        }
        if(probeFrame==5){stage.status=3;stage.timeout=0;}
    """)
    title=work/"PROBE.JSH"
    title.write_bytes(encode_html_chunk(compile_html_text(source,source_path=path)))
    slot=ProgramImage(title.read_bytes()).var_names.index("probeFrame")
    sim=SimBackend()
    try:
        sim._rpc("KEY 20")
        for _ in range(1200):
            sim._rpc("TICKN 10000")
            if "rom=1" in sim._rpc("SYS?") and "role=9 " in sim._rpc("WINDOW?"):break
        else:raise RuntimeError("Finder boot timed out")
        assert sim._rpc("JSHLOAD "+str(title)).startswith("OK")
        for frame in range(1,7):
            for _ in range(120):
                sim._rpc("FRAME 2000000")
                status=parse_status_kv(sim._rpc("VMSTAT?"))
                assert not status["fault"],status
                n=value_unpack_number(int(sim._rpc(f"VVARPEEK {slot}").split("v=0x")[1],16))
                if n==frame and status["sname"]=="S_WAIT_FRAME" and not status["fcap"]:break
            else:raise AssertionError((frame,n,status))
            _,w,h,pixels=sim._rpc("FBBANK? 1").split(" ",3)
            width=int(w)
            assert (width,int(h)) == (800,600)
            x,y=240,160
            data=base64.b64decode(pixels)
            patch=b"".join(data[row*width+x-13:row*width+x+14] for row in range(y-13,y+14))
            if frame==1:clean=patch
            if frame==3:assert patch!=clean,"ghost never appeared on test patch"
            if frame>=5:assert patch==clean,"ghost pixels survived respawn"
        print(f"PASS {width}x{h}: vacated ghost footprint exactly matches clean maze after losing a life")
    finally:sim.shutdown()

if __name__=="__main__":
    with tempfile.TemporaryDirectory() as directory:
        run(Path(directory))
