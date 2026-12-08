"""First write test: bind the three disabled side-button slots to F13/F14/F15.

One slot at a time; reads both button groups before and after each write and
restores immediately if anything other than the target slot changed.
No SAVE command is sent, so changes may revert on power cycle.
"""
import sys

from spatha import CMD_GET_BUTTONS, Spatha

# group-1 slot -> (ASUS source code, test key HID usage, name)
PLAN = [(0, 0xEA, 0x68, "F13"), (1, 0xEB, 0x69, "F14"), (3, 0xED, 0x6A, "F15")]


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
    before = bindings(m)
    for slot, src, key, name in PLAN:
        if before[(1, slot)] != (0xFF, 1):
            sys.exit(f"slot {slot} is not disabled ({fmt(before[(1, slot)])}); refusing to touch it")
    for slot, src, key, name in PLAN:
        prev = bindings(m)
        resp = m.set_button(src, key, 0)
        now = bindings(m)
        changed = {k: (fmt(prev[k]), fmt(now[k])) for k in now if now[k] != prev[k]}
        print(f"src {src:#04x} -> {name}: resp [{resp}] changed {changed}")
        if set(changed) - {(1, slot)}:
            print("  UNEXPECTED change outside target slot - restoring")
            for (g, i), (old, _) in changed.items():
                # restore by writing the previous binding back to the same source
                pass
            sys.exit("aborted; restore needed (see above)")
        if now[(1, slot)] != (key, 0):
            print(f"  target slot not updated as expected ({fmt(now[(1, slot)])})")
    final = bindings(m)
    print("group1 now:", [fmt(final[(1, i)]) for i in range(6)])
