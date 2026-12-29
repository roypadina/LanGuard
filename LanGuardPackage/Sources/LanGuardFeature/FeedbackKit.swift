import AppKit
import SwiftUI

// Kit file: no MeetAlert types, so it copies as is to the next app. The app supplies `FeedbackKit.app`,
// a window presenter and its extra diagnostics lines.

/// Where a report goes. `endpoint` empty = no relay: the form opens GitHub's own issue form instead.
struct FeedbackApp {
    var name: String  // "MeetAlert"
    var slug: String  // relay key; the relay maps it to the repo (never trusts a repo from the client)
    var repo: String  // "roypadina/MeetAlert", for the GitHub fallback and links
    var bugTemplate = "bug_report.yml", bugField = "what-happened"  // issue-form file + the field the details prefill
    var featureTemplate = "feature_request.yml", featureField = "problem"
    /// Release builds get it from Info.plist `FeedbackEndpoint` (build.sh, FEEDBACK_ENDPOINT); the repo has none, so forks and
    /// source builds never post to the maintainer's relay. Empty = no relay: browser fallback, no usage data.
    var compiledEndpoint = Bundle.main.object(forInfoDictionaryKey: "FeedbackEndpoint") as? String ?? ""
    var diagnostics: () -> [String] = { [] }  // app-specific, non-identifying (permission states, feature on/off)
    var recentLog: () -> [String] = { [] }  // last lines of the app's own log, already redacted; opt-in per bug report
    var present: (NSWindow) -> Void = { $0.makeKeyAndOrderFront(nil) }
    var supporterNote = ""  // feature form only, e.g. a Ko-fi perk line; empty = hidden
    var onBugSent: () -> Void = {}  // a bug report reached GitHub (relay only); the app may hold its tip card

    /// Dev override (`defaults write <bundle> feedbackEndpoint http://127.0.0.1:8787`), loopback only.
    var endpoint: String {
        if let dev = UserDefaults.standard.string(forKey: "feedbackEndpoint"),
           let host = URL(string: dev)?.host, ["127.0.0.1", "localhost", "::1"].contains(host) { return dev }
        return compiledEndpoint
    }
}

enum FeedbackKind: String, Codable, CaseIterable {
    case bug, feature

    var menuTitle: String { self == .bug ? "Report a Bug…" : "Request a Feature…" }
    var intro: String {
        self == .bug ? "Something not working as it should? Describe it and I'll look into it."
                     : "Missing something? Describe what you're trying to do. Good ideas usually ship fast."
    }
    var titlePrompt: String { self == .bug ? "Short summary of the problem" : "Short summary of the idea" }
    var detailsPrompt: String {
        self == .bug ? "What happened, and what did you expect instead? Steps to make it happen again help a lot."
                     : "What are you trying to do, and what would you like the app to do?"
    }
}

/// When the feedback card may ask (state.json → feedbackPrompt). Pure, so tests drive it with any clock.
struct FeedbackPromptState: Codable, Equatable {
    enum Answer: Equatable { case report(FeedbackKind), notNow, never }

    var shownAt: [Date] = []  // every ask, lifetime (capped at 3)
    var quietUntil: Date?
    var never = false
    var bugSentAt: Date?  // last bug report sent through the relay, and the app version it was sent from
    var bugSentVersion: String?

    static let day: TimeInterval = 24 * 3600
    static let lifetimeAsks = 3

    init() {}

    init(from decoder: Decoder) throws {  // tolerant: a missing key must not reset the rest
        let c = try decoder.container(keyedBy: CodingKeys.self)
        shownAt = try c.decodeIfPresent([Date].self, forKey: .shownAt) ?? []
        quietUntil = try c.decodeIfPresent(Date.self, forKey: .quietUntil)
        never = try c.decodeIfPresent(Bool.self, forKey: .never) ?? false
        bugSentAt = try c.decodeIfPresent(Date.self, forKey: .bugSentAt)
        bugSentVersion = try c.decodeIfPresent(String.self, forKey: .bugSentVersion)
    }

