"""Clocks per instruction by opcode on FPGA-SIM, for a few real programs.

Boots the card to Finder and profiles: Finder idle, Space Invaders (INVF),
Donkey Kong (CBDNKF) and MacPaint drawing with the mouse. Each run is a few
dozen frames. Counts are VM clocks (core clocks / 3), idle frame waits
excluded (OPPROFCLR / OPPROF? in sim/sim_main.cpp).

    make sim && python3 sim/cpi_profile.py [out.json]

JMR_SIM_BUILD=<dir under sim/> picks another simulator build (A/B).
Uses a private copy of the corresponding system disk.
"""
import json
import os
import shutil
import sys
from pathlib import Path

PORT = Path(__file__).resolve().parent.parent
ROOT = Path(os.environ.get("CPI_SOURCE", PORT)).resolve()
WORK = PORT / "build" / ("profile_card_" + ROOT.name + "_" + os.environ.get("JMR_SIM_BUILD", "sim_build_synth"))
FINDER, APP = 9, 6
FRAMES = int(os.environ.get("CPI_FRAMES", "40"))
OPS = {1: "LOAD_CONST", 2: "LOAD_VAR", 3: "STORE_VAR", 4: "ADD", 5: "SUB", 6: "MUL",
       7: "DIV", 8: "LT", 9: "GT", 10: "EQ", 11: "JUMP", 12: "JIF", 13: "CALL",
       14: "RETURN", 15: "POP", 16: "DUP", 17: "NEG", 18: "NOT", 19: "MAKE_ARR",
       20: "ARR_GET", 21: "ARR_SET", 22: "LET_VAR", 23: "MOD", 24: "CALL_USER",
       25: "RET_VAL", 26: "MAKE_OBJ", 27: "GET_PROP", 28: "SET_PROP", 29: "NEW_OBJ",
       30: "CALL_METH", 31: "BIT_OR", 32: "BIT_AND", 33: "MAKE_FN", 34: "CALL_VAL"}

shutil.rmtree(WORK, ignore_errors=True)
WORK.mkdir(parents=True)
card = (ROOT / "build/development.img") if ROOT == PORT else (ROOT / "card.img")
shutil.copyfile(card, WORK / "card.img")
os.environ["JMR_CARD_IMG"] = str(WORK / "card.img")
os.environ.pop("JMR_SIM_HOST", None)
sys.path.insert(0, str(ROOT))
from runtime.sim_backend import SimBackend  # noqa: E402

sim = SimBackend()
rpc = sim._rpc


from finder_driver import FinderDriver

desktop = FinderDriver(sim)


def profile(label, step):
    rpc("OPPROFCLR")
    rpc("STATEHIST?")
    for i in range(FRAMES):
        step(i)
    reply = rpc("OPPROF?")
    hist = rpc("STATEHIST?").split(" | ")
    names = {}
    try:
        from runtime.vm_state_names import VM_STATE_NAMES as _N  # noqa: E402
        names = dict(enumerate(_N))
    except Exception:
        pass
    sh = sorted(((int(c), int(s)) for s, c in (t.split(":") for t in hist[0].split()[1:])), reverse=True)
    print("  parent states (VM clocks): " + " ".join(
        f"{names.get(s, s)}={c // 3}" for c, s in sh[:10]), flush=True)
    eh = sorted(((int(c), int(s)) for s, c in (t.split(":") for t in hist[1].split()[1:])), reverse=True)
    print("  exec sub-states: " + " ".join(f"{names.get(s, s)}={c // 3}" for c, s in eh[:6]), flush=True)
    head, _, sub = reply.partition(" |")
    kv = dict(p.split("=") for p in head.split()[1:4])
    ops = {}
    for tok in head.split()[4:]:
        op, n, clk = (int(v) for v in tok.split(":"))
        ops[OPS.get(op, str(op))] = (n, clk)
    subs = {}
    for tok in sub.split():
        key, n, clk = tok.split(":")
        subs[key] = (int(n), int(clk))
    insn, busy = int(kv["insn"]), int(kv["busy"])
    print(f"\n== {label}: {insn} instructions, {busy} busy VM clocks, "
          f"CPI {busy / max(insn, 1):.2f}, idle {kv['idle']}", flush=True)
    for name, (n, clk) in sorted(ops.items(), key=lambda t: -t[1][1])[:16]:
        print(f"  {name:10s} n={n:8d} {100 * n / max(insn, 1):5.1f}%  clk={clk:9d} "
              f"{100 * clk / max(busy, 1):5.1f}%  cpi={clk / max(n, 1):6.2f}")
    for key, (n, clk) in sorted(subs.items(), key=lambda t: -t[1][1])[:14]:
        op, arg = key.split(".")
        print(f"    {OPS.get(int(op), op)}#{arg} n={n} clk={clk} cpi={clk / max(n, 1):.1f}")
    return {"insn": insn, "busy": busy, "idle": int(kv["idle"]), "ops": ops, "subs": subs}


results = {}
try:
    rpc("TICKN 100")
    rpc("KEY 20")
    desktop.wait_for(FINDER)
    desktop.settle(4)
    results["finder_idle"] = profile("Finder idle", lambda i: desktop.settle(1))
    # Finder with the mouse moving over the desktop (pointer tracking).
    results["finder_mouse"] = profile(
        "Finder mouse move", lambda i: (rpc(f"MOUSE {100 + 8 * i} {200 + 3 * i} 0"), desktop.settle(1)))

    for game in ("INVF.HTM", "CBDNKF.HTM"):
        desktop.open_icon(game)
        running = 0
        for _ in range(1500):
            rpc("TICKN 1000")
            rpc("FRAME 2000000")
            if desktop.role() != FINDER and desktop.vm().get("sname") not in ("S_IDLE", "S_DONE"):
                running += 1
                if running >= 5:
                    break
            else:
                running = 0
        else:
            raise AssertionError((game, "did not start", rpc("WINDOW?")))
        desktop.settle(30)
        desktop.tap(13, 13)
        desktop.tap(32, 32)
        desktop.settle(10)

        def play(i):
            code = (37, 39, 32)[(i // 8) % 3]
            rpc(f"KEYEVT {code} 1 0")
            desktop.settle(1)
            rpc(f"KEYEVT {code} 0 0")
        results[game] = profile(game, play)
        rpc("KEY 1b")
        desktop.wait_for(FINDER)
        desktop.settle(4)

    desktop.open_icon("MACPAINT.HTM")
    desktop.wait_for(APP)
    desktop.settle(10)
    rpc("MOUSE 200 150 0")
    desktop.settle(2)

    def draw(i):
        x = 200 + 4 * (i % 30)
        y = 150 + 2 * (i % 30) + (i // 30) * 10
        rpc(f"MOUSE {x} {y} 1")
        desktop.settle(1)
    results["macpaint_draw"] = profile("MacPaint drawing", draw)
    rpc("MOUSE 320 240 0")
    desktop.settle(2)
    print("CPI_PROFILE_DONE")
finally:
    sim.shutdown()
    if len(sys.argv) > 1:
        Path(sys.argv[1]).write_text(json.dumps(results, indent=1))
