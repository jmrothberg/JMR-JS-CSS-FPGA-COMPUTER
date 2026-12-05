#!/usr/bin/env python3
"""Stage mouse-enabled HTML/JSH pairs on a clone of the existing FAT card.

Unrelated files are preserved. --install additionally makes a recoverable
backup and atomically replaces the project image after checking it has not
changed during staging. No physical SD card or FPGA is touched.
"""
from pathlib import Path
import argparse
import hashlib
import json
import os
import shutil
import sys
import time
ROOT=Path(__file__).resolve().parents[1]
sys.path.insert(0,str(ROOT))
from tools.compile_js import compile_html_text, encode_html_chunk
from tools.update_game_mouse import TITLES
from tools.make_sd_image import populate, squash_long_html_lines, Memory, SdSpiCard, Fat32Volume
from functional_model.jsb_format import ProgramImage

def stage(source, target):
    original=source.read_bytes()
    files=[];manifest=[]
    for stem in (*TITLES,'FLDF','2DFANTA2'):
        html=ROOT/'storage'/f'{stem}.HTML'
        blob=encode_html_chunk(compile_html_text(html.read_text(),source_path=html))
        image=ProgramImage(blob)
        assert image.code_bram_overflow==0,(stem,'code BRAM overflow')
        data,_=squash_long_html_lines(stem+'.HTM',html.read_bytes())
        files.extend(((stem+'.HTM',data),(stem+'.JSH',blob)))
        manifest.append({'title':stem,'bytes':len(blob),'sha256':hashlib.sha256(blob).hexdigest()})
    updated=populate(bytearray(original),files)
    # Verify actual FAT file contents after all writes, including JSH parse.
    mem=Memory();card=SdSpiCard(mem,updated);card.init()
    vol=Fat32Volume(mem,card);vol.mount()
    for name,data in files:
        assert vol.read_file(name)==data,(name,'FAT readback differs')
    target.parent.mkdir(parents=True,exist_ok=True)
    target.write_bytes(updated)
    target.with_suffix('.mouse.json').write_text(json.dumps(manifest,indent=2)+'\n')
    return hashlib.sha256(original).digest()

def main():
    ap=argparse.ArgumentParser(description=__doc__)
    ap.add_argument('--image',type=Path,default=ROOT/'card.img')
    ap.add_argument('--output',type=Path,default=ROOT/'build/mouse/card.img')
    ap.add_argument('--install',action='store_true')
    args=ap.parse_args()
    if args.image.resolve()==args.output.resolve():ap.error('stage to a separate output path')
    before=stage(args.image,args.output)
    if args.install:
        if hashlib.sha256(args.image.read_bytes()).digest()!=before:
            raise RuntimeError('source card changed while staging; rerun to preserve newer contents')
        backup=args.output.parent/f'card.before-mouse-{time.time_ns()}.img'
        shutil.copy2(args.image,backup)
        temporary=args.image.with_name(args.image.name+'.mouse-new')
        shutil.copy2(args.output,temporary)
        os.replace(temporary,args.image)
        print('Installed',args.image,'backup',backup)
    else:print('Staged',args.output)
if __name__=='__main__':main()
