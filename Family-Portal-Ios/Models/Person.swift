import Foundation
import SwiftData

@Model
final class Person {
    var id: UUID = UUID()
    var remoteId: String? = nil
    var name: String
    var gender: Gender
    /// Set only for a full date. Anything less exact is in `birth`.
    var birthday: Date? = nil
    /// The birth date as the family knows it, read through `birth`. `nil` until a server that states it has sent it, or someone enters it here.
    var statedBirthKind: String? = nil
    var statedBirthValue: String? = nil
    /// Whether they have died. `nil` until a server that records it has said so, or someone enters it here.
    var died: Bool? = nil
    /// The date of death as the family knows it, read through `death`. `nil` for the living, and for a date this build couldn't read.
    var statedDeathKind: String? = nil
    var statedDeathValue: String? = nil
    /// True while `birthday` is a due date rather than a birth date, which is what makes the age read in weeks.
    var isPregnancy: Bool = false
    var profilePhotoId: Int? = nil
    /// In the household's extended family. The server's to decide (`PersonDTO.extended`); chosen here only when adding someone.
    var isExtended: Bool = false

    /// The server's wording for how this person relates to the signed-in account's own person — "daughter", "grandfather", "cousin" — derived by walking the relation graph in backend/relation_label.go. Read-only here and `nil` for anyone the graph doesn't reach, including when the account has no person of its own to phrase it against.
    var relationship: String? = nil

    /// How the profile photo is framed inside the avatar circle. Editable only on the web; `nil` means centred at 1×, and the server sends Go zero values for a crop that was never set.
    var profileCropX: Double? = nil
    var profileCropY: Double? = nil
    var profileCropScale: Double? = nil

    var family: Family? = nil

    /// The server id of the household this person belongs to. The pull includes linked households' people too, and chip rows list the caller's own household first (`FamilyGroups.chipOrder`). `nil` until the first pull after upgrading, and for anyone added to the account's own household offline — both read as "ours". Set before a create, it is the household they are added to.
    var familyRemoteId: Int? = nil

    @Relationship(deleteRule: .cascade)
    var growthData: [GrowthData] = []

    @Relationship(deleteRule: .cascade)
    var milestones: [Milestone] = []

    @Relationship(deleteRule: .nullify)
    var photos: [Photo] = []
    
    init(
        id: UUID = UUID(),
        remoteId: String? = nil,
        name: String,
        gender: Gender,
        birthday: Date? = nil,
        isPregnancy: Bool = false,
        isExtended: Bool = false,
        profilePhotoId: Int? = nil,
        relationship: String? = nil,
        family: Family? = nil,
        growthData: [GrowthData] = [],
        milestones: [Milestone] = [],
        photos: [Photo] = []
    ) {
        self.id = id
        self.remoteId = remoteId
        self.name = name
        self.gender = gender
        self.birthday = birthday
        self.isPregnancy = isPregnancy
        self.isExtended = isExtended
        self.profilePhotoId = profilePhotoId
        self.relationship = relationship
        self.family = family
        self.growthData = growthData
        self.milestones = milestones
        self.photos = photos
    }

    /// The birth date as exactly as the family knows it; for an expected baby, the due date. A full date always comes from `birthday`.
    var birth: StatedDate {
        get {
            if let kind = statedBirthKind.flatMap(StatedDate.Kind.init(rawValue:)), kind != .day {
                let stated = StatedDate(kind: kind, value: statedBirthValue ?? "")
                if stated.isValid { return stated }
            }
            guard let birthday else { return .unknown }
            let day = StatedDate(day: birthday)
            return day.isValid ? day : .unknown
        }
        set {
            statedBirthKind = newValue.kind.rawValue
            statedBirthValue = newValue.value
            birthday = newValue.fullDate
        }
    }

    /// The date of death as exactly as the family knows it, `unknown` when nobody has said; `nil` for the living.
    var death: StatedDate? {
        get {
            guard died == true else { return nil }
            guard let kind = statedDeathKind.flatMap(StatedDate.Kind.init(rawValue:)) else { return .unknown }
            let stated = StatedDate(kind: kind, value: statedDeathValue ?? "")
            return stated.isValid ? stated : .unknown
        }
        set {
            died = newValue != nil
            statedDeathKind = newValue?.kind.rawValue
            statedDeathValue = newValue?.value
        }
    }

    var hasDied: Bool { died == true }

    var life: LifeDates {
        LifeDates(birth: birth, isPregnancy: isPregnancy, death: death)
    }

    var anchorBirth: StatedDate? { life.anchorBirth }

    var fullBirthday: Date? { life.fullBirthday }

    /// Whether features that count from an exact day leave them out for want of a full birthday. Nobody is asked to add one for someone who has died.
    var lacksFullBirthday: Bool {
        !hasDied && !isPregnancy && fullBirthday == nil
    }

    /// Whether the server understands a birth date that isn't a full one. It says so by sending `statedBirth`; a roster with nobody synced yet can't tell.
    static func acceptsIncompleteBirths(_ people: [Person]) -> Bool {
        let synced = people.filter { $0.remoteId != nil }
        return synced.isEmpty || synced.contains { $0.statedBirthKind != nil }
    }

    /// Whether the server records deaths and former partners, which it learned together. It says so by sending `died`.
    static func recordsDeaths(_ people: [Person]) -> Bool {
        let synced = people.filter { $0.remoteId != nil }
        return synced.isEmpty || synced.contains { $0.died != nil }
    }
}

extension String {
    /// "Clara" for "Clara Jane Smith" — how chips, charts and copy name someone, as the web does.
    nonisolated var firstName: String {
        split(separator: " ").first.map(String.init) ?? self
    }
}
