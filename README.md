<p align="center">
  <img src="Support/AppIcon-1024.png" width="160" alt="Tether app icon">
</p>

<h1 align="center">Tether</h1>

<p align="center">
  <b>Your Android phone, right on your Mac.</b><br>
  Mirror it, control it and record it in a native window, over USB or Wi-Fi.
</p>

<p align="center">
  <img src="https://img.shields.io/badge/macOS-13%2B-black?logo=apple" alt="macOS 13+">
  <img src="https://img.shields.io/badge/Swift-SwiftUI-F05138?logo=swift&logoColor=white" alt="Swift and SwiftUI">
  <img src="https://img.shields.io/badge/license-GPL--3.0-0E8F7E" alt="GPL-3.0 license">
</p>

<p align="center">
  <img src="docs/demo.gif" width="400" alt="Clicking Start Mirroring in Tether opens the Android phone in its own window on the Mac">
</p>

---

Mac users with an iPhone get iPhone Mirroring. Android users get a terminal and a list of flags to remember.

**Tether fixes that.** It wraps the excellent open-source [scrcpy](https://github.com/Genymobile/scrcpy) in a real Mac app: pick your phone, press one button, and its screen opens in a window you can click and type into. Everything runs locally between your Mac and your phone. No accounts, no cloud, nothing to install on the phone.

## What it does

| | |
|---|---|
| **One-click mirroring** | Your phone in a portrait window, the way iPhone Mirroring looks. Mouse, keyboard and audio all work. |
| **Wireless, automatically** | Switch a USB phone to Wi-Fi in one click, or pair over Wi-Fi with a code. Tether finds your phone on the network by itself, even after it restarts and changes port. |
| **Screenshots and recordings** | Grab the screen to your Desktop, or record it to `~/Movies` as MP4. |
| **Phone buttons on your Mac** | Home, Back, Recents, volume and power from the toolbar, the Mirror menu or the menu bar. |
| **Names you choose** | Rename phones ("Work Pixel", "Mum's Galaxy"). Tether remembers them, and every phone you've connected. |
| **Lives in the menu bar** | Start and stop mirroring, take screenshots and record without opening the main window. |
| **At home on macOS** | Liquid Glass on macOS 26 and later, standard materials on 13–15, plus a setup guide and a shortcut cheat sheet. |
| **Keeps itself current** | Tells you when a newer scrcpy or adb is out, and updates them through Homebrew in one click. |
| **Explains errors** | A built-in console shows what scrcpy and adb said, with a plain-English hint for common problems. |

## Get started

**1. Install the two free tools Tether uses**

```bash
brew install scrcpy android-platform-tools
```

**2. Get Tether**

**Download:** grab `Tether.zip` from the [latest release](https://github.com/Avguser661/Tether/releases/latest), unzip it and drag **Tether** into Applications. Tether isn't notarized by Apple, so the first time, **right-click it and choose Open**, then click **Open**. (On macOS 15 and later, if there's no Open button: *System Settings → Privacy & Security → Open Anyway*.)

**Or build it yourself:** no warning, and it only needs Apple's Command Line Tools: no Xcode and no paid developer account.

```bash
git clone https://github.com/Avguser661/Tether.git
cd Tether
scripts/build_app.sh --install
```

**3. Connect your phone**

On the phone, turn on **Settings → Developer options → USB debugging** (tap *Build number* seven times to unlock Developer options). Plug it in, tap **Allow** on the phone, and it shows up in Tether. The setup guide on first launch walks you through Wi-Fi too.

## Good to know

- **Local Network permission.** For Wi-Fi mirroring, macOS asks whether Tether may find devices on your network. Click **Allow**, or switch Tether on later in *System Settings → Privacy & Security → Local Network*.
- **Shortcuts in the mirror window** use left ⌘ or left ⌥ as the modifier. Press ⌘/ in Tether to see them all.
- **Why the warning on download?** Apple only skips it for apps notarized through a paid Apple Developer account. Tether is open source, so you can read every line or build it yourself instead.

<details>
<summary><b>Under the hood</b></summary>

<br>

Tether is pure SwiftUI and `Foundation.Process`: no Electron, no web views. scrcpy and adb run as separate programs.

```
Sources/Tether/
  App/       TetherApp (scenes, menus, menu bar), AppState (the store)
  Models/    Devices, mirror options, saved phones, log hints
  Services/  Process runner, tool finder, adb client, scrcpy session,
             Bonjour discovery, notifications, update checker
  Views/     Main window, device list, mirror card, Wi-Fi panel, console,
             settings, setup guide, shortcuts, menu bar
Support/     Info.plist, entitlements (sandbox off), app icon
scripts/     build_app.sh, make_icon.swift
```

- **Finding your phone:** macOS Bonjour browses for Android's Wireless debugging service, with `adb mdns services` as a backup. Known phones reconnect by themselves when their port changes.
- **Finding the tools:** a custom path from Settings first, then Homebrew's folders, the Android SDK, and your shell's `$PATH`.
- **Clean shutdown:** scrcpy is stopped with SIGINT so recordings are finalized, then SIGTERM and SIGKILL if needed. This also happens when you quit.
- **Recording** restarts the mirror with `--record`, because scrcpy can't start recording mid-session.
- **Signing:** builds are signed ad-hoc (`codesign --sign -`). Apps you build yourself carry no quarantine flag, so Gatekeeper lets them open.
- **`@ViewState`** is an alias for SwiftUI's `State`. It lets the project build with Command Line Tools alone, since the `@State` macro plugin ships only with full Xcode.
- **The icon** is drawn in code by `scripts/make_icon.swift`. Edit it, run `swift scripts/make_icon.swift`, then rebuild.
- **Developing:** `swift run` starts the app straight from source. Notifications only work in the built `.app`.

</details>

## Credits

Tether stands on [scrcpy](https://github.com/Genymobile/scrcpy) by Genymobile and Android's `adb`. Both are free and open source, and they do the heavy lifting.

*Tether was formerly called DroidMirror.*

## License

Copyright © 2026 Alwysonline. Tether is free software under the [GNU General Public License v3.0](LICENSE).

You're welcome to use, study, change and share it. If you distribute a modified version, it must stay under the GPL with its source code available.

scrcpy and adb have their own licenses (Apache 2.0); Tether only runs them.
