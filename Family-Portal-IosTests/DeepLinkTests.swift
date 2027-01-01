import Foundation
import Testing
@testable import Family_Portal_Ios

@Suite("Deep links")
struct DeepLinkTests {

    // MARK: - Paths

    @Test("Every destination the server can send is understood", arguments: [
        // The two `pushEventSpecs` destinations, the only ones a notification carries today.
        ("/chat", DeepLink.chat),
        ("/settings", DeepLink.settings),
        // The rest of the association's path list.
        ("/photos", DeepLink.photos),
        ("/dashboard", DeepLink.home),
        ("/explore", DeepLink.explore),
        ("/history", DeepLink.history),
        // Legacy paths land on their replacements, as `appNav.legacyRedirect` sends them on the web.
        ("/family-timeline", DeepLink.history),
        ("/growth", DeepLink.growth),
        ("/family-chart", DeepLink.growth),
        ("/same-age?age=40m&from=7", DeepLink.sameAge(ageMonths: 40, from: 7)),
        ("/same-age", DeepLink.sameAge(ageMonths: nil, from: 0)),
        ("/compare", DeepLink.sameAge(ageMonths: nil, from: 0)),
        ("/same-age?age=40m&from=7&view=details", DeepLink.sameAge(ageMonths: 40, from: 7, view: .details)),
        ("/same-age?age=40m&from=7&family=all&view=details", DeepLink.sameAge(ageMonths: 40, from: 7, view: .details, everyone: true)),
        ("/same-age?family=some", DeepLink.sameAge(ageMonths: nil, from: 0)),
        ("/same-age?view=portraits", DeepLink.sameAge(ageMonths: nil, from: 0, view: .portraits)),
        ("/same-age?view=nonsense", DeepLink.sameAge(ageMonths: nil, from: 0, view: .portraits)),
        ("/profile/7", DeepLink.person(remoteId: 7)),
        ("/profile/7?tab=growth", DeepLink.person(remoteId: 7, tab: .growth)),
        // Legacy: a person's activities are now a tab of their page.
        ("/person-activities/7", DeepLink.person(remoteId: 7, tab: .activities)),
        // A record's own page, which the widgets open.
        ("/view-photo/123", DeepLink.photo(remoteId: 123)),
        // A clip link opens its video with the clip selected; a clip id that isn't one is ignored.
        ("/view-photo/123?clip=6", DeepLink.photo(remoteId: 123, clipId: 6)),
        ("/view-photo/123?t=4&clip=6", DeepLink.photo(remoteId: 123, clipId: 6)),
        ("/view-photo/123?clip=abc", DeepLink.photo(remoteId: 123)),
        ("/view-photo/123?clip=0", DeepLink.photo(remoteId: 123)),
        ("/milestone/45", DeepLink.milestone(remoteId: 45)),
        ("/view-growth/88", DeepLink.measurement(remoteIds: [88])),
        ("/view-growth/88,89", DeepLink.measurement(remoteIds: [88, 89])),
        // An interview's page, and its conduct screen.
        ("/interview/12", DeepLink.interview(id: 12)),
        ("/interview/12/ask", DeepLink.interview(id: 12, ask: true)),
        ("/interview/new/7", DeepLink.interviewSetup(personId: 7)),
        ("/interview/past/7", DeepLink.interviewPast(personId: 7)),
        ("/interviews", DeepLink.interviews),
        ("/interview-questions", DeepLink.interviewQuestions),
        ("/interview/compare?question=31", DeepLink.interviewCompare(questionId: 31)),
        ("/interview/compare", DeepLink.interviewCompare(questionId: 0)),
    ])
    func knownPaths(path: String, expected: DeepLink) {
        #expect(DeepLink.parse(path: path) == expected)
    }

    @Test("An unknown tab opens the person's Story")
    func unknownTabIsStory() {
        #expect(DeepLink.parse(path: "/profile/7?tab=nonsense") == .person(remoteId: 7))
    }

    @Test("A universal link keeps the person's tab")
    func universalLinkKeepsTab() throws {
        let url = try #require(URL(string: "https://familyrecord.app/profile/7?tab=photos"))
        #expect(DeepLink.parse(url: url) == .person(remoteId: 7, tab: .photos))
    }

    @Test("A query or fragment does not change where a link goes")
    func queryAndFragmentAreIgnored() {
        #expect(DeepLink.parse(path: "/chat?from=push") == .chat)
        #expect(DeepLink.parse(path: "/profile/7#growth") == .person(remoteId: 7))
    }

