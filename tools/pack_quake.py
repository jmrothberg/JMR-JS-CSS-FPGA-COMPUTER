"""Pack Quake's two texture sheets and existing item art for the KU5P."""
import sys
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
from functional_model.jsb_format import build_artx, read_artx
from tools.compile_js import _build_title_palette, _harvest_source_colors, _quantize_sprites

ART = ROOT / 'resources/quake'
GAME = ROOT / 'storage/QUAKE.HTML'


def supplied_items():
    palette, sheets, _ = read_artx((ART / 'items.artx').read_bytes())
    for w, h, data in sheets:
        im = Image.frombytes('P', (w, h), data)
        im.putpalette([v for color in palette for v in color])
        im.info['transparency'] = 0
        yield im.convert('RGBA')


def monster_rows():
    # The same scale and origin across a row keep the stance stable on hits.
    # KU5P index zero is a cutout, with no partially transparent edge pixels.
    sheet = Image.open(ART / 'monsters.png').convert('RGBA')
    assert sheet.size == (1536, 1024)
    for y in (0, 512):
        row = sheet.crop((0, y, 1536, y + 512)).resize((576, 192), Image.Resampling.LANCZOS)
        # At the edges of horns and between claws some of the neutral
        # backing is nearly opaque. Reserve index 0 for this matte too.
        mask = Image.new('L', row.size)
        mask.putdata([0 if a < 194 or (min(r,g,b) > 142 and max(r,g,b)-min(r,g,b)<35 and a<246)
                      else 255 for r,g,b,a in (row.get_flattened_data() if hasattr(row, "get_flattened_data") else row.getdata())])
        row.putalpha(mask)
        yield row


def materials():
    src = Image.open(ART / 'materials.png').convert('RGB')
    half = src.width // 2
    assert src.size == (2 * half, 2 * half)
    stone, door, floor, roof = [
        src.crop((x, y, x + half, y + half)).resize((128, 128), Image.Resampling.LANCZOS)
        for y in (0, half) for x in (0, half)
    ]
    walls = Image.new('RGB', (256, 384))
    for i, light in enumerate((1, .74, .49)):
        for j, tile in enumerate((stone, door)):
            walls.paste(tile.point(lambda c: round(c * light)), (128*j, 128*i))

    # Sample a horizontal plane at the same horizon and FOV as the raycaster.
    # One indexed backdrop blit covers both planes. The walls cover the vanishing line.
    pixels = []
    for y in range(290):
        z = 144.5 / abs(y - 144.5)
        tile = (roof if y < 145 else floor).load()
        v = int(z * 96) & 127
        for x in range(400):
            u = int((x - 200) * .66 / 200 * z * 96) & 127
            light = max(.1, .91 - z*.135) * (1 - .35 * abs(x-200)/200)
            pixels.append(tuple(int(c * light) for c in tile[u, v]))
    planes = Image.new('RGB', (400, 290))
    planes.putdata(pixels)
    return walls.convert('RGBA'), planes.convert('RGBA')


def main():
    walls, planes = materials()
    guard, warden = monster_rows()
    sprites = [walls, guard, warden, *supplied_items(), planes]
    colors = _harvest_source_colors(GAME.read_text())
    palette = _build_title_palette(sprites, colors)
    GAME.with_suffix('.ARTX').write_bytes(build_artx(palette, _quantize_sprites(sprites, palette)))


if __name__ == '__main__':
    main()
