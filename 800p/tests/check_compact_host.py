"""Check the host compiler and optional Agent_learning fixture without a board."""
import json
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest
from zipfile import ZipFile

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))

from functional_model.modern_source import lower_source
from functional_model.toolbox_rom import unpack_rom
from tools.p800_preview import compile_game, loop_sheet_indices
from tools.toolbox_linker import prefix_bytes


class CompactHostChecks(unittest.TestCase):
    def test_sprite_loop_bounds(self):
        loop = 'for (var i=0;i<3;i+=1) { img.src="jmr:spr:"+i; }'
        self.assertEqual(loop_sheet_indices(loop), {0, 1, 2})
        self.assertEqual(loop_sheet_indices(loop.replace("i+=1", "i++")), {0, 1, 2})
        for other in (loop.replace("i<3", "i<n"), loop.replace("img.src", "i++;img.src"),
                      loop.replace("+i;", "+j;")):
            self.assertFalse(loop_sheet_indices(other))

    @unittest.skipUnless(shutil.which("node"), "Node is needed for JavaScript semantics")
    def test_capture_order_and_pending_exception(self):
        source = '''"use ku5p 1";
        var count=0, x=4;
        function inc(){count++;return count;}
        function pair(a,b){return a*10+b;}
        function stop(){throw 12;}
        function calc(){var local;local=pair(x,++x);return pair(local,inc());}
        var result=calc();
        try{pair(stop(),inc());}catch(e){result+=e;}finally{result+=1;}
        '''
        for program in (source, lower_source(source)):
            result = subprocess.check_output(["node", "-"], text=True,
                                             input=program + "\nconsole.log(result,count,x);")
            self.assertEqual(result.strip(), "464 1 5")

    def test_host_matches_pinned_game_package(self):
        folder = ROOT.parent / "Agent_learning/games/p800/source/holochess"
        if not (folder / "HoloChess-KU5P.zip").is_file():
            self.skipTest("Install Agent_learning alongside this repository for the package check")
        source = folder / "CHESS.html"
        sheets = [item["file"] for item in json.loads(source.with_suffix(".p800-atlas.json").read_text())]
        with ZipFile(folder / "HoloChess-KU5P.zip") as package, tempfile.TemporaryDirectory() as tmp:
            self.assertEqual(package.read("CHESS.HTM"), source.read_bytes())
            _, art, _, image, report = compile_game(source, Path(tmp) / "CHESS.HTML", sheets)
            self.assertFalse(report["errors"])
            self.assertEqual(image.code_bram_overflow, 0)
            self.assertEqual(prefix_bytes(image), unpack_rom((ROOT / "storage/TOOLBOX.ROM").read_bytes()))
            self.assertTrue(art == package.read("CHESS.ART"), "Artwork differs from package")
            self.assertTrue(image.data == package.read("CHESS.JSH"), "Program differs from package")


if __name__ == "__main__":
    unittest.main()
