// Changelog 1.0.0 — shared by GuideKit and UpdateKit. Vendor one copy.
// nonisolated: it also builds in an app target whose default isolation is the main actor.
import Foundation

/// A marketing version as numbers: "v1.2" == "1.2.0" == "1.2.0-beta.1" (a pre-release counts as its release).
/// "NEXT", "" or anything without a leading number does not parse: that page is unreleased.
nonisolated struct GuideVersion: Comparable, Sendable {
    let parts: [Int]

    init?(_ text: String) {
        var t = Substring(text.trimmingCharacters(in: .whitespaces))
        if t.first == "v" || t.first == "V" { t = t.dropFirst() }
        if let cut = t.firstIndex(where: { $0 == "-" || $0 == "+" }) { t = t[..<cut] }
        let numbers = t.split(separator: ".", omittingEmptySubsequences: false).map { Int($0) }
        guard !numbers.isEmpty, numbers.allSatisfy({ $0 != nil }) else { return nil }
        parts = numbers.compactMap { $0 }
    }

    private func padded(_ count: Int) -> [Int] { parts + Array(repeating: 0, count: max(0, count - parts.count)) }
    static func == (a: Self, b: Self) -> Bool {
        let n = max(a.parts.count, b.parts.count)
        return a.padded(n) == b.padded(n)
    }
    static func < (a: Self, b: Self) -> Bool {
        let n = max(a.parts.count, b.parts.count)
        return a.padded(n).lexicographicallyPrecedes(b.padded(n))
    }
}

nonisolated struct ChangelogSection: Equatable, Sendable {
    let version: String
    let date: String?
    let body: String

    var heading: String { [version, date].compactMap { $0 }.joined(separator: " — ") }
}

nonisolated struct Changelog: Sendable {
    let releases: [ChangelogSection]
    let isVersioned: Bool
    private let legacyBody: String?

    init(_ text: String) {
        var lines = text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).map(String.init)
        while let last = lines.last, last.trimmingCharacters(in: .whitespaces).isEmpty
                || last.range(of: #"^ {0,3}\[[^\]]+\]:[ \t]*\S"#, options: .regularExpression) != nil {
            lines.removeLast()
        }

        var sections: [(GuideVersion, ChangelogSection)] = []
        var heading: (version: String, date: String?)?
        var body: [String] = []
        var hasReleaseHeadings = false
        func finishSection() {
            guard let heading, let version = GuideVersion(heading.version),
                  !sections.contains(where: { $0.0 == version }) else { return }
            let content = body.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
            sections.append((version, ChangelogSection(version: heading.version, date: heading.date, body: content)))
        }

        var fence: Character?
        for line in lines {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if let marker = trimmed.first, trimmed.hasPrefix("```") || trimmed.hasPrefix("~~~") {
                if fence == marker { fence = nil }
                else if fence == nil { fence = marker }
                body.append(line)
                continue
            }
            guard fence == nil, line.hasPrefix("## ") else {
                body.append(line)
                continue
            }
            finishSection()
            body.removeAll(keepingCapacity: true)
            let parts = line.dropFirst(3).components(separatedBy: " - ")
            let name = parts[0].trimmingCharacters(in: .whitespaces)
            let version = name.hasPrefix("[") && name.hasSuffix("]") ? String(name.dropFirst().dropLast()) : name
            hasReleaseHeadings = hasReleaseHeadings || GuideVersion(version) != nil || version.lowercased() == "unreleased"
            heading = (version, parts.dropFirst().first)
        }
        finishSection()

        isVersioned = hasReleaseHeadings
        releases = sections.sorted { $0.0 > $1.0 }.map(\.1)
        let unversioned = lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        legacyBody = hasReleaseHeadings || unversioned.isEmpty ? nil : unversioned
    }

    func sections(newerThan installed: String, upTo offered: String) -> [ChangelogSection] {
        guard let lower = GuideVersion(installed), let upper = GuideVersion(offered), lower < upper else { return [] }
        if let legacyBody { return [ChangelogSection(version: offered, date: nil, body: legacyBody)] }
        return releases.filter {
            guard let version = GuideVersion($0.version) else { return false }
            return lower < version && version <= upper
        }
    }
}
