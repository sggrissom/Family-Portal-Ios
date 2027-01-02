import OSLog
import SwiftUI

/// The tab bar's identities — the web's phone bar: Home, **+**, Explore. A raw value rather than an index, so a tab inserted later cannot silently change what a deep link selects.
/// `.add` is not a destination: selecting it presents the add sheet and leaves the previous tab selected.
enum MainTab: String, Hashable, CaseIterable {
    case home, add, explore
}

/// The person page's tabs. The raw value is the `?tab=` a link carries, so it matches the web's.
/// `nonisolated` because `DeepLink`, which is, carries one.
nonisolated enum PersonTab: String, Hashable, CaseIterable, Identifiable, Sendable {
    case story, quotes, artwork, interviews, photos, growth, activities

    var id: String { rawValue }

    var label: String {
        switch self {
        case .story: return Copy.person.tabs.story
        case .quotes: return Copy.person.tabs.quotes
        case .artwork: return Copy.person.tabs.artwork
        case .interviews: return Copy.person.tabs.interviews
        case .photos: return Copy.person.tabs.photos
        case .growth: return Copy.person.tabs.growth
        case .activities: return Copy.person.tabs.activities
        }
    }
}

/// Somewhere a tab's stack can be pushed to. One enum for the whole app, so Settings, Tags and Face review — reached from the account menu on *any* tab — and Explore's destinations are registered once at every tab root instead of once per screen that might link to them.
enum AppRoute: Hashable {
    /// The photo gallery, showing `AppNavigator.photoFilter`.
    case photos
    /// The family growth chart.
    case growth
    /// Who is in immediate and extended family.
    case people
    /// The family tree around a person, by local id.
    case tree(UUID)
    case history
    case chat
    case activities
    case books
    /// One book by server id. The title is shown while the book itself loads.
    case book(id: Int, title: String)
    case settings
    case tags
    case faces
    /// A person by local id, on one of their tabs. `manages` shows the edit affordances, which only the Settings directory offers.
    case person(UUID, tab: PersonTab = .story, manages: Bool = false)
    /// Everyone at one age. `fromRemoteId` 0 lets the server choose the anchor; neither an age nor a person is a direct visit, which starts at the richest comparison. `everyone` opens it with extended people included.
    case sameAge(ageMonths: Int?, fromRemoteId: Int, view: SameAgeMode = .portraits, everyone: Bool = false)
    /// Photos opened from a day's mosaic.
    case photoSet(ids: [UUID], title: String)
    /// A group of similar shots, by server id, cover first.
    case similarPhotos(ids: [Int])
    /// A photo the server returned that this device doesn't hold yet. `startMs` and `clipId` are as on `PhotoRoute`.
    case remotePhoto(id: Int, startMs: Int = 0, clipId: Int? = nil)
    /// One milestone by local id, as its own page — where a link to it lands.
    case milestone(UUID)
    /// Measurements by local id, as their own page — where a link to them lands.
    case measurements([UUID])
    /// A competition or other event, where its results are entered — what the add sheet's Result rows open.
    case event(id: Int, name: String)
    /// One annual interview by server id. Interviews live on the server only, so there is no local id to name.
    case interview(id: Int)
    /// Setting up a new interview for a person, by server id.
    case interviewSetup(personId: Int)
    /// Asking an interview, one question at a time.
    case interviewAsk(id: Int)
    /// Typing in a past interview for a person, by server id.
    case interviewPast(personId: Int)
    /// The family's question list.
    case interviewQuestions
    /// The family's Interviews page, under Explore.
    case interviews
    /// One question's answers by age, everyone side by side. 0 lets the server choose the question.
    case interviewCompare(questionId: Int)
    /// Global search, from the magnifying glass on every tab root. A query starts it searching.
    case search(query: String?)

    /// The account menu's screens (Face review is also a Home nudge). They are pushed onto whichever tab is up but belong to none of them, so leaving the tab hands them back. Explore's destinations are its own and are not borrowed.
    var isBorrowed: Bool {
        switch self {
        case .settings, .tags, .faces: return true
        default: return false
        }
    }
}

