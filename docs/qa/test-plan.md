> Runner: Scripts/qa.sh fast|full. Plan IDs ↔ tests are checked strictly (a test ID not in the plan, or a
> plan ID with no test and not DEFERRED, fails the run).
> Release gate: qa.sh full green, every P0 GUARD passes, every open P0 XFAIL named in the release notes.

# LanGuard: interface names, usage report, bug-report hint QA test plan
- Baseline: origin/main 1d3815e, version 1.6.1 (v1.6.0..1d3815e). Evidence: code read of InterfaceCatalog.swift, UsageData.swift, FeedbackKit.swift, AppModel.swift, the CHANGELOG and README Privacy line. No forensics (light round): no XFAIL-C; P0 = the change's behaviour lines as GUARDs.

## 0. How to read
| Label | Meaning |
|---|---|
| GUARD | correct today, must stay |
| XFAIL-S | expected to fail, suspected from code; first run confirms |
| CONTRACT | fact about an outside dependency (the feedback relay) that the app copies |

No timing words except SC-03 (mean milliseconds per `InterfaceCatalog.all()` call over 100 calls).
Layers: all scenarios are `unit` (pure call or read-only live SystemConfiguration / Launch Services call, no process, no window).

## 1. Model
- Actors: `InterfaceCatalog` (enum, stateless), `NetInterface` (value), `UsageData` (enum; `static var slug` set at launch by FeedbackPrompt.swift:38, default `""`), `FeedbackKind`.
- State read: SCPreferences (System Settings › Network services, read-only, no admin needed), `SCNetworkInterfaceCopyAll`, Launch Services (`NSWorkspace.urlForApplication`). Nothing is written. No file or UserDefaults path is touched by these scenarios (UD scenarios call `UsageData.report` pure; it reads `installID()` through `UserDefaults.standard` and writes a UUID on first call: see Harness H3).
- Transitions: none. Invariants:
  1. `names(i).primary` is never empty when `displayName` is non-empty; `hardware` is nil or differs (case-insensitively) from `primary`.
  2. `serviceNames()` has at most one name per bsd; an enabled service beats a disabled one; an empty name never appears; failure of SCPreferences gives `[:]`, never a throw.
  3. `all()` never fails because of services: a missing service name only means the hardware name shows.
  4. `otherApps()` only ever contains values of `padinaApps`, never `UsageData.slug`, sorted, no duplicates.
- Not redirectable: `serviceNames()` reads the live SCPreferences of the test Mac (read-only, safe); `otherApps()` reads this Mac's installed apps (result varies, so tests assert properties and an independent oracle, never a fixed list).

## 2. Scenario catalogue

### 2.0 Already covered (do not duplicate)
- `InterfaceCatalogTests.test_label_showsRenamedServiceWithHardwareName`: one renamed adapter, label and name (LanGuardFeatureTests.swift:136).
- `InterfaceCatalogTests.test_label_defaultNameShownOnce`: service equal to hardware (case, with suffix) and blank-space service (:143).
- `UsageDataTests.testReportHoldsOnlyTheDocumentedKeys`: key set of the report includes `otherApps` (FeedbackTests.swift:87). Does not check the value.
- `isVirtual` classification tests (:122, :130): out of scope.
- Nothing covers `serviceNames()`, `all()` attaching names, `otherApps()` values, `titlePrompt`.

### IN — Interface names and labels
Pure naming of an adapter: the System Settings name, the hardware name and the bsd id, as shown in Settings › Interfaces and in the to-LAN banner.

#### IN-01 | P0 | unit | GUARD | Settings row shows "<service>  (<hardware>, <bsd>)" or "<hardware>  (<bsd>)" in every naming case
- Given: a table of `NetInterface` values (bsd, displayName, serviceName): renamed service; service nil; service equal to hardware in other case ("THUNDERBOLT 1" vs "Thunderbolt 1"); service equal to hardware with its own suffix ("Ethernet Adapter (en2)"); hardware with own suffix and different service; service with leading/trailing spaces ("  Dock LAN  "); Hebrew service name; Wi-Fi ("Wi-Fi" service, "Wi-Fi" hardware).
- When: read `iface.label` for each.
- Then: exact strings, e.g. `Dock LAN  (Realtek USB LAN, en8)`, `Thunderbolt 1  (en1)`, `Ethernet Adapter  (en2)`, `Wi-Fi  (en0)`; the bsd id appears exactly once in every label; two spaces before "(".
- Evidence: CHANGELOG 1.6.1 Changed + Fixed lines; InterfaceCatalog.swift:26-31, :80-87; Views.swift:513 renders `iface.label` unchanged.
- Discriminates: service differing from hardware only by case (must show hardware once) versus service that is a different word (must show both); a case-sensitive compare or a missing suffix strip fails one row each.
- Evidence files: `given-table.txt`, `then-labels.txt`.

