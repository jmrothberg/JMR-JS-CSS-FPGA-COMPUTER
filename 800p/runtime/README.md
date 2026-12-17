# A200T GUI runtimes

The A200T GUI offers the Python machine model and the Verilator RTL simulator. Both use `build/development.img`. F9 switches between them. F10 opens the processor and display monitor.

`backend.py` connects the GUI to Python. `sim_backend.py` starts the A200T simulator and verifies its source receipt. The GUI registers only these two backends.
