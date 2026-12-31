# Changelog

All notable changes to LanGuard are documented here.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [1.9.0] - 2026-12-31

### Added
- Choose when a pop-up tells you about a new version: when it is out, once a week or never. The menu and Settings always show it, with the changes of every version you missed.
- Move update pop-ups or ask to be reminded later.

## [1.8.1] - 2026-12-30

### Added
- Added a switch for anonymous usage data to the Welcome window.

### Fixed
- A bug report or feature request you have typed but not sent is back when you open the window again after a quit, an update or a crash. It is kept only on this Mac.

## [1.8.0] - 2026-12-27

### Added
- **A panel on the menu bar icon:** how your Mac is connected, a card for each wired and Wi-Fi adapter with its state and the switch from Settings > Interfaces, Auto-Toggle Wi-Fi, connection protection with Restore Normal Networking (Panic), Switch to Wi-Fi (Safe Unplug) and Settings. Return presses Switch to Wi-Fi or Back to LAN.

### Changed
- **A click on the icon now opens the panel.** The menu, with every command as before, opens with a right-click or Control-click on the icon, or from the panel's ⋯.
- **A new look** in light and dark for Settings, Welcome, About, the switch progress window and the "Safe to unplug" alert. Settings has its pages in a sidebar, with the same settings and defaults.
- Apart from the Wi-Fi fix below, how LanGuard switches and protects your network did not change.

### Fixed
- Wi-Fi now comes back on when you switch off the adapter that was keeping it off, or flip a switch just as you pull the cable. Before, it stayed off, and pulling the cable did not turn it back on.
- Settings could crash while reading adapter links.
- Recording a new shortcut stops when you leave the Switching page or the Settings window, and the old shortcut stays.
- The Guide and What's New windows use the app's own colours again, and the example text in the feedback form's title field is light again.

## [1.7.1] - 2026-12-25

### Fixed
- Maintenance release: small internal fixes, nothing changes in how you use the app.

## [1.7.0] - 2026-12-22

### Added
- Rename adapters inside LanGuard: click the pencil next to an adapter in Settings > Interfaces (or right-click > Rename…). The name is used only in LanGuard, in Settings and the Wi-Fi off banner; your adapter's name in System Settings > Network stays as it is. Reset to macOS Name brings the old name back. Thanks @smarrocco ([#43](https://github.com/roypadina/LanGuard/discussions/43)).

### Changed
- The daily usage report says how many adapters you renamed in LanGuard (a count range, never the names).
- Usage data (when on) also says how the app was installed (Homebrew or download), Sparkle's update settings, launches and whether the last run quit normally, how often Settings, the Guide and What's New are opened, and how many networks you turned protection off for. README › Privacy lists every field.

### Fixed
- Settings > Interfaces reads adapter names from your current network Location only, so a name from another Location no longer shows up.

## [1.6.1] - 2026-12-18

### Fixed

- The bug report's title hint no longer shows another app's example.
- An adapter whose name already ends in its interface id no longer shows it twice in Settings (e.g. "Ethernet Adapter (en2) (en2)").

