"""Exercise the installed JavaScript games in the KU5P software model."""
import argparse
from concurrent.futures import ProcessPoolExecutor
import os
import shutil
import tempfile
from pathlib import Path

from check_disk_games import GAMES, ROOT
from hardware_model.js_vm import JsHwVm, value_payload
from tools.make_sd_image import open_volume
from game_scene import check_scene, region


def launch(name):
    original = os.environ.get("JMR_CARD_IMG")
    source = Path(original or ROOT / "build/development.img")
    # A game may write localStorage on scoring or on death. Isolate each
    # session so a test cannot ship a score or affect another worker.
    with tempfile.TemporaryDirectory() as work:
        disk = Path(work) / "game.img"
        shutil.copyfile(source, disk)
        os.environ["JMR_CARD_IMG"] = str(disk)
        try:
            return play_card(name, disk)
        finally:
            if original is None:
                os.environ.pop("JMR_CARD_IMG")
            else:
                os.environ["JMR_CARD_IMG"] = original


def play_card(name, disk):
    vm = JsHwVm()
    vm.step_budget = float("inf")
    vm.load_blob(open_volume(disk).read_file(name + ".JSH"))
    assert not vm.error, (name, vm.error)

    def frame():
        vm.frame_tick()
        assert not vm.error, (name, vm.error)
        pixels = vm.canvas.back
        assert len(pixels) == 800 * 600, name
        menu = bytes(pixels[:22*800])
        assert len(set(menu)) > 1, (name, "empty menu")
        return menu

    menu = frame()
    if name == "QUAKE":
        # The Warden's furnace and both hands should be lit on the title.
        for x, y in ((430,247), (576,254), (725,247)):
            patch = region(vm.canvas.back, x-38, y-56, 76, 112)
            assert sum(vm.canvas.palette[i][0]>210 and vm.canvas.palette[i][1]>70
                       and vm.canvas.palette[i][2]<110 for i in patch)>140, (name, x, y)
    action = (13, "Enter")
    if name in ("DOOM3DFI", "STARWARS", "INVF", "TANK", "ASTEROI9", "BOMBFAST", "AURORA"):
        action = (32, "Space")
    elif name in ("CBMKBA","CBMKCA"):
        action = (70,"f")
    elif name == "MINDCRFT":
        assert vm.globals["hit"] == 1
        action = (70, "f")
    vm.input.key_event(*action, True)
    assert frame() == menu, (name, "menu overwritten on keydown")
    vm.input.key_event(*action, False)
    assert frame() == menu, (name, "menu overwritten on keyup")
    assert len(set(vm.canvas.back[22*800:])) > 1, (name, "empty screen")
    check_scene(name, vm.canvas.back, vm.canvas.palette)

    def play(code=0, key="", down=True):
        if code:
            vm.input.key_event(code, key, down)
        assert frame() == menu, (name, "menu lost during play")

    def state_field(key):
        state = vm._value_objects[value_payload(vm.globals["state"])]
        return vm._value64_host_value(state[vm._value_strings.index(key)])

    if name == "ASTEROID":
        # A second save in the HUD used to replace the outer origin.
        # The entire next frame then moved down another 22 pixels.
        for _ in range(6):
            play()
            ctx = vm._value_canvas_aux[value_payload(vm.globals["c"])]
            assert ctx.get("_ty", 0) == 0, (name, "vertical drift")
    if name == "ASTEROI9":
        assert vm.globals["fireCooldown"] > 0, "Space did not fire"
        play(38, "ArrowUp")
        assert vm.globals["thrustHeld"] > 0, "Up did not engage thrust"
        play(38, "ArrowUp", False)
        assert vm.globals["thrustHeld"] == 0
    if name in ("RIDGERAC", "OUTRUN63"):
        def check_body(x):
            patch = region(vm.canvas.back, x-90, 416, 180, 100)
            red = sum(vm.canvas.palette[i][0] > 175 and vm.canvas.palette[i][1] < 90
                      and vm.canvas.palette[i][2] < 95 for i in patch)
            assert red > 900, (name, "missing red body", red)
        check_body(400)
        assert len(set(region(vm.canvas.back, 0, 180, 800, 97))) > 8, "missing panorama"
    if name == "RIDGERAC":
        assert state_field("phase") == "countdown", "Enter did not start the countdown"
        remaining = state_field("countdown")
        play(38, "ArrowUp")
        assert state_field("countdown") == remaining - 1
        for _ in range(int(remaining)):
            play()
        assert state_field("phase") == "race"
        assert vm.globals["camera"] == 0
        play(39, "ArrowRight")
        assert vm.globals["camera"] > 0
        check_body(400)
    if name == "OUTRUN63":
        assert state_field("mode") == "race", "Enter did not start the race"
        distance = state_field("dist")
        play(38, "ArrowUp")
        assert state_field("speed") > 0 and state_field("dist") > distance
        for _ in range(4):
            play(37, "ArrowLeft")
        assert state_field("turn") < -0.75
        check_body(400 + int(state_field("playerX") * 198))

    if name == "CBPACFAS":
        # Request Up before the first opening. The player must stay on
        # y=445 until x=233, then stop at y=391. Ignore the reserve lives.
        def check_player(cx, cy):
            patch = region(vm.canvas.back,cx-6,cy-6,12,12)
            assert sum(vm.canvas.palette[i][0]>215 and vm.canvas.palette[i][1]>180
                       and vm.canvas.palette[i][2]<60 for i in patch)>75, (name,cx,cy)
        play(37, "ArrowLeft")
        play(37, "ArrowLeft", False)
        play(38, "ArrowUp")
        play(38, "ArrowUp", False)
        for step in range(7,49):
            play()
            check_player(max(233,251-2*step), max(391,445-2*max(0,step-9)))
    if name == "CBMRDOF":
        assert vm.globals["ROWS"] == 26 and vm.globals["_fieldCache"]
        # Walk six steps to the right, then dig through four pairs of
        # cherries. This exercises the score, particles and cached dirt together.
        assert (vm.globals["pcx"], vm.globals["pcy"]) == (10, 24)
        cherries = vm.globals["cherriesLeft"]
        saved = vm.globals["savedHi"]
        play(39, "ArrowRight")
        for _ in range(29):
            play()
        vm.input.key_event(39, "ArrowRight", False)
        play(38, "ArrowUp")
        for _ in range(93):
            play()
        assert vm.globals["cherriesLeft"] == cherries - 8
        assert vm.globals["score"] == 900 and vm.globals["cherryStreak"] == 0
        assert vm.globals["savedHi"] == saved, "wrote a score during play"
        vm.input.key_event(38, "ArrowUp", False)
        play(32, "Space")
        assert vm.globals["ballLive"]
    if name == "CBDNKF":
        play(13,"Enter")
        play(13,"Enter",False)
        assert vm.globals["gameState"] == "game"
        y = vm.globals["_mdy"]
        assert any(region(vm.canvas.back,66,578,140,22)), "no score"
        assert any(region(vm.canvas.back,572,578,120,22)), "no lives"
        # The initial player stands here on black between the two girders.
        def jump_path():
            return region(vm.canvas.back,90,500,40,56)
        assert any(jump_path()), "missing player"
        play(32,"Space")
        play(32,"Space",False)
        top = y
        for _ in range(100):
            play()
            top = min(top,vm.globals["_mdy"])
            if abs(vm.globals["_mdy"]-y)<1:
                break
        assert top<y-25 and abs(vm.globals["_mdy"]-y)<1, "incomplete jump"
        play(39,"ArrowRight")
        for _ in range(24):
            play()
        assert not any(jump_path()), "jump trail"
    if name in ("DOOM","DOOM3DFI"):
        # The starting demon should be visible above the center reticle.
        patch = region(vm.canvas.back,360,250,80,60)
        assert sum(r>95 and r>1.7*g and r>1.7*b
                   for r,g,b in (vm.canvas.palette[i] for i in patch)) > 200, (name,"missing demon")
        before = region(vm.canvas.back,40,150,220,280)
        play(39, "ArrowRight")
        play(38, "ArrowUp")
        play(32, "Space")
        play(39, "ArrowRight",False)
        check_scene(name,vm.canvas.back,vm.canvas.palette)
        assert before!=region(vm.canvas.back,40,150,220,280), (name,"view stuck")
    if name in ("DOOM","DOOM3DFI","QUAKE"):
        # Compare a fixed wall, away from enemies, reticle, HUD and minimap.
        play(39,"ArrowRight",False)
        play(38,"ArrowUp",False)
        play(32,"Space",False)
        def wall():
            return region(vm.canvas.back,28,150,180,260)
        rest = wall()
        play(38,"ArrowUp")
        play(38,"ArrowUp",False)
        ahead = wall()
        assert rest != ahead, (name,"Up did not move forward")
        play(40,"ArrowDown")
        play(40,"ArrowDown",False)
        assert wall() != ahead, (name,"Down did not move backward")
    if name == "PRINCEB":
        # The player and HUD can render even when the room sheet is missing.
        room = {vm.canvas.back[y*800+x] for y in range(120,460,4) for x in range(280,660,4)}
        assert len(room) > 3 and vm.globals["MODE"] == 1, "missing room"
    if name == "MINDCRFT":
        assert vm.globals["hit"] != 1 and vm.globals["oldHole"] >= 0
        vm.input.key_event(88, "x", True)
        assert frame() == menu and vm.globals["hit"] == 1
        z, pitch = vm.globals["pz"], vm.globals["pitch"]
        play(38, "ArrowUp")
        play(38, "ArrowUp", False)
        assert vm.globals["pz"] > z and vm.globals["pitch"] == pitch
        play(40, "ArrowDown")
        play(40, "ArrowDown", False)
        assert abs(vm.globals["pz"]-z)<1e-6 and vm.globals["pitch"] == pitch
    if name in ("CBFLDF", "CBPACFAS"):
        assert vm.globals["cbOn"] == 1, (name, "background snapshot failed")
    return name


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("titles", nargs="*")
    parser.add_argument("-j", type=int, default=2)
    args = parser.parse_args()
    if not set(args.titles).issubset(GAMES):
        parser.error("Expected a game name from the card without the extension")
    with ProcessPoolExecutor(args.j) as pool:
        for name in pool.map(launch, args.titles or GAMES):
            print("PASS", name, flush=True)
