"""Mouse report -> shared INPUT -> serialized JavaScript -> framebuffer gates."""
from functional_model.input_engine import InputEngine
from functional_model.compiler import compile_source
from functional_model.jsb_format import ProgramImage
from hardware_model.js_vm import JsHwVm
from hardware_model.js_vm import value_unpack_number


def test_mouse_input_coalesces_motion_preserves_click_and_disconnect():
    m = InputEngine()
    m.mouse_report(4, -3, 1)
    m.mouse_report(2, 1, 0)
    events = m.drain_mouse_events()
    assert [e['type'] for e in events] == ['mousedown', 'mouseup', 'click', 'mousemove']
    assert events[0]['clientX'] == 324
    assert events[1]['clientX'] == 326
    assert (events[-1]['movementX'], events[-1]['movementY']) == (6, -2)
    assert m.drain_mouse_events() == []
    m.mouse_report(32767, -32768, 6)
    events = m.drain_mouse_events()
    assert (events[-1]['clientX'], events[-1]['clientY']) == (639, 0)
    assert [e['button'] for e in events[:2]] == [2, 1]
    m.mouse_report(0, 0, 0, False)
    assert [e['type'] for e in m.drain_mouse_events()] == ['mouseup', 'mouseup']


def test_mouse_hw_model_real_program_image():
    src = '''var n=0; var x=0; var dx=0; var b=0; var rect=document.getElementById("c").getBoundingClientRect();
    addEventListener('mousedown', function(e){ n=n+1; b=e.buttons; });
    addEventListener('mouseup', function(e){ n=n+10; });
    addEventListener('click', function(e){ n=n+100; });
    addEventListener('mousemove', function(e){ x=e.clientX; dx=e.movementX; });'''
    hm=JsHwVm()
    hm.load_image(ProgramImage.from_chunk(compile_source(src), v2=True, value64=True))
    hm.input.mouse_report(9,-4,1)
    hm.input.mouse_report(3,0,0)
    hm.frame_tick()
    assert hm.error is None, hm.error
    def val(name):
        return value_unpack_number(hm._value_vars[hm.program_image.var_names.index(name)])
    assert (val('n'),val('x'),val('dx'),val('b')) == (111,332,12,1)


def test_mouse_rtl_events_and_mixed_controls():
    from test_rtl_snippets import _sim, _fb_raw, _fb_pix, _vmstat_int
    src='''var c=document.getElementById('c').getContext('2d');
var n=0; var x=0; var y=0; var dx=0; var dy=0; var b=0; var k=0;
addEventListener('mousedown',function(e){n=n+1;b=e.buttons;});
addEventListener('mouseup',function(e){n=n+10;});
addEventListener('click',function(e){n=n+100;});
addEventListener('mousemove',function(e){x=e.clientX;y=e.clientY;dx=e.movementX;dy=e.movementY;});
addEventListener('keydown',function(e){if(e.keyCode===65)k=k+1;});
function tick(){
c.fillStyle=n;c.fillRect(0,0,2,2);
c.fillStyle=x-320;c.fillRect(4,0,2,2);
c.fillStyle=y-230;c.fillRect(8,0,2,2);
c.fillStyle=dx;c.fillRect(12,0,2,2);
c.fillStyle=dy+10;c.fillRect(16,0,2,2);
c.fillStyle=b;c.fillRect(20,0,2,2);
c.fillStyle=k;c.fillRect(24,0,2,2);
c.fillStyle=keyLeft()?7:0;c.fillRect(28,0,2,2);
swapBuffers();requestAnimationFrame(tick);}
requestAnimationFrame(tick);'''
    sim=_sim()
    try:
        image=ProgramImage.from_chunk(compile_source(src),v2=True,value64=True)
        sim._program_image=image.data
        assert sim._stream_program_image().startswith('OK')
        sim._rpc('FRAME')
        assert sim._rpc('MOUSE 9 -4 1') == 'OK'
        assert sim._rpc('MOUSE 3 0 0') == 'OK'
        sim._rpc('KEYEVT 65 1')
        sim._rpc('JOY 4')
        sim._rpc('FRAME')
        raw=_fb_raw(sim)
        assert [_fb_pix(raw,x,0) for x in (0,4,8,12,16,20,24,28)] == [111,12,6,12,6,1,1,7], sim._rpc('VMSTAT?')
        sim._rpc('FRAME')
        assert _fb_pix(_fb_raw(sim),0,0) == 111, 'click repeated without another report'
        assert _vmstat_int(sim._rpc('VMSTAT?'),'fault') == 0
    finally:
        sim.shutdown()


