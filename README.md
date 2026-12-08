# Spatha

A native macOS app for the ASUS ROG Spatha X mouse, replacing Armoury Crate (Windows only) and Karabiner-Elements.

The mouse stores its bindings on-board. Each non-standard button is programmed to send a key macOS ignores (F13–F20), and Spatha, running in the menu bar, turns those into actions: keyboard shortcuts, macOS commands (Mission Control, desktops, screenshots, media), mouse back/forward, opening apps or running shell commands.

| Button | Sends |
|---|---|
| Thumb 1–6 (top row front/back, middle row, bottom row) | F13–F18 |
| Small button beside left click, front / back | F19 / F20 |

Works over the 2.4 GHz dongle (`0b05:1979`) or cable (`0b05:1977`).

## Build and install

Requires macOS 15+ and Xcode.

```sh
./make-app.sh             # build + sign build/Spatha.app
./make-app.sh --install   # also install to /Applications and relaunch
```

On first run, grant Spatha **Input Monitoring** (to read button presses) and **Accessibility** (to send shortcuts) in System Settings → Privacy & Security. Enable **Start at login** from the menu bar icon.

Settings live in `~/Library/Application Support/Spatha/` (`actions.json` maps each F-key to an action).

## Layout

- `Sources/SpathaCore`: HID input monitor (passive, never seizes the device) and the remapper that performs actions.
- `Sources/SpathaApp`: SwiftUI menu bar app: mouse diagram, action editor, diagnostics and button-check wizard.
- `Sources/SpathaCLI`: `spatha-cli listen [seconds]` prints raw button events.
- `spatha.py`: Python library for the mouse's config protocol (read state, set button bindings, save). Needs `pip install hidapi`.
  - `spatha.py dump`: print the mouse's current config as JSON.
  - `apply_fkeys.py`: program the F13–F20 bindings.
- `snapshots/`: config snapshots, including the original Windows-made config.
- `reference/libratbag/`: the libratbag ASUS driver this protocol was ported from (MIT, © 2021 Kyoken).

## Protocol notes

64-byte HID reports on the vendor interface (usage page `0xFF01`): `00` + little-endian 16-bit command + parameters.

| Command | Purpose |
|---|---|
| `0x0012` | profile and firmware info |
| `0x0312` | LED (single zone on this mouse) |
| `0x0412` | DPI presets, polling rate, debounce |
| `0x0512` | button bindings (param = group 0 or 1) |
| `0x2151` | set button: `00 00 <source> 01 <action> <type>` |
| `0x0350` | save to on-board memory |

Thumb button source codes are `0xEA`–`0xEF`; their order on the mouse is not positional (see `apply_fkeys.py`).
