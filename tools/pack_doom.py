"""Compile both Doom games' indexed graphics from the source sheets."""
import sys
from pathlib import Path
from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
from functional_model.jsb_format import build_artx, read_artx
from tools.compile_js import _build_title_palette, _harvest_source_colors, _quantize_sprites

ART = ROOT / 'resources/doom'


def original(title):
    palette, sheets, _ = read_artx((ART / (title + '.artx')).read_bytes())
    for w, h, data in sheets:
        im = Image.frombytes('P', (w, h), data)
        im.putpalette([c for color in palette for c in color])
        im.info['transparency'] = 0
        yield im.convert('RGBA')


def monsters():
    sheet = Image.open(ART / 'monsters.png').convert('RGBA')
    assert sheet.size == (1536, 1024)
    # The gap between hooves and exhaust stacks is above the midpoint.
    for start, end in [(0, 474), (474, 1024)]:
        row = sheet.crop((0, start, 1536, end)).resize((576, 192), Image.Resampling.LANCZOS)
        row.putalpha(row.getchannel('A').point(lambda a: 255 if a >= 194 else 0))
        yield row


def foundry():
    src = Image.open(ART / 'materials.png').convert('RGB')
    half = src.width // 2
    assert src.width == src.height
    steel, furnace, floor, roof = [
        src.crop((x, y, x + half, y + half)).resize((128, 128), Image.Resampling.LANCZOS)
        for y in (0, half) for x in (0, half)
    ]
    walls = Image.new('RGB', (256, 384))
    for i, light in enumerate((1, .76, .52)):
        for j, tile in enumerate((steel, furnace)):
            walls.paste(tile.point(lambda c: round(c * light)), (128*j, 128*i))

    # Project the floor and ceiling offline. Leave room above and below the
    # viewport for pitch and pan by changing only the source rectangle.
    pixels = []
    for y in range(512):
        z = 150 / abs(y - 255.5)
        tile = (roof if y < 256 else floor).load()
        v = int(z * 96) & 127
        for x in range(400):
            u = int((x - 200) * .66 / 200 * z * 96 + 64) & 127
            light = max(.12, .92 - z*.14) * (1 - .32 * abs(x-200)/200)
            pixels.append(tuple(int(c * light) for c in tile[u, v]))
    planes = Image.new('RGB', (400, 512))
    planes.putdata(pixels)
    return walls.convert('RGBA'), planes.convert('RGBA')


def write(title, sprites):
    game = ROOT / 'storage' / (title + '.HTML')
    palette = _build_title_palette(sprites, _harvest_source_colors(game.read_text()))
    game.with_suffix('.ARTX').write_bytes(build_artx(palette, _quantize_sprites(sprites, palette)))


def main():
    demon, boss = monsters()
    walls, doors, planes, items, hand, glow = original('DOOM')
    sheets = [walls, doors, planes, demon, items, hand, glow]
    for light in (.87, .69):
        for tile in (walls, doors):
            sheets.append(tile.point([round(c * light) for c in range(256)] * 3 + list(range(256))))
    write('DOOM', [*sheets, boss])
    write('DOOM3DFI', [*foundry(), demon, boss, *original('DOOM3DFI')])


if __name__ == '__main__':
    main()
