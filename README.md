<div align="center">

<img src="docs/social-preview.png" alt="LanGuard — Wi-Fi off when you're wired, back on when you're not. A free, open-source macOS menu-bar app." width="760">

# LanGuard

### Wi-Fi off when you're wired. Back on when you're not.

A tiny native macOS menu-bar app that turns **Wi-Fi off the moment a wired LAN link goes up**,
and back **on when you unplug** — edge-based, wake-aware, per-interface, and **no admin rights needed** by default (the optional Connection Protection installs a root helper — see below).

```bash
brew install --cask roypadina/tap/languard
```

[![macOS](https://img.shields.io/badge/macOS-14%2B-000000?logo=apple&logoColor=white)](https://www.apple.com/macos/)
[![Universal](https://img.shields.io/badge/Apple%20Silicon%20%2B%20Intel-universal-555555?logo=apple&logoColor=white)](#requirements)
[![Swift](https://img.shields.io/badge/Swift-5-F05138?logo=swift&logoColor=white)](https://swift.org)
[![Homebrew](https://img.shields.io/badge/brew-roypadina%2Ftap-FBB040?logo=homebrew&logoColor=white)](https://github.com/roypadina/homebrew-tap)
[![Release](https://img.shields.io/github/v/release/roypadina/LanGuard?logo=github&label=release)](https://github.com/roypadina/LanGuard/releases/latest)
[![CI](https://github.com/roypadina/LanGuard/actions/workflows/ci.yml/badge.svg)](https://github.com/roypadina/LanGuard/actions/workflows/ci.yml)
[![Website](https://img.shields.io/badge/website-apps.roypadina-2F62E6)](https://apps.roypadina.synology.me/apps/languard/)
[![License: MIT](https://img.shields.io/badge/License-MIT-green.svg?logo=opensourceinitiative&logoColor=white)](LICENSE)
[![PRs Welcome](https://img.shields.io/badge/PRs-welcome-brightgreen.svg?logo=github)](CONTRIBUTING.md)
[![Stars](https://img.shields.io/github/stars/roypadina/LanGuard?style=social)](https://github.com/roypadina/LanGuard/stargazers)
[![Ko-fi](https://img.shields.io/badge/Ko--fi-support-F16061?logo=ko-fi&logoColor=white)](https://ko-fi.com/roypadina)

<br>

<img src="docs/demo.gif" alt="LanGuard in action: plugging in the LAN flips the menu-bar item to LAN and turns Wi-Fi off; a click on it opens the panel, where Switch to Wi-Fi (Safe Unplug) turns Wi-Fi on, moves traffic over and shows Safe to unplug LAN; unplugging flips the item back to Wi-Fi." width="720">

<sub><i>Plug in → <b>LAN</b>, Wi-Fi off · <b>Switch to Wi-Fi (Safe Unplug)</b> → safe to unplug, no connection drops · unplug → back to <b>Wi-Fi</b>.</i></sub>

<br>

<picture><source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/panel-dark.png"><img src="docs/screenshots/panel.png" alt="The panel under the menu-bar icon: You're on the LAN, a card for the wired adapter Desk dock with its link up, a card for Wi-Fi, which is off, Auto-Toggle Wi-Fi, Connection Protection with the Panic button, and Switch to Wi-Fi (Safe Unplug)" width="400"></picture>

</div>

---

## Table of Contents

- [Why](#why)
- [Features](#features)
- [How LanGuard compares](#how-languard-compares)
- [Install](#install)
- [Usage](#usage)
- [How it works](#how-it-works)
- [Is it safe?](#is-it-safe)
- [Privacy](#privacy)
- [FAQ](#faq)
- [Uninstall](#uninstall)
- [Reporting a bug](#reporting-a-bug)
- [Contributing](#contributing)
- [Support](#support)
- [License](#license)

## Why

macOS keeps Wi-Fi on even when you're docked over Ethernet — wasting an IP lease, adding a
second default route, sometimes sending traffic out the wrong interface, and leaving an extra
radio exposed. LanGuard switches Wi-Fi **off** the instant a wired link is active and switches
it back **on** when the cable's gone. It only acts on plug/unplug **transitions**, so if you
manually flip Wi-Fi back on while docked, it stays on until you next unplug.

## Features

| | |
|---|---|
| 🔌 **Edge-based** | Acts only on wired plug/unplug transitions — your manual Wi-Fi changes are respected. |
| 😴 **Wake-aware** | A transition that happened while asleep is detected and corrected on wake. |
| 🪟 **One panel** | Click the icon: a card per adapter with its state, Auto-Toggle, protection and Switch to Wi-Fi. Right-click or Control-click for the menu with every command. |
| 🎛️ **Per-interface** | Pick which wired adapters trigger and which Wi-Fi adapters are controlled. |
| 🧪 **Ignores virtual NICs** | Bridge / VPN / VM adapters (e.g. VMware `vmnet`) are off by default so they can't pin Wi-Fi off. |
| 🤝 **No-drop hand-over** | Plug in LAN: Wi-Fi stays on until the LAN reaches the internet and traffic has moved to it, then turns off. |
| ⌨️ **Switch to Wi-Fi** | The panel, the menu or a global shortcut (default `⌃⌥⇧⌘L`, record your own in Settings) before unplugging: Wi-Fi on, traffic moved to it with a live progress window, then — once the internet answers through it — a "safe to unplug LAN" popup (otherwise traffic stays on the LAN). Press it again while still plugged in to go back to LAN. |
| 🔔 **Notifications** | Each banner / popup can be switched on or off in Settings. |
| 🧭 **Configurable indicator** | Menu-bar shows `LAN` / `Wi-Fi` / `Off` — icon only, icon + label, or label only. |
| ⏸️ **Master switch** | Pause all automatic toggling from the panel or the menu. |
| 🚀 **Open at Login** | Off until you turn it on (Welcome or Settings). Self-healing login item — re-registers if the app moves; Settings offers a button to Login Items if macOS needs approval. |
| 🔐 **No admin by default** | Wi-Fi power via CoreWLAN, link state via SystemConfiguration, network calls only for the daily update check, one anonymous usage report a day (you can turn it off; see [Privacy](#privacy)) and a bug report or feature request when you send one. Only the optional Connection Protection installs a root helper (one admin prompt). |

> **Menu-bar indicator** (icon + label style):
>
> ![LanGuard menu-bar indicator showing "LAN" while a wired link is active](docs/screenshots/menubar.png)
>
> **Settings → Interfaces** — pick which wired adapters trigger and which Wi-Fi adapters are controlled. Click the pencil (or right-click › **Rename…**) to give an adapter your own name, used only in LanGuard:
>
> ![LanGuard Settings, Interfaces page: the sidebar, a list of wired adapters with "Link up" on the active one, a pencil next to each to rename it, and the controlled Wi-Fi adapter](docs/screenshots/settings-interfaces.png)

## How LanGuard compares

|  | **LanGuard** | BridgeChecker | ToggleWifi |
|---|:---:|:---:|:---:|
| Price | **Free** | $49 a year | Free |
| Open source | ✅ (MIT) | ❌ | ✅ |
| Per-interface selection | ✅ | ✅ | ❌ |
| Edge-based (respects manual toggle) | ✅ | — | — |
| Wake-from-sleep handling | ✅ | — | not documented |
| No admin / sudo (core feature) | ✅ | — | ❌ (needs admin) |

<sub>Comparison based on each project's public docs at time of writing; verify current details on their sites. LanGuard is signed with my own certificate, **not** notarized — see [Is it safe?](#is-it-safe).</sub>

## Install

## Requirements

macOS 14 Sonoma or later · Apple Silicon and Intel (universal binary)

### Homebrew

```bash
brew install --cask roypadina/tap/languard
```

> LanGuard is signed with my own certificate, not notarized by Apple. On first launch macOS blocks it: open **System Settings →
> Privacy & Security**, scroll down and click **Open Anyway** (right-click → Open no longer works on macOS 15+).
> Or clear the quarantine flag once:
> ```bash
> xattr -dr com.apple.quarantine "/Applications/LanGuard.app"
> ```
> See [Is it safe?](#is-it-safe) for why.

### Updating

In **Settings → About → Updates**, choose when a pop-up tells you about a new version: **When it is out**, **Once a week** or **Never**. A new version always shows in Settings and the menu. Turn off **Check for new versions every day** to stop the checks. Use **Check for Updates…** to check now. An in-app update needs no `xattr` step. Homebrew users can also run
`brew upgrade --cask languard`.

### Build from source

```bash
git clone https://github.com/roypadina/LanGuard.git
cd LanGuard
xcodebuild -workspace LanGuard.xcworkspace -scheme LanGuard -configuration Release build
cp -R ~/Library/Developer/Xcode/DerivedData/LanGuard-*/Build/Products/Release/LanGuard.app /Applications/
open /Applications/LanGuard.app
```

The app lives in the menu bar (no Dock icon, except while Settings, About or Welcome is open). On first launch a Welcome window explains it; click **Allow** on the
notification prompt if you want toggle banners.

## Usage

Click the menu-bar icon for the panel: a card per adapter with its state, the **Auto-Toggle Wi-Fi** master switch, connection protection, **Switch to Wi-Fi (Safe Unplug)** (Return) and **Settings**. The switch on a card says whether LanGuard uses that adapter, as in Settings → Interfaces; it does not turn the adapter itself on or off. Ports with nothing in them fold into one line.
Right-click or Control-click the icon, or press **⋯** in the panel, for the menu with every command.
New to LanGuard? **LanGuard Guide** in the menu (or in About and Settings → General) opens a short tour. After an update with new features, a short What's New window shows them once.

In **Settings** you can:
- choose which **wired adapters** count as triggers (real adapters on by default, virtual off),
- choose which **Wi-Fi adapters** are controlled,
- toggle each **notification** (Wi-Fi off / Wi-Fi back on banners, progress window, "safe to unplug" popup),
- record the **Switch to Wi-Fi shortcut**,
- turn on optional **connection protection** (one admin prompt installs a root helper, see below),
- pick the **menu-bar icon style** (icon / icon + label / label),
- enable **Open at Login**.

<div align="center">

<img src="docs/screenshots/settings.png" alt="LanGuard Settings, Protection page: connection protection on, this network protected, status showing the stable address on the wired link, and the Panic instructions. Other pages in the sidebar: General, Interfaces, Switching, About." width="640">

</div>

## How it works

```
wired link UP   ─▶  Wi-Fi OFF
wired link DOWN ─▶  Wi-Fi ON
(no edge)       ─▶  leave Wi-Fi alone   ← respects manual override
```

| Component | Role |
|---|---|
| `NetworkMonitor` | `SCDynamicStore` link/IP callbacks + `NSWorkspace` wake notification |
| `WiFiController` | CoreWLAN power on/off (no sudo) |
| `ToggleEngine`   | Edge state machine — dependency-injected, fully unit-tested |
| `InterfaceCatalog` | Enumerate + classify Ethernet/Wi-Fi; flag virtual adapters |
| `LoginItem` | `SMAppService` login item (self-healing) |
| `Notifier` | `UNUserNotificationCenter` banners |

See the [Wiki](https://github.com/roypadina/LanGuard/wiki) for deeper docs,
[`CHANGELOG.md`](CHANGELOG.md) for release history, and [`CLAUDE.md`](CLAUDE.md) for the
full component map.

## Connection protection & Panic

Optional (Settings → Protection, off by default). LanGuard keeps a stable address that moves
between LAN and Wi-Fi, so connections (agents, VPNs, downloads) survive plugging/unplugging the cable.
Example: docked in the office with Claude Code or Codex running, press the Switch to Wi-Fi shortcut before
a meeting, unplug once LanGuard says it's safe, and the agents keep running. Plug the dock back in and
traffic moves back to the LAN before Wi-Fi turns off, so the sessions don't drop.
Protection only applies on networks where LAN and Wi-Fi share a router. Everything it changes is one extra
address plus two routes (`0.0.0.0/1`, `128.0.0.0/1`), and copies of those two routes limited to the other
connection (so apps bound to it, e.g. Tailscale, keep working) — nothing persistent; a reboot clears it.
A root guardian checks every ~3 s and removes everything when the network looks wrong. When an update
changes the helper, the status reads "helper update needed": click Settings → Protection → **Update helper…**.
Limits: IPv4 only; needs DHCP on both LAN and Wi-Fi; don't combine with a full-tunnel VPN ("send all
traffic", e.g. OpenVPN `redirect-gateway`) — split-tunnel VPNs (Pritunl profiles with routes, Tailscale) work.
Pulling a whole dock removes its network adapter: VPN clients tied to it (e.g. Pritunl/OpenVPN) may
drop and need a manual reconnect; Claude Code, browsers and most apps carry on.
The first unplug on a new network is not protected yet: a network is learned once LAN and Wi-Fi are seen
on the same router (or tick "Protect this network").

**Panic — restore normal networking**, from easiest:
1. Click the menu-bar icon (or right-click it for the menu) → **Restore Normal Networking (Panic)**.
2. Terminal, works even if LanGuard is hung (asks for your password): `sudo /Library/PrivilegedHelperTools/languard-net panic`, or run [`Scripts/languard-panic.sh`](Scripts/languard-panic.sh) from a clone of this repo (it falls back to the one-liner below if the helper is missing). You can bind that script in Raycast as a Script Command; its header is ready.
3. Without LanGuard or its helper: run `sudo -s`, then paste:
   ```sh
   for n in 0.0.0.0/1 128.0.0.0/1; do i=$(route -n get -net $n 2>/dev/null | awk '$1=="interface:"{print $2}'); case $i in en[0-9]*) route -q -n delete -net $n;; esac; done; for i in $(ifconfig -l | tr ' ' '\n' | grep -E '^en[0-9]+$'); do p=$(ipconfig getifaddr $i); ifconfig $i | awk '/inet .* netmask 0xffffffff/{print $2}' | while read a; do [ "$a" != "$p" ] && ifconfig $i inet $a -alias; done; done; rm -f /var/run/languard-net.state; touch /var/run/languard-net.panic
   ```
4. Reboot.

Re-enable afterwards from the panel or the menu (**Re-Enable Connection Protection**).

Quitting LanGuard does **not** turn protection off (so a quit, update or relaunch doesn't cut your
connections): the guardian keeps watching and the next launch takes over. While LanGuard is quit, an
unplug can't move the address, so the guardian removes it within seconds — connections on it drop and
networking falls back to normal. To turn protection off, use the Settings switch or panic.

## Is it safe?

Fair question — it toggles your network and launches at login. Here's the honest picture:

- **Open source (MIT).** Every line is in this repo; read or build it yourself.
- **Network calls: a daily update check (downloads the release feed from github.com and sends nothing about you), one anonymous usage report a day that you can turn off (see [Privacy](#privacy)), and a bug report or feature request when you send one. No ads.** It uses local macOS
  networking APIs (CoreWLAN, SystemConfiguration). The only external tools it ever runs are
  read-only `ifconfig` (a link-state fallback) and a one-time `launchctl` to remove the legacy
  LaunchAgent — never `networksetup`, never with elevated privileges.
- **No admin by default.** The core Wi-Fi toggle never asks for your password. Only the optional connection protection installs a root helper (a shell script, so it runs on Apple Silicon and Intel alike), a LaunchDaemon guardian and a sudo rule for that helper alone. Panic and uninstall remove all of it.
- **Signed with my own certificate, _not_ notarized.** That's the one rough edge: macOS can't verify the
  developer, so the first launch is blocked until you click **Open Anyway** in System Settings → Privacy & Security
  (or clear quarantine with the `xattr` command above). Notarization needs a paid Apple Developer ID;
  it's on the roadmap. If you'd rather not trust a prebuilt binary, **build from source**.
- Each release ships a **SHA-256** for the download so you can verify it.

## Privacy

**Usage data (on by default).** Once a day LanGuard sends one anonymous report, so I can see which versions and features are used and what to fix next. The report never holds network names, addresses, adapter names, your shortcut or anything that identifies you. It holds:

- a random ID made on your Mac (not tied to you, your Mac or your Apple ID), the day, the app version and build, the macOS major version (for example 27), Apple Silicon or Intel, and your language;
- how long ago LanGuard was installed, in ranges (0, 1, 2–7, 8–30, 31–90, 91+ days);
- which of my other apps are installed on this Mac: only their names, checked against a fixed list of my apps (for example MeetAlert or PullPing);
- which settings are on: booleans, choices and count ranges (0, 1–2, 3–5, 6–10, 11+), such as auto-toggle on/off, the menu-bar icon style, whether connection protection and its helper are on, how many networks and adapters you use, how many adapters you renamed in LanGuard (never the names) and how many networks you turned protection off for ([the full list](LanGuardPackage/Sources/LanGuardFeature/FeedbackPrompt.swift), `usageSettings()`);
- how LanGuard was installed (Homebrew, downloaded into Applications, or elsewhere; found from Homebrew's folder names and links, no file is read) and Sparkle's update settings (update choice, automatic install on/off, whether you skipped a version);
- counts since the last report: launches, launches after a run that did not quit normally (a crash, force quit or power loss), Settings, the Guide and What's New opened by you, automatic Wi-Fi switches each way, Switch to Wi-Fi, safe-to-unplug, Back to LAN and Panic uses, and how the feedback and Ko-fi cards were answered.

The complete list of fields is one function: `UsageData.report` in [UsageData.swift](LanGuardPackage/Sources/LanGuardFeature/UsageData.swift). The report goes through a small relay I run on Cloudflare, which keeps a copy and forwards it to [TelemetryDeck](https://telemetrydeck.com) (EU-hosted, built for privacy). Neither stores your IP address. The first report waits at least 24 hours after you install or update to a version that has the switch.

**Turn it off:** In Welcome, in Settings → General → Usage Data, or `defaults write com.roy.languard usageDataEnabled -bool false`. Off deletes the random ID and any counts not yet sent, and nothing more is sent.

**Bug reports and feature requests** you send from the app go through the same relay and become public GitHub issues. They hold what you type, the app and Mac details shown under the checkbox (app and macOS version, Apple Silicon or Intel, auto-toggle on/off, wired link up or down and Wi-Fi on or off, connection protection state; ticked by default, untick to leave them out) and, only if you tick it and debug logging is on, the recent debug log with IPv4 addresses, MAC addresses and your user name hidden (it can still show your shortcut and adapter names like en7). Source builds (without the release relay) open GitHub in your browser instead and send nothing.

## FAQ

**Wi-Fi turned back on by itself while I was docked — bug?**
No. LanGuard is *edge-based*: it acts only at the moment you plug/unplug. If you (or another
app) turn Wi-Fi on while wired, LanGuard respects that until your next unplug/replug.

**I'm docked but Wi-Fi stayed on.**
Either you turned it on manually since plugging in (see above), or that wired adapter isn't
selected as a trigger in Settings (virtual adapters are off by default).

**Does it work with USB-C / Thunderbolt docks and USB-Ethernet adapters?**
Yes — any adapter macOS reports as an Ethernet interface. You choose which ones count.

**Why is my VPN / VM adapter ignored?**
Virtual adapters (VPN tunnels, VMware/Parallels `vmnet`, bridges) are off by default so they
can't be mistaken for a real wired link. You can opt any of them in under Settings.

**Does it need admin rights?**
Not for the core feature: Wi-Fi power goes through CoreWLAN and link state through SystemConfiguration,
both as your normal user. Only the optional connection protection installs a root helper (one admin prompt).

**macOS says it "can't verify the developer."**
It's not notarized yet — click **Open Anyway** in System Settings → Privacy & Security, or run the `xattr` command in
[Install](#install). See [Is it safe?](#is-it-safe).

## Uninstall

```bash
brew uninstall --cask languard          # if installed via Homebrew
# or just drag /Applications/LanGuard.app to the Trash

defaults delete com.roy.languard        # forget all settings (optional)
```
Also remove it under **System Settings → General → Login Items** if it's still listed.

## Reporting a bug

Hit something odd (Wi-Fi toggling when it shouldn't, etc.)? Choose **Report a Bug…** in the menu-bar menu: it becomes a GitHub issue, no GitHub account needed (see [Privacy](#privacy)). With **Settings → About → Enable debug logging** on, you can attach the recent log in the same form. Or turn on **Settings → About →
Enable debug logging**, reproduce it, then click **Reveal Logs in Finder** and attach
`~/Library/Logs/LanGuard/languard.log` to your [issue](https://github.com/roypadina/LanGuard/issues). Check it first: it can hold IP and MAC addresses.
The log stays on your Mac until you send it.

## Contributing

PRs welcome! `main` is protected — fork, branch, add tests, and open a PR. Good first issues are
[labeled here](https://github.com/roypadina/LanGuard/labels/good%20first%20issue). See
[CONTRIBUTING.md](CONTRIBUTING.md) and the [Code of Conduct](CODE_OF_CONDUCT.md).

```bash
cd LanGuardPackage && swift test   # pure logic, no hardware needed
```

## Feature requests and contributions

Have an idea for LanGuard? Choose **Request a Feature…** in the menu-bar menu, or [request a feature](https://github.com/roypadina/LanGuard/issues/new?template=feature_request.yml) and say what you're trying to do; that matters more than the exact feature. Found a bug? [Report it](https://github.com/roypadina/LanGuard/issues/new?template=bug_report.yml).

See [CONTRIBUTING.md](CONTRIBUTING.md).

Tipped on [Ko-fi](https://ko-fi.com/roypadina)? Add your Ko-fi name to the request and it goes to the front of my queue. It's a thank-you, not a purchase: no promise on what ships or when.

## More Mac apps by Roy

Free, open-source Mac menu-bar apps and terminal tools, all on one site: **[apps.roypadina.synology.me](https://apps.roypadina.synology.me/)**.

- [SmartHiddenBar](https://apps.roypadina.synology.me/apps/smarthiddenbar/) — Hide the menu bar clutter. Reach it in one click.
- [Window Organizer](https://apps.roypadina.synology.me/apps/window-organizer/) — Clear the desk in one keystroke.
- [VaultBar](https://apps.roypadina.synology.me/apps/vaultbar/) — Your encrypted vaults, one click from the menu bar.
- [MeetAlert](https://apps.roypadina.synology.me/apps/meetalert/) — Meeting alerts you can't miss: a popup that stays, a phone push that escalates.

## Support

If LanGuard keeps your Wi-Fi and wired connection from fighting each other, you can support its development — it's optional and always appreciated.

Once in a while, LanGuard asks too. A small receipt card shows up about 10 seconds after LanGuard turned Wi-Fi off because you plugged in the LAN. It only appears after more than 24 automatic switches (both directions count), and at most 3 times a year. "Ask me in 2 weeks" snoozes it, and "Nope, don't ask again" keeps it away until the next major version. If another switch starts while the card is still open, it closes and counts as a snooze. Left unanswered, it fades after 5 minutes and counts as a snooze too. It never shows while you are away, while your microphone is in use, or while Settings or the welcome window is open, and it never takes keyboard focus.

[![Support me on Ko-fi](https://ko-fi.com/img/githubbutton_sm.svg)](https://ko-fi.com/roypadina)

A ⭐ on the repo helps just as much.

## License

[MIT](LICENSE) © Roy Padina · [Support on Ko-fi ☕](https://ko-fi.com/roypadina)
