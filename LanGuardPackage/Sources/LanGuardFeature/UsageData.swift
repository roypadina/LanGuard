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

    private static let enabledKey = "usageDataEnabled"
    private static let installKey = "usageDataInstallID"
    private static let countsKey = "usageDataCounts"
    private static let sentDayKey = "usageDataSentDay"
    private static let firstSeenKey = "usageDataFirstSeen"  // first launch of a build with the switch: no report in the first 24 h
    static let lastReportKey = "usageDataLastReport"  // the last report as sent (JSON), for anyone who wants to look
    private static var retryAfter = Date.distantPast

    static var enabled: Bool {
        // bool(forKey:) also reads `defaults write … usageDataEnabled NO` (a string) as off.
        get { UserDefaults.standard.object(forKey: enabledKey) == nil || UserDefaults.standard.bool(forKey: enabledKey) }
        set {
            UserDefaults.standard.set(newValue, forKey: enabledKey)
            // Off: the id and pending counts go, nothing is sent, not even an "opted out" event. On again = a new id.
            if !newValue { for key in [installKey, countsKey, sentDayKey, lastReportKey] { UserDefaults.standard.removeObject(forKey: key) } }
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

    /// Call often (each app tick): sends at most once per UTC day, retries a failure after an hour.
    static func sendIfDue(installDate: Date?, settings: @autoclosure () -> [String: String], now: Date = Date()) {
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
            "settings": settings,
            "counts": counts,
            "otherApps": otherApps(),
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
