"""Input and capture cases compiled by the same path as ordinary game scripts."""
from check_vm import compare, JsHwVm, compile_source, ProgramImage

SOURCE = """
var down=0,up=0,right=0,held=0,released=0,doubles=0,moved=0;
var canvas=document.getElementById("c");
canvas.addEventListener("pointerdown",function(e){canvas.setPointerCapture(e.pointerId);});
canvas.addEventListener("pointermove",function(e){
    if(canvas.hasPointerCapture(e.pointerId))moved=e.clientX;
});
canvas.addEventListener("pointerup",function(e){canvas.releasePointerCapture(e.pointerId);});
canvas.addEventListener("dblclick",function(e){doubles++;});
addEventListener("keydown",function(e){
    if(e.code==="Space" && e.keyCode===32 && e.timeStamp===Date.now())down++;
    if(e.repeat)held++;
    if(e.code==="ShiftRight" && e.location===2 && e.charCode===0)right++;
});
addEventListener("keyup",function(e){
    if(!e.repeat && e.code==="ShiftLeft" && e.location===1)up++;
});
_ku_down({keyCode:16,charCode:1});_ku_up({keyCode:16,charCode:1});
_ku_down({keyCode:16,charCode:0});_ku_up({keyCode:16,charCode:0});
_ku_down({keyCode:32});_ku_down({keyCode:32});_ku_up({keyCode:32});
var press={clientX:60,clientY:50,button:0};
_ku_press(press);_ku_drag({clientX:799,clientY:20});_ku_release({clientX:799,clientY:20,button:0});
released=!canvas.hasPointerCapture(1);
_ku_press(press);_ku_release(press);_ku_press(press);_ku_release(press);
"""

def held_keys():
    source = """
    var side=0,held=0,stopped=0,key=0;
    addEventListener("keydown",function(e){
        if(e.code==="ShiftRight")side=e.location;
        if(e.code==="Space"){key=e.keyCode;if(e.repeat)held++;}
    });
    addEventListener("keyup",function(e){if(e.code==="Space")stopped++;});
    function frame(){requestAnimationFrame(frame);}requestAnimationFrame(frame);
    """
    vm = JsHwVm()
    vm.load_image(ProgramImage.from_chunk(compile_source(source), v2=True, value64=True))
    for code, name, down, frames in [(16, "ShiftRight", True, 1), (16, "ShiftRight", False, 1),
                                     (32, " ", True, 26), (32, " ", False, 5)]:
        vm.input.key_event(code, name, down)
        for _ in range(frames):
            vm.frame_tick()
            assert not vm.error, vm.error
    assert [vm.globals[x] for x in ("side", "key", "held", "stopped")] == [2, 32, 1, 1]


if __name__ == "__main__":
    held_keys()
    compare(SOURCE,dict(right=1,up=1,down=2,held=1,moved=799,released=True,doubles=1), stop_state="S_WAIT_FRAME")
    print("PASS key metadata, pointer capture, release and double click")
