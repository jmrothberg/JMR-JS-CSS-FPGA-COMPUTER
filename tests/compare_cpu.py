"""Compare the same JavaScript image on two separately built Verilator CPUs."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import struct
import subprocess
import sys

TARGET = Path(__file__).resolve().parents[1]


def measure(root, count):
    # A separate process keeps the model, current directory and executable
    # for one target together. SimBackend locates its server below that root.
    os.chdir(root)
    sys.path.insert(0, str(root))
    from functional_model.compiler import compile_source
    from functional_model.jsb_format import ProgramImage
    from runtime.backend import parse_status_kv
    from runtime.sim_backend import SimBackend

    src = f"var x=1; for(var i=0;i<{count};i++){{x=(x*3+i)&65535;}}"
    image = ProgramImage.from_chunk(compile_source(src), v2=True, value64=True)
    expected = 1
    for i in range(count):
        expected = (expected * 3 + i) & 65535
    sim = SimBackend()
    try:
        assert sim._use_rtl and sim.available
        sim._rpc("OPPROFCLR")
        sim._program_image = image.data
        assert sim._stream_program_image().startswith("OK")
        for _ in range(2000):
            sim._rpc("TICKN 10000")
            state = parse_status_kv(sim._rpc("VMSTAT?"))
            assert not state["fault"], state
            if state["sname"] == "S_IDLE":
                break
        else:
            raise RuntimeError(state)
        result = parse_status_kv(sim._rpc("VVARPEEK 0"))
        bits = int(str(result["v"]), 0) if isinstance(result["v"], str) else result["v"]
        assert result["valid"] and bits == int.from_bytes(struct.pack(">d", expected), "big")
        prof = parse_status_kv(sim._rpc("OPPROF?").split(" idle=")[0])
        return dict(sha256=hashlib.sha256(image.data).hexdigest(), instructions=prof["insn"],
                    busy=prof["busy"], result=expected)
    finally:
        sim.shutdown()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--baseline", type=Path, default=TARGET.parent)
    parser.add_argument("--worker", type=Path)
    parser.add_argument("--count", type=int)
    args = parser.parse_args()
    os.environ.pop("JMR_SIM_HOST", None)
    if args.worker:
        print(json.dumps(measure(args.worker.resolve(), args.count)))
        return
    runs = []
    for count in (1000, 5000):
        pair = []
        for root in (args.baseline, TARGET):
            cmd = [sys.executable, __file__, "--worker", str(root.resolve()), "--count", str(count)]
            data = json.loads(subprocess.check_output(cmd, text=True))
            print(root.name, count, data)
            pair.append(data)
        assert pair[0]["sha256"] == pair[1]["sha256"]
        assert pair[0]["instructions"] == pair[1]["instructions"]
        assert pair[1]["busy"] <= pair[0]["busy"]
        runs.append(pair)
    incremental = [runs[1][i]["busy"] - runs[0][i]["busy"] for i in range(2)]
    assert incremental[1] <= incremental[0], incremental
    print("VM busy clocks for 4,000 additional iterations (A200T, KU5P)", incremental)


if __name__ == "__main__":
    main()
