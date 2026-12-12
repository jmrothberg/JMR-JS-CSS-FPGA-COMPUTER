"""Compare native KU5P screen and cache operations on the model and installed RTL."""
import base64
import os
import shutil
from pathlib import Path
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
from functional_model.jsb_format import ProgramImage
from hardware_model.js_vm import JsHwVm, value_unpack_number
from runtime.backend import parse_status_kv
from runtime.sim_backend import SimBackend
from tools.toolbox_linker import compile_linked


def main(work):
    os.environ.pop("JMR_SIM_HOST", None)
    card = Path(work) / "card.img"
    shutil.copyfile(Path(os.environ.get("JMR_CARD_IMG") or ROOT / "build/development.img"), card)
    os.environ["JMR_CARD_IMG"] = str(card)
    source = """
    var ctx=document.getElementById("c").getContext("2d");
    ctx.fillRect(0,0,800,600,0);
    tbSessionProperty(ctx,0,8);tbSessionProperty(ctx,1,0);
    ctx.fillRect(0,-30,800,40,203);ctx.fillRect(0,0,800,600,203);
    var mapped=_tbSessionMap({clientX:799,clientY:599,offsetX:799,offsetY:599,movementX:10,movementY:12});
    var gameX=Math.floor(mapped.offsetX),gameY=Math.floor(mapped.clientY),deltaX=mapped.movementX;
    tbPortReset();
    var screen=308000, saved=308064, small=308128;
    tbScreen(screen);tbSurface(saved,0,800,384,800,8);
    tbRect(screen,799,599,1,1);tbPlace(screen,799,599,1);
    tbRect(saved,799,383,1,1);tbPlace(saved,799,383,1);
    stgWrite(307199,203);
    var restored=tbCopyBits(saved,screen);
    stgWrite(307199,0);
    var captured=tbCopyBits(screen,saved);
    var pixel=stgRead(307199);
    tbSurface(small,320000,1,1,1,8);stgWrite(320000,111);
    tbRect(screen,799,599,1,1);tbPlace(screen,799,599,1);
    var cornerWrite=tbCopyBits(small,screen);
    stgWrite(320000,0);var cornerRead=tbCopyBits(screen,small);
    var corner=stgRead(320000);
    tbSurface(small,320512,128,1,128,8);
    for(var i=0;i<128;i++)stgWrite(320512+i,17+i);
    tbRect(screen,672,550,128,1);tbPlace(screen,672,550,1);
    var strip=tbCopyBits(small,screen);
    var window=[8,34,772,540];tbWindowAdjust(window,100,100,1);
    var windowW=window[2],windowH=window[3];
    """
    expected = dict(gameX=799,gameY=599,deltaX=10,restored=1,captured=1,pixel=203,cornerWrite=1,cornerRead=1,corner=111,windowW=792,windowH=566,strip=128)
    image = ProgramImage.from_chunk(compile_linked(source), v2=True, value64=True)
    model = JsHwVm()
    model.load_image(image)
    assert not model.error, model.error
    for name, value in expected.items():
        assert model.globals[name] == value, (name, model.globals[name])
    assert model.canvas.back[:22*800] == bytes(22*800)
    assert model.canvas.back[22*800] == 203 and model.canvas.back[600*800-2] == 203
    assert model._m.canvas.back[539*800+719] == 203
    assert model._m.canvas.back[599*800+799] == 111
    assert bytes(model.canvas.back[550*800+672:551*800]) == bytes(range(17,145))
    sim = SimBackend()
    try:
        sim._rpc("KEY 20")
        for _ in range(400):
            sim._rpc("TICKN 10000")
            if "rom=1" in sim._rpc("SYS?") and "role=9 " in sim._rpc("WINDOW?"):
                break
        else:
            raise RuntimeError("Boot did not install the disk Toolbox")
        with tempfile.TemporaryDirectory() as tmp:
            title = Path(tmp)/"GAMECOPY.JSH"
            title.write_bytes(image.data)
            assert sim._rpc("JSHLOAD "+str(title)).startswith("OK")
        for _ in range(80):
            sim._rpc("TICKN 100")
            state = parse_status_kv(sim._rpc("VMSTAT?"))
            assert not state["fault"], state
            if state["sname"] in ("S_IDLE","S_WAIT_FRAME"):
                break
        else:
            raise RuntimeError(state)
        for name, value in expected.items():
            result = parse_status_kv(sim._rpc(f"VVARPEEK {image.var_names.index(name)}"))
            assert result["valid"] and value_unpack_number(int(result["v"],16)) == value, (name,result)
        _, width, height, data = sim._rpc("FBBANK? 1").split(" ", 3)
        assert (width, height) == ("800", "600")
        assert base64.b64decode(data) == bytes(model.canvas.back), "full Python/RTL canvas mismatch"
        print("PASS pixel-for-pixel Python/RTL comparison of the entire 800x600 drawing surface")
        print("PASS resident CopyBits save/restore at cache (799,383) and screen (799,599), window resize to 792x566")
    finally:
        sim.shutdown()


if __name__ == "__main__":
    with tempfile.TemporaryDirectory() as work:
        main(work)
