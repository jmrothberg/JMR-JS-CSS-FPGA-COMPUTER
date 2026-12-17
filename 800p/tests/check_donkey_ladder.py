"""Exercise ladder entry from ordinary play and the KU5P RTL event queue."""
import os
import shutil
import tempfile
from pathlib import Path
import sys

root=Path(__file__).resolve().parents[1]
sys.path.insert(0,str(root))
from tools.compile_js import compile_html_text, encode_html_chunk
from functional_model.jsb_format import ProgramImage
from hardware_model.js_vm import JsHwVm, value_unpack_number, value_payload
from tools.make_sd_image import open_volume
from runtime.sim_backend import SimBackend
from runtime.backend import parse_status_kv

def walk_from_title(card, pickup=False, jump=None):
    machine = JsHwVm()
    machine.load_blob(open_volume(card).read_file("CBDNKF.JSH"))

    def frame(count=1):
        for _ in range(count):
            machine.frame_tick()
            assert not machine.error, machine.error

    def key(code, name, down):
        machine.input.key_event(code, name, down)
        frame()

    frame()
    for _ in range(2):
        key(13, "Enter", True)
        key(13, "Enter", False)
    assert machine.globals["gameState"] == "game"
    key(39, "ArrowRight", True)
    for step in range(480):
        if pickup and step in (80,91):
            key(32, " ", step == 80)
        if jump and step == 365:
            key(32, " ", True)
        if jump == "tap" and step == 369:
            key(32, " ", False)
        if jump and step == 390:
            assert machine.globals["_mdy"] < 580, "no jump before first ladder"
        if machine.globals["_mdx"] >= 1105:
            break
        frame()
    key(39, "ArrowRight", False)
    x = machine.globals["_mdx"]
    assert x < 1125 and x + 35 > 1125 and x + 17.5 < 1125, x
    def upper_landing():
        # Physical pixels inside the player sprite at the first upper landing.
        return b"".join(machine.canvas.back[y*800+596:y*800+616] for y in range(472, 506))

    empty_landing = upper_landing()
    menu = bytes(machine.canvas.back[:22*800])
    def swing_time():
        hammer = machine._value_objects[value_payload(machine.globals["hammer"])]
        return value_unpack_number(hammer[machine._value_strings.index("time")])
    if pickup:
        assert swing_time() > 0, "jump missed hammer"
    else:
        assert swing_time() == 0, "unexpected hammer"
    key(38, "ArrowUp", True)
    frame(5)
    assert swing_time() == 0, "failed to drop hammer on ladder"
    y = machine.globals["_mdy"]
    assert 575 < y < 590, y
    key(38, "ArrowUp", False)
    frame(4)
    assert machine.globals["_mdy"] == y
    key(40, "ArrowDown", True)
    frame(2)
    assert machine.globals["_mdy"] > y
    key(40, "ArrowDown", False)
    key(38, "ArrowUp", True)
    frame(42)
    assert abs(machine.globals["_mdy"] - 523) < 1
    if jump == "held":
        key(32, " ", False)
    assert upper_landing() != empty_landing, "player never appeared on the upper girder"
    assert bytes(machine.canvas.back[:22*800]) == menu
    key(38, "ArrowUp", False)
    key(37, "ArrowLeft", True)
    frame(26)
    assert machine.globals["_mdx"] < 1090 and 517 < machine.globals["_mdy"] < 527
    print("PASS title to upper girder, climb, hold, descend, resume and walk off, hammer =", pickup, "jump =", jump, flush=True)


def check(work):
    card=work/"card.img"
    shutil.copy(Path(os.environ.get("JMR_CARD_IMG") or root/"build/development.img"),card)
    os.environ["JMR_CARD_IMG"]=str(card)
    path=root/"storage/CBDNKF.HTML"
    source=path.read_text()
    # Shorten the walk for RTL. Keep the actual title, character selection,
    # input listeners, renderer and gameplay frame loop.
    source=source.replace("this.mario.x = 200","this.mario.x = 1106")
    source=source.replace("this.mario.y = 608","this.mario.y = 596")
    probe="""
var probeScore=0,probeLife=0,probeUsed=0,probeExpired=0,probeLocked=0;
game.mario.x=hammer.xs[0];game.mario.y=hammer.ys[0]+10;
hammerStep(game.mario,16);probeUsed=hammer.used;
hammerStep(game.mario,100);
game.barrels.push(new Barrel(hammer.x,hammer.y,27,42));
game.updateBarrels(16);game.updateBarrels(16);game.loseLife();
probeScore=game.score;probeLife=game.lives;
game.mario.x=1000;game.mario.y=599;
game.mario.keys.w.pressed=true;game.updateMario(16);
game.mario.keys.space.pressed=true;game.updateMario(16);
probeLocked=(!game.mario.isJumping && !game.mario.currentLadder && hammer.time>0)?1:0;
game.mario.keys.space.pressed=false;game.mario.keys.w.pressed=false;
hammerStep(game.mario,10000);probeExpired=hammer.time==0?1:0;
game.mario.x=1106;game.mario.y=596;
"""
    source=source.replace("tbSessionProgram('CBDNKF.HTM');",probe+"tbSessionProgram('CBDNKF.HTM');")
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
        settle()
        for name,want in dict(probeUsed=1,probeScore=300,probeLife=3,probeLocked=1,probeExpired=1).items():
            assert peek(name)==want,(name,peek(name),want)
        print("PASS hammer pickup, single barrel award, movement restrictions, and expiry")
        for _ in range(2):
            sim._rpc("KEYEVT 13 1 13");settle()
            sim._rpc("KEYEVT 13 0 0");settle()
        assert peek("_mdx")==1106 and 595<=peek("_mdy")<=597
        sim._rpc("KEYEVT 32 1 32");settle()
        assert peek("_mdy")<596, "jump did not begin"
        sim._rpc("KEYEVT 38 1 0")
        for _ in range(6):settle()
        assert 575<peek("_mdy")<590,peek("_mdy")
        sim._rpc("KEYEVT 38 0 0");settle()
        held=peek("_mdy");settle()
        assert peek("_mdy")==held
        sim._rpc("KEYEVT 38 1 0")
        for _ in range(34):settle()
        y=peek("_mdy")
        assert 522<=y<=524,y
        print("PASS RTL jump into ladder with Space held, hold rung, climb and stop on upper girder", flush=True)
    finally:sim.shutdown()

if __name__=="__main__":
    walk_from_title(Path(os.environ.get("JMR_CARD_IMG") or root/"build/development.img"))
    walk_from_title(Path(os.environ.get("JMR_CARD_IMG") or root/"build/development.img"), pickup=True)
    for jump in ("tap", "held"):
        walk_from_title(Path(os.environ.get("JMR_CARD_IMG") or root/"build/development.img"), jump=jump)
    with tempfile.TemporaryDirectory() as tmp:check(Path(tmp))