def test_mouse_rtl_existing_browser_coordinate_conversion():
    from test_rtl_snippets import _sim, _fb_raw, _fb_pix, _vmstat_int
    src="""var canvas=document.getElementById('c');var c=canvas.getContext('2d');
var x=0;var y=0;
canvas.addEventListener('click',function(e){var rect=canvas.getBoundingClientRect();
x=(e.clientX-rect.left)*canvas.width/rect.width;
y=(e.clientY-rect.top)*canvas.height/rect.height;});
function t(){c.fillStyle=x-320;c.fillRect(0,0,2,2);c.fillStyle=y-230;c.fillRect(4,0,2,2);swapBuffers();requestAnimationFrame(t);}requestAnimationFrame(t);"""
    sim=_sim()
    try:
        sim._program_image=ProgramImage.from_chunk(compile_source(src),v2=True,value64=True).data
        sim._stream_program_image();sim._rpc('FRAME')
        sim._rpc('MOUSE 12 -4 1');sim._rpc('MOUSE 0 0 0');sim._rpc('FRAME')
        raw=_fb_raw(sim)
        assert [_fb_pix(raw,x,0) for x in (0,4)] == [12,6],sim._rpc('VMSTAT?')
        assert _vmstat_int(sim._rpc('VMSTAT?'),'fault') == 0
    finally:sim.shutdown()


def test_mouse_rtl_three_buttons_and_relative_motion_at_screen_boundary():
    from test_rtl_snippets import _sim, _fb_raw, _fb_pix
    src="""var c=document.getElementById('c').getContext('2d');var down=0;var up=0;var click=0;var motion=0;
addEventListener('mousedown',function(e){down=down+e.button*10+e.buttons;});
addEventListener('mouseup',function(e){up=up+e.button*10+e.buttons;});
addEventListener('click',function(e){click=click+1;});
addEventListener('mousemove',function(e){if(e.clientX===639&&e.clientY===0&&e.movementX===2000&&e.movementY===-2000)motion=7;});
function t(){c.fillStyle=down;c.fillRect(0,0,2,2);c.fillStyle=up;c.fillRect(4,0,2,2);
c.fillStyle=click;c.fillRect(8,0,2,2);c.fillStyle=motion;c.fillRect(12,0,2,2);swapBuffers();requestAnimationFrame(t);}requestAnimationFrame(t);"""
    sim=_sim()
    try:
        sim._program_image=ProgramImage.from_chunk(compile_source(src),v2=True,value64=True).data
        sim._stream_program_image();sim._rpc('FRAME')
        sim._rpc('MOUSE 1000 -1000 6');sim._rpc('MOUSE 1000 -1000 0');sim._rpc('FRAME')
        raw=_fb_raw(sim)
        assert [_fb_pix(raw,x,0) for x in (0,4,8,12)]==[42,30,0,7],sim._rpc('VMSTAT?')
    finally:sim.shutdown()


def test_mouse_rtl_button_queue_overflow_is_visible():
    from test_rtl_snippets import _sim, _vmstat_int
    sim=_sim()
    try:
        sim._program_image=ProgramImage.from_chunk(compile_source('function t(){requestAnimationFrame(t);}requestAnimationFrame(t);'),v2=True,value64=True).data
        sim._stream_program_image();sim._rpc('FRAME')
        for i in range(65):sim._rpc(f'MOUSE 0 0 {1 if i%2==0 else 0}')
        sim._rpc('FRAME')
        assert _vmstat_int(sim._rpc('VMSTAT?'),'fault')==3
    finally:sim.shutdown()


def test_mouse_hw_model_run_flush_and_capacity_fault():
    src="var clicks=0;addEventListener('click',function(e){clicks=clicks+1;});"
    image=ProgramImage.from_chunk(compile_source(src),v2=True,value64=True)
    hm=JsHwVm();hm.input.mouse_report(10,0,1);hm.input.mouse_report(0,0,0)
    hm.load_image(image);hm.frame_tick()
    slot=image.var_names.index('clicks')
    assert value_unpack_number(hm._value_vars[slot])==0
    assert hm.input.mouse_x==330
    for i in range(65):hm.input.mouse_report(0,0,1 if i%2==0 else 0)
    hm.frame_tick()
    assert hm._error_code==3