#### IN-02 | P0 | unit | GUARD | Banner/short name is the System Settings name, else the hardware name, never with the bsd id
- Given: renamed adapter ("Anker 1GB", hardware "USB 10/100/1000 LAN", en8); not renamed (service nil); service blank; hardware with own " (en8)" suffix.
- When: read `iface.name`.
- Then: "Anker 1GB"; "USB 10/100/1000 LAN"; "USB 10/100/1000 LAN"; hardware without the suffix. None contains "en8". This is the text AppModel.swift:48 puts in the to-LAN banner (`InterfaceCatalog.wired().first{…}?.name ?? "Wired LAN"`); the `?? "Wired LAN"` fallback is inside the AppModel init closure and is not reachable headless (Harness H4).
- Evidence: InterfaceCatalog.swift:26; AppModel.swift:48.
- Discriminates: a hardware name that carries the bsd suffix: `name` returning the raw `displayName` fails.

#### IN-03 | P1 | unit | GUARD | Only the adapter's own " (bsd)" suffix is stripped, and the service name is trimmed
- Given: bsd en2, displayName "Ethernet Adapter (en3)" (another id), no service; bsd en2 displayName "Ethernet Adapter (en2)" no service; service "  Anker  " with hardware "Ethernet".
- When: `names(i)` and `label`.
- Then: first keeps "(en3)": `Ethernet Adapter (en3)  (en2)`; second drops it: `Ethernet Adapter  (en2)`; third primary "Anker" (no spaces), hardware "Ethernet".
- Evidence: InterfaceCatalog.swift:81-86 (`hasSuffix(" (\(bsd))")`, `trimmingCharacters`).
- Discriminates: strip by regex "\(.*\)" would also remove "(en3)": fails the first row.

#### IN-04 | P2 | unit | GUARD | A service name made only of a newline or tab is treated as no name
- Given: bsd en8, displayName "Realtek USB LAN", serviceName "\n"; again with "\t".
- When: read `names(i)` and `label`.
- Then: primary "Realtek USB LAN", hardware nil, label `Realtek USB LAN  (en8)`.
- Evidence: InterfaceCatalog.swift:84 trims `.whitespaces`, which excludes newlines; `"\n".isEmpty` is false, so the row would show a blank name. Real System Settings names rarely hold newlines, hence P2.
- Was: primary "\n", label `\n  (Realtek USB LAN, en8)`; fixed by trimming `.whitespacesAndNewlines` (the tab row always passed).

### SC — Service names from the live system
`serviceNames()` and `all()`: read-only SystemConfiguration calls on this Mac, plus their cost on the switching path.

#### SC-01 | P0 | unit | GUARD | serviceNames() maps each bsd id to the name of its enabled service, one name per id, never empty
- Given: this Mac's real services, read by the test itself with `SCPreferencesCreate` + `SCNetworkSetCopyCurrent` + `SCNetworkSetCopyServices`, the current network Location only (independent oracle, written separately from the app code).
- When: call `InterfaceCatalog.serviceNames()`.
- Then: every value is non-empty; for every service in the oracle with a bsd id B and non-empty name: the map has B, and when at least one enabled service has B the map value is the name of one enabled service for B; no key without a service in the oracle. Evidence lists map and oracle (service names only, no secrets).
- Evidence: InterfaceCatalog.swift:63-74 (enabled first, `out[bsd] == nil` first wins, empty name skipped).
- Discriminates: oracle prefers enabled over disabled; a disabled-first ordering returns a disabled service's name for a bsd that has both. On a Mac with no such pair the check is weak: evidence records "no duplicate-bsd pair on this Mac" and the scenario passes with that note; the disabled/duplicate ordering is then covered only by code read (SCPreferences cannot be faked, Harness H1).

