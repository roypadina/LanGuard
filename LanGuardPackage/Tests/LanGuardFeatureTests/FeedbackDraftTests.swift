import XCTest
@testable import LanGuardFeature

@MainActor
final class FeedbackDraftTests: XCTestCase {
    func testTypedReportComesBackUntilItIsSentOrCleared() throws {
        let suite = "FeedbackDraftTests"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defaults.removePersistentDomain(forName: suite)
        FeedbackDraft.defaults = defaults
        defer {
            FeedbackDraft.defaults = .standard
            defaults.removePersistentDomain(forName: suite)
        }
        let app = FeedbackApp(name: "Test", slug: "test", repo: "roypadina/Test")
        func openedForm() -> FeedbackFormModel {  // what the window does; nothing but the preferences links two of them
            let form = FeedbackFormModel(app: app, kind: .bug)
            form.keepDraft()
            return form
        }

        let typed = openedForm()
        typed.title = "Title"
        typed.details = "שלום 👋\nsecond line"
        typed.includeDiagnostics = false
        typed.includeLog = true
        let back = openedForm()
        XCTAssertEqual([back.title, back.details], ["Title", "שלום 👋\nsecond line"])
        XCTAssertEqual([back.includeDiagnostics, back.includeLog], [false, true])

        FeedbackFormModel(app: app, kind: .bug).title = "Picture"
        XCTAssertEqual(FeedbackDraft.stored?.title, "Title", "a form without the window leaves the draft alone")

        back.title = "Newer"
        typed.dropSentDraft()
        XCTAssertEqual(FeedbackDraft.stored?.title, "Newer", "the older report was sent: the newer text stays")
        back.dropSentDraft()
        XCTAssertNil(FeedbackDraft.stored, "sent")

        back.title = "Again"
        XCTAssertNotNil(FeedbackDraft.stored)
        back.title = ""
        back.details = ""
        XCTAssertNil(FeedbackDraft.stored, "cleared by the user")
        XCTAssertEqual(openedForm().title, "")
    }
}
