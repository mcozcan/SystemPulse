<p align="center">
  <img src="assets/logo.png" alt="SystemPulse — free system monitor for macOS" width="620">
</p>

<h1 align="center">SystemPulse — system monitor for macOS</h1>

<p align="center">
  <b>See your Mac's CPU, memory, GPU, temperature, network speed, battery and disk at a glance.</b><br>
  A free, lightweight, native menu bar app. One window for the full picture, and a menu bar readout you choose yourself.
</p>

<p align="center">
  <i>Mac için ücretsiz sistem monitörü: işlemci, bellek, sıcaklık, ağ hızı ve pil menü çubuğunuzda. <a href="README.tr.md">Türkçe sayfa →</a></i>
</p>

<p align="center">
  <a href="https://github.com/mcozcan/SystemPulse/releases/latest/download/SystemPulse.dmg"><img src="https://img.shields.io/badge/Download-SystemPulse.dmg-4F7BFF?style=for-the-badge&logo=apple&logoColor=white" alt="Download SystemPulse for macOS"></a>
</p>

<p align="center">
  <a href="https://github.com/mcozcan/SystemPulse/releases"><img src="https://img.shields.io/github/downloads/mcozcan/SystemPulse/total?label=downloads&color=22E3FF" alt="Total downloads"></a>
  <a href="https://github.com/mcozcan/SystemPulse/releases/latest"><img src="https://img.shields.io/github/v/release/mcozcan/SystemPulse?label=version&color=4F7BFF" alt="Latest version"></a>
  <a href="https://github.com/mcozcan/SystemPulse/stargazers"><img src="https://img.shields.io/github/stars/mcozcan/SystemPulse?color=C06BFF" alt="GitHub stars"></a>
  <img src="https://img.shields.io/badge/macOS-15%2B-0b1020?logo=apple&logoColor=white" alt="macOS 15 or later">
  <img src="https://img.shields.io/badge/Apple%20Silicon%20%2B%20Intel-universal-4F7BFF" alt="Universal: Apple Silicon and Intel">
  <img src="https://img.shields.io/badge/languages-EN%20%7C%20TR%20%7C%20DE%20%7C%20ES%20%7C%20FR-22E3FF" alt="English, Turkish, German, Spanish, French">
</p>

<p align="center">
  <a href="README.tr.md">🇹🇷 Türkçe</a> · <a href="#install">Install</a> · <a href="#how-to-use-it">How to use it</a> · <a href="#build-from-source">Build from source</a>
</p>

<p align="center">
  <img src="assets/screenshots/dashboard.png" alt="SystemPulse dashboard: CPU, memory, GPU, disk, network and top processes on macOS" width="860">
</p>

## Why SystemPulse

