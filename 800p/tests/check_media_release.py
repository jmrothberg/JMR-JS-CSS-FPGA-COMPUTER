"""Run a card-authored Canvas and WAV program on the reference and Verilated VM."""
import base64
import os
import re
from pathlib import Path
import shutil
import sys
import struct
import tempfile
import wave

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
from functional_model.jsb_format import ProgramImage, build_artx, _name_hash
from hardware_model.js_vm import JsHwVm, value_unpack_number, value_pack_tagged, VALUE_KIND_BOOL
from runtime.backend import parse_status_kv
from runtime.sim_backend import SimBackend
from tools.make_sd_image import prepare_host_files, patch_card_file

SCENE = '''<canvas width="800" height="600"></canvas>
<script data-ku5p-logic>"use ku5p 1";
function stereoPlay(){const example=new Audio("STEREO.WAV");return example.play();}
</script><script data-ku5p-canvas>
var c=document.getElementById("c").getContext("2d");
// The Chrome, software VM and RTL tests consume the same values and pixels.
var signed=new Int32Array(65);signed[64]=2147483648;
var unsigned=new Uint32Array(signed),heightMap=new Float32Array(2);heightMap[1]=0.25;
var packedOK=signed[64]===-2147483648 && unsigned[64]===2147483648 && heightMap[1]===0.25;
toolbox(12,22*65536,578*65536+800,0);
c.fillStyle=2;c.fillRect(8,20,4,4);
var cap=toolbox(16,0,0,0);
c.fillStyle="#ff0000";c.fillRect(10,30,4,4);
c.save();c.translate(30,40);c.scale(2,2);c.save();c.rotate(Math.PI/2);
c.fillStyle="#00ff00";c.fillRect(1,1,2,3);c.restore();
c.fillStyle="#0000ff";c.fillRect(1,1,1,1);c.restore();
c.globalAlpha=0.5;c.fillStyle="#0000ff";c.fillRect(11,31,2,2);c.globalAlpha=1;
c.beginPath();c.ellipse(40,55,4,2,Math.PI/2,0,2*Math.PI);c.fillStyle="#00ff00";c.fill();
var g=c.createLinearGradient(50,0,54,0);g.addColorStop(0,"#ff0000");g.addColorStop(1,"#0000ff");c.fillStyle=g;c.fillRect(50,26,4,1);
var hue=c.createLinearGradient(50,0,54,0);hue.addColorStop(0,"hsl(0,100%,50%)");hue.addColorStop(1,"hsl(240,100%,50%)");c.fillStyle=hue;c.fillRect(50,27,4,1);
var ink=[],red=255;ink[0]="rgb("+red+",0,0)";c.fillStyle=ink[0];c.fillRect(50,28,2,1);
c.fillStyle="rgba(0,0,255,0.5)";c.fillRect(51,28,1,1);
var glow=c.createRadialGradient(80.5,50.5,0,80.5,50.5,2);
glow.addColorStop(0,"#ff0000");glow.addColorStop(1,"#0000ff");
c.fillStyle=glow;c.fillRect(80,50,3,1);
c.save();c.globalCompositeOperation="lighter";c.fillStyle=2;c.fillRect(80,50,1,1);
c.globalCompositeOperation="destination-out";c.fillRect(82,50,1,1);c.restore();
c.fillStyle=3;c.fillRect(83,50,1,1);
var im=new Image();var unloaded=!im.complete;im.src="jmr:spr:0";var ready=im.complete,iw=im.naturalWidth,ih=im.naturalHeight;c.setTransform(0,1,-1,0,70,60);c.drawImage(im,0,0);c.setTransform();c.drawImage(im,55,67);
c.fillStyle=3;c.font="16px monospace";c.fillText("A",12,68);
c.font="14px monospace";c.fillText("A",32,68);
c.fillStyle=2;c.beginPath();c.ellipse(62,36,6,3,0,0,2*Math.PI);c.fill();
c.drawImage(im,0,0,2,2,72.2,29.2,4.2,4.2);
var a=new Audio("chime.wav"),b=new Audio();b.src="CHIME.WAV";
var played=a.play() && b.play(),overlap=a.channel!==b.channel;
var first=a.channel;a.currentTime=0;var restarted=a.play() && first===a.channel;
b.pause();var stopped=b.channel===-1;var stereo=stereoPlay();var end=42;
</script>'''
EXPECTED = {"packedOK":True,"unloaded":True,"ready":True,"iw":2,"ih":2,"played": True, "overlap": True, "restarted": True, "stopped": True, "stereo": True, "end": 42}
PIXELS = {(16,52):3,(36,54):3,(62,36):2,(62,32):0,(72,29):2,(75,29):3,(72,32):4,(80,50):2,(81,50):5,(82,50):0,(83,50):3,(8,20): 0, (8,22): 2, (10,30): 2, (11,31): 5, (24,43): 3,
          (32,42): 4, (40,55): 3, (50,26): 2, (51,26): 6, (53,26): 4,
          (50,27): 2, (51,27): 6, (53,27): 4, (50,28): 2, (51,28): 5,
          (69,60): 2, (68,60): 4, (69,61): 3, (55,67): 2, (56,67): 3, (55,68): 4}


