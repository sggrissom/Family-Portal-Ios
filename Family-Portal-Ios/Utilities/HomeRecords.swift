import Foundation

/// Which of the store's records Home shows — `BelongsOnHome` in backend/family_groups.go: anything with somebody immediate on it, or nobody at all.
/// An untagged photo is judged by the people of the moments it is attached to. Its events are only known to the server.
struct HomeRecords {
    private var momentPeople: [Int: [Person]] = [:]

    init(milestones: [Milestone]) {
        for milestone in milestones {
            guard let person = milestone.person else { continue }
            for photoId in milestone.photoRemoteIds {
                momentPeople[photoId, default: []].append(person)
            }
        }
    }

    func includes(_ photo: Photo) -> Bool {
        let tagged = photo.taggedPeople
        let people = tagged.isEmpty ? photo.serverId.flatMap { momentPeople[$0] } ?? [] : tagged
        return people.isEmpty || people.contains { !$0.isExtended }
    }

    func includes(_ person: Person?) -> Bool {
        person?.isExtended != true
    }
}

/// What stands at the top of Home.
enum HomeStrip: Equatable {
    case people(hasMore: Bool)
    /// Nobody is immediate, and this account can choose who is.
    case choosePeople
    case moreFamily

    static func lead(people: [Person], canChoosePeople: Bool) -> HomeStrip {
        if people.isEmpty { return .people(hasMore: false) }
        if people.contains(where: { !$0.isExtended }) { return .people(hasMore: true) }
        return canChoosePeople ? .choosePeople : .moreFamily
    }
}

/// A saved dashboard can predate a death, so Home drops the nudges it would no longer make.
enum HomeNudges {
    private static let livingKinds: Set<String> = ["birthday", "measure", "interview"]

    static func forLiving(_ nudges: [DashboardNudgeDTO], died: Set<Int>) -> [DashboardNudgeDTO] {
        nudges.filter { !livingKinds.contains($0.kind) || !died.contains($0.personId) }
    }
}