/// Which tab is showing and what each tab's stack holds. App-scoped and in the environment, so the account menu, the add flow and the deep-link router can all push onto whatever tab the user is standing on.
@MainActor
@Observable
final class AppNavigator {
    private(set) var selectedTab: MainTab = .home
    private var paths: [MainTab: NavigationPath] = [:]
    /// How deep each tab's own stack was when a borrowed screen (`AppRoute.isBorrowed`) went on top of it. Leaving the tab pops back to that depth, so coming back to Growth later finds Growth — and whatever was opened from it — not the History opened over it an hour ago.
    private var borrowedFrom: [MainTab: Int] = [:]

    /// History's filters and the Photos tab's, held here — above every navigation stack — so opening a record and coming back finds them as they were.
    var historyFilters = HistoryFilters()
    var photoFilter = PhotoFilter()

    /// Bumped to hand the gallery a search to run on its words, as "See all photos" does. The gallery runs each request once.
    private(set) var photoSearchRequest = 0
    /// The last request a gallery ran. Held here, not in the gallery, because Explore makes a new gallery each time Photos is opened.
    var handledPhotoSearchRequest = 0

    /// "Open in Photos →": the gallery, filtered to one person.
    func openPhotos(of personId: UUID) {
        var filter = PhotoFilter()
        filter.personLocalIds = [personId]
        openPhotos(filter)
    }

    /// The gallery on Explore, showing `filter`. With `search`, the gallery also runs a server search for the filter's words.
    func openPhotos(_ filter: PhotoFilter, search: Bool = false) {
        photoFilter = filter
        if search, !filter.trimmedSearch.isEmpty {
            photoSearchRequest += 1
        }
        show([.photos], on: .explore)
    }

    /// Switches tabs, handing back whatever the tab being left had borrowed.
    func select(_ tab: MainTab) {
        guard tab != selectedTab else { return }
        returnBorrowed(on: selectedTab)
        selectedTab = tab
    }

    private func returnBorrowed(on tab: MainTab) {
        guard let depth = borrowedFrom.removeValue(forKey: tab), var path = paths[tab], path.count > depth else { return }
        path.removeLast(path.count - depth)
        paths[tab] = path
    }

    /// Faces to review, from `GetFaceReviewCount`; nil when face tagging is off or the count has not arrived.
    private(set) var faceReviewCount: Int?

    func path(for tab: MainTab) -> Binding<NavigationPath> {
        Binding(
            get: { self.paths[tab] ?? NavigationPath() },
            set: { path in
                self.paths[tab] = path
                // Backed out of the borrowed screens by hand: nothing left to hand back.
                if let depth = self.borrowedFrom[tab], path.count <= depth {
                    self.borrowedFrom[tab] = nil
                }
            }
        )
    }

    /// Pushes onto the current tab's stack — the account menu's screens and the add sheet's events, which belong to no tab.
    func push(_ route: AppRoute) {
        let path = paths[selectedTab, default: NavigationPath()]
        if route.isBorrowed, borrowedFrom[selectedTab] == nil {
            borrowedFrom[selectedTab] = path.count
        }
        paths[selectedTab, default: NavigationPath()].append(route)
    }

    /// Opens a photo on the current tab — for screens whose rows hold several buttons, where a `NavigationLink` would swallow the row.
    func push(_ route: PhotoRoute) {
        paths[selectedTab, default: NavigationPath()].append(route)
    }

    /// Replaces the current tab's stack — a link asks to be looking at something, not to be several screens deep with it on top.
    func show(_ routes: [AppRoute], on tab: MainTab? = nil) {
        if let tab { select(tab) }
        var path = NavigationPath()
        for route in routes { path.append(route) }
        paths[selectedTab] = path
        borrowedFrom[selectedTab] = routes.firstIndex(where: \.isBorrowed)
    }

    /// A photo as a link asks for it: the tab's root, then the photo.
    func show(_ photo: PhotoRoute, on tab: MainTab) {
        show([], on: tab)
        push(photo)
    }

