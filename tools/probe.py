"""Read-only probe: find the Spatha X vendor HID interface and query profile data.

Sends only GET commands (0x0012 profile/firmware, 0x0412 settings), never writes config.
"""
import struct
import sys
import time

import hid

VID = 0x0B05
PIDS = {0x1977, 0x1979}  # wired, dongle


def xfer(dev, cmd, params=b"", timeout_ms=1000):
    pkt = struct.pack("<H", cmd) + params
    pkt = pkt.ljust(64, b"\0")
    n = dev.write(b"\x00" + pkt)  # leading 0 = no report ID
    resp = dev.read(64, timeout_ms)
    return n, bytes(resp)


def main():
    infos = [d for d in hid.enumerate(VID, 0) if d["product_id"] in PIDS]
    for d in infos:
        print(f"iface={d['interface_number']} usage_page=0x{d['usage_page']:04x} "
              f"usage=0x{d['usage']:04x} path={d['path'].decode()}")
    print()
    for d in infos:
        if d["usage_page"] != 0xFF01:
            continue
        print(f"== opening vendor iface {d['interface_number']} usage 0x{d['usage']:04x}")
        dev = hid.device()
        try:
            dev.open_path(d["path"])
        except OSError as e:
            print("  open failed:", e)
            continue
        try:
            n, r = xfer(dev, 0x0012)
            print(f"  GET_PROFILE_DATA wrote={n} resp({len(r)}B)={r[:24].hex(' ')}")
            if r:
                res = r[2:]
                print("  status code:", hex(struct.unpack('<H', r[:2])[0]))
                if len(res) > 13:
                    print(f"  profile={res[8]} dpi_preset={res[9]} "
                          f"fw_primary={res[13]}.{res[12]}.{res[11]} "
                          f"fw_secondary={res[4]}.{res[3]}.{res[2]}")
            n, r = xfer(dev, 0x0412)
            print(f"  GET_SETTINGS resp({len(r)}B)={r[:24].hex(' ')}")
        finally:
            dev.close()


if __name__ == "__main__":
    main()