- **Everything in one place.** Processor load per core, memory pressure, GPU, temperatures, network and disk speed, battery health, top processes.
- **Your menu bar, your choice.** Show only the numbers you care about, in mono or in color. Values never jump around.
- **Alerts when it matters.** Get a notification when the processor, temperature, memory or disk crosses your limit.
- **Light and private.** A small native app. It reads everything locally. The only connection it makes is the update check on GitHub.
- **Free.** No account, no subscription, no ads.
- **Need more room?** Its sister app [ByteBroom](https://github.com/mcozcan/ByteBroom) finds large files, junk and duplicates on Mac, Windows and Linux.

## What it shows

| | |
| --- | --- |
| **Processor** | Total and per-core load, performance and efficiency cores, max clock speed, load average |
| **Memory** | App, wired, compressed and cached memory, plus memory pressure |
| **GPU** | Live utilization |
| **Disk** | Used and free space |
| **Network** | Download and upload speed, totals since boot |
| **Open apps** | Every running app with its icon and memory use, closed with one click |
| **Disk cleanup** | App caches, logs, old installers, Xcode data and files over 500 MB; review, then move to the Trash |
| **Startup items** | Apps that open at login and background helpers, each with an on/off switch |
| **Top processes** | The eight heaviest apps, by CPU or by memory |
| **Temperatures** | Processor, GPU, SSD and battery, in degrees (Apple Silicon) |
| **Battery** | Charge, time remaining, power draw, temperature, cycle count |
| **Disk activity** | Live read and write speed |
| **Connection** | Wi-Fi or Ethernet, local IP, signal strength, link speed |
| **Fans** | Speed in rpm, on Macs that have fans |
| **Hardware** | Model, chip, displays, storage, battery health |

<p align="center">
  <img src="assets/screenshots/details.png" alt="Battery, disk activity and connection cards" width="860">
</p>

<p align="center">
  <img src="assets/screenshots/hardware.png" alt="Hardware details" width="860">
</p>

## Your menu bar, your choice

SystemPulse lives in the menu bar and keeps running after you close the window. Pick the numbers you want to see; each one gets its own symbol.

<p align="center">
  <img src="assets/screenshots/menubar.png" alt="Menu bar readout: CPU, memory, GPU, disk, network, battery" width="640">
</p>

| Symbol | Value |
| --- | --- |
| Chip | Processor load |
| Memory module | Memory in use, as a percentage or as an amount (for example 5.7 GB) |
| Cube | GPU load |
| Drive | Free disk space |
| Arrows | Download and upload speed |
| Battery | Charge |
| Thermometer | Processor temperature |
| Fan | Fan speed |

Values keep a fixed width, so the menu bar never jumps around. Choose **Mono** (matches the menu bar), **Colorful** (one color per value) or **By load** (green, orange, red as things get busy).

## Install

### With Homebrew

```sh
brew install --cask mcozcan/tap/systempulse
```

The first launch still needs the **Open Anyway** step below (step 4), because SystemPulse is not notarized by Apple yet. After that it updates itself.

### By hand

1. [Download SystemPulse.dmg](https://github.com/mcozcan/SystemPulse/releases/latest/download/SystemPulse.dmg) (or pick a version on the [Releases](../../releases) page).
2. Open it and drag **SystemPulse** into **Applications**.
3. Open SystemPulse from Applications. The first time, macOS says it cannot verify the app, because SystemPulse is not notarized by Apple yet. Click **Done**.
4. Open **System Settings → Privacy & Security**, scroll down and click **Open Anyway** next to SystemPulse. You only do this once.

Prefer Terminal? This one line does the same as steps 3 and 4:

```sh
xattr -dr com.apple.quarantine /Applications/SystemPulse.app
```

Seeing **“Apple could not verify…”** or **“is damaged”**? See [the fix below](#apple-could-not-verify-warning).

Requires macOS 15 or later. Works on Apple Silicon and Intel Macs.

## “Apple could not verify…” warning

The first time you open SystemPulse, macOS may say:

> **“SystemPulse” Not Opened.** Apple could not verify “SystemPulse” is free of malware that may harm your Mac or compromise your privacy.

or, on some Macs, that **“SystemPulse” is damaged and can't be opened**.

This does **not** mean the app is harmful. macOS shows it for every app that is not notarized by Apple (notarization needs a paid Apple Developer account). SystemPulse is open source: you can read every line here, or build it yourself (see *Build from source*).

This also happens when you install with **Homebrew**: Homebrew marks downloaded apps the same way, and it no longer has an option to skip the check. The fix below is the same.

**Fix it once, either way:**

1. Click **Done** (not *Move to Trash*).
2. Open **System Settings → Privacy & Security**, scroll down to **Security** and click **Open Anyway** next to SystemPulse. The button shows up for about an hour after you tried to open the app.
3. Enter your password and click **Open Anyway** again.

**Or in Terminal** (also fixes the *damaged* message):

```sh
xattr -dr com.apple.quarantine "/Applications/SystemPulse.app"
```

After that the app opens normally, and updates keep working without the warning.

## How to use it

- **Open the dashboard:** launch SystemPulse, or click its menu bar item and choose **Open Window**.
- **Glance at the essentials:** click the menu bar item for a compact panel with CPU, memory, disk, network and the busiest processes.
- **Open Settings:** click the gear in the window, or the menu bar item and then **Customize**.
- **Customize the menu bar:** in Settings, switch each value on or off. Your choice is remembered.
- **Get alerts:** in Settings, turn on **Send notifications** and set your own limits for processor load, temperature and free disk space. A full-memory warning is included.
- **Start with your Mac:** in Settings, turn on **Open SystemPulse at login**.
- **Stay up to date:** SystemPulse checks for a new version at launch and every 6 hours, installs it by itself and reopens. Turn off **Install updates automatically** in Settings and an **Update** button appears at the top right of the window (and a ↓ mark in the menu bar) instead.
- **Free up space:** click **Scan** on the **Disk cleanup** card, tick what to remove and click **Clean Up**. You choose between Move to Trash and Delete Permanently.
- **Control what starts with your Mac:** click **Manage…** on the **Startup items** card. Every app that opens at login and every background helper has an on/off switch. Switching one off never uninstalls it, and you can switch it back on any time.
- **Close an app:** click **×** next to it in **Open apps** or **Top processes**, then choose **Quit** or **Force Quit**.
- **Sort processes:** use the **CPU / Memory** switch on the Top processes card.
- **Quit:** click the menu bar item and choose **Quit**. Closing the window alone keeps SystemPulse running in the menu bar.

SystemPulse follows your system language: English, Turkish, German, Spanish or French. You can also pick the language yourself in Settings.

<p align="center">
  <img src="assets/screenshots/settings.png" alt="Settings window" width="380">
</p>

## Build from source

You need the Xcode Command Line Tools (`xcode-select --install`). No Xcode project, no dependencies.

```sh
git clone https://github.com/mcozcan/SystemPulse.git
cd SystemPulse
./build.sh          # build/SystemPulse.app
./build.sh --dmg    # also build/SystemPulse-<version>.dmg
./build.sh --icon   # redraw the icon and logo from icon.swift first
```

To distribute without the first-launch warning, sign with a Developer ID and notarize the DMG:

```sh
SIGN_IDENTITY="Developer ID Application: Your Name (TEAMID)" ./build.sh --dmg
```

## Add a language

1. Copy `Resources/tr.lproj` to `Resources/<code>.lproj` (for example `it.lproj`).
2. Translate the right-hand side of each line in `Localizable.strings`.

The build picks up every `.lproj` folder automatically.

## Project layout

| Path | What it is |
| --- | --- |
| `Sources/App.swift` | Readers, model and the main views (SwiftUI and Swift Charts) |
| `Sources/Cards.swift` | Battery, disk and connection cards, settings window |
| `Sources/RunningApps.swift` | Open apps list |
| `Sources/Cleanup.swift` | Disk cleanup |
| `Sources/Startup.swift` | Startup items |
| `Sources/Sensors.swift` | Fans, disk throughput, battery and connection readers |
| `Sources/Alerts.swift` | Threshold notifications |
| `Sources/Updater.swift` | Update check and self-install from GitHub releases |
| `icon.swift` | Draws the app icon and the logo |
| `Resources/*.lproj` | Translations |
| `build.sh` | Builds the app and the DMG |
| `.github/workflows/release-dmg.yml` | Builds the DMG and attaches it to each new release |
| `assets/` | Icon, logo and screenshots |

## Privacy

SystemPulse reads everything locally from macOS and collects nothing. Its only network request asks GitHub for the latest release, at launch and every 6 hours, to check for updates. Disk cleanup and startup items work entirely on your Mac.

## More from mcozcan.com

<a href="https://github.com/mcozcan/ByteBroom"><img src="assets/bytebroom.png" alt="ByteBroom icon" width="72" align="left"></a>

**[ByteBroom](https://github.com/mcozcan/ByteBroom): free disk cleaner for Mac, Windows and Linux.** Finds the largest files and folders, caches, logs, temp files and duplicate files, and frees up space in a few clicks. Goes further than SystemPulse's disk cleanup: any folder or disk, file-type filters and a real duplicate finder.

<br clear="left">

---

<p align="center">Made by <a href="https://mcozcan.com">mcozcan.com</a></p>
