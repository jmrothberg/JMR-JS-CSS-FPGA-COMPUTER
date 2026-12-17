"""Verify the card copy and play through the native Chrome simulator."""
import sys
from pathlib import Path
from playwright.sync_api import sync_playwright

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
from tools.make_sd_image import open_volume


def check_card():
    volume = open_volume(ROOT / "build/development.img")
    for ext, source in (("HTM", "HTML"), ("ART", "ARTX"), ("JSH", "JSH")):
        assert volume.read_file("CHESS." + ext) == (ROOT / "storage" / ("CHESS." + source)).read_bytes()
    assert b"CHESS.HTM\x09HoloChess" in volume.read_file("CARD.SYS")


def check_browser(url):
    with sync_playwright() as driver:
        browser = driver.chromium.launch(channel="chrome")
        page = browser.new_page()
        page.goto(url, timeout=90000)
        page.wait_for_function("document.querySelector('#status').innerText.includes('CHESS.HTM')", timeout=90000)
        game = page.frames[-1]
        game.wait_for_function("window.state && state.board.pieces.length === 32")

        # Empty center squares must stay clear throughout a board sweep.
        start = game.evaluate("state.animationTime")
        for offset in range(0, 13200, 400):
            game.wait_for_function("t => state.animationTime >= t", arg=start + offset)
            stripe = page.locator("#screen").evaluate("""canvas => {
                const ctx = canvas.getContext('2d');
                const pixels = ctx.getImageData(176, 204, 448, 224).data;
                let consecutive = 0; // Ignore the thin grid lines.
                for (let y = 0; y < 224; y += 4) {
                    let cyan = 0;
                    for (let x = 28; x < 448; x += 56) {
                        const i = 4 * (448 * y + x);
                        if (pixels[i] < 140 && pixels[i+1] > 200 && pixels[i+2] > 220) cyan++;
                    }
                    consecutive = cyan === 8 ? consecutive + 1 : 0;
                    if (consecutive >= 3) return true;
                }
                return false;
            }""")
            assert not stripe, "Cyan stripe across all eight files"

        def click(file, rank):
            box = page.locator("#screen").bounding_box()
            x = 204 + (ord(file) - ord("a")) * 56
            y = 120 + (8 - rank) * 56
            page.mouse.click(box["x"] + box["width"] * x / 800,
                             box["y"] + box["height"] * y / 600, delay=80)

        for start, end in (("e2", "e4"), ("g1", "f3")):
            click(start[0], int(start[1]))
            game.wait_for_function("sq => state.legalTargets.some(t => t.trim() === sq)", arg=end)
            click(end[0], int(end[1]))
            game.wait_for_function("""sq => state.turn === 'light' && !state.moving &&
                state.lastMove?.side === 'dark' && state.board.pieces.some(p =>
                p.side === 'light' && !p.captured && p.file === sq.charCodeAt(0)-97 &&
                p.rank === Number(sq[1])-1)""", arg=end)
        page.keyboard.press("Escape")
        page.wait_for_function("document.querySelector('#status').innerText.includes('FINDER.HTM')")
        browser.close()


if __name__ == "__main__":
    check_card()
    check_browser(sys.argv[1] if len(sys.argv) > 1 else "http://localhost:8000/web/native.html?game=CHESS")
    print("PASS card files, HoloChess, e4, Nf3, computer replies and return to Finder")