    @Test("Paths the app has no screen for are refused", arguments: [
        "/",
        "/privacy",
        "/admin/users",
        "/import",
        // Claiming this would open the app on a reset token it cannot spend.
        "/reset-password",
        // A person id has to be a number; the local store is keyed by UUID.
        "/profile/ada",
        "/profile/7/edit",
        "/chat/12",
        "/view-photo",
        "/view-photo/abc",
        "/milestone/45/edit",
        "/view-growth",
        "/view-growth/88,abc",
        "/view-growth/88,",
        "/view-growth/88/edit",
        // Interview pages the app has no screen for yet, and a setup link with no person id.
        "/interview/new/ada",
        "/interview/past/ada",
        "/interview/import",
        "/interview/12/edit",
    ])
    func unknownPathsAreRefused(path: String) {
        #expect(DeepLink.parse(path: path) == nil)
    }

    // MARK: - URLs

    @Test("A link to this site routes")
    func siteURLRoutes() throws {
        let url = try #require(URL(string: "https://familyrecord.app/chat"))
        #expect(DeepLink.parse(url: url) == .chat)
    }

    @Test("A link to anywhere else is refused", arguments: [
        "https://example.com/chat",
        "https://familyrecord.app.evil.test/chat",
        "http://familyrecord.app/chat",
        "com.googleusercontent.apps.123://oauth/callback",
    ])
    func foreignURLsAreRefused(raw: String) throws {
        let url = try #require(URL(string: raw))
        #expect(DeepLink.parse(url: url) == nil)
    }

    @Test("A widget's tap URL routes to the record")
    func widgetURLRoutes() throws {
        let url = try #require(URL(string: AppConstants.defaultServerURL + "/view-photo/9"))
        #expect(DeepLink.parse(url: url) == .photo(remoteId: 9))
    }

    @Test("The host is matched without regard to case")
    func hostIsCaseInsensitive() throws {
        let url = try #require(URL(string: "https://FamilyRecord.app/photos"))
        #expect(DeepLink.parse(url: url) == .photos)
    }

    // MARK: - Push payloads

    private static func chatPush(destination: String = "/chat") -> [AnyHashable: Any] {
        [
            "aps": ["alert": ["title": "New message", "body": "…"], "category": "chat_message"],
            "data": [
                "v": 1,
                "type": "chat_message",
                "record_id": 812,
                "destination": destination,
                "family_id": 2,
                "sender_id": 4,
                "message_id": 812
            ]
        ]
    }

    @Test("A chat notification routes to chat")
    func chatPushRoutes() {
        #expect(DeepLink.parse(pushPayload: Self.chatPush()) == .chat)
    }

    @Test("An event this build has never heard of still routes by destination")
    func unknownEventTypeStillRoutes() {
        var payload = Self.chatPush(destination: "/photos")
        var data = payload["data"] as! [AnyHashable: Any]
        data["type"] = "photo_ready_in_some_future_release"
        payload["data"] = data

        #expect(DeepLink.parse(pushPayload: payload) == .photos)
    }

    @Test("A payload with nothing to route on is refused")
    func unroutablePayloadsAreRefused() {
        // Nothing at all.
        #expect(DeepLink.parse(pushPayload: [:]) == nil)
        // An alert with no routing half, as a server older than the versioning sends.
        #expect(DeepLink.parse(pushPayload: ["aps": ["alert": "hello"]]) == nil)
        // A routing half with no destination.
        #expect(DeepLink.parse(pushPayload: ["data": ["v": 1, "type": "chat_message"]]) == nil)
        // A destination this build has no screen for.
        #expect(DeepLink.parse(pushPayload: ["data": ["destination": "/nowhere-in-particular"]]) == nil)
    }

    // MARK: - Router

    @MainActor
    @Test("A link waits until something claims it")
    func linkIsHeldUntilClaimed() {
        let router = DeepLinkRouter()
        router.open(.chat)

        #expect(router.pending == .chat)
        #expect(router.claim { $0 == .photos } == nil)
        #expect(router.pending == .chat)

        #expect(router.claim { $0 == .chat } == .chat)
        #expect(router.pending == nil)
    }

    @MainActor
    @Test("An unroutable URL does not park anything")
    func unroutableURLLeavesNothingPending() throws {
        let router = DeepLinkRouter()
        router.open(url: try #require(URL(string: "https://example.com/chat")))

        #expect(router.pending == nil)
    }

    @MainActor
    @Test("A second link replaces the first")
    func latestLinkWins() {
        let router = DeepLinkRouter()
        router.open(.chat)
        router.open(.photos)

        #expect(router.pending == .photos)
    }

    @MainActor
    @Test("Clearing drops a link a signed-out account left behind")
    func clearDropsPending() {
        let router = DeepLinkRouter()
        router.open(.person(remoteId: 7))
        router.clear()

        #expect(router.pending == nil)
    }
}
