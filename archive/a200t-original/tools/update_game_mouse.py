"""Embed the common input fallback in standalone titles; preserve game handlers.

Run after editing game_mouse_adapter.js to refresh its marked blocks. Game
specific point/aim controls live in the title's main script, not in hardware.
"""
from pathlib import Path
import re
ROOT=Path(__file__).resolve().parents[1]
TITLES=('ASTEROID','BOMBFAST','DNKF','DNKFAST','DOOMOLD','DOOM3DFI',
        'INVF','JOYDEMO','MISSILE','MKBA','MKCA','MRDOF','PACFAST','SNDDEMO')
START='<!-- JMR shared mouse input -->'
END='<!-- End JMR shared mouse input -->'

def block(stem):
    text=(ROOT/'tools/game_mouse_adapter.js').read_text()
    config=''
    if stem in ('MISSILE','DOOMOLD','DOOM3DFI','INVF'):
        config+='jmrMouse.point = 1;\n'
    if stem in ('ASTEROID','SNDDEMO'):
        config+='jmrMouse.horizontal = 1;\n'
    if stem in ('ASTEROID','DOOMOLD','DOOM3DFI'):
        config+='jmrMouse.right = 1;\n'
    return START+'\n<script>\n'+text+config+'</script>\n'+END

def refresh():
    for stem in TITLES:
        p=ROOT/'storage'/f'{stem}.HTML'
        text=p.read_text()
        if START in text:
            text=re.sub(re.escape(START)+r'.*?'+re.escape(END),lambda _:block(stem),text,flags=re.S)
        else:
            # Insert immediately before the first machine script (Chrome-only
            # asset setup remains ahead of this; source script order is retained).
            hit=re.search(r'<script\s*>',text,re.I)
            assert hit,stem
            text=text[:hit.start()]+block(stem)+'\n'+text[hit.start():]
        p.write_text(text)

if __name__=='__main__':
    refresh()
