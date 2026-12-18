import XCTest
import SystemConfiguration
@testable import LanGuardFeature

final class QAInterfaceTests: QACase {

    private func ni(_ bsd: String, _ hw: String, svc: String? = nil, wifi: Bool = false) -> NetInterface {
        NetInterface(bsdName: bsd, displayName: hw, isWiFi: wifi, serviceName: svc)
    }

    // MARK: IN

    func test_IN01_settingsLabelInEveryNamingCase() {
        let rows: [(String, NetInterface, String)] = [
            ("renamed", ni("en8", "Realtek USB LAN", svc: "Dock LAN"), "Dock LAN  (Realtek USB LAN, en8)"),
            ("service nil", ni("en1", "Thunderbolt 1"), "Thunderbolt 1  (en1)"),
            ("case-only", ni("en1", "Thunderbolt 1", svc: "THUNDERBOLT 1"), "Thunderbolt 1  (en1)"),
            ("service has hw suffix", ni("en2", "Ethernet Adapter (en2)", svc: "Ethernet Adapter (en2)"), "Ethernet Adapter  (en2)"),
            ("hw suffix, other service", ni("en2", "Ethernet Adapter (en2)", svc: "Office"), "Office  (Ethernet Adapter, en2)"),
            ("padded service", ni("en8", "Realtek USB LAN", svc: "  Dock LAN  "), "Dock LAN  (Realtek USB LAN, en8)"),
            ("hebrew", ni("en5", "USB LAN", svc: "רשת משרד"), "רשת משרד  (USB LAN, en5)"),
            ("wifi", ni("en0", "Wi-Fi", svc: "Wi-Fi", wifi: true), "Wi-Fi  (en0)"),
        ]
        evidence("given-table.txt", rows.map { "\($0.0): bsd=\($0.1.bsdName) hw=\($0.1.displayName) svc=\($0.1.serviceName ?? "nil")" }.joined(separator: "\n"))
        var out = ""
        for (what, i, want) in rows {
            out += "\(what): [\(i.label)]\n"
            XCTAssertEqual(i.label, want, what)
            XCTAssertEqual(i.label.components(separatedBy: i.bsdName).count - 1, 1, "\(what): bsd id exactly once")
        }
        evidence("then-labels.txt", out)
    }

    func test_IN02_bannerNameIsServiceOrHardwareNeverBsd() {
        let rows: [(String, NetInterface, String)] = [
            ("renamed", ni("en8", "USB 10/100/1000 LAN", svc: "Anker 1GB"), "Anker 1GB"),
            ("not renamed", ni("en8", "USB 10/100/1000 LAN"), "USB 10/100/1000 LAN"),
            ("blank service", ni("en8", "USB 10/100/1000 LAN", svc: "   "), "USB 10/100/1000 LAN"),
            ("hw suffix", ni("en8", "USB 10/100/1000 LAN (en8)"), "USB 10/100/1000 LAN"),
        ]
        evidence("given-table.txt", rows.map { "\($0.0): hw=\($0.1.displayName) svc=\($0.1.serviceName ?? "nil")" }.joined(separator: "\n"))
        var out = ""
        for (what, i, want) in rows {
            out += "\(what): [\(i.name)]\n"
            XCTAssertEqual(i.name, want, what)
            XCTAssertFalse(i.name.contains("en8"), what)
        }
        evidence("then-names.txt", out)
    }

    func test_IN03_onlyOwnSuffixStrippedServiceTrimmed() {
        let a = ni("en2", "Ethernet Adapter (en3)")
        let b = ni("en2", "Ethernet Adapter (en2)")
        let c = ni("en2", "Ethernet", svc: "  Anker  ")
        evidence("given-table.txt", "A hw=Ethernet Adapter (en3) bsd=en2\nB hw=Ethernet Adapter (en2) bsd=en2\nC hw=Ethernet svc=\"  Anker  \"")
        evidence("then-labels.txt", "A [\(a.label)]\nB [\(b.label)]\nC \(InterfaceCatalog.names(c))")
        XCTAssertEqual(a.label, "Ethernet Adapter (en3)  (en2)")
        XCTAssertEqual(b.label, "Ethernet Adapter  (en2)")
        let n = InterfaceCatalog.names(c)
        XCTAssertEqual(n.primary, "Anker")
        XCTAssertEqual(n.hardware, "Ethernet")
    }

    func test_IN04_newlineOnlyServiceNameIsNoName() {
        var log = ""
        // tab row: trimming .whitespaces covers it
        let tab = ni("en8", "Realtek USB LAN", svc: "\t")
        log += "tab: primary=\(InterfaceCatalog.names(tab).primary.debugDescription) label=\(tab.label.debugDescription)\n"
        XCTAssertEqual(InterfaceCatalog.names(tab).primary, "Realtek USB LAN")
        XCTAssertNil(InterfaceCatalog.names(tab).hardware)
        XCTAssertEqual(tab.label, "Realtek USB LAN  (en8)")
        let nl = ni("en8", "Realtek USB LAN", svc: "\n")
        let n = InterfaceCatalog.names(nl)
        log += "newline: primary=\(n.primary.debugDescription) hardware=\(String(describing: n.hardware)) label=\(nl.label.debugDescription)\n"
        evidence("given-input.txt", "hw=Realtek USB LAN bsd=en8 service=\"\\n\" and \"\\t\"")
        evidence("then-output.txt", log)
        knownBug("IN-04", "trim excludes newlines (InterfaceCatalog.swift:84)") {
            XCTAssertEqual(n.primary, "Realtek USB LAN")
            XCTAssertNil(n.hardware)
            XCTAssertEqual(nl.label, "Realtek USB LAN  (en8)")
        }
    }

