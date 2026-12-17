"""Generate Finder Compile libraries from the same sources as the host compiler."""
from pathlib import Path
import json
import re
import sys
import zlib

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
from functional_model.modern_source import helper_declarations, reachable_helpers
from functional_model.canvas_engine import CSS_NAMED
from functional_model.jsb_format import NATIVE_ALIASES, NATIVE_IDS, _name_hash


def libraries():
    model = ROOT / "functional_model"
    shared, buffers = helper_declarations((model / "modern_runtime.js").read_text())
    _, paint = helper_declarations((model / "media_canvas.js").read_text())
    # The card can link a resident or a standalone program from the same library.
    paint["_ku_view"] = """function _ku_view(){
    if(typeof _tbPortRect==="undefined")return [1,1,0,0];
    return [1,1,_tbPortRect[4]||0,_tbPortRect[5]||0];
}
"""
    paint["_ku_minY"] = 'function _ku_minY(){return _tbSRole===8?22:0;}\n'
    colors = "".join(f'if(s==="{k}")return {4278190080+(r<<16)+(g<<8)+b};'
                     for k, (r,g,b) in CSS_NAMED.items())
    paint["_ku_namedColor"] = ('function _ku_namedColor(s){if(s.slice(0,3)==="hsl")'
                               'return _ku_hslString(s);' + colors + 'return 4278190080;}\n')
    # Native fillStyle does not parse CSS functional colors. Keep hex/slot
    # rectangles on the hardware fast path and use spans for functional ink.
    paint["_ku_fillRect"] = paint["_ku_fillRect"].replace(
        'typeof style==="string" &&', 'typeof style==="string" && strByte(style,0)===35 &&')
    for filename, declarations, prefix, roots in (
        ("KUBUF.JS", buffers, shared, "_ku_buffer() _ku_fetch() _ku_put() _ku_bufferFill()"),
        ("KUPAINT.JS", paint, "", "_ku_fillRect() _ku_gradient() _ku_radial() _ku_alpha() _ku_composite()"),
    ):
        used = reachable_helpers(roots, declarations)
        yield filename, (prefix + "\n" + "".join(body for name,body in declarations.items()
                                                  if name in used) + "\n").encode()
    yield "KUMATH.JS", (model / "game_math.js").read_bytes() + b"\n"


def native_table():
    """Pack Finder's hash, length and opcode records from the JSB ABI."""
    entries = {**NATIVE_IDS, **NATIVE_ALIASES}
    for name in ("clearRect", "setFillStyle"):
        entries[name] = NATIVE_IDS["_stub"]
    if len(entries) > 128:
        raise ValueError("Finder NAT_OFF capacity exceeded")
    keys = set()
    data = []
    for name, opcode in entries.items():
        key = _name_hash(name) | (len(name) << 16)
        if key in keys:
            raise ValueError(f"Finder native hash collision for {name}")
        keys.add(key)
        word = key | (opcode << 24)
        data.extend(chr((word >> shift) & 127) for shift in range(0, 32, 7))
    return f'var data={json.dumps("".join(data))};nNat={len(entries)};'


def stage_source(path, libs):
    source = path.read_text()
    if path.stem == "COMPIL2":
        source, count = re.subn(r'(?<=function natInit\(\)\{)var data=.*?;nNat=\d+;',
                                lambda _: native_table(), source)
        if count != 1:
            raise ValueError("Expected one Finder native table")
    for bit, (name, data) in zip((32, 64, 128), libs, strict=True):
        source, count = re.subn(rf'b&{bit}\?\d+:0', f'b&{bit}?{len(data)}:0', source)
        if count != 1:
            raise ValueError(f"Missing length field for {name}")
        if path.stem == "COMPILER":
            source, count = re.subn(
                rf'runtimeRead\("{re.escape(name)}",\d+,\d+,dst\)\)return 0;dst\+=\d+;',
                f'runtimeRead("{name}",{len(data)},{zlib.crc32(data)},dst))return 0;dst+={len(data)};',
                source)
            if count != 1:
                raise ValueError(f"Missing checksum field for {name}")
    return source


if __name__ == "__main__":
    libs = list(libraries())
    outputs = {ROOT / "storage" / name: data for name, data in libs}
    for stage in ("COMPILER", "COMPIL2"):
        path = ROOT / "storage" / (stage + ".HTML")
        outputs[path] = stage_source(path, libs).encode()
    for path, data in outputs.items():
        if not path.exists() or data != path.read_bytes():
            if "--write" in sys.argv:
                path.write_bytes(data)
            else:
                raise SystemExit(f"{path.name} is stale. Run tools/card_runtime.py --write")
        print(path.name, len(data), zlib.crc32(data))
