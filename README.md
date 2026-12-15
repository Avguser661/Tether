# Tether

*Formerly DroidMirror.*

A native macOS 13+ SwiftUI app that wraps [`scrcpy`](https://github.com/Genymobile/scrcpy) and `adb` in an iPhone-Mirroring-style window. It's pure SwiftUI and `Foundation.Process`, with no Electron and no web views.

## Requirements

```bash
brew install scrcpy android-platform-tools
```

On the phone, turn on **Developer options → USB debugging**.

## Build and install (no paid Apple Developer account needed)

```bash
scripts/build_app.sh --install
```

This builds a universal release binary and assembles `Tether.app`. It signs the app **ad-hoc** (`codesign --sign -`) with the entitlements in `Support/` and copies it to `/Applications`. Without `--install` the app goes to `build/Tether.app`.

### Why you don't need a paid account
- macOS only requires **notarization** for apps downloaded from the internet. Gatekeeper checks apps that carry the `com.apple.quarantine` flag, and a browser sets that flag when it downloads a file. An app you compile on your own Mac never gets the flag, so it opens normally.
- Ad-hoc signing is free and needs no certificate. Apple Silicon requires every binary to carry at least an ad-hoc signature.
- The App Sandbox is turned off, so the app can run Homebrew binaries. That's allowed for apps outside the Mac App Store.

### Sharing the .app with another Mac
When the app is copied to another Mac by AirDrop, a zip download or similar, it gets the quarantine flag. macOS then shows a message that it "can't be opened". The other person can do either of these:
- Right-click the app, choose **Open**, then click **Open**. On macOS 15+, go to **System Settings → Privacy & Security → Open Anyway** instead.
- Or run `xattr -dr com.apple.quarantine /Applications/Tether.app`

Only a paid account ($99/yr) removes this step for other people, through a Developer ID certificate and notarization.

### Using Xcode instead
Open `Package.swift` in Xcode and press ⌘R to run. A free Apple ID added under Xcode → Settings → Accounts is enough for "Sign to Run Locally". The `scripts/build_app.sh` route doesn't need Xcode at all; Command Line Tools are enough.

### Develop
```bash
swift run
```
macOS notifications only work inside a real `.app` bundle, so with `swift run` they're skipped.

## Project layout

```
Package.swift
Sources/Tether/
  App/       TetherApp (scenes, menu bar extra, AppDelegate), AppState (store)
  Models/    AndroidDevice (adb devices -l parser), MirrorOptions, SavedEndpoint, LogEntry + error hints
  Services/  ProcessRunner, BinaryLocator, ADBClient, ScrcpySession, NotificationService
  Views/     ContentView, OnboardingView, DeviceListView, MirrorControlCard,
             QuickActionsBar, WirelessConnectView, ConsoleDrawer, SettingsView, MenuBarView
Support/     Info.plist, Tether.entitlements (sandbox off)
scripts/     build_app.sh
```

## Notes
- **Liquid Glass:** on macOS 26 and later, cards, buttons and status pills use the system glass material (`glassEffect`, `.glassProminent`). On macOS 13–15 they fall back to standard materials, set up in `Views/GlassStyle.swift`.
- **Setup guide:** shown on first launch, and again from Help → Setup Guide… or Settings. It covers USB debugging, Wireless debugging, and the Local Network permission.
- **Shortcut cheat sheet:** Help → Mirror Window Shortcuts (⌘/) lists scrcpy's mirror-window shortcuts. The modifier is left ⌘ or left ⌥.
- **Updates:** checks for a newer scrcpy once a day (GitHub releases, or Homebrew as a fallback) and Android platform-tools (Homebrew). Shows a banner, and the **Update** button runs `brew upgrade`. Also in Tether → Check for Updates… and in Settings.
- **Binary detection** checks a custom path from Settings first. Then it looks in `/opt/homebrew/bin`, `/usr/local/bin`, `/opt/local/bin` and `~/Library/Android/sdk/platform-tools`, and finally in the app's `$PATH` and your login shell's `$PATH`. scrcpy is handed the `ADB` env var so it uses the same adb.
- **Polling:** `adb devices -l` runs every 2 s while idle and every 5 s while mirroring.
- **Recording:** scrcpy can't start or stop recording in the middle of a session. Toggling recording restarts the mirror with `--record ~/Movies/Tether_<timestamp>.mp4`.
- **Shutdown:** scrcpy is stopped with SIGINT so the MP4 gets finalized. If that doesn't work, SIGTERM follows, then SIGKILL. This runs on Stop, on quit (`applicationWillTerminate`), and when the app receives SIGTERM/SIGINT/SIGHUP.
- `@ViewState` is a typealias for SwiftUI's `State` property wrapper. It lets the project build with Command Line Tools alone, because the newest SDKs' `@State` macro plugin ships only with full Xcode.
- **App icon:** `scripts/make_icon.swift` draws the icon in code and writes `Support/AppIcon-1024.png` and `Support/AppIcon.icns`. The build script bundles the `.icns`. To change the colors or shapes, edit the script, run `swift scripts/make_icon.swift`, then rebuild.

## License

MIT. See [LICENSE](LICENSE). scrcpy and adb are separate programs with their own licenses (Apache 2.0); Tether only runs them.
