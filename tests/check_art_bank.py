"""The same low address must select different texels on either side of bit 23."""
import base64
import tempfile
from pathlib import Path
from check_vm import JsHwVm, ProgramImage, SimBackend, parse_status_kv
from functional_model.jsb_format import build_artx, build_aset_payload, CART_MAX_BYTES
from tools.compile_js import compile_html_text, encode_html_chunk

palette=[(0,0,0),(255,0,0),(0,255,0)]+[(0,0,0)]*253
art=build_artx(palette,[(4096,2048,b'\x01'*(1<<23)),(2,2,b'\x02'*4)])
html="""<canvas id="c" width="800" height="600"></canvas><script>
var ctx=document.getElementById("c").getContext("2d");
var image=new Image();image.src="jmr:spr:1";ctx.drawImage(image,32,48);
</script>"""
data=encode_html_chunk(compile_html_text(html,artx=art))
model=JsHwVm()
model.load_image(ProgramImage(data))
assert not model.error,model.error
assert model.canvas.back[48*800+32]==2
assert len(build_aset_payload(palette,[(1024,16383,b''),(256,1,b'')])[0])==CART_MAX_BYTES
try:
    build_aset_payload(palette,[(4096,4096,b'')])
except ValueError:
    pass
else:
    raise AssertionError("accepted oversized bank")
with tempfile.TemporaryDirectory() as d:
    p=Path(d)/'BANK.JSH'
    p.write_bytes(data)
    sim=SimBackend()
    try:
        assert sim._rpc('JSHLOAD '+str(p)).startswith('OK')
        for _ in range(100):
            sim._rpc('TICKN 1000')
            status=parse_status_kv(sim._rpc('VMSTAT?'))
            assert not status['fault'],status
            if status['sname']=='S_IDLE':
                break
        pixels=base64.b64decode(sim._rpc('FBBANK? 1').split(' ',3)[3])
        assert pixels[48*800+32]==2,pixels[48*800+32]
    finally:
        sim.shutdown()
print('PASS high sprite address, exact bank size and overflow')
