# LanGuard

macOS menu-bar app. Turns Wi-Fi **off** when a wired LAN link goes up, **on** when it
goes down. Replaces the old shell `com.roy.wifitoggle` LaunchAgent (the app removes it
on first launch).

## Layout
- `LanGuard/` — app target (`LanGuardApp.swift`): an empty `Settings` scene (+ the app menu's commands); `AppDelegate` starts `StatusItemController` and `AppModel`, shows the first-launch `WelcomeWindow` (`didShowWelcome`; skipped under `LANGUARD_TEST=1`, set by the UI test) and opens Settings on reopen (Finder/Raycast).
- `LanGuardPackage/Sources/LanGuardFeature/` — all logic (modular, unit-tested):
  - `InterfaceCatalog` — enumerate + classify Ethernet/Wi-Fi via SystemConfiguration. `isVirtual(bsdName:displayName:)` flags bridge/VPN/VM/tunnel adapters (pure, tested). `serviceNames()` reads the user's service names (System Settings > Network); `names(_:)` (pure, tested) picks the macOS row text: user name + hardware name + BSD name, a trailing " (enN)" in the hardware name dropped. A LanGuard-only name (`NetInterface.customName`, from `AppSettings.interfaceLabels`, keyed by BSD name; Settings > Interfaces pencil / right-click Rename…) wins over both in `name`/`label`; macOS's own service name is never changed.
  - `NetworkMonitor` — `SCDynamicStore` callbacks (link/IPv4) + `NSWorkspace` sleep/wake; per-interface link reads (SC `kSCPropNetLinkActive`, ifconfig fallback). **Flap guard:** ignores link changes while asleep (`willSleepNotification` → `suspended`), waits a settle interval after `didWakeNotification` before evaluating once (sleeping again cancels a pending settle), and debounces callback bursts/brief flaps (1.5s). Stops a docked Mac's Ethernet dropping on sleep + returning on wake from looking like a real unplug→replug.
  - `WiFiController` — CoreWLAN `setPower` / `powerOn` (no sudo, no shell). `setPower` returns false if any interface failed (logged); callers announce a change (banner, status) only on success.
  - `Notifier` — `UNUserNotificationCenter` wrapper; banners on Wi-Fi toggle (needs OS permission, requested on launch).
  - `Log` — opt-in file logger. When `debugLoggingEnabled` (Settings → About, Debug group) is on, appends timestamped events to `~/Library/Logs/LanGuard/languard.log` (rotates at ~1MB, one backup). `Log.write` is a no-op while off. `revealInFinder()` / `clear()` back the Settings buttons. Instrumented across start / evaluate / edges / setWiFiPower / sleep-wake so users can capture + send a log.
  - `MenuIcon` — `MenuState` (lan/wifi/paused, pure mapping) + `MenuIconStyle` (icon / icon+label / label). `StatusItemController.draw` puts them on the button.
  - `ToggleEngine` — **edge-based** decision logic, dependencies injected → testable.
  - `Handover` — make-before-break moves. `toLAN`: wait until the LAN reaches the internet (`Probe`, TCP to 1.1.1.1:443 scoped by `requiredInterfaceType`), `protection.settle()` with preferWiFi=false, then Wi-Fi off (kept on if protection could not leave Wi-Fi). `toWiFi` (menu + global `HotKey`, recordable `HotKeyCombo`): Wi-Fi on → reachable → `protection.settle()` with preferWiFi=true → "safe to unplug" popup. Floating `ProgressPanel` while it runs. Pressed again while `switchedToWiFi` (LAN still plugged) → `AppModel.backToLAN()` (reset → reconcile → `engine.reapply()` → `toLAN`).
  - `Protection` — **connection protection**: a stable per-network /32 address A on whichever link is active + routes `0.0.0.0/1`,`128.0.0.0/1 -ifa A`, so TCP connections survive LAN↔Wi-Fi (TCP is pinned to its source IP; A moves, the IP doesn't change). Own undebounced SCDynamicStore watcher + 5 s common-mode timer; serial queue; settings captured as a main-thread `Snapshot`. **Link-flap refresh:** a `State:/Network/Interface/<if>/Link` change on A's interface (or another en* on the same router) marks it pending; once the link is usable again the app re-runs `up` (down + up = fresh /1s + alias). A 0.25 s en8 flap left A + /1s in place and Network.framework flows to hosts in use then timed out for 12 h while kernel sockets worked (2026-10-30); also once after an `adopt` at launch. Only on networks (router IP@MAC) where LAN+Wi-Fi shared a router (learned) or ticked by hand; user "off" → `disabledNetworks`, never re-learned. 30-min hold only when the guardian tore down as `unhealthy`; 5-min hold on verify failure / no free address.
  - `NetHelper` — root side (quitting LanGuard KEEPS protection: the guardian guards it, the next launch `adopt`s it; disable/panic/uninstall remove it): `Resources/languard-net.sh` → `/Library/PrivilegedHelperTools/languard-net` (verbs up/move/adopt/down/panic/arm/check/status; exit codes mirrored in `NetHelper.Exit`), LaunchDaemon `com.roypadina.languard-net` (KeepAlive `guard` loop runs `check` every 3 s; launchd only (`PPID` 1); default 10 s throttle, AbandonProcessGroup so a bootout never kills a `check` mid-`down`; stamps `/var/run/languard-net.tick`; never back to a 3 s StartInterval: the job-respawn flood + an open Login Items settings pane panicked launchd, 2026-10-24), sudoers `/etc/sudoers.d/languard` = that helper path only. State-changing verbs run one at a time under `lockf` (`/var/run/languard-net.lock`, 0600; on a 15 s timeout `panic`/`down` run unlocked, others exit 75). Guardian: a vanished interface is a normal strike (`iface-gone`); instant teardown only on corrupt state (`bad-state`) — an instant undock teardown raced the app's `move` (2026-10-09). Health = router via A AND TCP 1.1.1.1:443 via A vs the plain address (`nc -G`, never `-w`: macOS `-w` is idle-only, a dead SYN waits 75 s); `toWiFi` checks `Net.internetVia(A)` before "Safe to unplug", else back to LAN (2026-10-11 office outage). `attach` also adds the /1s `-ifscope` each OTHER en* on the same router (`scope_others`; `down` → `unscope`): sockets bound to the still-primary dock NIC (Tailscale NE → MagicDNS 100.100.100.100) otherwise get ENETUNREACH while A is on Wi-Fi = every name lookup SERVFAIL until unplug (root cause of the 10-11/10-12 office outages; by-IP checks never see it). `attach` and `down` `unscope` FIRST: with a scoped and an unscoped /1 on the same iface, `route get` returns the scoped one (IFSCOPE) → `route_if` empty → verify fails (1.1.5 bug). One admin prompt (`install`/`remove`). App never arms without a fresh tick. Panic: menu → helper `panic` → admin fallback → inline `panicOneLiner` (also README + `~/Raycast-Scripts/languard-panic.sh`). Safety contract in the script header; reviewed by 3 Fable gates (2026-10-06).
  - `AppSettings` — UserDefaults. Physical wired + Wi-Fi = **opt-out** (`disabledWired`/`disabledWiFi`); virtual wired = **opt-in** (`enabledVirtual`, off by default). `notificationsEnabled` (Wi-Fi back on), `notifyMovedToLAN`, `switchProgressPopup`, `safeToUnplugPopup`, `hotKey`, `menuIconStyle`, `protectionEnabled`, `protectedNetworks`/`disabledNetworks`, per-network stable address + holds (UserDefaults dicts).
  - `LoginItem` / `LegacyCleanup` — SMAppService login item (self-healing, see below); removes legacy LaunchAgent.
  - `GuideState` / `GuideWindow` — vendored GuideKit 1.1.2 (finalize-app-release `references/guide-kit`), byte-identical, never edited here. `GuideContent` — the app's tour + What's New pages (drawn pictures, made-up data) and `Guide`, the public bridge `AppDelegate` calls (`start` after Welcome, `userOpenedApp` on reopen). "Ran before" = `lastWired` exists (every launch since 1.0) or `didShowWelcome`. Renders: `swift test --filter test_renderGuide` → `$RENDER_GUIDE` or `$TMPDIR/guide-renders/LanGuard`.
  - `AppModel` — wires everything; singleton `AppModel.shared`. `setWiFiPower` is idempotent — only toggles interfaces whose power actually differs and only posts the banner when something really changed.
  - `StatusItem` — `StatusItemController`: the `NSStatusItem`. Left click = the panel in a transient `NSPopover`, right-click / Control-click (and the panel's ⋯) = `makeMenu()`, every command, built per click. Every LanGuard window closes the panel first (`closePanel`).
  - `Panel` — `LanPanelView(state:actions:)` over a plain `PanelState`, so tests and pictures use made-up networks; `PanelActions` are the calls the menu and Settings make too. A card's switch is the Settings > Interfaces one (use this adapter), never the adapter's power. Two wired cards plus every link; other ports fold. `PanelFeed` reads the model **outside** a view's body: `linkActive` can run `ifconfig`, whose wait turns the run loop, and that inside a SwiftUI update aborts the app (AttributeGraph precondition; `ConfigView` still reads in its body).
  - `Look` — the accent on the shared look, the package PadinaDesignSystem (exact version pinned in `Package.swift`); colours, type and parts come from there. `Theme.controls` for system controls (Settings too).
  - `Views` — `ConfigView(model:pane:adapters:)` (one Settings page, from the package's `PDPane`/`PDGroup`; adapters are passed in, never read while drawing: a link read can run ifconfig; virtual adapters get a "virtual" pill), About window, progress panel, `SwitchAlert` (the modal at the end of Switch to Wi-Fi: `runModal(for:)`, ended by OK or `NSApp.abortModal()`), `RenameSheet`. `SettingsWindow` = `PDSettingsWindow` showing `SettingsRoot` (pages in a sidebar, last page kept in `settingsTab`; a `PanelFeed` made before the window reads the adapters); `AccessoryWindows` flips the app to `.regular` while Settings/About/Welcome are open. `WelcomeWindow` also holds `LaunchAtLoginToggle` and `SupportBox`.
- `Config/` — xcconfig + entitlements. **Un-sandboxed** (CoreWLAN power + launchctl), ad-hoc signed, `LSUIElement=YES` (no Dock icon).

## Core behaviour (edge-based)
Acts only on wired-link **transitions**: up → Wi-Fi off, down → Wi-Fi on. Between edges it
never touches Wi-Fi, so a manual Wi-Fi change is respected until the next unplug/replug.
Last wired state is persisted, so a transition across sleep is seen as an edge on wake.
First launch with wired up enforces Wi-Fi off once. Master "Auto-toggle" switch disables
all action. Physical adapters are opt-out (new real adapters auto-included); virtual
adapters (bridge/VPN/VM, e.g. VMware `vmnet`) are opt-in so they can't pin Wi-Fi off.
Why protection: a TCP connection is pinned to its source IP; unplugging kills everything opened
over the LAN (live test 2026-10-06: Claude Code stream hung 69 s → "Connection lost mid-response").
Service order / draining can't fix that (pooled keep-alive sockets stay on the LAN). Moving a stable
address between links can (validated: download + Tailscale + Pritunl survived a physical unplug).
A LAN without internet never turns Wi-Fi off. Banners and popups each have a Settings flag.

## Build / test / run
```bash
# build (XcodeBuildMCP session default = this workspace)
xcodebuild -workspace LanGuard.xcworkspace -scheme LanGuard -configuration Debug build
# unit tests (engine edge logic)
cd LanGuardPackage && swift test
# install
rm -rf /Applications/LanGuard.app && ditto "$(built .app)" /Applications/LanGuard.app   # replace, never merge: ditto over an old .app leaves stale files → "sealed resource is missing"; not cp -R (nests)
```
Release build (universal arm64 + x86_64; needs the generic destination, otherwise only the host arch is built):
`xcodebuild -workspace LanGuard.xcworkspace -scheme LanGuard -configuration Release -destination 'generic/platform=macOS' -derivedDataPath /tmp/lg-dd build`, then `lipo -archs` the binary. README screenshots (panel light and dark, Settings › Interfaces, which shows this Mac's adapters): `RENDER_SCREENSHOTS=$PWD/docs/screenshots swift test --filter ScreenshotRenderTests` (in `LanGuardPackage`).
Min macOS 14. Swift 5 language mode (avoids Swift 6 strict-concurrency friction).

## Login item (self-healing)
`LoginItem.ensureRegistered()` runs every launch (`AppModel.start`) but never opts the user in:
the `LaunchAtLoginToggle` (Welcome, Settings > General) is the opt-in and records the
`registeredBundlePath` UserDefault. Once enabled, it auto re-registers if the path changes
(app moved/rebuilt-into-/Applications) or the registration is lost (`.notFound`), and only logs
it (no launch-time alerts). A `.notRegistered` status with no stored path means "off" and stays off.
`.requiresApproval` shows an "Allow in Login Items…" button in the toggle. Pure decision in `LoginItem.decide(status:storedPath:currentPath:)` (unit-tested).
Just `ditto` a new build over `/Applications/LanGuard.app` and relaunch — no manual defaults
surgery needed.

## Gotchas
- `lastWired` UserDefault is the edge memory; delete it to force fresh enforcement.
- `registeredBundlePath` UserDefault tracks where the login item is registered from.
- Helper self-test (no root): `bash LanGuardPackage/Tests/helper/selftest.sh`; `shellcheck -s bash` the script.
- `route -n get -net 0.0.0.0/1` falls back to the DEFAULT route when the /1 is absent → `route_if` must require `mask: 128.0.0.0`; never `route change` a /1 (edits the default route) — delete + add.
- Default shortcut is ⌃⌥⇧⌘L (was ⌃⌥⌘L through 1.3.0: VaultBar's panic lock defaults to ⌃⌥⌘L, and two apps can't share one Carbon hotkey). Never ⌃⌥⌘W: cmux binds `cmd+ctrl+w` = closeWindow, so missing ⌥ on ⌃⌥⌘W closes the whole cmux window.
- "Who toggled Wi-Fi?": `/usr/bin/log show --last 30m --predicate 'process == "airportd" AND eventMessage CONTAINS "SET POWER"'` prints `SET POWER ON/OFF request received from pid N (proc)` (ControlCenter = user). Use `/usr/bin/log`: zsh's `log` builtin shadows it.
