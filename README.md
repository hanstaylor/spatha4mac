# spatha4mac

A shamelessly vibe coded native macOS app for the ASUS ROG Spatha X that allows configuring a variety of macros to the programmable buttons, editing DPI modes and setting RGB modes. I slapped this together for personal use but figured the 7 other people in the world who own the same mouse and also use macOS may benefit from my "work". Given the mostly unsupervised nature of the codebase, I make no warranties about this working or being safe. It might break, it might explode your computer, it might even do a kickflip. But hey, it does the job for me and it might do the job for you.

I will update the codebase as I see fit, mostly driven by what I want out of my mouse.

The mouse stores its bindings on-board. Each non-standard button is programmed to send a key macOS ignores (F13–F20), and spatha4mac, running in the menu bar, turns those into actions: keyboard shortcuts, macOS commands (Mission Control, desktops, screenshots, media), mouse back/forward, hold to side-scroll, a gesture button (hold and swipe to switch desktops or open Mission Control), opening apps or running shell commands. It also sets the mouse's DPI stages, polling rate, button response, angle snapping and lighting.

| Button | Sends |
|---|---|
| Thumb 1–6 (top row front/back, middle row, bottom row) | F13–F18 |
| Small button beside left click, front / back | F19 / F20 |

Works over the 2.4 GHz dongle (`0b05:1979`) or cable (`0b05:1977`).

> **Use at your own risk.** spatha4mac writes settings to the mouse's on-board memory using a reverse-engineered protocol. It has been tested on one Spatha X (firmware 17.145.41 / 1.0.34).

## Known issues

- While spatha4mac is running, F13–F20 are hidden from all apps, not just when the mouse sends them. If your keyboard has real F13–F19 keys (e.g. Apple's full-size keyboards), they won't reach apps.

## Install

Download the latest `spatha4mac-<version>.zip` from [Releases](https://github.com/hanstaylor/spatha4mac/releases), unzip it and move `spatha4mac.app` to Applications. Requires macOS 15 or later; runs on Apple silicon and Intel.

On first run:

1. Grant spatha4mac **Input Monitoring** (to read button presses) and **Accessibility** (to send shortcuts) in System Settings → Privacy & Security, then quit and reopen it.
2. Click **Set up buttons** when the app offers it. This makes the eight extra buttons send F13–F20 and saves that to the mouse (it replaces whatever they did before, e.g. from Armoury Crate). It only needs doing once per mouse.
3. Enable **Start at login** from the menu bar icon.

Settings live in `~/Library/Application Support/spatha4mac/` (`actions.json` maps each F-key to an action).

## Build from source

Requires macOS 15+ and Xcode (or the Xcode Command Line Tools).

```sh
./make-app.sh             # build + sign build/spatha4mac.app
./make-app.sh --install   # also install to /Applications and relaunch
```

`make-app.sh` signs with the certificate named in `IDENTITY` (see `security find-identity -v -p codesigning`), and falls back to ad-hoc signing if it isn't in your keychain:

```sh
IDENTITY="Apple Development: Your Name (TEAMID)" ./make-app.sh --install
```

With ad-hoc signing macOS may ask for the permissions again after a rebuild.

`./make-app.sh --dist` makes a release build (universal, Developer ID signed, notarized) in `dist/`. Button setup is also available from the command line: `swift run spatha-cli setup`.

## Layout

- `Sources/SpathaCore`: HID input monitor (passive, never seizes the device), the remapper that performs actions, the config protocol (`SpathaConfig`) and the icon artwork (`SpathaArt`).
- `Sources/SpathaApp`: SwiftUI menu bar app: mouse diagram, action editor, DPI and lighting pages, diagnostics.
- `Sources/SpathaCLI`: `spatha-cli listen | read | set-dpi | set-led | raw | save | setup | render-icon`.
- `icon/`: app icon; `icon/make-icns.sh` regenerates it.
- `tools/`: Python tools from bring-up (need `pip install hidapi`):
  - `spatha.py dump`: print the mouse's current config as JSON.
  - `apply_fkeys.py`: program the F13–F20 bindings (the app's **Set up buttons** does the same).
  - `probe.py`, `write_test.py`: read-only probe and the first write test.
- `snapshots/`: config snapshots, including the original Windows-made config.
- `reference/libratbag/`: the libratbag ASUS driver this protocol was ported from (MIT, © 2021 Kyoken; libratbag's licence in `COPYING`).

## Protocol notes

64-byte HID reports on the vendor interface (usage page `0xFF01`): `00` + little-endian 16-bit command + parameters. A reply of `AA FF` means the request was rejected (or the mouse is asleep).

| Command | Purpose |
|---|---|
| `0x0012` | profile and firmware info |
| `0x0312` | get LED: param = zone (0 logo, 1 wheel, 2 thumb buttons) |
| `0x0412` | DPI presets, polling rate, debounce |
| `0x0512` | button bindings (param = group 0 or 1) |
| `0x2151` | set button: `00 00 <source> 01 <action> <type>` |
| `0x2851` | set LED: `<zone> 00 <mode> <brightness 0-100> <r> <g> <b> 00 <direction> 00 <speed>`; zone 3 = all (rainbow only works on all) |
| `0x3151` | set setting: `<field> 00 <lo> <hi>`; field 0–3 DPI stage ((dpi−50)/50), 4 polling, 5 debounce, 6 angle snapping |
| `0x0350` | save to on-board memory |

Thumb button source codes are `0xEA`–`0xEF`; their order on the mouse is not positional (see `tools/apply_fkeys.py`).

## Licence

MIT, see [LICENSE](LICENSE). The mouse protocol is ported from libratbag's ASUS driver (MIT); see [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md). Not affiliated with or endorsed by ASUS. ROG and Spatha are trademarks of ASUSTeK Computer Inc.