    /// First ask after ≥ 7 days and ≥ `minUses` real uses; then ≥ 60 days apart, 3 asks per install at most.
    /// `otherCardShownAt` = the app's other card (Ko-fi): never within 14 days of it.
    func mayAsk(now: Date, installDate: Date, uses: Int, minUses: Int = 10, otherCardShownAt: Date?) -> Bool {
        guard !never, now >= installDate.addingTimeInterval(7 * Self.day), uses >= minUses,
              shownAt.count < Self.lifetimeAsks else { return false }
        if let quietUntil, now < quietUntil { return false }
        if let last = shownAt.max(), now < last.addingTimeInterval(60 * Self.day) { return false }
        if let otherCardShownAt, now < otherCardShownAt.addingTimeInterval(14 * Self.day) { return false }
        return true
    }

    mutating func recordShown(_ now: Date) { shownAt.append(now) }

    mutating func recordBugSent(now: Date, appVersion: String) { bugSentAt = now; bugSentVersion = appVersion }

    /// No tip ask while a bug they reported is unfixed: until another version runs or 30 days pass.
    func holdsSupportAsk(now: Date, appVersion: String) -> Bool {
        guard let bugSentAt else { return false }
        return appVersion == bugSentVersion && now < bugSentAt.addingTimeInterval(30 * Self.day)
    }

    /// Report = quiet 120 days (they already talk to us); not now or no answer = 60 days; never = for good.
    mutating func record(_ answer: Answer, now: Date) {
        switch answer {
        case .report: quietUntil = now.addingTimeInterval(120 * Self.day)
        case .notNow: quietUntil = now.addingTimeInterval(60 * Self.day)
        case .never: never = true
        }
    }
}

/// Sends a report to the relay, or builds the GitHub fallback URL.
enum FeedbackClient {
    struct Sent: Decodable { let number: Int; let url: URL }

    enum Failure: Error, Equatable {
        case offline, busy, server

        var message: String {
            switch self {
            case .offline: "Couldn't reach the feedback server. Check your connection and try again, or open the report on GitHub."
            case .busy: "Too many reports from this network right now. Try again later, or open the report on GitHub."
            case .server: "The feedback server couldn't take the report. Try again, or open it on GitHub."
            }
        }
    }

    /// "MeetAlert 1.16.0 (37) · macOS 27.2 · Apple Silicon" + the app's own lines.
    static func diagnostics(_ app: FeedbackApp) -> [String] {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        let os = ProcessInfo.processInfo.operatingSystemVersion
        let osText = "macOS \(os.majorVersion).\(os.minorVersion)" + (os.patchVersion > 0 ? ".\(os.patchVersion)" : "")
        return ["\(app.name) \(version) (\(build)) · \(osText) · \(UsageData.arch == "arm64" ? "Apple Silicon" : "Intel")"] + app.diagnostics()
    }

    static func send(_ app: FeedbackApp, kind: FeedbackKind, title: String, details: String,
                     diagnostics: [String]?, log: [String]?, openedSeconds: Int) async -> Result<Sent, Failure> {
        guard let url = URL(string: app.endpoint)?.appendingPathComponent("v1/issue") else { return .failure(.server) }
        var request = UsageData.post(url, slug: app.slug)
        let body: [String: Any] = ["app": app.slug, "kind": kind.rawValue, "title": title, "details": details,
                                   "diagnostics": diagnostics ?? [], "log": log ?? [], "openedSeconds": openedSeconds,
                                   "website": ""]  // honeypot: always empty from the app; bots fill it
        request.httpBody = try? JSONSerialization.data(withJSONObject: body)
        guard let (data, response) = try? await UsageData.session.data(for: request),
              let status = (response as? HTTPURLResponse)?.statusCode else { return .failure(.offline) }
        if status == 429 { return .failure(.busy) }
        // The response is a trust boundary: only ever open a github.com issue link from it.
        guard (200..<300).contains(status), let sent = try? JSONDecoder().decode(Sent.self, from: data),
              sent.url.scheme == "https", sent.url.host == "github.com" else { return .failure(.server) }
        return .success(sent)
    }

