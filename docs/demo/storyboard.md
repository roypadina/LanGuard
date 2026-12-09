# LanGuard demo — storyboard (12.8 s, loops)

What it shows: how LanGuard works (Wi-Fi follows the cable; Switch to Wi-Fi before unplugging) and why it is worth installing
(you unplug without dropping a connection).

Real code: `MenuState` / `MenuIconStyle` (`LanGuardPackage/Sources/LanGuardFeature/MenuIcon.swift`) compiled unchanged with a
one-type `stubs.swift`; the status item uses `MenuState.symbol` + `.label` in the "Icon + label" style (a real Settings choice; the
default "Icon only" would put the app's Wi-Fi glyph next to the system one). Menu rows copy `MenuContent` (`Views.swift:12-95`)
verbatim, each with its line. The "Safe to unplug LAN" alert is a real `NSAlert` built like `Handover.popup` with the title and text
of `Handover.toWiFi` (`Handover.swift:118-121`), drawn into a bitmap, never shown. The progress window copies `SwitchProgressView`
(`Views.swift:560-575`) with the status texts of `Handover.toWiFi`. The "Wi-Fi off" banner text is `Handover.swift:61`.
The kit's menu bar always draws the system Wi-Fi glyph as on: while Wi-Fi is off the scene paints `wifi.slash` over it.
Fake data: wired adapter `en7` ("USB 10/100/1000 LAN"), Wi-Fi `en0`, stable address `192.168.1.240`. No network name.

State machine (checked in source): link up → `engine.wiredUp` → item reads LAN at once; Wi-Fi stays on until the LAN reaches the
internet and protection moved (`Handover.toLAN`), then Wi-Fi off + banner (`notifyMovedToLAN`, default on). Protection is on, so the
helper is installed and "Restore Normal Networking (Panic)" heads the menu. Switch to Wi-Fi: progress window (`switchProgressPopup`,
default on) "Turning Wi-Fi on…" → "Waiting for Wi-Fi to reach the internet…" → "Moving traffic to Wi-Fi…" → window closes, alert
(`safeToUnplugPopup`, default on). The item stays LAN until the cable is out. Unplug: item → Wi-Fi; Wi-Fi is already on, so no banner.

| # | Scene | Start | Dur | What happens | Caption |
|---|-------|-------|-----|--------------|---------|
| 1 | plug in | 0.0 | 2.6 | Item "Wi-Fi", system Wi-Fi on. At 0.4 s the item flips to "LAN"; at 1.1 s the system glyph turns to `wifi.slash` and the "Wi-Fi off" banner slides in top right; it leaves at 2.3 s. | Plug in the LAN: Wi-Fi turns itself off |
| 2 | menu | 2.6 | 3.0 | Cursor to the item, click: item highlights, menu opens at once (Panic, status lines disabled, Switch to Wi-Fi (Safe Unplug) ⌃⌥⇧⌘L, Auto-Toggle Wi-Fi ✓, Check for Updates…, Settings…, About, LanGuard Guide, What's New in LanGuard, Ko-fi, Quit). Cursor to Switch to Wi-Fi, click: menu closes, the progress window opens at once. Cursor fades. | Leaving? Choose Switch to Wi-Fi (Safe Unplug) |
| 3 | switch | 5.6 | 2.6 | Progress window: "Turning Wi-Fi on…"; at 0.5 s Wi-Fi glyph back on, "Waiting for Wi-Fi to reach the internet…"; at 1.5 s "Moving traffic to Wi-Fi…". No cursor. | Wi-Fi comes on, then traffic moves over |
| 4 | safe | 8.2 | 2.6 | Progress window gone, the real alert "Safe to unplug LAN" / "Traffic now goes over Wi-Fi. Unplugging the LAN won't drop any connection." / OK. Cursor to OK, click at 1.55 s: alert closes. Cursor fades. | Then it's safe to unplug. Nothing drops. |
| 5 | unplug | 10.8 | 2.0 | At 0.5 s the item flips to "Wi-Fi" (cable out). Holds (= scene 1's first frame: clean loop). | Unplug it. You stay online over Wi-Fi |

Transitions: 0.2 s crossfade between scenes; captions fade old 0–0.12 s / new 0.12–0.35 s; the last 0.2 s dissolves into scene 1.
Poster: frame 135 (t = 4.5 s, menu open, Switch to Wi-Fi highlighted).
Render: `./render.sh` (swiftc: kit + stubs + scene + real MenuIcon.swift; 30 fps frames; encode). Never launches LanGuard or its
helper and runs no network command: everything is drawn into bitmaps.
Known limits: the alert renders in its inactive look (grey OK button), since an offscreen NSAlert window is never key (a runtime
subclass answering the key-appearance selectors crashed). The progress window uses the kit's standard window chrome (close plus two
dimmed buttons); the real `ProgressPanel` is a utility panel with a close button only.
