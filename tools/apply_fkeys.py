"""Bind the 8 non-standard buttons to F13-F20 (one at a time, read-back verified).

No SAVE is sent. Original Windows config: ../snapshots/windows-config-profile0.json.
"""
import sys

from spatha import CMD_GET_BUTTONS, Spatha

# (physical name, ASUS source code, (group, slot), HID key, key name)
PLAN = [
    ("side1 top-front",     0xEC, (1, 2), 0x68, "F13"),
    ("side2 top-back",      0xEF, (1, 5), 0x69, "F14"),
    ("side3 middle-front",  0xEB, (1, 1), 0x6A, "F15"),
    ("side4 middle-back",   0xEE, (1, 4), 0x6B, "F16"),
    ("side5 bottom-front",  0xEA, (1, 0), 0x6C, "F17"),
    ("side6 bottom-back",   0xED, (1, 3), 0x6D, "F18"),
    ("small front (fwd)",   0xE5, (0, 4), 0x6E, "F19"),
    ("small back (back)",   0xE4, (0, 3), 0x6F, "F20"),
]


def bindings(m):
    out = {}
    for g in (0, 1):
        r = m.query(CMD_GET_BUTTONS, g)
        for i in range(8 if g == 0 else 6):
            out[(g, i)] = (r[4 + 2 * i], r[5 + 2 * i])
    return out


def fmt(b):
    return f"{b[0]:02x}/{b[1]}"


with Spatha() as m:
    for name, src, slot, key, kname in PLAN:
        prev = bindings(m)
        m.set_button(src, key, 0)
        now = bindings(m)
        changed = {k: (fmt(prev[k]), fmt(now[k])) for k in now if now[k] != prev[k]}
        ok = now[slot] == (key, 0) and set(changed) <= {slot}
        print(f"{'ok ' if ok else 'BAD'} {name:20} src {src:#04x} -> {kname}  changed {changed or '(already set)'}")
        if not ok:
            sys.exit("stopping: unexpected result (nothing further written)")
    final = bindings(m)
    print("group0:", [fmt(final[(0, i)]) for i in range(8)])
    print("group1:", [fmt(final[(1, i)]) for i in range(6)])
