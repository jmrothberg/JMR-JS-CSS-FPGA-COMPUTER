"""Confirm the overlay tracks live input while native JS has yet to yield."""
from check_vm import SimBackend, ProgramImage, compile_source, parse_status_kv
from hardware_model.js_vm import value_unpack_number

SOURCE = """
var stage=0, downs=0, ups=0, first=0, second=0, lastX=0, lastY=0;
addEventListener("mousedown",function(e){
    downs++;
    if(downs===1)first=e.clientX*1000+e.clientY;
    else second=e.clientX*1000+e.clientY;
});
addEventListener("mouseup",function(e){ups++;});
addEventListener("mousemove",function(e){lastX=e.clientX; lastY=e.clientY;});
var frames=0,movesAtFrame=0;
function draw(){frames++;movesAtFrame=lastX;requestAnimationFrame(draw);}
stage=1;
for(var i=0;i<300;i++){}
stage=2;
requestAnimationFrame(draw);
"""


def main():
    image = ProgramImage.from_chunk(compile_source(SOURCE), v2=True, value64=True)
    sim = SimBackend()

    def number(name):
        peek = parse_status_kv(sim._rpc(f"VVARPEEK {image.var_names.index(name)}"))
        return value_unpack_number(int(peek["v"], 16))

    def mouse(x, y, buttons=0):
        reply = sim._rpc(f"MOUSE {x} {y} {buttons}")
        assert reply == "OK", (x, y, buttons, reply)
        # The arrow bitmap starts one pixel above and left of its hot spot.
        overlay = sim._rpc("OVERLAY?").split()
        assert overlay[1:3] == [str(x - 1), str(y - 1)], (x, y, overlay[:3])

    try:
        assert sim._use_rtl and sim.available
        sim._program_image = image.data
        assert sim._stream_program_image().startswith("OK")
        for _ in range(1000):
            sim._rpc("TICKN 500")
            if number("stage") == 1:
                break
        else:
            raise AssertionError(sim._rpc("VMSTAT?"))
        for x in range(321, 429):
            mouse(x, 240 + 2 * (x - 320))
        for y in (456, 344):
            mouse(428, y, 1)
            mouse(428, y)
        for offset in range(1, 181):
            mouse(428 + offset, 344 + offset)
        assert number("stage") == 1 and number("downs") == 0
        for _ in range(8):
            sim._rpc("FRAME 1000000")
            assert not parse_status_kv(sim._rpc("VMSTAT?"))["fault"]
            if number("lastY") == 524:
                break
        result = [number(k) for k in ("stage","downs","ups","first","second","lastX","lastY")]
        assert result == [2, 2, 2, 428456, 428344, 608, 524], result
        print("PASS RTL cursor during native JS execution and ordered mouse listeners after yield")

        # Changing a button on every movement forces each position into
        # the FIFO even with motion coalescing. An animation callback must
        # run partway through the backlog. Keep the two edges of each pair.
        previous = number("frames")
        for n in range(12):
            mouse(200 + n, 540, 1 - (n % 2))
        seen = []
        for _ in range(12):
            sim._rpc("FRAME 1000000")
            assert not parse_status_kv(sim._rpc("VMSTAT?"))["fault"]
            current = number("frames")
            if current != previous:
                seen.append(number("movesAtFrame"))
                previous = current
            if seen and seen[-1] == 211:
                break
        assert seen == [207, 211], seen
        assert number("downs") == number("ups") == 8
        print("PASS animation advances during a mouse backlog and every press/release is delivered")
    finally:
        sim.shutdown()


if __name__ == "__main__":
    main()
