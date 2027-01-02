import Foundation
import SwiftData
import Testing
@testable import Family_Portal_Ios

/// A read whose first answer the test holds back.
@MainActor
private final class HeldRead {
    private(set) var sent = 0
    private var held: CheckedContinuation<Int, Never>?

    var isWaiting: Bool { held != nil }

    func next() async -> Int {
        sent += 1
        guard sent == 1 else { return sent }
        return await withCheckedContinuation { held = $0 }
    }

    func answerFirst() {
        held?.resume(returning: 1)
        held = nil
    }
}

@MainActor
@Suite("Home")
struct HomeTests {

    // MARK: - Family strip (frontend/lib/familyStrip.test.ts)

    private static let zone = TimeZone(identifier: "America/Chicago")!

    private static let today: Date = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        return calendar.date(from: DateComponents(year: 2026, month: 9, day: 27, hour: 10))!
    }()

    private static func utc(_ iso: String) -> Date {
        ISO8601DateFormatter().date(from: iso + "T00:00:00Z")!
    }

    private static func age(_ born: String) -> String {
        FamilyStrip.compactAge(birthday: utc(born), today: today.localRecordDay(in: zone))
    }

    private static func due(_ date: String) -> String {
        FamilyStrip.dueSummary(dueDate: utc(date), today: today.localRecordDay(in: zone))
    }

    @Test("A newborn is counted in days and weeks")
    func newborn() {
        #expect(Self.age("2026-09-24") == "3d")
        #expect(Self.age("2026-09-06") == "3w")
    }

    @Test("Months under two")
    func months() {
        #expect(Self.age("2026-01-10") == "8m")
        #expect(Self.age("2024-10-01") == "23m")
    }

    @Test("Years and months for children, years for adults")
    func years() {
        #expect(Self.age("2023-05-02") == "3y 4m")
        #expect(Self.age("2019-09-27") == "7y")
        #expect(Self.age("1985-03-01") == "41y")
    }

    @Test("A date that has not come yet has no age")
    func future() {
        #expect(Self.age("2026-12-01") == "")
    }

    @Test("A due date counts down in weeks and days")
    func dueDates() {
        #expect(Self.due("2026-11-01") == "Due in 5w")
        #expect(Self.due("2026-11-03") == "Due in 5w 2d")
        #expect(Self.due("2026-09-30") == "Due in 3 days")
        #expect(Self.due("2026-09-27") == "Due today")
        #expect(Self.due("2026-09-26") == "Due date passed 1 day ago")
    }

    // MARK: - Nudges

    private static func scratch() -> UserDefaults {
        let name = "HomeTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    private static func nudges(_ keys: [String]) throws -> [DashboardNudgeDTO] {
        try keys.map { key in
            try APIClient.decode(DashboardNudgeDTO.self, from: Fixture.data([
                "kind": "measure", "key": key, "text": key, "personId": 1, "count": 0,
            ]))
        }
    }

    @Test("At most two nudges show, in the server's order, minus the dismissed")
    func visibleNudges() throws {
        let dismissals = NudgeDismissals(defaults: Self.scratch())
        let all = try Self.nudges(["a", "b", "c"])

        #expect(dismissals.visible(all).map(\.key) == ["a", "b"])

        dismissals.dismiss("a")
        #expect(dismissals.visible(all).map(\.key) == ["b", "c"])
    }

    @Test("A saved dashboard's nudges about someone who has died are dropped, except an interview under way")
    func nudgesAfterDeath() throws {
        let all = try ["birthday", "measure", "interview", "interview-continue", "faces"].map { kind in
            try APIClient.decode(DashboardNudgeDTO.self, from: Fixture.data([
                "kind": kind, "key": kind, "text": kind, "personId": 1, "count": 0,
            ]))
        }
        #expect(HomeNudges.forLiving(all, died: [1]).map(\.kind) == ["interview-continue", "faces"])
        #expect(HomeNudges.forLiving(all, died: [2]).count == 5)
    }

    @Test("Dismissals are capped at the newest hundred")
    func dismissalCap() {
        let dismissals = NudgeDismissals(defaults: Self.scratch())
        for index in 0..<105 {
            dismissals.dismiss("n\(index)")
        }
        #expect(dismissals.keys.count == 100)
        #expect(dismissals.keys.first == "n5")
        #expect(dismissals.keys.last == "n104")
    }

    @Test("Dismissing again moves a key to the newest end rather than repeating it")
    func redismiss() {
        let dismissals = NudgeDismissals(defaults: Self.scratch())
        dismissals.dismiss("a")
        dismissals.dismiss("b")
        dismissals.dismiss("a")
        #expect(dismissals.keys == ["b", "a"])
    }

    // MARK: - Immediate family

    private static func person(_ name: String, extended: Bool) -> Person {
        Person(name: name, gender: .other, isExtended: extended)
    }

    @Test("The strip shows immediate people and leads on to the rest")
    func stripLead() {
        let ann = Self.person("Ann", extended: false)
        let june = Self.person("June", extended: true)
        #expect(HomeStrip.lead(people: [ann, june], canChoosePeople: true) == .people(hasMore: true))
        #expect(HomeStrip.lead(people: [june], canChoosePeople: true) == .choosePeople)
        #expect(HomeStrip.lead(people: [june], canChoosePeople: false) == .moreFamily)
        #expect(HomeStrip.lead(people: [], canChoosePeople: true) == .people(hasMore: false))
    }

    @Test("Home keeps a photo with anybody immediate in it, or nobody tagged")
    func homePhotos() throws {
        let context = try TestStore.makeContext()
        let ann = Self.person("Ann", extended: false)
        let june = Self.person("June", extended: true)
        let together = Photo(title: "", descriptionText: "", photoDate: Date())
        let junes = Photo(title: "", descriptionText: "", photoDate: Date())
        let untagged = Photo(title: "", descriptionText: "", photoDate: Date())
        let attached = Photo(title: "", descriptionText: "", photoDate: Date())
        attached.serverId = 40
        let moment = Milestone(descriptionText: "Recital", category: .other, date: Date())
        context.insert(ann)
        context.insert(june)
        [together, junes, untagged, attached].forEach(context.insert)
        context.insert(moment)
        together.taggedPeople = [ann, june]
        junes.taggedPeople = [june]
        moment.person = june
        moment.photoRemoteIds = [40]

        let home = HomeRecords(milestones: [moment])
        #expect(home.includes(together))
        #expect(!home.includes(junes))
        #expect(home.includes(untagged))
        #expect(!home.includes(attached))
        #expect(home.includes(ann))
        #expect(!home.includes(june))
    }

    @Test("Only Home asks for Home's memories, and its answer is cached apart")
    func homeMemories() throws {
        func body(_ request: GetMemoriesRequestDTO) throws -> [String: Any] {
            try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(request)) as? [String: Any])
        }
        #expect(try body(GetMemoriesRequestDTO(today: "2026-09-27", seed: 1, home: true))["home"] as? Bool == true)
        let profile = try body(GetMemoriesRequestDTO(today: "2026-09-27", seed: 1, personId: 4))
        #expect(profile["home"] == nil)
        #expect(profile["personId"] as? Int == 4)
        #expect(profile["limit"] as? Int == 12)
    }

    @Test("A changed choice drops what was cached under the old one, and nothing else")
    func changedChoiceDropsCachedHome() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("HomeTests-\(UUID().uuidString)")
        let cache = ActivitySnapshotCache(directory: directory)
        let memories = Fixture.data(["memories": [], "recentlyAdded": []])
        let profile = ActivitySnapshotKey(.getMemories, 4, 0)
        await cache.store(memories, key: .homeMemories)
        await cache.store(memories, key: profile)

        await cache.remove(ActivitySnapshotKey.familyChoice)

        #expect(await cache.load(GetMemoriesResponseDTO.self, key: .homeMemories) == nil)
        #expect(await cache.load(GetMemoriesResponseDTO.self, key: profile) != nil)
    }

    @Test("A dashboard read that was out when the choice changed is sent again")
    func overtakenReadIsSentAgain() async {
        let state = ActivityScreenState<Int>()
        let read = HeldRead()

        let load = Task { await state.load(ActivityRead(cached: { nil }, live: { await read.next() })) }
        while !read.isWaiting { await Task.yield() }
        await state.invalidate()
        read.answerFirst()
        await load.value

        #expect(state.value == 2)
        #expect(read.sent == 2)
    }

    // MARK: - Cached dashboard

    @Test("A cached dashboard reads back, and its day says whether it is today's")
    func cachedDashboard() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("HomeTests-\(UUID().uuidString)")
        let cache = ActivitySnapshotCache(directory: directory)
        let payload = Fixture.data([
            "today": "2026-09-26",
            "people": [], "relations": [], "nudges": [], "seasons": [], "onThisDay": [],
            "recent": ["from": "2026-09-13", "photos": [], "milestones": [], "growth": []],
        ])
        await cache.store(payload, key: ActivitySnapshotKey(.getDashboard))

        let snapshot = await cache.load(GetDashboardResponseDTO.self, key: ActivitySnapshotKey(.getDashboard))

        #expect(snapshot?.value.today == "2026-09-26")
        // A server that predates the choice.
        #expect(snapshot?.value.canChoosePeople == false)
        #expect(snapshot?.value.today != "2026-09-27")
    }
}
