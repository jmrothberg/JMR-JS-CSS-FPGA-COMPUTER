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
            ("JavaScript CPU", "Value64 bytecode · 49,152 application words · 8,192 resident words"),
            ("Drawing", "800 × 600 indexed pixels · BRAM canvas · two pixels copied per fabric clock"),
            ("Display", "UltraRAM front image → dual-clock line buffer → 40 MHz pixel output"),
            ("System memory", "64 MiB HyperRAM · instruction, drawing and scanout memories reside on chip"),
        ):
            ttk.Label(panel, text=title).pack(anchor="w")
            ttk.Label(panel, text=detail, wraplength=450).pack(anchor="w", pady=(0, 12))
        ttk.Label(panel, textvariable=self.state).pack(anchor="w")

    def update(self, *, runtime, snap, **kwargs):
        fields = [runtime]
        for label, key in (("State", "sname"), ("Instruction", "ip"), ("Stack depth", "sp")):
            if key in snap:
                fields.append(f"{label}  {snap[key]}")
        self.state.set("   ·   ".join(fields))