    // MARK: SC

    private struct Svc { let bsd: String; let name: String; let enabled: Bool }

    /// Independent oracle: this Mac's services straight from SCPreferences.
    private func oracle() -> [Svc] {
        guard let prefs = SCPreferencesCreate(nil, "QA-oracle" as CFString, nil),
              let all = SCNetworkServiceCopyAll(prefs) as? [SCNetworkService] else { return [] }
        return all.compactMap { s in
            guard let i = SCNetworkServiceGetInterface(s), let b = SCNetworkInterfaceGetBSDName(i) as String?,
                  let n = SCNetworkServiceGetName(s) as String?, !n.isEmpty else { return nil }
            return Svc(bsd: b, name: n, enabled: SCNetworkServiceGetEnabled(s))
        }
    }

    func test_SC01_serviceNamesMapsEnabledServicePerBsd() {
        let map = InterfaceCatalog.serviceNames()
        let o = oracle()
        let dup = Dictionary(grouping: o, by: \.bsd).filter { $0.value.contains { $0.enabled } && $0.value.contains { !$0.enabled } }
        evidence("given-oracle.txt", o.map { "\($0.bsd)\t\($0.name)\tenabled=\($0.enabled)" }.joined(separator: "\n"))
        evidence("then-map.txt", map.sorted { $0.key < $1.key }.map { "\($0.key)\t\($0.value)" }.joined(separator: "\n")
                 + (dup.isEmpty ? "\nnote: no enabled+disabled duplicate-bsd pair on this Mac" : "\nenabled+disabled pairs: \(dup.keys.sorted())"))
        for (k, v) in map {
            XCTAssertFalse(v.isEmpty, "empty name for \(k)")
            XCTAssertTrue(o.contains { $0.bsd == k }, "key \(k) without a service in the oracle")
        }
        for b in Set(o.map(\.bsd)) {
            guard let v = map[b] else { XCTFail("missing \(b)"); continue }
            let mine = o.filter { $0.bsd == b }
            let enabled = mine.filter(\.enabled)
            if !enabled.isEmpty { XCTAssertTrue(enabled.contains { $0.name == v }, "\(b): \(v) is not an enabled service name") }
            else { XCTAssertTrue(mine.contains { $0.name == v }, "\(b): \(v)") }
        }
    }

    func test_SC02_allSortedAttachesServiceNamesAndPartitions() {
        let all = InterfaceCatalog.all(), wired = InterfaceCatalog.wired(), wifi = InterfaceCatalog.wifi()
        let map = InterfaceCatalog.serviceNames()
        evidence("then-all.txt", all.map { "\($0.bsdName)\twifi=\($0.isWiFi)\thw=\($0.displayName)\tsvc=\($0.serviceName ?? "nil")" }.joined(separator: "\n")
                 + "\ntypes present: wired=\(wired.count) wifi=\(wifi.count)")
        XCTAssertEqual(all.map(\.bsdName), all.map(\.bsdName).sorted())
        XCTAssertEqual(Set(all.map(\.bsdName)).count, all.count, "duplicate bsd")
        for i in all {
            XCTAssertEqual(i.serviceName, map[i.bsdName], i.bsdName)
            XCTAssertFalse(i.bsdName.isEmpty); XCTAssertFalse(i.displayName.isEmpty)
        }
        XCTAssertTrue(wifi.allSatisfy(\.isWiFi)); XCTAssertTrue(wired.allSatisfy { !$0.isWiFi })
        XCTAssertTrue(Set(wired.map(\.bsdName)).isDisjoint(with: wifi.map(\.bsdName)))
        XCTAssertEqual(Set(wired.map(\.bsdName)).union(wifi.map(\.bsdName)), Set(all.map(\.bsdName)))
        let hasWiFiHW = (SCNetworkInterfaceCopyAll() as? [SCNetworkInterface] ?? []).contains {
            (SCNetworkInterfaceGetInterfaceType($0) as String?) == (kSCNetworkInterfaceTypeIEEE80211 as String) }
        if hasWiFiHW { XCTAssertGreaterThanOrEqual(all.count, 1) } else { evidence("then-note.txt", "no Wi-Fi hardware on this Mac: count assert skipped") }
    }

    func test_SC03_allIsFastEnoughForSwitchingPath() {
        let first = InterfaceCatalog.all()  // warm-up
        var times: [Double] = []
        var same = true
        for _ in 0..<100 {
            let t0 = ContinuousClock.now
            let r = InterfaceCatalog.all()
            let d = ContinuousClock.now - t0
            times.append(Double(d.components.seconds) * 1000 + Double(d.components.attoseconds) / 1e15)
            if r != first { same = false }
        }
        let total = times.reduce(0, +), mean = total / 100
        evidence("then-timing.txt", String(format: "calls=100 total=%.1f ms mean=%.2f ms/call max=%.2f ms identical=%@", total, mean, times.max() ?? 0, "\(same)"))
        XCTAssertLessThan(mean, 250)
        XCTAssertTrue(same, "results differ between calls")
    }

    func test_SC04_allIsStableUnderConcurrency() {
        let baseline = InterfaceCatalog.all()
        let lock = NSLock()
        var bad = 0
        DispatchQueue.concurrentPerform(iterations: 8) { _ in
            for _ in 0..<25 where InterfaceCatalog.all() != baseline { lock.lock(); bad += 1; lock.unlock() }
        }
        evidence("then-result.txt", "8 x 25 calls, differing results: \(bad), baseline count \(baseline.count)")
        XCTAssertEqual(bad, 0)
    }
}
