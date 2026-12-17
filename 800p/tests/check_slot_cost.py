"""Measure added VM clock holds in the Verilated A200T core.

Use a fixed line latency to isolate slot traffic. The 16-bit legacy port
remains behavioral. Results exclude physical timing and display contention.
"""
from pathlib import Path
import os
import sys

sys.path.insert(0,str(Path(__file__).resolve().parents[1]))
from functional_model.compiler import compile_source
from functional_model.jsb_format import ProgramImage
from runtime.sim_backend import SimBackend
from runtime.backend import parse_status_kv


def measure(name, source, expected):
    image = ProgramImage.from_chunk(compile_source(source), v2=True, value64=True)
    sim = SimBackend()
    try:
        assert sim._use_rtl and sim.available
        sim._program_image = image.data
        assert sim._stream_program_image().startswith("OK")
        for _ in range(200):
            sim._rpc("TICKN 250")
            status = parse_status_kv(sim._rpc("VMSTAT?"))
            assert not status["fault"], status
            if status["sname"] == "S_IDLE":
                break
        else:
            raise AssertionError(status)
        slot = image.var_names.index("answer")
        bits = int(sim._rpc(f"VVARPEEK {slot}").split("v=0x")[1],16)
        import struct
        assert struct.unpack(">d",bits.to_bytes(8,"big"))[0] == expected, hex(bits)
        counts = parse_status_kv(sim._rpc("CACHESTAT?"))
        active, edges = int(counts["active"]), int(counts["edges"])
        assert edges > 0
        print(f"{name}   {active} active clocks   {edges} VM edges   {counts['bursts']} line transfers   "
              f"{100*(active/(2*edges)-1):.2f}% extra clocks vs uninterrupted divide-by-two",flush=True)
    finally:
        sim.shutdown()


if __name__ == "__main__":
    os.environ.pop("JMR_SIM_HOST",None)
    os.environ.setdefault("JMR_DMA_LATENCY","200")
    print("Added wait per DMA transfer",os.environ["JMR_DMA_LATENCY"],flush=True)
    measure("small working set", """
        var player={x:2,y:3}; var v=[1,2,3,4]; var answer=0;
        for(var i=0;i<2048;i++) {answer+=player.x*v[i&3]+player.y;}
    """,16384)
    measure("streaming", """
        var a=Array(1024); var answer=0;
        for(var i=0;i<1024;i++) {a[i]=i;}
        for(var j=0;j<1024;j++) {answer+=a[j];}
    """,523776)
    measure("five active rows", """
        var a=Array(1024);var b=Array(1024);var c=Array(1024);
        var d=Array(1024);var e=Array(1024);var answer=0;
        for(var i=0;i<1024;i++) {a[i]=i;b[i]=i;c[i]=i;d[i]=i;e[i]=i;}
        for(var j=0;j<1024;j++) {answer+=a[j]+b[j]+c[j]+d[j]+e[j];}
    """,2618880)
