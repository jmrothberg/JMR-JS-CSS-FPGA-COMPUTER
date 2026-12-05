"""Prepare version-one JavaScript for the computer's standalone compiler."""

import argparse
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from functional_model.modern_source import DIRECTIVE, lower_source

if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    source = args.source.read_text()
    if not DIRECTIVE.match(source):
        parser.error('Begin the source with "use ku5p 1";')
    if args.source.resolve() == args.output.resolve():
        parser.error("Choose a separate output file")
    args.output.write_text(lower_source(source) + "\n")