    func popToRoot(_ tab: MainTab) {
        paths[tab] = NavigationPath()
        borrowedFrom[tab] = nil
    }

    /// How many screens deep a tab's stack is.
    func depth(of tab: MainTab) -> Int {
        paths[tab]?.count ?? 0
    }

    /// The Faces screen keeps its own counts as answers land; it hands them over rather than asking again.
    func updateFaceReviewCount(enabled: Bool, unknownCount: Int, autoCount: Int) {
        faceReviewCount = enabled ? unknownCount + autoCount : nil
    }

    func refreshFaceReviewCount(apiClient: APIClient = .shared) async {
        do {
            let response: FaceReviewSummaryDTO
            do {
                response = try await apiClient.callRPC(.getFaceReviewCount, payload: EmptyRequestDTO())
            } catch {
                // Servers from before GetFaceReviewCount.
                response = try await apiClient.callRPC(.getFaceReview, payload: EmptyRequestDTO())
            }
            updateFaceReviewCount(enabled: response.enabled, unknownCount: response.unknownCount, autoCount: response.autoCount)
        } catch {
            // A badge is not worth an alert. The last count stays.
            AppLog.ui.info("Face review count unavailable: \(String(describing: error), privacy: .public)")
        }
    }
}

extension View {
    /// Registers every `AppRoute` and `PhotoRoute` destination. Applied once to each stack, at every tab root and in the sheets a profile can be opened from: SwiftUI uses the registration nearest the root, so a second one further up the stack would only ever be ignored.
    func appDestinations() -> some View {
        navigationDestination(for: AppRoute.self) { route in
            AppRouteDestination(route: route)
        }
        .navigationDestination(for: PhotoRoute.self) { route in
            PhotoDetailView(photoId: route.id, openedFrom: route.openedFrom, startMs: route.startMs, clipId: route.clipId)
        }
    }
}

private struct AppRouteDestination: View {
    let route: AppRoute

    var body: some View {
        switch route {
        case .photos:
            PhotoGalleryView()
        case .growth:
            GrowthRootView()
        case .people:
            PeopleView()
        case .tree(let id):
            FamilyTreeView(personId: id)
        case .history:
            HistoryView()
        case .chat:
            ChatView()
        case .activities:
            ActivitiesRootView()
        case .books:
            BooksView()
        case .book(let id, let title):
            BookReaderView(bookId: id, title: title)
        case .settings:
            SettingsView()
        case .tags:
            ManageTagsView()
        case .faces:
            FaceReviewView()
        case .person(let id, let tab, let manages):
            PersonDetailView(personId: id, tab: tab, allowsManagementActions: manages)
        case .sameAge(let ageMonths, let fromRemoteId, let view, let everyone):
            SameAgeView(ageMonths: ageMonths, fromRemoteId: fromRemoteId, view: view, everyone: everyone)
        case .photoSet(let ids, let title):
            PhotoSetView(ids: ids, title: title)
        case .similarPhotos(let ids):
            SimilarPhotosView(remoteIds: ids)
        case .remotePhoto(let id, let startMs, let clipId):
            RemotePhotoDetailView(remoteId: id, startMs: startMs, clipId: clipId)
        case .event(let id, let name):
            CompetitionView(eventId: id, eventName: name)
        case .milestone(let id):
            MilestoneRouteView(milestoneId: id)
        case .measurements(let ids):
            MeasurementRouteView(measurementIds: ids)
        case .interview(let id):
            InterviewView(interviewId: id)
        case .interviewSetup(let personId):
            InterviewSetupView(personId: personId)
        case .interviewAsk(let id):
            InterviewAskView(interviewId: id)
        case .interviewPast(let personId):
            PastInterviewView(personId: personId)
        case .interviewQuestions:
            InterviewQuestionsView()
        case .interviews:
            FamilyInterviewsView()
        case .interviewCompare(let questionId):
            InterviewCompareView(questionId: questionId)
        case .search(let query):
            SearchView(initialQuery: query)
        }
    }
}