#### SC-02 | P0 | unit | GUARD | all() lists only Wi-Fi and Ethernet interfaces, sorted by bsd, each carrying the service name of serviceNames()
- Given: this Mac.
- When: call `InterfaceCatalog.all()`, `wired()`, `wifi()` and `serviceNames()`.
- Then: sorted ascending by `bsdName`; no duplicate bsd; for each item `serviceName == serviceNames()[bsd]`; `wired()` and `wifi()` partition `all()` (disjoint, union equal); every Wi-Fi item has `isWiFi == true`; every `bsdName` and `displayName` non-empty; `all().count >= 1` on a Mac with Wi-Fi hardware, else evidence note (skipped assert only for count).
- Evidence: InterfaceCatalog.swift:40-56; behaviour line 4.
- Discriminates: attaching `serviceNames()[bsd]` only on the Ethernet branch (or only Wi-Fi) leaves nil where the map has a name: caught on whichever type this Mac has; evidence prints which types were present.

#### SC-03 | P0 | unit | GUARD | all() stays fast enough for the switching path: 100 calls, mean under 250 ms
- Given: this Mac, warm (one throwaway call first).
- When: time 100 consecutive `InterfaceCatalog.all()` calls with `ContinuousClock`.
- Then: mean per call under 250 ms (generous: a UI render or a switch makes 2-4 calls); the evidence records total ms, mean ms/call and max ms/call; all 100 results equal (same bsd list and names, no flicker).
- Evidence: all() calls serviceNames() each time (InterfaceCatalog.swift:41, :64); callers AppModel.swift:31/37/46/70/162, Protection.swift:35/182, Views.swift:251-252.
- Discriminates: bound 250 ms mean; a regression that adds a per-call network or `networksetup` spawn crosses it. Evidence numbers are the real result: the lead reports them, a pass only means "not pathological".

#### SC-04 | P1 | unit | GUARD | all() called from several threads at once returns the same list and does not crash
- Given: this Mac.
- When: 8 concurrent tasks (DispatchQueue.concurrentPerform) call `all()` 25 times each.
- Then: every result equals the single-thread result; no crash or hang (test finishes in under 30 s).
- Evidence: all() creates a fresh SCPreferences per call, no shared state (InterfaceCatalog.swift:64); switching code calls it from timers and the main thread together.
- Discriminates: a shared cached SCPreferences or a static map added later and mutated unlocked would produce differing results or crash.

### UD — Usage report: otherApps
What the daily report says about Roy's other apps, and that it never says more.

