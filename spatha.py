"""ROG Spatha X config library (macOS, via hidapi).

Protocol ported from libratbag's ASUS driver (MIT, (C) 2021 Kyoken).
Read-only for now: every function here sends GET commands only.
"""
import json
import struct
import sys

import hid

VID = 0x0B05
PIDS = {0x1977: "wired", 0x1979: "dongle"}
VENDOR_USAGE_PAGE = 0xFF01

CMD_GET_PROFILE = 0x0012
CMD_GET_LED = 0x0312
CMD_GET_SETTINGS = 0x0412
CMD_GET_BUTTONS = 0x0512
CMD_SET_BUTTON = 0x2151
CMD_SAVE = 0x0350
STATUS_ERROR = 0xAAFF

POLLING_RATES = [125, 250, 500, 1000]
DEBOUNCE_MS = [4, 8, 12, 16, 20, 24, 28, 32]
LED_MODES = {0: "static", 1: "breathing", 2: "color cycle", 3: "rainbow wave",
             4: "reactive", 5: "custom", 6: "battery"}

# Spatha X: binding slot i holds the binding for physical button BUTTON_CODES[i]
BUTTON_CODES = [0xF0, 0xF1, 0xF2, 0xE4, 0xE5, 0xE6, 0xE8, 0xE9,
                0xEA, 0xEB, 0xEC, 0xED, 0xEE, 0xEF]
BUTTON_NAMES = {
    0xF0: "left", 0xF1: "right", 0xF2: "middle", 0xE4: "back (left side)",
    0xE5: "forward (left side)", 0xE6: "DPI", 0xE8: "wheel up", 0xE9: "wheel down",
    0xEA: "side A", 0xEB: "side B", 0xEC: "side C", 0xED: "side D",
    0xEE: "side E", 0xEF: "side F",
}
# action codes when type == 1 (mouse button / special)
ACTION_NAMES = {
    0xF0: "left click", 0xF1: "right click", 0xF2: "middle click",
    0xE4: "back", 0xE5: "forward", 0xE1: "back (right side)", 0xE2: "forward (right side)",
    0xE6: "DPI cycle", 0xE7: "DPI target", 0xE8: "wheel up", 0xE9: "wheel down",
    0xFF: "disabled",
}


def hid_key_name(code):
    """ASUS keyboard codes are USB HID usage IDs."""
    if 0x04 <= code <= 0x1D:
        return "key " + chr(ord("A") + code - 4)
    if 0x1E <= code <= 0x26:
        return f"key {code - 0x1D}"
    if code == 0x27:
        return "key 0"
    if 0x3A <= code <= 0x45:
        return f"key F{code - 0x39}"
    names = {0x28: "Enter", 0x29: "Esc", 0x2A: "Backspace", 0x2B: "Tab", 0x2C: "Space",
             0x4A: "Home", 0x4B: "PageUp", 0x4C: "Delete", 0x4E: "PageDown",
             0x4F: "Right", 0x50: "Left", 0x51: "Down", 0x52: "Up"}
    return "key " + names.get(code, f"0x{code:02x}")


class SpathaError(Exception):
    pass


