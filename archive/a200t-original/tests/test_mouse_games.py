"""Every joystick seed keeps its input path and fits the real serialized ABI."""
from pathlib import Path
import pytest
from tools.compile_js import compile_html_text, encode_html_chunk
from tools.update_game_mouse import TITLES, START, END, block
from functional_model.jsb_format import ProgramImage, PROGRAM_CODE_WORDS
from functional_model.compiler import compile_source
from hardware_model.js_vm import JsHwVm, value_unpack_number
ROOT=Path(__file__).resolve().parents[1]

@pytest.mark.parametrize('stem',(*TITLES,'FLDF','2DFANTA2'))
def test_mouse_title_compiles_with_preserved_keyboard_and_joystick(stem):
    path=ROOT/'storage'/f'{stem}.HTML'
    text=path.read_text()
    blob=encode_html_chunk(compile_html_text(text,source_path=path))
    image=ProgramImage(blob)
    assert (image.code_end + 3)//4 <= PROGRAM_CODE_WORDS
    assert 'keydown' in image.names
    if stem in TITLES:
        assert text[text.index(START):text.index(END)+len(END)] == block(stem)
        assert 'joy()' in text
        assert 'jmrMouseBits()' in text
    else:
        assert 'click' in image.names or 'mousedown' in image.names


def test_mouse_adapter_quick_click_does_not_overwrite_keyboard_or_joystick():
    src=(ROOT/'tools/game_mouse_adapter.js').read_text()+'''
var observed=0;var pointerX=0;var keyboard=0;
addEventListener('keydown',function(e){if(e.keyCode===65)keyboard=1;});
addEventListener('keyup',function(e){if(e.keyCode===65)keyboard=0;});
function tick(){observed=jmrMouseBits();pointerX=jmrMouse.x;requestAnimationFrame(tick);}
requestAnimationFrame(tick);'''
    hm=JsHwVm();hm.load_image(ProgramImage.from_chunk(compile_source(src),v2=True,value64=True))
    hm.input.key_event(65,'a',True);hm.input.set_joy(4)
    hm.input.mouse_report(30,-20,1);hm.input.mouse_report(0,0,0)
    hm.frame_tick()
    def value(name):return value_unpack_number(hm._value_vars[hm.program_image.var_names.index(name)])
    assert hm.error is None,hm.error
    assert int(value('observed')) & 16
    assert value('pointerX')==350
    for _ in range(10):hm.frame_tick()
    assert value('observed')==0
    assert value('keyboard')==1
    assert hm.input.play_bits()==4
