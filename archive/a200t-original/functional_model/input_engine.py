"""INPUT — keyboard FIFO, joystick state, and independent mouse reports.

The same joystick bitfield is used on PYTHON, FPGA-SIM and BOARD.
Bits: 0=UP 1=DOWN 2=LEFT 3=RIGHT 4=FIRE1 5=FIRE2

NEW (HTML games): generic key-state engine — PS/2 scancode → JS keyCode →
per-key down table + edge event queue. Tether KEYBITS OR into the same table
as debug only; HTML keydown/keyup handlers decide bindings (no hardcoded WASD).
"""

from __future__ import annotations

from collections import deque
from typing import Deque, Dict, List, Optional, Tuple

# Digital joystick / gamepad bitfield (matches RTL joy_regs).
JOY_UP = 1 << 0
JOY_DOWN = 1 << 1
JOY_LEFT = 1 << 2
JOY_RIGHT = 1 << 3
JOY_FIRE1 = 1 << 4
JOY_FIRE2 = 1 << 5

# Keyboard play bits (arrow keys + space) — OR'd into the same surface games read.
KEY_LEFT = JOY_LEFT
KEY_RIGHT = JOY_RIGHT
KEY_UP = JOY_UP
KEY_DOWN = JOY_DOWN
KEY_FIRE = JOY_FIRE1

# NEW: PS/2 Set-2 make codes → JS keyCode (subset for games + letters)
# Break = F0 + make; extended = E0 + make (arrows).
_PS2_MAKE_TO_KEYCODE: Dict[int, Tuple[int, str]] = {
    # arrows (E0 prefix stripped by caller)
    0x75: (38, "ArrowUp"),
    0x72: (40, "ArrowDown"),
    0x6B: (37, "ArrowLeft"),
    0x74: (39, "ArrowRight"),
    0x29: (32, " "),  # space
    # WASD / letters (HTML titles bind these themselves)
    0x1C: (65, "a"),
    0x1B: (83, "s"),
    0x23: (68, "d"),
    0x1D: (87, "w"),
    0x15: (81, "q"),
    0x24: (69, "e"),
    0x2D: (82, "r"),
    0x2C: (84, "t"),
    0x35: (89, "y"),
    0x3C: (85, "u"),
    0x43: (73, "i"),
    0x44: (79, "o"),
    0x4D: (80, "p"),
    0x1A: (90, "z"),
    0x22: (88, "x"),
    0x21: (67, "c"),
    0x2A: (86, "v"),
    0x32: (66, "b"),
    0x31: (78, "n"),
    0x3A: (77, "m"),
    0x5A: (13, "Enter"),
    0x76: (27, "Escape"),
}

# NEW: joy/KEYBITS mask → (keyCode, key) for tether debug OR
_PLAY_BIT_TO_KEY: List[Tuple[int, int, str]] = [
    (KEY_LEFT, 37, "ArrowLeft"),
    (KEY_UP, 38, "ArrowUp"),
    (KEY_RIGHT, 39, "ArrowRight"),
    (KEY_DOWN, 40, "ArrowDown"),
    (KEY_FIRE, 32, " "),
]


