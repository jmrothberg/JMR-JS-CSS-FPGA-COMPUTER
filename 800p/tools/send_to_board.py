"""F8 transfers for the A200T using the KU5P-compatible card format and channel B."""
import argparse
import fcntl
import hashlib
import os
import sys
from contextlib import contextmanager
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
from functional_model.jsb_format import FLAG_TOOLBOX, ProgramImage
from functional_model.toolbox_rom import unpack_rom
from functional_model.memory import Memory
from hardware_model.fat32 import Fat32Volume
from tools.toolbox_linker import prefix_bytes
from tools.make_sd_image import audio_files_in_html, card_html_sidecars, open_volume, prepare_host_files, squash_long_html_lines


class StagedSectors:
    """Keep intermediate FAT edits in memory until a complete replacement fits."""
    initialised = True

    def __init__(self, card):
        self.card = card
        self.cache = {}
        self.pending = {}

    def read_block(self, lba):
        if lba in self.pending:
            return self.pending[lba]
        if lba not in self.cache:
            self.cache[lba] = self.card.read_block(lba)
        return self.cache[lba]

    def write_block(self, lba, data):
        self.pending[lba] = bytes(data)


def mount(sectors):
    volume = Fat32Volume(Memory(), sectors)
    volume.mount()
    return volume


def update(card, files, progress=print):
    sectors = StagedSectors(card)
    volume = mount(sectors)
    g = volume.geom
    if b'KU5P' not in volume.read_file('CARD.SYS'):
        raise ValueError("The installed card does not identify itself as a KU5P disk")
    files = dict(files)
    old_dir = {volume._cluster_lba(c)+i for c in volume._chain(g.root_cluster)
               for i in range(g.sectors_per_cluster)}
    for name, raw in files.items():
        if name.endswith('.JSH'):
            image = ProgramImage(raw)
            if image.flags & FLAG_TOOLBOX:
                rom = files['TOOLBOX.ROM'] if 'TOOLBOX.ROM' in files else volume.read_file('TOOLBOX.ROM')
                if prefix_bytes(image) != unpack_rom(rom):
                    raise ValueError(f"{name} requires a different resident Toolbox on this card")
    old_chains = []
    changed = []
    for name, data in files.items():
        if volume.decode_83(volume.encode_83(name)) != name:
            raise ValueError(f"Invalid KU5P disk filename {name!r}")
        progress(f"Checking {name} on the card")
        record = volume.find(name)
        if record:
            entry = record[3]
            if volume._entry_size(entry) == len(data) and volume.read_file(name) == data:
                progress(f"{name} already matches")
                continue
            old_chains.append(volume._entry_cluster(entry))
        volume.write_file(name, data, keep_old_chain=True)
        changed.append(name)
    before = {}
    def commit(lba, data, metadata):
        if not g.part_lba <= lba < g.part_lba + g.total_sectors:
            raise IOError(f"Sector {lba} outside the mounted FAT partition")
        if metadata and lba not in before:
            before[lba] = card.read_block(lba)
        card.write_block(lba, data)
        if card.read_block(lba) != data:
            raise IOError(f"Card readback mismatch at sector {lba}")

    try:
        if changed:
            progress("Writing and reading back the new file contents")
        # Stage data in free clusters first; publish FAT links before names.
        # A newly grown directory cluster is also prepared before it is linked.
        for lba, data in sectors.pending.items():
            if lba >= g.data_start and lba not in old_dir:
                commit(lba, data, False)
        for lba, data in sectors.pending.items():
            if lba < g.data_start:
                commit(lba, data, True)
        for lba, data in sectors.pending.items():
            if lba in old_dir:
                commit(lba, data, True)
        progress("Reopening the card filesystem for verification")
        reread = mount(StagedSectors(card))
        hashes = {}
        for name, data in files.items():
            physical = reread.read_file(name)
            if physical != data:
                raise IOError(f"{name} differs after reopening the physical filesystem")
            hashes[name] = hashlib.sha256(physical).hexdigest()
            progress(f"Verified {name} {hashes[name]}")
        # Preserve the new FAT view when clearing the old allocations.
        sectors.cache.update(sectors.pending)
        sectors.pending.clear()
        for cluster in old_chains:
            if cluster >= 2:
                volume._free_chain(cluster)
        for lba, data in sectors.pending.items():
            commit(lba, data, True)
        return hashes
    except BaseException:
        for lba, data in reversed(before.items()):
            card.write_block(lba, data)
            if card.read_block(lba) != data:
                raise IOError(f"Card rollback failed for metadata sector {lba}")
        raise


def image_files(names, image=None, sidecars=True):
    source = open_volume(Path(image or os.environ.get("JMR_CARD_IMG") or ROOT/'build/development.img'))
    available = set(source.catalog())
    chosen = []
    for name in names:
        name = name.upper()
        if name not in available:
            raise FileNotFoundError(name)
        chosen.append(name)
        if sidecars:
            chosen.extend(card_html_sidecars(name, available))
            if name.endswith(('.HTM','.HTML')):
                chosen.extend(audio_files_in_html(source.read_file(name)))
    return {n:source.read_file(n) for n in dict.fromkeys(chosen)}


@contextmanager
def board_card():
    from tools.serial_sd import SerialSD
    lock_dir = Path(os.environ.get('XDG_RUNTIME_DIR', Path.home()/'.cache'))
    lock_dir.mkdir(exist_ok=True)
    with (lock_dir/'a200t-f8.lock').open('a') as lock:
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        transport = SerialSD()
        try:
            transport.connect()
            transport.acquire()
            try:
                transport.init()
                yield transport
            finally:
                transport.release()
        finally:
            transport.close()


def send(names, *, host=False, image=None, progress=print):
    if host:
        pairs, _ = prepare_host_files(names)
        files = {n:squash_long_html_lines(n, data)[0] for n,data in pairs}
    else:
        files = image_files(names, image)
    with board_card() as card:
        return update(card, files, progress)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--host', action='store_true', help='compile and send host files')
    parser.add_argument('--image', type=Path, help='source KU5P image for disk filenames')
    parser.add_argument('names', nargs='+', help='disk filenames, or host paths with --host')
    args = parser.parse_args()
    send(args.names, host=args.host, image=args.image, progress=lambda msg: print(msg, flush=True))


if __name__ == '__main__':
    main()