def check(directory):
    palette = [(0,0,0),(255,255,255),(255,0,0),(0,255,0),(0,0,255),
               (128,0,128),(191,0,64),(64,0,191)] + [(0,0,0)]*248
    source = directory / "MEDIA.HTM"
    source.write_text(SCENE)
    source.with_suffix(".ARTX").write_bytes(build_artx(palette, [(2,2,bytes([2,3,4,0]))]))
    with wave.open(str(directory / "CHIME.WAV"), "wb") as wav:
        wav.setparams((1, 1, 1000, 200, "NONE", ""))
        wav.writeframes(bytes(range(200)))
    with wave.open(str(directory / "STEREO.WAV"), "wb") as wav:
        wav.setparams((2, 2, 8000, 200, "NONE", ""))
        wav.writeframes(struct.pack("<hh", -4096, 8192) * 200)
    files = dict(prepare_host_files([source])[0])
    assert set(files) == {"MEDIA.HTM", "MEDIA.ART", "MEDIA.JSH", "CHIME.WAV", "STEREO.WAV"}, files.keys()
    disk = directory / "test.img"
    shutil.copyfile(Path(os.environ.get("JMR_CARD_IMG") or ROOT / "build/development.img"), disk)
    for name in ("CHIME.WAV", "STEREO.WAV"):
        patch_card_file(disk, name, files[name])
    os.environ["JMR_CARD_IMG"] = str(disk)
    binary = directory / "MEDIA.JSH"
    binary.write_bytes(files["MEDIA.JSH"])
    image = ProgramImage(files["MEDIA.JSH"])
    # The KU5P loader selects native method IDs by 16-bit hash. A glyph
    # block matching "push" used to silently discard the next frame callback.
    rtl = (ROOT / "rtl/engines/jmr_js_vm.sv").read_text()
    reserved = {int(h) for h in re.findall(r"16'd(\d+)\)\s*id_", rtl)}
    for literal in image.names:
        if len(literal) > 32:
            assert _name_hash(literal) not in reserved, literal[:24]
    model = JsHwVm()
    model.load_image(image)
    assert model.error is None, model.error
    assert model._m._media.samples[200:400] == bytes([8])*200
    assert {key: model.globals[key] for key in EXPECTED} == EXPECTED, {k:model.globals[k] for k in EXPECTED}
    for (x,y), color in PIXELS.items():
        assert model.canvas.back[y*800+x] == color, (x,y)
    sim = SimBackend()
    try:
        assert sim._rpc("JSHLOAD " + str(binary)).startswith("OK")
        for _ in range(300):
            sim._rpc("TICKN 1000")
            state = parse_status_kv(sim._rpc("VMSTAT?"))
            assert not state["fault"], state
            if state["sname"] in ("S_IDLE", "S_WAIT_FRAME"):
                break
        else:
            raise AssertionError(state)
        for key, expected in EXPECTED.items():
            peek = parse_status_kv(sim._rpc("VVARPEEK " + str(image.var_names.index(key))))
            bits = int(peek["v"], 16)
            assert peek["valid"]
            if isinstance(expected, bool):
                assert bits == value_pack_tagged(VALUE_KIND_BOOL, payload=int(expected)), (key, peek)
            else:
                assert value_unpack_number(bits) == expected, (key, peek)
        pixels = base64.b64decode(sim._rpc("FBBANK? 1").split(" ", 3)[3])
        for y in range(20,75):
            start = y*800+8
            assert pixels[start:start+76] == model.canvas.back[start:start+76], y
    finally:
        sim.shutdown()
    print("PASS F8 host import, SD WAV playback, overlap, restart and pause")
    print("PASS native Canvas framebuffer, nested transforms, ellipse, gradient, alpha, atlas and menu clip")


def check_resident_game(directory):
    source = directory / "LINKED.HTM"
    source.write_text('''<!-- jmr-toolbox: resident-v2 -->
<canvas width="800" height="600"></canvas>
<script data-ku5p-logic>"use ku5p 1";
function score(left,right){
    const record={...{left:left},right:right};
    let n=0;for(const [k,v] of Object.entries(record)){n+=v;}return n;
}
</script><script data-ku5p-canvas>
var answer=score(20,22);
var ctx=document.getElementById("c").getContext("2d");
tbSessionProperty(ctx,0,8);tbSessionProperty(ctx,1,0);
ctx.fillStyle=13;ctx.fillRect(8,19,5,5);
ctx.save();ctx.translate(10,30);ctx.scale(2,1);
ctx.strokeStyle=13;ctx.strokeRect(0,0,4,4);ctx.restore();
</script>''')
    files = dict(prepare_host_files([source])[0])
    binary = source.with_suffix(".JSH")
    binary.write_bytes(files["LINKED.JSH"])
    image = ProgramImage(files["LINKED.JSH"])
    sim = SimBackend()
    try:
        from sim.finder_driver import FinderDriver
        sim._rpc("KEY 20")
        FinderDriver(sim).wait_for(9)
        assert sim._rpc("JSHLOAD " + str(binary)).startswith("OK")
        for _ in range(300):
            sim._rpc("TICKN 1000")
            state = parse_status_kv(sim._rpc("VMSTAT?"))
            assert not state["fault"], state
            if state["sname"] in ("S_IDLE", "S_WAIT_FRAME"):
                break
        else:
            raise AssertionError(state)
        slot = image.var_names.index("answer")
        peek = parse_status_kv(sim._rpc("VVARPEEK " + str(slot)))
        assert peek["valid"] and value_unpack_number(int(peek["v"],16)) == 42, peek
        pixels = base64.b64decode(sim._rpc("FBBANK? 1").split(" ",3)[3])
        assert pixels[22*800+10] == pixels[30*800+10] == 13
        assert pixels[21*800+10] != 13
    finally:
        sim.shutdown()
    print("PASS F8 linked game with versioned logic, affine strokeRect and native menu protection")


if __name__ == "__main__":
    with tempfile.TemporaryDirectory() as tmp:
        check(Path(tmp))
        check_resident_game(Path(tmp))
