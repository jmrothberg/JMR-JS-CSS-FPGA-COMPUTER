"""Prepare ordinary Canvas, math and buffer calls or versioned JS for Finder Compile."""

import argparse
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from functional_model.canvas_source import extended_canvas, lower_stroke_rect
from functional_model.modern_source import DIRECTIVE, lower_source


def prepare_script(source, *, linked=False):
    """Prepare a JS block for Finder Compile, not a host-compiled .JSH."""
    if DIRECTIVE.match(source):
        return lower_source(source)
    return lower_stroke_rect(lower_source(extended_canvas(source, linked=linked)))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--resident", action="store_true", help="Target a resident-v2 Toolbox script")
    args = parser.parse_args()
    source = args.source.read_text()
    if args.source.resolve() == args.output.resolve():
        parser.error("Choose a separate output file")
    args.output.write_text(prepare_script(source, linked=args.resident) + "\n")
