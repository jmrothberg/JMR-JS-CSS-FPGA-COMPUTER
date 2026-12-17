"""Exercise four silent PCM buffers using the game clock and real card reader."""
import sys
import tempfile
import wave
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
from functional_model.compiler import compile_source
from functional_model.jsb_format import ProgramImage
from hardware_model.js_vm import JsHwVm

SOURCE = """
var a=new Audio("ZERO.WAV"),b=new Audio("ZERO.WAV"),c=new Audio("ZERO.WAV"),d=new Audio("ZERO.WAV");
a.loop=true;b.loop=true;c.loop=true;d.loop=true;
var started=a.play() && b.play() && c.play() && d.play();
var pos=0,step=0,freeze=0,resumed=0,after=0;
function tick(){
    step++;
    if(step===1){pos=a.currentTime;a.pause();}
    if(step===2){freeze=a.currentTime;a.currentTime=0.09;resumed=a.play();}
    if(step===3){after=a.currentTime;a.currentTime=0;}
    if(step<4)requestAnimationFrame(tick);
}
requestAnimationFrame(tick);
"""


def check(folder):
    with wave.open(str(folder / "ZERO.WAV"), "wb") as wav:
        wav.setparams((1, 1, 1000, 100, "NONE", ""))
        wav.writeframes(bytes([128])*100)
    image = ProgramImage.from_chunk(compile_source(SOURCE), v2=True, value64=True)
    model = JsHwVm(storage_root=folder)
    model.load_image(image)
    assert not model.error and model.globals["started"], model.error
    media = model._m._media
    assert all(v[1] == 100 for v in media.voices)
    for _ in range(3):
        model.frame_tick()
        assert not model.error, model.error
    g = model.globals
    assert 0 < g["pos"] == g["freeze"] < .02, (g["pos"],g["freeze"])
    assert g["resumed"] and 0 < g["after"] < .01, g["after"]
    assert media.voices[0][1] == 100 and all(0 < v[1] < 100 for v in media.voices[1:])
    print("PASS four looping voices, playback position, pause, seek, wrap and restart")


if __name__ == "__main__":
    with tempfile.TemporaryDirectory() as directory:
        check(Path(directory))
