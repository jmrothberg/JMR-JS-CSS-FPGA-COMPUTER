"""Live KU5P processor state for the simulator's F10 monitor."""
import tkinter as tk
from tkinter import ttk


class ArchitectureView:
    def __init__(self, window):
        window.title("KU5P architecture monitor")
        self.state = tk.StringVar(master=window)
        panel = ttk.Frame(window, padding=18)
        panel.pack(fill="both", expand=True)
        for title, detail in (
            ("JavaScript CPU", "Value64 bytecode · 49,152 app words · 8,192 Toolbox words · 32-entry HW try/catch/throw"),
            ("Math & Heap Engines", "jmr_math64 (IEEE-754 binary64 trig/exp/log/pow/hypot) · jmr_hheap (8 TypedArrays + overflow objects/arrays)"),
            ("Drawing", "800 × 600 indexed pixels · BRAM canvas · two pixels copied per fabric clock"),
            ("Display", "UltraRAM front image → dual-clock line buffer → 40 MHz pixel output"),
            ("System memory", "64 MiB HyperRAM (16 MiB system · 16 MiB art · 32 MiB JS heap & TypedArrays)"),
        ):
            ttk.Label(panel, text=title).pack(anchor="w")
            ttk.Label(panel, text=detail, wraplength=480).pack(anchor="w", pady=(0, 12))
        ttk.Label(panel, textvariable=self.state).pack(anchor="w")

    def update(self, *, runtime, snap, **kwargs):
        fields = [runtime]
        for label, key in (("State", "sname"), ("Instruction", "ip"), ("Stack depth", "sp")):
            if key in snap:
                fields.append(f"{label}  {snap[key]}")
        self.state.set("   ·   ".join(fields))