class InputEngine:
    def __init__(self, fifo_depth: int = 64) -> None:
        self._keys: Deque[str] = deque(maxlen=fifo_depth)
        self.joy: int = 0  # mouse / Pmod stick
        self.key_bits: int = 0  # arrow / space held state (tether debug)
        # analog-joy: raw Pmod stick axes (rtl/phys/jmr_i2c_joy.sv analog_x/
        # analog_y, 0..255 rest ~128) + 5 discrete buttons (bit0=A bit1=B
        # bit2=C bit3=D bit4=click). Separate from the digital joy bitfield
        # above — extra axes a title can poll, not a mouse.
        self.analog_x: int = 128
        self.analog_y: int = 128
        self.joy_buttons: int = 0
        self.escape_pending: bool = False
        # NEW: key-state engine
        self._down: Dict[int, bool] = {}  # keyCode → pressed
        self._events: Deque[Tuple[str, int, str]] = deque(maxlen=64)  # (type, keyCode, key)
        self._ps2_ext = False
        self._ps2_break = False
        self._prev_play = 0  # last play_bits for tether edge OR
        self.mouse_x, self.mouse_y = 320, 240
        self.mouse_buttons = 0
        self.mouse_present = False
        self.mouse_overflow = False
        self._mouse_edges = deque()
        self._mouse_delivered = 0
        self._mouse_dx = self._mouse_dy = 0

    def mouse_report(self, dx: int, dy: int, buttons: int, present: bool = True) -> None:
        """Relative screen coordinates, +Y down; buttons L=1 R=2 M=4."""
        dx, dy = (int(dx), int(dy)) if present else (0, 0)
        buttons = int(buttons) & 7 if present else 0
        self.mouse_x = max(0, min(639, self.mouse_x + dx))
        self.mouse_y = max(0, min(479, self.mouse_y + dy))
        self._mouse_dx += dx
        self._mouse_dy += dy
        self.mouse_present = bool(present)
        if buttons != self.mouse_buttons:
            if len(self._mouse_edges) == 64:
                self.mouse_overflow = True
            else:
                self._mouse_edges.append((self.mouse_x, self.mouse_y, buttons))
        self.mouse_buttons = buttons

    def drain_mouse_events(self) -> list[dict]:
        """Button transitions in order, then one coalesced movement per frame."""
        out = []
        def event(kind, x, y, buttons, button=0, dx=0, dy=0):
            return dict(type=kind, clientX=x, clientY=y, movementX=dx,
                        movementY=dy, button=button, buttons=buttons)
        while self._mouse_edges:
            x, y, buttons = self._mouse_edges.popleft()
            changed = self._mouse_delivered ^ buttons
            for mask, button in ((1, 0), (2, 2), (4, 1)):
                if changed & mask:
                    down = bool(buttons & mask)
                    out.append(event("mousedown" if down else "mouseup", x, y, buttons, button))
                    if not down and mask == 1:
                        out.append(event("click", x, y, buttons))
            self._mouse_delivered = buttons
        if self.mouse_present and (self._mouse_dx or self._mouse_dy):
            out.append(event("mousemove", self.mouse_x, self.mouse_y, self.mouse_buttons,
                             dx=self._mouse_dx, dy=self._mouse_dy))
        self._mouse_dx = self._mouse_dy = 0
        return out

    def push_key(self, ch: str) -> None:
        if ch == "\x1b":
            self.escape_pending = True
            return
        if len(ch) == 1:
            self._keys.append(ch)

    def pop_key(self) -> Optional[str]:
        if not self._keys:
            return None
        return self._keys.popleft()

    def set_joy(self, bits: int) -> None:
        self.joy = int(bits) & 0x3F

    def set_analog(self, x: int, y: int, buttons: int) -> None:
        """GUI/tether/FPGA-SIM debug feed for the Pmod stick's raw axes."""
        self.analog_x = int(x) & 0xFF
        self.analog_y = int(y) & 0xFF
        self.joy_buttons = int(buttons) & 0x1F

    def set_key_bits(self, bits: int) -> None:
        """Tether/GUI KEYBITS — OR into key-state as debug mirror of arrows+space."""
        self.key_bits = int(bits) & 0x3F
        self._sync_play_bits_to_keys()

    def play_bits(self) -> int:
        """Combined stick + keyboard for games (arrows + fire)."""
        return (self.joy | self.key_bits) & 0x3F

    def clear_escape(self) -> None:
        self.escape_pending = False

    # --- NEW: key-state engine --------------------------------------------

    def push_ps2_byte(self, byte: int) -> None:
        """Feed one PS/2 Set-2 byte; updates down table + event queue."""
        b = int(byte) & 0xFF
        if b == 0xE0:
            self._ps2_ext = True
            return
        if b == 0xF0:
            self._ps2_break = True
            return
        make = b
        ext, brk = self._ps2_ext, self._ps2_break
        self._ps2_ext = False
        self._ps2_break = False
        info = _PS2_MAKE_TO_KEYCODE.get(make)
        if info is None:
            return
        key_code, key = info
        # Arrows are E0+make on a spec keyboard. Some PS/2 / PIC24 HID
        # translators drop E0, so accept 6B/75/74/72 with or without it
        # (same as rtl/phys/ps2_decode.sv kmap).
        _ = ext
        self._set_key(key_code, key, pressed=not brk)

    def _set_key(self, key_code: int, key: str, pressed: bool) -> None:
        was = bool(self._down.get(key_code))
        if pressed == was:
            return
        self._down[key_code] = pressed
        self._events.append(("keydown" if pressed else "keyup", key_code, key))

    def _sync_play_bits_to_keys(self) -> None:
        """OR tether KEYBITS into key-state (debug); edges → event queue."""
        bits = self.play_bits()
        prev = self._prev_play
        self._prev_play = bits
        for mask, code, key in _PLAY_BIT_TO_KEY:
            down = bool(bits & mask)
            was = bool(prev & mask)
            if down and not was:
                self._set_key(code, key, True)
            elif was and not down:
                self._set_key(code, key, False)

    def key_down(self, key_code: int) -> bool:
        return bool(self._down.get(int(key_code)))

    def key_event(self, key_code: int, key: str, pressed: bool) -> None:
        """NEW: GUI/host raw keyboard → key-state engine (the HTML decides
        bindings; this is the honest path for Enter/letters, not KEYBITS)."""
        self._set_key(int(key_code), str(key), bool(pressed))

    def drain_key_events(self) -> List[Tuple[str, int, str]]:
        """Pop queued keydown/keyup events (type, keyCode, key)."""
        out: List[Tuple[str, int, str]] = []
        while self._events:
            out.append(self._events.popleft())
        return out

    def discard_queued_keys(self) -> None:
        """Drop prompt/LIST KEYBITS so they cannot start a game on first rAF."""
        self._events.clear()
        self._prev_play = self.play_bits()
        self.discard_mouse_events()

    def discard_mouse_events(self) -> None:
        """RUN/BREAK flushes pending input, preserving the pointer position."""
        self._mouse_edges.clear()
        self._mouse_dx = self._mouse_dy = 0
        self._mouse_delivered = 0
        self.mouse_overflow = False