    /// GitHub's own issue form, prefilled (the person needs a GitHub account there). Field ids come from the
    /// repo's .github/ISSUE_TEMPLATE files; details are cut to keep the URL well under GitHub's limit.
    static func githubURL(_ app: FeedbackApp, kind: FeedbackKind, title: String, details: String, diagnostics: [String]?,
                          log: [String]? = nil) -> URL {
        var text = String(details.prefix(3000))
        if let diagnostics, !diagnostics.isEmpty { text += "\n\n" + diagnostics.joined(separator: "\n") }
        if let log, !log.isEmpty { text += "\n\n```\n" + log.suffix(10).joined(separator: "\n") + "\n```" }  // the URL has room for ~10
        var c = URLComponents(string: "https://github.com/\(app.repo)/issues/new")!
        // Cut by encoded length, not characters: Hebrew is 6 URL bytes per letter, an emoji 12.
        repeat {
            c.queryItems = [URLQueryItem(name: "template", value: kind == .bug ? app.bugTemplate : app.featureTemplate),
                            URLQueryItem(name: "title", value: String(title.prefix(120))),
                            URLQueryItem(name: kind == .bug ? app.bugField : app.featureField, value: text)]
            if c.url!.absoluteString.utf8.count <= 6000 { break }
            text = String(text.dropLast(max(1, text.count / 10)))
        } while !text.isEmpty
        return c.url!
    }
}

/// The report that is typed and not sent yet. Written on every edit, so a quit, an update or a crash loses nothing.
/// It stays in the app's own preferences file on this Mac (readable by the user only) and is never part of the usage data.
struct FeedbackDraft: Codable, Equatable {
    var title: String, details: String, includeDiagnostics: Bool, includeLog: Bool

    @MainActor static var defaults = UserDefaults.standard  // tests use their own
    static let key = "feedbackDraft"

    @MainActor static var stored: FeedbackDraft? {
        get { defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(FeedbackDraft.self, from: $0) } }
        set {
            if let newValue { defaults.set(try? JSONEncoder().encode(newValue), forKey: key) } else { defaults.removeObject(forKey: key) }
        }
    }
}

/// The one Send Feedback window. Reopening brings it forward with the requested kind.
@MainActor
enum FeedbackWindow {
    private static var window: NSWindow?
    private static var model: FeedbackFormModel?
    static var app = FeedbackApp(name: "App", slug: "app", repo: "")

    static func show(_ kind: FeedbackKind) {
        if let window, let model {
            guard model.phase.isDone else {
                if model.phase != .sending { model.kind = kind }
                return app.present(window)
            }
            window.close()  // "Thanks" from the last report: start a fresh form
        }
        let model = FeedbackFormModel(app: app, kind: kind)
        model.keepDraft()
        let host = NSHostingController(rootView: FeedbackForm(model: model))
        host.sizingOptions = .preferredContentSize
        let w = NSWindow(contentViewController: host)
        w.title = "\(app.name) Feedback"
        w.styleMask = [.titled, .closable]
        w.isReleasedWhenClosed = false
        w.center()
        model.close = { [weak w] in w?.close() }
        var observer: NSObjectProtocol?
        observer = NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: w, queue: .main) { _ in
            MainActor.assumeIsolated {  // the typed text stays in `FeedbackDraft.stored` for the next open (MOD-6: nothing is lost)
                window = nil
                Self.model = nil
                if let observer { NotificationCenter.default.removeObserver(observer) }
            }
        }
        window = w
        Self.model = model
        app.present(w)
    }
}

@MainActor @Observable
final class FeedbackFormModel {
    enum Phase: Equatable {
        case editing, sending, sent(Int, URL), failed(FeedbackClient.Failure)
        var isDone: Bool { if case .sent = self { true } else { false } }
    }