class Spatha:
    def __init__(self):
        self.dev = None
        self.transport = None

    def open(self):
        for d in hid.enumerate(VID, 0):
            if d["product_id"] in PIDS and d["usage_page"] == VENDOR_USAGE_PAGE:
                dev = hid.device()
                dev.open_path(d["path"])
                self.dev = dev
                self.transport = PIDS[d["product_id"]]
                return self
        raise SpathaError("Spatha X vendor interface not found (is the mouse/dongle connected?)")

    def close(self):
        if self.dev:
            self.dev.close()
            self.dev = None

    def __enter__(self):
        return self.open()

    def __exit__(self, *a):
        self.close()

    def query(self, cmd, *params):
        pkt = (struct.pack("<H", cmd) + bytes(params)).ljust(64, b"\0")
        self.dev.write(b"\x00" + pkt)
        resp = bytes(self.dev.read(64, 1500))
        if len(resp) < 64:
            raise SpathaError(f"short/no response to {cmd:#06x} ({len(resp)} bytes) - mouse asleep?")
        if struct.unpack("<H", resp[:2])[0] == STATUS_ERROR:
            raise SpathaError(f"mouse returned error status for {cmd:#06x} (asleep or invalid state)")
        return resp

    # ---- reads -----------------------------------------------------------
    def get_profile(self):
        r = self.query(CMD_GET_PROFILE)[2:]
        return {
            "profile": r[8],  # 0-based
            "dpi_preset": r[9] - 1 if r[9] else None,  # 0-based
            "firmware_primary": f"{r[13]}.{r[12]}.{r[11]}",
            "firmware_secondary": f"{r[4]}.{r[3]}.{r[2]}",
        }

    def get_settings(self):
        r = self.query(CMD_GET_SETTINGS, 0)
        dpi_raw = struct.unpack_from("<4H", r, 4)
        rate, resp, snap = struct.unpack_from("<3H", r, 12)
        return {
            "dpi": [v * 50 + 50 for v in dpi_raw],
            "polling_hz": POLLING_RATES[rate],
            "debounce_ms": DEBOUNCE_MS[resp],
            "angle_snapping": bool(snap),
            "raw": r[:20].hex(" "),
        }

    def get_buttons(self):
        r = self.query(CMD_GET_BUTTONS, 0)
        out = []
        for i, src in enumerate(BUTTON_CODES[:8]):
            action, typ = r[4 + 2 * i], r[5 + 2 * i]
            if action == 0xFF:
                desc = "disabled"
            elif typ == 0:
                desc = hid_key_name(action)
            else:
                desc = ACTION_NAMES.get(action, f"button code 0x{action:02x}")
            out.append({"button": BUTTON_NAMES[src], "code": f"{src:02x}",
                        "action": f"{action:02x}", "type": typ, "desc": desc})
        return out

    def get_extra_buttons_raw(self):
        """Group 1 bindings. Physical button mapping not yet established."""
        r = self.query(CMD_GET_BUTTONS, 1)
        return [{"slot": i, "action": f"{r[4 + 2 * i]:02x}", "type": r[5 + 2 * i]}
                for i in range(6)]

    def get_leds(self):
        """Single-zone 'LED v2' layout observed on this mouse (index param is ignored)."""
        r = self.query(CMD_GET_LED, 0)
        return {"mode": LED_MODES.get(r[4], f"unknown({r[4]})"),
                "brightness_pct": r[5],
                "rgb": f"#{r[6]:02x}{r[7]:02x}{r[8]:02x}",
                "raw": r[:16].hex(" ")}

    # ---- writes ----------------------------------------------------------
    def set_button(self, src_code, action, action_type):
        """Bind physical button `src_code` (ASUS code, e.g. 0xEA) to `action`.
        action_type 0 = keyboard key (HID usage), 1 = mouse button/special. 0xFF/1 = disabled.
        Not persisted until save() is called."""
        r = self.query(CMD_SET_BUTTON, 0, 0, src_code, 1, action, action_type)
        return r[:8].hex(" ")

    def save(self):
        return self.query(CMD_SAVE)[:8].hex(" ")

    def dump(self):
        return {"transport": self.transport, "profile": self.get_profile(),
                "settings": self.get_settings(), "buttons": self.get_buttons(),
                "extra_buttons_raw": self.get_extra_buttons_raw(),
                "led": self.get_leds()}


def main():
    cmd = sys.argv[1] if len(sys.argv) > 1 else "dump"
    with Spatha() as m:
        if cmd == "dump":
            print(json.dumps(m.dump(), indent=2))
        else:
            sys.exit(f"unknown command {cmd!r} (try: dump)")


if __name__ == "__main__":
    main()
