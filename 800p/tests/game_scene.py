"""Scene checks shared between the KU5P software model and RTL."""

def region(pixels, x, y, w, h):
    return b"".join(pixels[r*800+x:r*800+x+w] for r in range(y, y+h))


def check_scene(name, pixels, palette):
    """Check the moving scene independently of the menu, text and minimap."""
    if name == "CBPACFAS":
        # Distinguish the actual actor from the yellow reserve lives on the right.
        player = region(pixels, 140, 425, 190, 40)
        assert sum(palette[i][0]>215 and palette[i][1]>180 and palette[i][2]<60 for i in player)>140, "no player"
        house = region(pixels, 200, 235, 120, 70)
        assert len(set(house)) >= 6, "ghosts missing"
        dots = region(pixels, 24, 42, 205, 13)
        assert sum(min(palette[i])>190 for i in dots)>80, "missing dots"
    if name == "CBMRDOF":
        assert len(set(region(pixels, 355, 531, 95, 41)))>=6, "player hidden at spawn"
        assert len(set(region(pixels, 160, 500, 480, 70)))>=8, "missing lower maze"
    if name == "QUAKE":
        for y in (92, 230, 440):
            assert len(set(region(pixels,235,y,115,75)))>8, ("missing dungeon texture", y)
    if name in ("DOOM","DOOM3DFI"):
        for x in (28,560):
            assert len(set(region(pixels,x,152,210,288))) >= 8, (name,"missing corridor",x)
        assert len(set(region(pixels,340,410,120,128)))>=10, (name,"missing foreground")
    if name in ("CBMKBA","CBMKCA"):
        assert len(set(region(pixels,15,120,205,220)))>=30, (name,"missing arena")