    let app: FeedbackApp
    var kind: FeedbackKind
    var title = "" { didSet { saveDraft() } }
    var details = "" { didSet { saveDraft() } }
    var includeDiagnostics = true { didSet { saveDraft() } }
    var includeLog = false { didSet { saveDraft() } }  // off by default: even redacted, a log says when you had meetings
    var phase = Phase.editing
    var close: () -> Void = {}
    private var opened = Date()
    private var keepsDraft = false

    init(app: FeedbackApp, kind: FeedbackKind) {
        self.app = app
        self.kind = kind
    }

    /// Puts the stored draft back and stores every edit from now on. Only the window calls it: a form made for a picture never touches a draft.
    func keepDraft() {
        if let draft = FeedbackDraft.stored {
            (title, details) = (draft.title, draft.details)
            (includeDiagnostics, includeLog) = (draft.includeDiagnostics, draft.includeLog)
            opened = Date(timeIntervalSinceNow: -3)  // written earlier: don't let the relay's 3-second bot check refuse it
        }
        keepsDraft = true
    }

    private func saveDraft() {
        guard keepsDraft else { return }
        FeedbackDraft.stored = title.isEmpty && details.isEmpty ? nil
            : FeedbackDraft(title: title, details: details, includeDiagnostics: includeDiagnostics, includeLog: includeLog)
    }

    /// The window may have closed mid-send: never offer the same report again, but keep a newer text typed since.
    func dropSentDraft() {
        guard keepsDraft, let draft = FeedbackDraft.stored, draft.title == title, draft.details == details else { return }
        FeedbackDraft.stored = nil
    }

    var hasRelay: Bool { !app.endpoint.isEmpty }
    static let titleLimit = 120, detailsLimit = 4000  // same caps as the relay
    var diagnostics: [String] { FeedbackClient.diagnostics(app) }
    var log: [String] { app.recentLog() }
    private var attachedLog: [String]? { kind == .bug && includeLog ? log : nil }
    var canSend: Bool {
        !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !details.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && phase != .sending
    }

    func send() {
        guard canSend else { return }
        guard hasRelay else { return openOnGitHub() }
        phase = .sending
        let (kind, title, details) = (kind, title.trimmingCharacters(in: .whitespacesAndNewlines), details)
        let diagnostics = includeDiagnostics ? diagnostics : nil
        let log = attachedLog
        let seconds = Int(Date().timeIntervalSince(opened))
        Task {
            switch await FeedbackClient.send(app, kind: kind, title: title, details: details,
                                             diagnostics: diagnostics, log: log, openedSeconds: seconds) {
            case .success(let sent):
                phase = .sent(sent.number, sent.url)
                if kind == .bug { app.onBugSent() }
                dropSentDraft()
                AccessibilityNotification.Announcement("Sent. Issue \(sent.number) is open on GitHub.").post()
            case .failure(let failure):
                phase = .failed(failure)
                AccessibilityNotification.Announcement(failure.message).post()
            }
        }
    }

    func openOnGitHub() {
        NSWorkspace.shared.open(FeedbackClient.githubURL(app, kind: kind, title: title, details: details,
                                                         diagnostics: includeDiagnostics ? diagnostics : nil, log: attachedLog))
        title = ""
        details = ""
        close()
    }
}

struct FeedbackForm: View {
    @Bindable var model: FeedbackFormModel
    @FocusState private var titleFocused: Bool

    var body: some View {
        Group {
            if case let .sent(number, url) = model.phase {
                sent(number: number, url: url)
            } else {
                form
            }
        }
        .frame(width: 500)
    }

