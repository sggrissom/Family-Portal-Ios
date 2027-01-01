import Foundation

/// A destination named by a site-relative path, the same string a push payload routes on and a universal link carries.
/// **This list and the one in `backend/universal_links.go` are the same list.** A path the association claims but this cannot parse opens the app and does nothing.
nonisolated enum DeepLink: Equatable, Sendable {
    case chat
    case settings
    case photos
    /// `/dashboard`, the Home tab.
    case home
    /// `/explore`, the Explore tab's directory.
    case explore
    /// `/history`, and the legacy `/family-timeline` it replaced.
    case history
    /// `/growth`, and the legacy `/family-chart`.
    case growth
    /// `/same-age?age=40m&from=7&view=details`, and the legacy `/compare`. `ageMonths` nil is the anchor's current age; `from` 0 lets the server choose; `view` absent is Portraits; `family=all` compares extended people too.
    case sameAge(ageMonths: Int?, from: Int, view: SameAgeMode = .portraits, everyone: Bool = false)
    /// `/profile/<serverId>?tab=` — the id the server knows them by, not the local `UUID`; resolving one to the other is the router's job and can fail. `tab` nil is the person's Story.
    case person(remoteId: Int, tab: PersonTab? = nil)
    /// `/view-photo/<serverId>?clip=<clipId>` — the photo page. One this device does not hold yet opens from the server. `clipId` opens a video with that clip selected.
    case photo(remoteId: Int, clipId: Int? = nil)
    /// `/milestone/<serverId>` — the milestone page. Waits, as a person does, for a sync to bring a milestone this device has not seen.
    case milestone(remoteId: Int)
    /// `/view-growth/<serverId>[,<serverId>]` — one measurement, or a checkup's values together. Waits for a sync like a milestone.
    case measurement(remoteIds: [Int])
    /// `/interview/<serverId>` — one annual interview, and `/interview/<serverId>/ask`, its conduct screen. Interviews are read from the server, so unlike a milestone there is nothing to wait for.
    case interview(id: Int, ask: Bool = false)
    /// `/interview/past/<personServerId>` — typing in a past interview.
    case interviewPast(personId: Int)
    /// `/interview-questions`, the family's question list.
    case interviewQuestions
    /// `/interviews`, the family's Interviews page.
    case interviews
    /// `/interview/compare?question=<id>` — one question's answers by age. Absent or unreadable is 0, the server's choice.
    case interviewCompare(questionId: Int)
    /// `/interview/new/<personServerId>` — setting up a new interview, which Home's "time for an interview" nudge opens on the web.
    case interviewSetup(personId: Int)

    // App-only destinations: Siri, Shortcuts, controls and the Home Screen quick actions open these. No path parses to them, so they have no place in `backend/universal_links.go`.

    /// Global search, run on `query` when there is one.
    case search(query: String?)
    /// The add flow's photo picker.
    case addPhotos
    /// A new quote, for the person with this server id when there is one.
    case addQuote(personRemoteId: Int?)

    /// Parses a site-relative path. The fragment is ignored, and the query only where a destination reads one (`/profile`'s `tab`, `/same-age`'s `age`, `from`, `family` and `view`, `/view-photo`'s `clip`).
    static func parse(path rawPath: String) -> DeepLink? {
        let withoutFragment = rawPath.split(separator: "#", maxSplits: 1, omittingEmptySubsequences: false)[0]
        let halves = withoutFragment.split(separator: "?", maxSplits: 1, omittingEmptySubsequences: false)
        let path = halves[0]
        let query = halves.count > 1 ? String(halves[1]) : ""

        let segments = path.split(separator: "/", omittingEmptySubsequences: true).map(String.init)

        switch segments.first {
        case "chat" where segments.count == 1:
            return .chat
        case "settings" where segments.count == 1:
            return .settings
        case "photos" where segments.count == 1:
            return .photos
        case "dashboard" where segments.count == 1:
            return .home
        case "explore" where segments.count == 1:
            return .explore
        case "history" where segments.count == 1:
            return .history
        // Legacy paths map to their replacements, as `appNav.legacyRedirect` does on the web.
        case "family-timeline" where segments.count == 1:
            return .history
        case "growth" where segments.count == 1, "family-chart" where segments.count == 1:
            return .growth
        case "same-age" where segments.count == 1, "compare" where segments.count == 1:
            return .sameAge(
                ageMonths: AgeSteps.parseAgeParam(queryValue("age", in: query)),
                from: queryValue("from", in: query).flatMap(Int.init) ?? 0,
                view: SameAgeMode(param: queryValue("view", in: query)),
                everyone: queryValue("family", in: query) == "all"
            )
        case "profile" where segments.count == 2:
            return Int(segments[1]).map { DeepLink.person(remoteId: $0, tab: queryValue("tab", in: query).flatMap(PersonTab.init(rawValue:))) }
        case "person-activities" where segments.count == 2:
            return Int(segments[1]).map { DeepLink.person(remoteId: $0, tab: .activities) }
        case "view-photo" where segments.count == 2:
            return Int(segments[1]).map { DeepLink.photo(remoteId: $0, clipId: queryValue("clip", in: query).flatMap(Int.init).flatMap { $0 > 0 ? $0 : nil }) }
        case "milestone" where segments.count == 2:
            return Int(segments[1]).map { DeepLink.milestone(remoteId: $0) }
        case "view-growth" where segments.count == 2:
            let ids = segments[1].split(separator: ",", omittingEmptySubsequences: false).map { Int($0) }
            guard !ids.isEmpty, !ids.contains(nil) else { return nil }
            return .measurement(remoteIds: ids.compactMap { $0 })
        case "interviews" where segments.count == 1:
            return .interviews
        case "interview-questions" where segments.count == 1:
            return .interviewQuestions
        case "interview" where segments.count == 2 && segments[1] == "compare":
            return .interviewCompare(questionId: queryValue("question", in: query).flatMap(Int.init) ?? 0)
        case "interview" where segments.count == 2:
            return Int(segments[1]).map { DeepLink.interview(id: $0) }
        case "interview" where segments.count == 3 && segments[2] == "ask":
            return Int(segments[1]).map { DeepLink.interview(id: $0, ask: true) }
        case "interview" where segments.count == 3 && segments[1] == "new":
            return Int(segments[2]).map { DeepLink.interviewSetup(personId: $0) }
        case "interview" where segments.count == 3 && segments[1] == "past":
            return Int(segments[2]).map { DeepLink.interviewPast(personId: $0) }
        default:
            return nil
        }
    }

    private static func queryValue(_ name: String, in query: String) -> String? {
        URLComponents(string: "?" + query)?.queryItems?.first { $0.name == name }?.value
    }

    /// Parses a universal link. The host is checked because `onOpenURL` also receives the Google sign-in callback and anything else the app is registered for.
    static func parse(url: URL) -> DeepLink? {
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              components.scheme == "https",
              let host = components.host,
              host.caseInsensitiveCompare(Self.siteHost) == .orderedSame
        else {
            return nil
        }
        let query = components.percentEncodedQuery.map { "?" + $0 } ?? ""
        return parse(path: components.path + query)
    }

    /// Reads the routing half of a push payload. `data.type` and `data.record_id` are deliberately not consulted — the server picks the destination from one spec table.
    static func parse(pushPayload: [AnyHashable: Any]) -> DeepLink? {
        guard let data = pushPayload["data"] as? [AnyHashable: Any],
              let destination = data["destination"] as? String
        else {
            return nil
        }
        return parse(path: destination)
    }

    /// The link that opens a video with one clip selected, as the web's Copy link makes it.
    static func clipURL(videoId: Int, clipId: Int) -> URL? {
        URL(string: AppConstants.defaultServerURL)
            .flatMap { URL(string: "/view-photo/\(videoId)?clip=\(clipId)", relativeTo: $0)?.absoluteURL }
    }

    /// The host whose links this app answers for, derived from the configured server so the two cannot disagree.
    static var siteHost: String {
        URL(string: AppConstants.defaultServerURL)?.host ?? "familyrecord.app"
    }
}
