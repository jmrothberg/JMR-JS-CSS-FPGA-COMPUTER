"""Read both FAT images without making changes. Preserve every KU5P file."""
import argparse
from pathlib import Path
import sys

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
from tools.make_sd_image import open_volume


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("original", type=Path, nargs="?",
                        default=ROOT.parent / "build/development.img")
    args = parser.parse_args()
    original = open_volume(args.original)
    current = open_volume(ROOT / "build/development.img")
    names = {n for n, _ in original.list_root_info()}
    if {n for n, _ in current.list_root_info()} != names:
        raise SystemExit("Card file lists differ")
    programs = [n for n in names if n.endswith(".JSH")]
    if not programs:
        raise SystemExit("No compiled programs on source image")
    for n in sorted(names):
        a, b = original.read_file(n), current.read_file(n)
        if a != b:
            raise SystemExit(f"Payload changed for {n}")
    print(f"PASS {len(programs)} unchanged JSH files, {len(names)} identical source payloads in total")



if __name__ == "__main__":
    main()
