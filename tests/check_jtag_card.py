"""F8's disk transaction against a removable image, including a failed directory write."""
from pathlib import Path
import sys

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
from tools.make_sd_image import open_volume
from tools.send_to_board import mount, update


def main():
    card = open_volume(ROOT/'build/development.img').card
    before = bytes(card.image)
    files = {'CBDNKF.HTM': b'new program source'*150, 'F8TEST.TXT': b'new file'}
    original = mount(card)
    root = original._cluster_lba(original.geom.root_cluster)
    root_lbas = {original._cluster_lba(c)+s for c in original._chain(original.geom.root_cluster)
                 for s in range(original.geom.sectors_per_cluster)}
    untouched = original.read_file('TOOLBOX.ROM')
    write = card.write_block
    pending = True

    def fail_once(lba, data):
        nonlocal pending
        write(lba, data)
        if pending and lba in root_lbas:
            pending = False
            raise IOError("simulated directory write failure")

    card.write_block = fail_once
    try:
        update(card, files, lambda msg: None)
    except IOError as error:
        assert str(error) == "simulated directory write failure"
    else:
        raise AssertionError("directory fault was not exercised")
    assert not pending
    roll = mount(card)
    assert roll.read_file('CBDNKF.HTM') == open_volume(ROOT/'build/development.img').read_file('CBDNKF.HTM')
    assert roll.find('F8TEST.TXT') is None
    assert card.image[:root*512] == before[:root*512]
    card.write_block = write
    for _ in range(2):
        assert set(update(card,files,lambda msg:None)) == set(files)
    done = mount(card)
    for name, data in files.items():
        assert done.read_file(name)==data
    assert done.read_file('TOOLBOX.ROM')==untouched
    print("PASS JTAG card update, independent file readback, unchanged retry and metadata rollback")


if __name__ == "__main__":
    main()
