// padina-qa template (XCTest, macOS). Copy into each test target that holds scenario tests.
// Scenario tests are named test_<LETTERS><DIGITS>_<what>, e.g. test_Q01_confirmedMoveIsSilent,
// and subclass QACase. Each writes "<ID> <RESULT> <test name>" to $QA_RESULTS and every failure message
// (expected ones too) as "<ID>\t<file:line>\t<message>" to $QA_NOTES (both set by Scripts/qa.sh). Evidence for
// the round report goes to $QA_EVIDENCE/<ID>/: what the test attaches with evidence(...), plus one test-<name>.json
// (result, seconds) per test, for PASS and FAIL alike.
import Foundation
import XCTest

class QACase: XCTestCase {
    /// "XFAIL" | "XPASS" | "SKIP" | "HARNESS", set by the helpers below.
    var qaMark: String?
    /// knownBug blocks whose asserts all passed; XCTest records one "expected failure" failure for each.
    private var qaFixed = 0

    /// Per-test temp dir under $QA_SANDBOX (qa.sh) or $TMPDIR. Point every state path of the app here.
    lazy var sandbox: URL = {
        let root = ProcessInfo.processInfo.environment["QA_SANDBOX"] ?? NSTemporaryDirectory()
        let url = URL(fileURLWithPath: root).appendingPathComponent(UUID().uuidString)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }()

    /// Attach an input, output or log to this scenario's evidence (kept for PASS and FAIL). Start the name with
    /// given-, when- or then- to show it under that step. Text over 64 KB is cut. Never attach secrets or real user data.
    func evidence(_ name: String, _ text: String) {
        let data = Data(text.utf8)
        QAResults.evidence(self.name, name, data.count > 65_536 ? data.prefix(65_536) + Data("\n… (cut at 64 KB)".utf8) : data)
    }

    /// Attach a screenshot (PNG) of the sandboxed UI under test; over 2 MB it is replaced by a note.
    func evidence(_ name: String, png: Data) {
        if png.count > 2_097_152 { evidence(name + ".skipped.txt", "screenshot over 2 MB, not kept"); return }
        QAResults.evidence(self.name, name.hasSuffix(".png") ? name : name + ".png", png)
    }

    override func tearDown() {
        let failures = testRun?.totalFailureCount ?? 0
        // XPASS only when the fixed knownBug blocks are the test's only failures; anything else failing is FAIL.
        // A test skipped by any XCTSkip is SKIP, never PASS.
        let result = failures > 0 ? (qaMark == "XPASS" && failures == qaFixed ? "XPASS" : "FAIL")
            : (testRun?.hasBeenSkipped == true ? "SKIP" : (qaMark ?? "PASS"))
        QAResults.record(name, result)
        let method = name.range(of: "test_[A-Za-z0-9_]+", options: .regularExpression).map { String(name[$0]) } ?? "test"
        let secs = testRun?.startDate.map { Date().timeIntervalSince($0) } ?? 0
        let info = "{\"test\": \"\(method)\", \"result\": \"\(result)\", \"seconds\": \(String(format: "%.3f", secs))}\n"
        QAResults.evidence(name, "test-\(method).json", Data(info.utf8))
        super.tearDown()
    }

    override func record(_ issue: XCTIssue) {
        QAResults.note(name, issue)
        super.record(issue)
    }

    /// Slow scenarios run only in `qa.sh full`.
    func slowOnly() throws {
        if ProcessInfo.processInfo.environment["QA_SLOW"] != "1" {
            qaMark = "SKIP"
            throw XCTSkip("slow tier")
        }
    }

    private func bump(_ mark: String) {   // strongest wins: HARNESS > XPASS > XFAIL
        let rank = ["XFAIL": 1, "XPASS": 2, "HARNESS": 3]
        if rank[mark, default: 0] > rank[qaMark ?? "", default: 0] { qaMark = mark }
    }

    /// Wrap ONLY the asserts that encode an open bug. While the bug lives they fail as expected (XFAIL, run stays
    /// green); the day it is fixed they pass (XPASS, the run fails) so the wrapper must be removed and the label flipped.
    /// A failure message containing "HARNESS:" stays a real failure (broken test setup, not the bug).
    func knownBug(_ id: String, _ ref: String, _ asserts: () -> Void) {
        let f = BugFlags()
        let options = XCTExpectedFailure.Options()
        options.issueMatcher = { issue in
            if issue.compactDescription.contains("HARNESS:") { f.harness = true; return false }
            f.bug = true
            return true
        }
        XCTExpectFailure("\(id): \(ref)", options: options) { asserts() }
        if !f.harness && !f.bug { qaFixed += 1 }
        bump(f.harness ? "HARNESS" : f.bug ? "XFAIL" : "XPASS")
    }
}

final class BugFlags: @unchecked Sendable { var bug = false; var harness = false }

enum QAResults {
    /// One O_APPEND write per line, so parallel test workers never interleave.
    static func record(_ testName: String, _ result: String) {
        guard let id = scenarioID(testName) else { return }
        append("QA_RESULTS", "\(id) \(result) \(testName)\n")
    }

    /// Failure message for the round report: file name (no path) and line, one line, capped.
    static func note(_ testName: String, _ issue: XCTIssue) {
        guard let id = scenarioID(testName) else { return }
        let loc = issue.sourceCodeContext.location.map { "\($0.fileURL.lastPathComponent):\($0.lineNumber)" } ?? "-"
        let msg = issue.compactDescription.replacingOccurrences(of: "\n", with: " ").replacingOccurrences(of: "\t", with: " ")
        append("QA_NOTES", "\(id)\t\(loc)\t\(msg.prefix(400))\n")
    }

    /// $QA_EVIDENCE/<ID>/<name> (name reduced to [A-Za-z0-9._-]).
    static func evidence(_ testName: String, _ name: String, _ data: Data) {
        guard let root = ProcessInfo.processInfo.environment["QA_EVIDENCE"], !root.isEmpty,
              let id = scenarioID(testName) else { return }
        let safe = String(name.map { $0.isLetter || $0.isNumber || ".-_".contains($0) ? $0 : "_" })
        let dir = URL(fileURLWithPath: root).appendingPathComponent(id)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try? data.write(to: dir.appendingPathComponent(safe))
    }

    private static func scenarioID(_ testName: String) -> String? {
        guard let re = try? NSRegularExpression(pattern: "test_([A-Z]+)([0-9]+[a-z]?)_"),
              let m = re.firstMatch(in: testName, range: NSRange(testName.startIndex..., in: testName)),
              let a = Range(m.range(at: 1), in: testName), let b = Range(m.range(at: 2), in: testName) else { return nil }
        return "\(testName[a])-\(testName[b])"
    }

    private static func append(_ variable: String, _ line: String) {
        guard let path = ProcessInfo.processInfo.environment[variable], !path.isEmpty else { return }
        let fd = open(path, O_WRONLY | O_APPEND | O_CREAT, 0o644)
        guard fd >= 0 else { return }
        _ = line.withCString { write(fd, $0, strlen($0)) }
        close(fd)
    }
}
