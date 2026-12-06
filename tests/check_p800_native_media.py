"""Run the board media acceptance scene through the portable P800 Chrome player."""
import asyncio
from pathlib import Path
import struct
import sys
import tempfile
import wave

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))

from check_media_release import EXPECTED, PIXELS, SCENE
from functional_model.jsb_format import ProgramImage, build_artx
from hardware_model.js_vm import JsHwVm
from tools.compile_js import compile_html_text, encode_html_chunk, lower_game_logic
from tools.p800_preview import make_preview


async def check(directory):
    from playwright.async_api import async_playwright

    stage = directory / "MEDIA.HTML"
    source = lower_game_logic(SCENE)
    stage.write_text(source)
    for name, channels, width, rate, samples in (
        ("CHIME", 1, 1, 1000, bytes(range(200))),
        ("STEREO", 2, 2, 8000, struct.pack("<hh", -4096, 8192) * 200),
    ):
        with wave.open(str(directory / (name + ".WAV")), "wb") as wav:
            wav.setparams((channels, width, rate, 200, "NONE", ""))
            wav.writeframes(samples)
    palette = [(0, 0, 0), (255, 255, 255), (255, 0, 0), (0, 255, 0), (0, 0, 255),
               (128, 0, 128), (191, 0, 64), (64, 0, 191)] + [(0, 0, 0)] * 248
    atlas = build_artx(palette, [(2, 2, bytes([2, 3, 4, 0]))])
    stage.with_suffix(".ARTX").write_bytes(atlas)
    model = JsHwVm(storage_root=directory)
    model.load_image(ProgramImage(encode_html_chunk(compile_html_text(source, source_path=stage))))
    assert not model.error, model.error
    assert {k: model.globals[k] for k in EXPECTED} == EXPECTED
    assert {(x,y): model.canvas.back[y*800+x] for x,y in PIXELS} == PIXELS
    preview = directory / "media.p800.html"
    preview.write_text(make_preview(stage, source, atlas))

    async with async_playwright() as pw:
        browser = await pw.chromium.launch(channel="chrome")
        try:
            page = await browser.new_page()
            await page.goto(preview.as_uri())
            await page.wait_for_function("document.querySelector('iframe')?.contentWindow.end === 42")
            game = page.frames[-1]
            result = await game.evaluate(
                "keys => Object.fromEntries(keys.map(k => [k, window[k]]))", list(EXPECTED)
            )
            assert result == EXPECTED, result
            pixels = await game.evaluate("points => points.map(([x,y]) => c._b[y*800+x])", list(PIXELS))
            assert dict(zip(PIXELS, pixels)) == PIXELS, dict(zip(PIXELS, pixels))
            times = await game.evaluate("""() => new Promise(resolve => {
                const times = [];
                function sample(t) {
                    times.push([t, performance.now(), Date.now()]);
                    if (times.length === 3) resolve(times);
                    else requestAnimationFrame(sample);
                }
                requestAnimationFrame(sample);
            })""")
            assert all(frame == perf == date for frame, perf, date in times), times
            assert times[0][0] < times[1][0] < times[2][0], times

            # Observe PCM buffers at the browser audio output after the user
            # enables sound. Play the same two board clips through the real adapter.
            await page.evaluate("""() => {
                const start = AudioBufferSourceNode.prototype.start;
                window.observedClips = [];
                AudioBufferSourceNode.prototype.start = function (...args) {
                    window.observedClips.push([this.buffer.length, this.buffer.getChannelData(0)[0]]);
                    return start.apply(this, args);
                };
            }""")
            await page.locator("#sound").click()
            await page.wait_for_function("document.querySelector('#sound').textContent === 'Sound on'")
            assert await game.evaluate("a.play() && stereoPlay()")
            assert await page.evaluate("observedClips") == [[200, -128/512], [200, 8/512]]
        finally:
            await browser.close()


if __name__ == "__main__":
    with tempfile.TemporaryDirectory() as directory:
        asyncio.run(check(Path(directory)))
    print("PASS native Chrome matched the board scene pixels, WAV controls and frame clock")