#### UD-01 | P0 | unit | GUARD | otherApps() is sorted, duplicate-free, never contains the app's own slug, and only holds known slugs
- Given: `UsageData.slug` set in turn to each of the 14 slugs of `padinaApps` (restored in tearDown), and once to `""`.
- When: call `UsageData.otherApps()`.
- Then: result equals its sorted self; no duplicates; subset of `Set(padinaApps.values)`; does not contain the current slug in any of the 14 runs.
- Evidence: UsageData.swift:142-145; own-slug filter `$0.value != slug`.
- Discriminates: iterating all slugs means the own-slug filter is exercised for an app that IS installed on this Mac (at least `languard`'s siblings in /Applications); dropping the filter fails whenever the chosen slug is installed. Evidence lists which slugs were installed.

#### UD-02 | P0 | unit | GUARD | report["otherApps"] holds exactly the fixed-list apps installed here and nothing else
- Given: `UsageData.slug = "languard"` (restored); an independent oracle: for each bundle id in `padinaApps`, `NSWorkspace.shared.urlForApplication(withBundleIdentifier:)` non-nil; a control id that is installed but not in the list (`com.apple.finder`).
- When: build `UsageData.report(installDate:settings:counts:now:)` (settings `[:]`, counts `[:]`).
- Then: `report["otherApps"] as? [String]` equals the oracle's slugs (minus "languard") sorted; contains no `finder` or any string with a dot; `JSONSerialization.isValidJSONObject(report)`; serialised body contains no bundle id from `padinaApps` keys and no "com.apple"; an empty array (none installed) is a valid value, not a missing key.
- Evidence: UsageData.swift:122, :133-145; README Privacy line 237; CHANGELOG "app names from a fixed list, nothing else".
- Discriminates: control id `com.apple.finder` is installed on every Mac; a lookup over all running apps instead of the fixed list would add it and fail. Bundle ids leaking instead of slugs fails the "no bundle id" check.

#### UD-03 | P1 | unit | CONTRACT | padinaApps slugs equal the relay's PADINA_APPS and satisfy its slug rule
- Given: a literal copy in the test of the relay's allowed slug list (14 slugs, sorted).
- When: compare with `Set(UsageData.padinaApps.values)`.
- Then: sets equal; bundle ids unique; every slug matches `^[a-z0-9][a-z0-9-]{0,39}$`; `otherApps().count <= list count` (the relay rejects a longer list).
- Evidence: the relay's allowed slug list and its rule that every listed slug is known and not the sending app. The copy can go stale: the release checklist re-diffs it against the relay (manual, one line).
- Discriminates: an app slug missing from, or extra to, the relay list (the relay would answer 400 and drop the whole report): either set difference fails.

### FB — Bug report title hint
#### FB-01 | P0 | unit | GUARD | The bug report title hint is generic and the feature hint is unchanged
- Given: `FeedbackKind.bug` and `.feature`.
- When: read `titlePrompt`.
- Then: bug = "Short summary of the problem"; feature = "Short summary of the idea"; the bug text contains no quote characters and none of "Zoom", "meeting", "Alert" (the other app's old example).
- Evidence: FeedbackKit.swift:39; commit 873f6ab; CHANGELOG Fixed.
- Discriminates: restoring the old string fails on the exact match and on the forbidden words.

### PN, SR — Panel and shortcut recording (round 2, unreleased panel + Settings sidebar)
Made-up adapters, test closures as actions, buttons pressed through the in-process accessibility tree, key events through `NSApp.sendEvent`; no window is shown, nothing reaches the helper or the network. `QAPanelTests.swift`. Not testable this way (code read): the `actions` wiring in `StatusItem.swift` to the running model, and its `closing` guard against a second Return.

#### PN-01 | P0 | unit | GUARD | Several wired adapters: each link has its own card and switch, header says LAN
#### PN-02 | P0 | unit | GUARD | No wired adapter: says so, header says Wi-Fi, Switch to Wi-Fi does nothing
#### PN-03 | P0 | unit | GUARD | No link and Wi-Fi off: header and card say it
#### PN-04 | P0 | unit | GUARD | The open panel follows a model change at once and a silent change within the 2 s tick
#### PN-05 | P0 | unit | GUARD | Cable pulled while the panel is open: card, header and button follow
#### PN-06 | P0 | unit | GUARD | Protection off, on, panicked, failed, paused: pill and Panic / Re-Enable buttons
#### PN-07 | P0 | unit | GUARD | Switch, Panic, Re-Enable, Settings, Back to LAN each call their action once
#### PN-08 | P0 | unit | GUARD | Auto-Toggle and an adapter switch call once with the new value and the right adapter
#### PN-09 | P0 | unit | GUARD | The header follows any real wired link (or a used virtual one); the button follows the used ones
#### SR-01 | P0 | unit | GUARD | A Settings redraw and the page's 2 s refresh do not end a shortcut recording
#### SR-02 | P0 | unit | GUARD | A recorded combo is saved once; the next key press is not recorded
#### SR-03 | P0 | unit | GUARD | Return or a plain key while recording is refused: nothing saved, still recording
#### SR-04 | P0 | unit | GUARD | Escape ends the recording and registers the old shortcut once

### TE — Re-applying after a switch, Auto-Toggle or Back to LAN
`ToggleEngine` on stand-ins (`QAToggleTests.swift`); each asserts the calls for Wi-Fi power and the saved last state.

#### TE-01 | P0 | unit | GUARD | Switching off the adapter that holds Wi-Fi off turns Wi-Fi on
#### TE-02 | P0 | unit | GUARD | A switch flipped right after the pull turns Wi-Fi on, once
#### TE-03 | P0 | unit | GUARD | No cable and last state "no cable" or none: Wi-Fi left alone
#### TE-04 | P0 | unit | GUARD | Back to LAN with a cable turns Wi-Fi off
#### TE-05 | P0 | unit | GUARD | Auto-Toggle off never touches Wi-Fi
#### TE-06 | P0 | unit | GUARD | Switching off the last used adapter ends a hand-over waiting for the LAN: Wi-Fi stays on, no status left (`QAHandoverTests.swift`)
#### TE-07 | P0 | unit | GUARD | With another used link up the hand-over goes on
#### TE-08 | P1 | unit | GUARD | The Wi-Fi banner says "disconnected" only when no cable is in

## 3. Harness
Smallest first. No app-source change is planned (lead: prefer none).
- H0. `Scripts/qa.sh` does not exist in the repo (lead installs it before batch B1; CONFIG: SwiftPM, `swift test --parallel` from `LanGuardPackage`, `TEST_DIR=LanGuardPackage/Tests`, `SCRUB_RE` adds `LANGUARD_TEST|RENDER_FEEDBACK|RENDER_GUIDE|RENDER_SCREENSHOTS`). `QACase.swift` is copied into `LanGuardPackage/Tests/LanGuardFeatureTests/`. New test files there: `QAInterfaceTests.swift` (IN, SC) and `QAUsageTests.swift` (UD, FB).
- H1. `serviceNames()` is not injectable: SC-01/SC-02 use this Mac's real read-only SCPreferences and an in-test oracle. Consequence: the "disabled service loses to enabled", "empty name skipped" and "SCPreferences nil gives [:]" branches are decided only when this Mac has such data; otherwise they are code read only (listed in section 6). Making the function take a services list is the one app-source change that would close it; not planned for a light round.
- H2. `UsageData.slug` is a static var: tests set and restore it in setUp/tearDown (class is `@MainActor`).
- H3. `UsageData.report` calls `installID()`, which writes a UUID into `UserDefaults.standard` on the first call (UsageData.swift:147-151). The test must not run it against the real domain: first check whether `UsageData.blocked` (true under XCTest, test at FeedbackTests.swift:81) guards only sending, not `installID()`. If it writes the real domain, UD-02 calls the report on a child of the existing test pattern the other test uses (`testReportHoldsOnlyTheDocumentedKeys` already does the same call); implementer records which domain was touched and, if the real one, moves `installID` behind a parameter (one-line app change) and reports it to the lead.
- H4. The to-LAN banner closure (AppModel.swift:46-48) is inside `AppModel.init`; not reachable without a running model + Handover. Covered only through `NetInterface.name` (IN-02).
- H5. Fixture `Fixtures/relay-padina-apps.txt` (UD-03); declare in the test target as a resource, or embed the 14 slugs as a Swift literal in the test if resources need a Package.swift change (prefer the literal: no Package.swift edit).

## 4. Product decisions
| PD | Question | Options | Recommended default (tests assert this) | Scenarios |
|----|----------|---------|------------------------------------------|-----------|
| none | No open product decision in this round. | | | |

## 5. Batches
- **B1 (all 12 scenarios, one implementer run, one commit).** IDs: IN-01, IN-02, IN-03, IN-04, SC-01, SC-02, SC-03, SC-04, UD-01, UD-02, UD-03, FB-01. Files: `LanGuardPackage/Tests/LanGuardFeatureTests/QACase.swift` (copy), `QAInterfaceTests.swift`, `QAUsageTests.swift`; `Scripts/qa.sh` (lead). Harness: H0, H2, H3, H5. Prove-by-mutation (once, record in the batch report): IN-01 case-sensitive compare; SC-02 drop service name on the Wi-Fi branch; UD-01 remove the own-slug filter; UD-02 look up a non-listed id; FB-01 old string. IN-04 is the only expected red: wrap its newline row in `knownBug("IN-04", "trim excludes newlines")`.

## 6. Not covered by tests (code read only)
- `serviceNames()` branches that need a faked SCPreferences: nil prefs gives `[:]` (InterfaceCatalog.swift:63-64, guard returns `[:]`; reviewed, degrades to hardware names), enabled-over-disabled and empty-name skip when this Mac has no such service (H1).
- AppModel.swift:48 `?? "Wired LAN"` (H4).
- Views.swift:513 `Text(iface.label)` and the on-screen look of the Settings row: no screen layer in this round; label text is decided by IN-01.
- Compile with `import AppKit` in UsageData.swift: decided by `build_app` (`swift build`) in qa.sh, not a scenario.
