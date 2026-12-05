#!/usr/bin/env python3
"""Compile the current HTML and exercise mouse + existing controls in real RTL.

No board flash and no user-card writes. JSHLOAD feeds serialized code/art to
jmr_js_core; JavaScript is executed only by Verilator, never a host JS engine.
"""
from pathlib import Path
import argparse
import base64
import json
import hashlib
import re
import sys
ROOT=Path(__file__).resolve().parents[1]
sys.path.insert(0,str(ROOT))
from tools.compile_js import compile_html_text,encode_html_chunk
from tools.update_game_mouse import TITLES
from functional_model.jsb_format import ProgramImage
from runtime.sim_backend import SimBackend
from runtime.backend import parse_status_kv

def verify(stem, out):
    html=ROOT/'storage'/f'{stem}.HTML'
    blob=encode_html_chunk(compile_html_text(html.read_text(),source_path=html))
    image=ProgramImage(blob)
    jsh=out/(stem+'.JSH');jsh.write_bytes(blob)
    sim=SimBackend()
    rows=[]
    try:
        assert sim.available and sim._use_rtl, 'real RTL simulator is required'
        reply=sim._rpc('JSHLOAD '+str(jsh.resolve()))
        assert reply.startswith('OK'),reply
        def frame(label):
            sim._rpc('FRAME')
            status=parse_status_kv(sim._rpc('VMSTAT?'))
            assert status.get('fault')==0, (stem,label,status)
            assert status.get('fcap')==0, (stem,label,'frame exceeded cycle cap',status)
            rows.append({'step':label,**{k:status.get(k) for k in ('rafcall','fclk','fault','fcap','obj','envl')}})
            print(stem,label,rows[-1],flush=True)
        frame('boot')
        sim._rpc('MOUSE 90 -60 0');frame('move')
        if 'jmrMouse' in image.var_names:
            slot=image.var_names.index('jmrMouse')
            raw=sim._rpc(f'VVARPEEK {slot}')
            word=int(raw.split('v=0x')[1],16)
            assert (word>>44)&15==5,(stem,'mouse state is not an object',raw)
            obj=sim._rpc(f'OBJPEEK {word & 0xffffffff}')
            # The pointer object is ordinary program data, not a simulator hook.
            def number(name):
                import struct
                key=image.names.index(name)
                match=re.search(r'\[\d+\]k='+str(key)+r' v=([0-9a-f]+)',obj)
                assert match,(stem,name,obj)
                return struct.unpack('>d',int(match[1],16).to_bytes(8,'big'))[0]
            assert (number('x'),number('y'),number('seen')) == (410,180,1),(stem,obj)
        # A complete click arrives while the VM is idle between frames.
        sim._rpc('MOUSE 0 0 1');sim._rpc('MOUSE 0 0 0');frame('left click')
        if stem in ('DNKF','DNKFAST'):
            sim._rpc('MOUSE 0 0 1');sim._rpc('MOUSE 0 0 0');frame('start selected character')
        sim._rpc('JOY 8');sim._rpc('KEYEVT 65 1');frame('mouse + keyboard + joystick')
        sim._rpc('JOY 0');sim._rpc('KEYEVT 65 0')
        sim._rpc('MOUSE -12 8 6');sim._rpc('MOUSE 0 0 0');frame('right/middle release')
        # Save actual RTL pixels for visual inspection.
        from PIL import Image
        response=sim._rpc('FB?');pixels=base64.b64decode(response.split(None,3)[3])
        palette=base64.b64decode(sim._rpc('PAL?')[4:])
        shot=Image.frombytes('P',(640,480),pixels);shot.putpalette(palette)
        shot.convert('RGB').save(out/(stem+'.png'))
        return {'title':stem,'result':'PASS','steps':rows,'program_bytes':len(blob),'sha256':hashlib.sha256(blob).hexdigest()}
    finally:
        sim.shutdown()

def main():
    ap=argparse.ArgumentParser(description=__doc__)
    ap.add_argument('titles',nargs='*')
    ap.add_argument('--output',type=Path,default=ROOT/'build/mouse')
    args=ap.parse_args();args.output.mkdir(parents=True,exist_ok=True)
    result=[]
    for stem in args.titles or (*TITLES,'FLDF','2DFANTA2'):
        try:result.append(verify(stem,args.output))
        except Exception as exc:
            print(stem,'FAIL',str(exc),flush=True)
            result.append({'title':stem,'result':'FAIL','error':str(exc)})
        (args.output/'rtl_mouse_results.json').write_text(json.dumps(result,indent=2)+'\n')
    return 0 if all(r['result']=='PASS' for r in result) else 1
if __name__=='__main__':raise SystemExit(main())
