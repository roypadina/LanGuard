import AppKit

// Kit file: no app types. Anonymous usage data: ONE report per install per day, holding counters since the last
// report plus a settings snapshot of booleans/enums and the slugs of my other apps found from a fixed list. No per-action events, no free text, no calendar data,
// no IP stored by the app (the relay must not log it either). Off = nothing is sent and the random install id
// and pending counters are deleted.

@MainActor
enum UsageData {
    static var slug = ""  // app key in the report
    static var endpoint: () -> String = { "" }  // empty = never sends
    /// Test runs, XCTest and bare `swift run` (no bundle id) never send.
    static var blocked = Bundle.main.bundleIdentifier == nil || NSClassFromString("XCTestCase") != nil

    /// The Welcome window, where the switch is, is open: nothing is sent until it closes.
    private(set) static var awaitingWelcome = false
    private static var welcomeCloseObserver: NSObjectProtocol?

    static func holdUntilClosed(_ window: NSWindow) {
        stopHoldingForWelcome()
        awaitingWelcome = true
        welcomeCloseObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.willCloseNotification, object: window, queue: .main
        ) { _ in
            MainActor.assumeIsolated { stopHoldingForWelcome() }
        }
    }

    private static func stopHoldingForWelcome() {
        if let observer = welcomeCloseObserver { NotificationCenter.default.removeObserver(observer) }
        welcomeCloseObserver = nil
        awaitingWelcome = false
    }

    private static let enabledKey = "usageDataEnabled"
    private static let installKey = "usageDataInstallID"
    private static let countsKey = "usageDataCounts"
    private static let sentDayKey = "usageDataSentDay"
    private static let firstSeenKey = "usageDataFirstSeen"  // first launch of a build with the switch: no report in the first 24 h
    static let lastReportKey = "usageDataLastReport"  // the last report as sent (JSON), for anyone who wants to look
    private static let runningKey = "usageDataRunning"  // set while the app runs; still set at the next launch = the last run did not quit normally
    /// Posted by GuideKit when the user opens the Guide or What's New (userInfo "news": Bool); automatic opens post nothing.
    nonisolated static let guideOpened = Notification.Name("GuideKit.userOpened")
    private static var retryAfter = Date.distantPast
    private static var started = false

    static var enabled: Bool {
        // bool(forKey:) also reads `defaults write … usageDataEnabled NO` (a string) as off.
        get { UserDefaults.standard.object(forKey: enabledKey) == nil || UserDefaults.standard.bool(forKey: enabledKey) }
        set {
            UserDefaults.standard.set(newValue, forKey: enabledKey)
            // Off: the id and pending counts go, nothing is sent, not even an "opted out" event. On again = a new id.
            if !newValue { for key in [installKey, countsKey, sentDayKey, lastReportKey, runningKey] { UserDefaults.standard.removeObject(forKey: key) } }
        }
    }

    nonisolated static var arch: String {
        #if arch(arm64)
        "arm64"
        #else
        "x86_64"
        #endif
    }

    /// Off, blocked or no endpoint (public source builds): no switch in Settings, no id, nothing counted or sent.
    static var active: Bool {
        guard enabled else {  // turned off with `defaults`, not the switch: purge here too
            if [installKey, countsKey].contains(where: { UserDefaults.standard.object(forKey: $0) != nil }) { enabled = false }
            return false
        }
        return !blocked && !endpoint().isEmpty
    }

    /// No cookies, cache or system User-Agent/Accept-Language (they carry the OS build and every preferred language).
    nonisolated static let session: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.httpCookieAcceptPolicy = .never
        c.httpShouldSetCookies = false
        c.urlCache = nil
        return URLSession(configuration: c)
    }()

    nonisolated static func post(_ url: URL, slug: String) -> URLRequest {
        var r = URLRequest(url: url, timeoutInterval: 20)
        r.httpMethod = "POST"
        r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        r.setValue(slug, forHTTPHeaderField: "User-Agent")
        r.setValue("en", forHTTPHeaderField: "Accept-Language")
        return r
    }

    /// One more of something (an alert shown, a snooze). Kept locally until the next daily report.
    static func count(_ name: String, by n: Int = 1) {
        guard active else { return }
        var counts = UserDefaults.standard.dictionary(forKey: countsKey) as? [String: Int] ?? [:]
        counts[name, default: 0] += n
        UserDefaults.standard.set(counts, forKey: countsKey)
    }

    /// Call once at launch, after `slug` and `endpoint` are set: counts the launch, a last run that did not quit normally
    /// (a crash, a force quit or a power loss: a rough crash rate) and the user's Guide / What's New opens.
    static func start() {
        guard active, !started else { return }
        started = true
        // Another copy still running (an update hand-off, a second launch): the flag is that copy's, not a crash.
        let pid = ProcessInfo.processInfo.processIdentifier
        let others = NSRunningApplication.runningApplications(withBundleIdentifier: Bundle.main.bundleIdentifier ?? "")
            .contains { $0.processIdentifier != pid }
        for name in launchCounts(wasRunning: UserDefaults.standard.bool(forKey: runningKey) && !others) { count(name) }
        UserDefaults.standard.set(true, forKey: runningKey)
        NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: .main) { _ in
            UserDefaults.standard.removeObject(forKey: "usageDataRunning")
        }
        NotificationCenter.default.addObserver(forName: guideOpened, object: nil, queue: .main) { note in
            let news = note.userInfo?["news"] as? Bool ?? false
            MainActor.assumeIsolated { count(news ? "whatsNewOpened" : "guideOpened") }
        }
    }

    /// No flag (first launch, or the first with this build) is not a crash.
    nonisolated static func launchCounts(wasRunning: Bool) -> [String] { wasRunning ? ["launches", "uncleanExits"] : ["launches"] }

    /// Call often (each app tick): sends at most once per UTC day, retries a failure after an hour.
    static func sendIfDue(installDate: Date?, settings: @autoclosure () -> [String: String], now: Date = Date()) {
        guard !awaitingWelcome else { return }
        let url = endpoint()
        guard active, now >= retryAfter,
              UserDefaults.standard.string(forKey: sentDayKey) != day(now),
              let target = URL(string: url)?.appendingPathComponent("v1/events") else { return }
        // An update never reports before the person could have seen the switch.
        guard let firstSeen = UserDefaults.standard.object(forKey: firstSeenKey) as? Date else {
            return UserDefaults.standard.set(now, forKey: firstSeenKey)
        }
        guard now >= firstSeen.addingTimeInterval(86400) else { return }
        let counts = UserDefaults.standard.dictionary(forKey: countsKey) as? [String: Int] ?? [:]
        let report = report(installDate: installDate, settings: settings(), counts: counts, now: now)
        guard let body = try? JSONSerialization.data(withJSONObject: report, options: [.sortedKeys]) else { return }
        retryAfter = now.addingTimeInterval(3600)  // also blocks a second send while this one is in flight
        var request = post(target, slug: slug)
        request.httpBody = body
        Task {
            guard let (_, response) = try? await session.data(for: request),
                  let status = (response as? HTTPURLResponse)?.statusCode, (200..<300).contains(status), enabled else { return }
            // Subtract what was sent, keeping anything counted while the request was out.
            var now = UserDefaults.standard.dictionary(forKey: countsKey) as? [String: Int] ?? [:]
            for (k, v) in counts { now[k] = (now[k] ?? 0) - v }
            UserDefaults.standard.set(now.filter { $0.value > 0 }, forKey: countsKey)
            UserDefaults.standard.set(report["day"] as? String, forKey: sentDayKey)
            UserDefaults.standard.set(String(data: body, encoding: .utf8), forKey: lastReportKey)
            retryAfter = .distantPast
        }
    }

    /// The whole report. Every field is here, so this function is the complete list of what is ever sent.
    static func report(installDate: Date?, settings: [String: String], counts: [String: Int], now: Date) -> [String: Any] {
        let info = Bundle.main.infoDictionary
        let os = ProcessInfo.processInfo.operatingSystemVersion
        return [
            "app": slug,
            "install": installID(),  // random UUID made on this Mac; not derived from hardware or the user
            "day": day(now),
            "version": info?["CFBundleShortVersionString"] as? String ?? "?",
            "build": info?["CFBundleVersion"] as? String ?? "?",
            "os": "\(os.majorVersion)",  // major only: with ~100 installs, minor + region + arch is near a fingerprint
            "arch": arch,
            "lang": Locale.current.language.languageCode?.identifier ?? "?",
            "installAge": installAge(installDate, now: now),
            "settings": settings.merging(kitSettings()) { app, _ in app },
            "counts": counts,
            "otherApps": otherApps(),
        ]
    }

    /// Same keys in every app: how the app was installed and the user's Sparkle update choices. Booleans and enums only.
    static func kitSettings() -> [String: String] {
        let sandboxed = ProcessInfo.processInfo.environment["APP_SANDBOX_CONTAINER_ID"] != nil
        return [
            "installSource": installSource(app: Bundle.main.bundleURL, sandboxed: sandboxed),
        ].merging(updateSettings(info: Bundle.main.infoDictionary ?? [:], defaults: .standard,
                                 sparkle: NSClassFromString("SPUUpdater") != nil)) { a, _ in a }
    }

    /// "brew": a Homebrew Caskroom entry links to this copy (directory listings and links only, no file is read).
    /// "direct": in an Applications folder without one. "other": anywhere else. "unknown": sandboxed and can't look.
    nonisolated static func installSource(app: URL, sandboxed: Bool,
                                          caskrooms: [String] = ["/opt/homebrew/Caskroom", "/usr/local/Caskroom"]) -> String {
        let fm = FileManager.default, me = app.resolvingSymlinksInPath().path, name = app.lastPathComponent
        var looked = false
        for room in caskrooms {
            guard let tokens = try? fm.contentsOfDirectory(atPath: room) else { continue }
            looked = true
            for token in tokens {
                for version in (try? fm.contentsOfDirectory(atPath: "\(room)/\(token)")) ?? [] {
                    guard let link = try? fm.destinationOfSymbolicLink(atPath: "\(room)/\(token)/\(version)/\(name)") else { continue }
                    if URL(fileURLWithPath: link).resolvingSymlinksInPath().path == me { return "brew" }
                }
            }
        }
        if sandboxed && !looked { return "unknown" }  // no Homebrew, or the sandbox hid it
        let folder = app.deletingLastPathComponent().standardizedFileURL.path
        return folder == "/Applications" || folder == NSHomeDirectory() + "/Applications" ? "direct" : "other"
    }

    /// Sparkle's own stored choices: automatic checks ("unset" = not asked yet), automatic install, a skipped version.
    nonisolated static func updateSettings(info: [String: Any], defaults: UserDefaults, sparkle: Bool) -> [String: String] {
        guard sparkle else { return ["updateChecks": "none"] }
        func flag(_ key: String) -> Bool? { defaults.object(forKey: key) != nil ? defaults.bool(forKey: key) : info[key] as? Bool }
        return [
            "updateChecks": flag("SUEnableAutomaticChecks").map { String($0) } ?? "unset",
            "autoInstall": String(flag("SUAutomaticallyUpdate") ?? false),
            "skippedVersion": String(["SUSkippedVersion", "SUSkippedMajorVersion"].contains { defaults.object(forKey: $0) != nil }),
        ]
    }

    nonisolated static func installAge(_ installDate: Date?, now: Date) -> String {
        guard let installDate else { return "?" }
        let days = Int(now.timeIntervalSince(installDate) / 86400)
        return switch days { case ..<1: "0"; case 1: "1"; case 2...7: "2-7"; case 8...30: "8-30"; case 31...90: "31-90"; default: "91+" }
    }

    /// Roy's apps, bundle id -> report slug. Keep in sync with PADINA_APPS in app-feedback-relay's worker.js.
    static let padinaApps = [
        "com.padina.agentreminders": "agentreminders", "com.padina.agentsmessager": "agentsmessager", "com.roy.agentsmonitor": "agentsmonitor",
        "com.padina.agents-session-hopper": "agentssessionhopper", "com.padina.keycut": "keycut", "com.roy.languard": "languard",
        "com.royp.MaccyPlus": "maccyplus", "com.roy.meetalert": "meetalert", "com.padina.ntfybar": "ntfybar",
        "com.roypadina.ObsidianVaultGitWatcher": "obsidianvaultgitwatcher", "com.padina.pullping": "pullping",
        "com.roypadina.SmartHiddenBar": "smarthiddenbar", "com.padina.vaultbar": "vaultbar", "com.padina.window-organizer": "windoworganizer",
    ]

    /// Which of Roy's other apps are on this Mac: only the fixed ids above are looked up (Launch Services, works sandboxed).
    static func otherApps() -> [String] {
        padinaApps.filter { $0.value != slug && NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0.key) != nil }
            .map(\.value).sorted()
    }

    private static func installID() -> String {
        if let id = UserDefaults.standard.string(forKey: installKey) { return id }
        let id = UUID().uuidString
        UserDefaults.standard.set(id, forKey: installKey)
        return id
    }

    private static func day(_ date: Date) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!)
    }

    /// "1-2", "3-5"… so a count never pins down one person's exact habits.
    nonisolated static func bucket(_ n: Int) -> String {
        switch n { case 0: "0"; case 1...2: "1-2"; case 3...5: "3-5"; case 6...10: "6-10"; default: "11+" }
    }
}