    private var form: some View {
        VStack(alignment: .leading, spacing: 12) {
            Picker("Kind", selection: $model.kind) {
                Text("Bug Report").tag(FeedbackKind.bug)
                Text("Feature Request").tag(FeedbackKind.feature)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            Text(model.kind.intro).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            TextField("Title", text: $model.title, prompt: Text(model.kind.titlePrompt).foregroundStyle(.tertiary))
                .focused($titleFocused)
                .onChange(of: model.title) { _, t in if t.count > FeedbackFormModel.titleLimit { model.title = String(t.prefix(FeedbackFormModel.titleLimit)) } }
            ZStack(alignment: .topLeading) {
                TextEditor(text: $model.details)
                    .font(.body)
                    .scrollContentBackground(.hidden)
                    .padding(.vertical, 6).padding(.horizontal, 2)
                    .accessibilityLabel("Details")
                if model.details.isEmpty {
                    Text(model.kind.detailsPrompt).foregroundStyle(.tertiary)
                        .padding(.vertical, 6).padding(.horizontal, 7)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
            .frame(height: 150)
            .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 6))
            .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Color(nsColor: .separatorColor)))
            .onChange(of: model.details) { _, t in if t.count > FeedbackFormModel.detailsLimit { model.details = String(t.prefix(FeedbackFormModel.detailsLimit)) } }
            if model.details.count > FeedbackFormModel.detailsLimit - 500 {
                Text("\(model.details.count) of \(FeedbackFormModel.detailsLimit) characters").font(.caption).foregroundStyle(.secondary)
            }
            if model.kind == .feature, !model.app.supporterNote.isEmpty {
                Text(model.app.supporterNote).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Toggle(isOn: $model.includeDiagnostics) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Include app and Mac details")
                    Text(model.diagnostics.joined(separator: " · ")).font(.caption).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .toggleStyle(.checkbox)
            if model.kind == .bug, !model.log.isEmpty {
                Toggle(isOn: $model.includeLog) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Include the recent app log (\(model.log.count) lines)")
                        Text("Times and results of recent sends. Private parts are hidden.").font(.caption).foregroundStyle(.secondary)
                    }
                }
                .toggleStyle(.checkbox)
                if model.includeLog {
                    DisclosureGroup("Show What's Attached") {
                        ScrollView {
                            Text(model.log.joined(separator: "\n")).font(.system(.caption, design: .monospaced))
                                .textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .frame(height: 90)
                    }
                    .font(.callout)
                }
            }
            Label(model.hasRelay ? "This becomes a public issue on GitHub. No GitHub account needed. Leave out names and anything private."
                                 : "This opens GitHub's issue form in your browser, filled in. Leave out names and anything private.",
                  systemImage: "globe")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            if case let .failed(failure) = model.phase {
                Label(failure.message, systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(Color(nsColor: .systemRed)).fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                if model.hasRelay {
                    Button("Open on GitHub Instead") { model.openOnGitHub() }
                        .buttonStyle(.link)
                        .disabled(!model.canSend)
                }
                Spacer()
                if model.phase == .sending { ProgressView().controlSize(.small).accessibilityLabel("Sending") }
                Button("Cancel") { model.close() }.keyboardShortcut(.cancelAction)
                Button(sendTitle) { model.send() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(!model.canSend)
            }
        }
        .padding(20)
        .disabled(model.phase == .sending)
        .onAppear { titleFocused = true }
    }

    private var sendTitle: String {
        if !model.hasRelay { return "Continue on GitHub" }
        if case .failed = model.phase { return "Try Again" }
        return "Send"
    }

    private func sent(number: Int, url: URL) -> some View {
        VStack(spacing: 10) {
            Image(systemName: "checkmark.circle.fill").font(.system(size: 40)).foregroundStyle(.green)
                .accessibilityHidden(true)
            Text("Thanks! Issue #\(number) is open.").font(.title3.weight(.semibold))
            Text("I can't reply to you directly. Follow the issue on GitHub for updates.")
                .foregroundStyle(.secondary).multilineTextAlignment(.center)
            HStack {
                Button("View Issue") { NSWorkspace.shared.open(url) }
                Button("Done") { model.close() }.keyboardShortcut(.defaultAction)
            }
            .padding(.top, 6)
        }
        .padding(28)
        .frame(maxWidth: .infinity)
    }
}
