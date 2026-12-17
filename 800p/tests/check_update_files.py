"""Negative checks for the actual paired release, without opening a device."""
from pathlib import Path
import sys
import tempfile
sys.path.insert(0,str(Path(__file__).resolve().parents[1]))
from tools.a200t_update import APP, approved, payload


def reject(fn, value):
    try:
        fn(value)
    except (ValueError, FileNotFoundError):
        return
    raise AssertionError('Unexpected acceptance')


def main():
    original = APP.read_bytes()
    assert approved(APP) == payload(original)
    reject(payload, original[:-1])
    reject(payload, original.replace(b'top_a200t_d2a1', b'top_a200t_d2a2', 1))
    reject(payload, original.replace(b'7a200tfbg484',b'7a100tfbg484',1))
    with tempfile.TemporaryDirectory() as d:
        f = Path(d) / 'image.bit'
        f.write_bytes(original)
        reject(approved, f)
        f.with_suffix('.bit.json').write_bytes(APP.with_suffix('.bit.json').read_bytes())
        damage = bytearray(original)
        damage[len(damage)//2] ^= 1
        f.write_bytes(damage)
        reject(approved, f)
    print('PASS rejected wrong board, wrong chip, truncation, missing manifest and damaged application')


if __name__ == '__main__':
    main()