### Changed
- Settings > Interfaces shows the names you gave your adapters in System Settings > Network, next to the hardware name and interface id (e.g. "Anker 1GB Ethernet Adapter (Ethernet Adapter, en2)"), so they are easy to match up. The Wi-Fi off banner uses that name too. Thanks @smarrocco ([#43](https://github.com/roypadina/LanGuard/discussions/43)).
- The daily usage report also says which of my other apps are installed on the same Mac (app names from a fixed list, nothing else), so I can see which apps are used together.

## [1.6.0] - 2026-12-11

### Added
- **Report a Bug…** and **Request a Feature…** in the menu: write it in the app and it becomes a GitHub issue, no GitHub account needed. You choose whether to include the app and Mac details (versions, auto-toggle, link and Wi-Fi state, protection state) and, with debug logging on, the recent log (IPv4 addresses, MAC addresses and your user name are hidden).
- Now and then, after a dock settles, a small card asks whether anything is broken or missing. "Don't Ask Again" stops it for good.
- Anonymous usage data, sent once a day (app and macOS version, which settings are on, counts such as automatic switches). Turn it off in Settings → General → Usage Data. Details in the README.

### Changed
- After you send a bug report, the Ko-fi card waits until the next version or 30 days.
- Tipped on Ko-fi? Add your Ko-fi name to a feature request and it goes to the front of the queue.

## [1.5.1] - 2026-12-10

### Changed
- What's New after updates is always on; the Settings switch is gone.

### Fixed
- After the Guide or What's New opens by itself, the support card stays away for a day, also across a relaunch.

## [1.5.0] - 2026-12-08

### Added
- The LanGuard Guide: a short paged tour of the menu, how Wi-Fi follows your cable, Interfaces, Switch to Wi-Fi, connection protection, Panic and Settings. It opens once on a fresh install, after the Welcome window; open it any time from LanGuard Guide in the menu-bar menu, About or Settings › General. Skip closes it on any page.
- What's New after updates: when an update brings new features, a short What's New window shows them, once. A launch at login opens nothing; the menu-bar menu marks "What's New in LanGuard" as New until you open it. Turn it off in Settings › General › Show What's New after updates.

### Changed
- The Ko-fi card stays away while the Guide or What's New is open, and for up to a day after either opened by itself.
- The Ko-fi card's receipt says since when it counts ("1,234 switches since 30 Nov.").
- The Ko-fi card waits until you are settled: never while you type, hold a mouse button or have a menu open.
- An open Ko-fi card closes as "Ask me in 2 weeks" when your Mac sleeps or locks, when the update window opens, after 2 minutes without input, when a call starts, when you use Restore Normal Networking (Panic), or when protection pauses because the internet stopped working. It no longer waits for you to come back.

## [1.4.3] - 2026-11-24

### Fixed
- Sleeping again within a few seconds of waking no longer causes a spurious Wi-Fi toggle and banner after the next wake. (#35, thanks @amaury-d)
- If macOS refuses to turn Wi-Fi off after you plug in the LAN, LanGuard no longer says it did: no "Wi-Fi off" banner, and the menu shows "Couldn't turn Wi-Fi off". (#36, thanks @amaury-d)
- If Wi-Fi can't be turned back on after you unplug the LAN, a "Couldn't turn Wi-Fi on" banner tells you, instead of a "Wi-Fi on" banner.

## [1.4.2] - 2026-11-15

### Fixed
- No longer takes focus back from another app you clicked into right after opening a window.

## [1.4.1] - 2026-11-15

### Fixed
- On macOS 14 and later, Settings, About and the Welcome window opened from the menu bar come to the front and stay there, instead of opening behind the app you were using.
- Check for Updates… brings the update window to the front.

## [1.4.0] - 2026-11-14

### Added
- Ko-fi support card: about 10 seconds after LanGuard turned Wi-Fi off because you plugged in the LAN, a small receipt card may ask for a tip. It waits until 7 days after you install or update to this version, and until LanGuard has made more than 24 automatic switches (both directions count; switches you start yourself, like Switch to Wi-Fi or Back to LAN, are not counted). It asks at most 3 times a year, and never while you are away, while your microphone is in use, while a switch is running or while Settings or the welcome window is open. "Ask me in 2 weeks" snoozes it. "Nope, don't ask again" keeps it quiet until the next major version, and for at least 90 days. A card still open when the next switch starts, or when you open Settings, closes and counts as a snooze.
- An unanswered support card fades after 5 minutes in front of you (time away doesn't count) and counts as a snooze.
- The card never takes keyboard focus, and the same three choices are in the menu for keyboard and VoiceOver users. Hold ⌥ in the menu for "Show Support Prompt Now" to preview it (macOS 15 or later).

## [1.3.2] - 2026-11-04

### Added
- **Check for Updates…** (or **Install Update X.Y.Z…** once one is found) in the menu-bar menu.

## [1.3.1] - 2026-11-04

### Changed
- The default Switch to Wi-Fi shortcut is now ⌃⌥⇧⌘L (was ⌃⌥⌘L, the same as VaultBar's default panic-lock shortcut, so only one of the two apps got it). If you never recorded your own shortcut, use ⌃⌥⇧⌘L from now on, or record another one in Settings › Switching. A shortcut you recorded yourself stays as it is.

## [1.3.0] - 2026-11-04

### Added
- Updates from inside the app. LanGuard checks for a new version once a day and asks before installing it; tick "Automatically download and install updates" in that prompt to skip the question next time. The check downloads the release feed from github.com and sends nothing about you. Check by hand with **Check for Updates…** in the About window or Settings › About. Updates are signed, and installing one this way needs no `xattr` step.

## [1.2.1] - 2026-10-30

### Fixed
- Connection protection: after a brief wired-link drop (for example a dock or cable blip of a fraction of a second), apps that use Apple's networking stack (URLSession / Network.framework) could time out for hours on hosts they were talking to at that moment, while Terminal tools still worked. LanGuard now re-applies the stable address and its routes once the link is back (also after a link change on another adapter on the same router, and once when LanGuard starts while protection is already on). On a docked Mac whose Ethernet drops during sleep this also happens once after each wake: a pause of about 2 seconds.
- Workaround for older versions: switch Connection Protection off and on in Settings › Protection.

## [1.2.0] - 2026-10-30

### Added
- A welcome window on first launch (and once after this update): what LanGuard does, where the icon is, what to do if it is hidden, and an Open at Login switch. Re-open it from Settings › About › **Welcome Guide…**.
- Opening LanGuard again from Applications, Finder or Raycast now opens Settings, so a hidden menu-bar icon no longer locks you out.
- If "Restore Normal Networking (Panic)" fails, an alert shows the Terminal command to run, with a Copy Command button.
- VoiceOver: the menu-bar icon reads "LanGuard, LAN", "LanGuard, Wi-Fi" or "LanGuard, paused"; interface rows say "Link up" / "Link down" (wired) or "On" / "Off" (Wi-Fi) instead of only a coloured dot; the Switch to Wi-Fi progress is announced.

### Changed
- Settings opens in a window with toolbar tabs, sized to each pane, with a title that follows the pane, and it reopens on the last pane. Settings, About and Welcome show LanGuard in the Dock and the menu bar while they are open.
- **Open at Login** is now an opt-in: a first launch no longer turns it on, and switching it off stays off. LanGuard no longer shows alerts at launch about its login item; if macOS needs your approval, Settings › General shows an **Allow in Login Items…** button.
- Menu items are Title Case (Restore Normal Networking (Panic), Re-Enable Connection Protection, Switch to Wi-Fi (Safe Unplug), Auto-Toggle Wi-Fi). Settings labels say what they do ("Banner when Wi-Fi turns off", "Progress window while switching", "“Safe to unplug” alert").
- The Panic steps in Settings are separate, selectable lines, and an empty interface list says what to do. The Switch to Wi-Fi progress window has that title and larger instruction text.

### Fixed
- Settings rows no longer lose keyboard focus (or the VoiceOver cursor) every 2 seconds.
- Turning off **Start at login** was undone at the next launch.
- The "Used by another app" shortcut warning is readable in light mode.

## [1.1.11] - 2026-10-25

### Changed
- Releases are now signed with a stable identity, so permissions survive future updates. After this one update you may need to re-allow Local Network access once.

## [1.1.10] - 2026-10-24

### Fixed
- Connection protection: the guardian is now one long-running process that checks every 3 s, instead of a LaunchDaemon that macOS started and stopped every 3 s. On macOS 27, that constant start/stop, with System Settings left open on Login Items, could crash `launchd` and kernel-panic the Mac.

### Changed
- When the installed helper is older than the app, the protection status says "helper update needed". Click Settings › Protection › **Update helper…** (admin password once) to switch to the new guardian.

## [1.1.9] - 2026-10-23

### Added
- About: request a feature / contribute. Two buttons open the feature-request form and CONTRIBUTING.md; Ko-fi supporters' requests go to the front of the queue.

## [1.1.8] - 2026-10-23

### Changed
- Panic: the repo now ships `Scripts/languard-panic.sh` and the app text, notification and README point to a copy-pasteable Terminal command instead of a Raycast script that was not in the repo (Raycast is optional).

## [1.1.7] - 2026-10-23

### Changed
- Universal build: now runs on Intel Macs as well as Apple Silicon (the root helper is a shell script, so it is universal too).
- README: "no admin" now says what it means (none by default; the optional Connection Protection installs a root helper), Open Anyway first-launch steps for macOS 15+, Requirements block, Settings screenshot.
- Public repo hygiene: SECURITY/Code of Conduct point to GitHub private vulnerability reporting.

## [1.1.6] - 2026-10-12

### Fixed
- 1.1.5: moving traffic between LAN and Wi-Fi while both were connected failed its own check and briefly
  switched protection off (popup "Protection is off on this network"), which could drop connections.

## [1.1.5] - 2026-10-12

### Fixed
- After Switch to Wi-Fi, while the LAN was still plugged in, websites stopped loading ("server IP address
  could not be found") until the LAN was unplugged. Apps that stick to the wired connection — Tailscale,
  which answers all DNS when "Use Tailscale DNS" is on — couldn't reach anything. They now keep a route
  through their own connection.

## [1.1.4] - 2026-10-11

### Fixed
- After Switch to Wi-Fi the internet could stop working through the stable address while the router still
  answered; the safety guardian didn't notice. The guardian now also checks the internet through the stable
  address (and removes protection within about 20 s if only it is cut off), and Switch to Wi-Fi checks the
  internet through it before saying "Safe to unplug" — otherwise traffic stays on the LAN.
- Internet checks gave up only after 75 s on a dead connection (macOS `nc -w` is not a connect timeout).

## [1.1.3] - 2026-10-10

### Added
- **Back to LAN:** changed your mind after Switch to Wi-Fi? Press the shortcut again (or menu › Back to
  LAN) while still plugged in — traffic moves back to the LAN, then Wi-Fi turns off as usual. Before,
  traffic stayed on Wi-Fi until the LAN was unplugged and plugged back in.

### Fixed
- Unplugging the dock without Switch to Wi-Fi first could race the safety guardian against the address
  move: the guardian removed protection at the same moment LanGuard moved it, which could drop
  connections. A vanished adapter is now handled like any other link loss (the app moves the address
  first), and the helper runs one action at a time.

## [1.1.2] - 2026-10-07

### Changed
- Quitting, updating or relaunching LanGuard keeps connection protection (and your connections); the
  guardian keeps it safe meanwhile and the next launch takes over. Turn it off with the Settings
  switch or panic.

### Fixed
- After a relaunch, addresses LanGuard itself used before were wrongly treated as taken.

## [1.1.1] - 2026-10-07

### Fixed
- Settings › Interfaces listed the first adapter repeatedly instead of every adapter.
- Switching tab caption described the old "wait for the LAN to go quiet" behaviour.

## [1.1.0] - 2026-10-07

### Added
- **Connection protection** (optional, Settings › Protection): traffic uses a stable address that moves
  between LAN and Wi-Fi, so running connections (e.g. AI agents, downloads) survive plugging or
  unplugging the LAN or a dock. Root helper + guardian installed with one admin prompt; the guardian
  removes everything within seconds if the network looks wrong. IPv4, DHCP networks where LAN and
  Wi-Fi share a router.
- **Panic**: "Restore normal networking" (top of the menu), a Raycast-friendly script, and a terminal
  one-liner in the README.
- **Switch to Wi-Fi** before unplugging: menu item + global shortcut (default ⌃⌥⌘L, recordable in
  Settings), live progress window, "Safe to unplug LAN" popup.
- Per-notification switches: Wi-Fi-off banner, Wi-Fi-back-on banner, progress window, popup.

### Changed
- Plugging in the LAN now waits until it reaches the internet before turning Wi-Fi off; a LAN without
  internet never cuts Wi-Fi.
- Settings is split into tabs (General, Interfaces, Switching, Protection, About).

## [1.0.4] - 2026-10-03

### Changed
- About is now a custom window (nothing clipped); Settings shows a compact About row; Settings captions no longer truncate.

## [1.0.3] - 2026-10-03

### Added
- About section in Settings, "About LanGuard" and "Support on Ko-fi" menu items.

## [1.0.2] - 2026-09-22

### Added
- App icon (blue shield with a plug emblem). The app previously shipped without one.

## [1.0.1] - 2026-06-09

### Fixed
- **Spurious toggle notifications on sleep/wake.** A docked Mac drops its wired Ethernet
  link on sleep and regains it on wake (especially USB/Thunderbolt dock NICs); each
  transition looked like a real unplug→replug, so Wi-Fi was toggled and a banner fired on
  every sleep/wake cycle while stationary. `NetworkMonitor` now ignores link changes while
  asleep, waits for the network to settle after wake before evaluating once, and debounces
  callback bursts / brief flaps. `setWiFiPower` is also idempotent — it only toggles
  interfaces whose power actually differs and only notifies when something really changed.

### Added
- **Opt-in debug logging** (Settings → Debug). Writes timestamped events to
  `~/Library/Logs/LanGuard/languard.log` (off by default, rotates at ~1 MB), with
  **Reveal Logs in Finder** / **Clear Logs** buttons — so an issue can be captured and sent.

## [1.0.0] - 2026-06-05

### Added
- **Edge-based Wi-Fi toggling** — turns Wi-Fi off when a wired LAN link goes up and back on
  when it goes down, acting only on plug/unplug transitions so manual changes are respected.
- **Wake-aware** state reconciliation — a transition that happened during sleep is corrected on wake.
- **Per-interface configuration** — choose which wired adapters trigger and which Wi-Fi
  adapters are controlled; new real adapters are auto-included.
- **Virtual-adapter handling** — bridge / VPN / VM adapters (e.g. VMware `vmnet`) are listed
  but off by default (opt-in), so they can't pin Wi-Fi off.
- **Optional notifications** when Wi-Fi is toggled.
- **Configurable menu-bar indicator** — `LAN` / `Wi-Fi` / `Off`, as icon, icon + label, or label.
- **Master pause switch** to disable all automatic toggling.
- **Start at login** via a self-healing `SMAppService` login item that re-registers if the app moves.
- **Homebrew cask** install: `brew install --cask roypadina/tap/languard`.

### Notes
- macOS 14 (Sonoma) or later.
- Ad-hoc signed, not notarized — first launch requires right-click → Open (or clearing quarantine).

[Unreleased]: https://github.com/roypadina/LanGuard/compare/v1.0.1...HEAD
[1.0.1]: https://github.com/roypadina/LanGuard/compare/v1.0.0...v1.0.1
[1.0.0]: https://github.com/roypadina/LanGuard/releases/tag/v1.0.0
