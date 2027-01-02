@preconcurrency import Foundation

extension KeyedDecodingContainer {
    /// A list that may be missing: Go marshals a nil slice as `null`, and an absent key reads the same way. For the hand-written decoders that remain; a field that only needs this is `@OrZero`.
    nonisolated func decodeList<T: Decodable>(_ type: T.Type, forKey key: Key) throws -> [T] {
        try decodeIfPresent([T].self, forKey: key) ?? []
    }

    nonisolated func decode<Value: Decodable & ZeroValue>(_ type: OrZero<Value>.Type, forKey key: Key) throws -> OrZero<Value> {
        OrZero(wrappedValue: try decodeOrZero(forKey: key))
    }

    /// `@OrZero`'s rule for a plain `var`, in the hand-written decoders of types that are changed after decoding.
    nonisolated func decodeOrZero<Value: Decodable & ZeroValue>(forKey key: Key) throws -> Value {
        try decodeIfPresent(Value.self, forKey: key) ?? .zero
    }
}

/// What Go marshals for an unset field, and so what a missing key means: `omitempty` drops zero values, a nil slice arrives as `null`, and a server older than a field never sends it.
nonisolated protocol ZeroValue {
    static var zero: Self { get }
}

nonisolated extension Int: ZeroValue {}
nonisolated extension Double: ZeroValue {}
nonisolated extension Bool: ZeroValue { static var zero: Bool { false } }
nonisolated extension String: ZeroValue { static var zero: String { "" } }
nonisolated extension Array: ZeroValue { static var zero: Array { [] } }
nonisolated extension Dictionary: ZeroValue { static var zero: Dictionary { [:] } }

/// A field that reads as its zero value when the key is missing or `null`, rather than failing the whole response. The one rule every DTO shares, written once instead of as a hand-written decoder per type; fields left plain still throw when missing, so a malformed response is still caught.
/// Get-only: a settable wrapped property in a `nonisolated` struct is refused ("'nonisolated' cannot be applied to mutable stored properties", an error in Swift 6), even where a plain `var` is accepted. A hand-written init therefore sets the storage (`_title = OrZero(wrappedValue: title)`), and a type whose fields change after decoding keeps plain `var`s and decodes them with `decodeOrZero` instead.
@propertyWrapper
nonisolated struct OrZero<Value: ZeroValue> {
    let wrappedValue: Value

    init(wrappedValue: Value) {
        self.wrappedValue = wrappedValue
    }
}

nonisolated extension OrZero: Decodable where Value: Decodable {
    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        wrappedValue = container.decodeNil() ? .zero : try container.decode(Value.self)
    }
}

nonisolated extension OrZero: Encodable where Value: Encodable {
    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(wrappedValue)
    }
}

nonisolated extension OrZero: Equatable where Value: Equatable {}
nonisolated extension OrZero: Hashable where Value: Hashable {}
nonisolated extension OrZero: Sendable where Value: Sendable {}

nonisolated struct AuthResponseDTO: Codable, Sendable {
    let id: Int
    let name: String
    let email: String
    let isAdmin: Bool
    let familyId: Int?
    /// The person record standing in for this account, which is the subject every derived relationship label is phrased against. `omitempty` on the Go side, so an account never linked to a person simply omits the key.
    let personId: Int?
    /// Every family this account can see and its role in each — what `FamilyAccess` reads to decide which add, edit and delete controls to show.
    @OrZero var families: [FamilyRefDTO]
}

/// One family in the auth response (backend/users.go `FamilyRef`). `role` is the backend's `AccessLevel`; see `FamilyAccess`.
nonisolated struct FamilyRefDTO: Codable, Sendable, Equatable {
    let id: Int
    @OrZero var name: String = ""
    @OrZero var role: Int
    @OrZero var isPrimary: Bool = false
}

/// What every sign-in answers with — password, Google, Apple, a new account — and what `api/refresh` answers with too.
nonisolated struct SessionResponseDTO: Codable, Sendable, Refusable {
    let success: Bool
    let error: String?
    let token: String?
    let auth: AuthResponseDTO?
}

nonisolated struct CreateAccountRequestDTO: Codable, Sendable {
    let name: String
    let email: String
    let password: String
    let confirmPassword: String
    let familyCode: String
    let initialPersonName: String
    let initialPersonGender: Int
    let initialPersonBirthdate: String
    /// An adult already in the invited family to sign up as, in place of adding an initial person. 0 for none.
    var claimPersonId: Int = 0
}

nonisolated struct GetInviteClaimsRequestDTO: Encodable, Sendable {
    let code: String
}

nonisolated struct InviteClaimDTO: Decodable, Sendable, Identifiable, Equatable {
    let personId: Int
    let name: String

    var id: Int { personId }
}

/// Empty for an unknown code: the proc answers the same either way, so it can't be used to test codes.
nonisolated struct GetInviteClaimsResponseDTO: Decodable, Sendable {
    @OrZero var familyName: String
    @OrZero var claims: [InviteClaimDTO]
}

nonisolated struct RequestPasswordResetRequestDTO: Codable, Sendable {
    let email: String
}

nonisolated struct RequestPasswordResetResponseDTO: Codable, Sendable, Refusable {
    let success: Bool
    let error: String?
}

/// `DeleteAccountRequest` in backend/account_deletion.go. `password` is empty for a Google-only account, where `confirmEmail` carries the whole weight.
nonisolated struct DeleteAccountRequestDTO: Codable, Sendable {
    let password: String
    let confirmEmail: String
}

nonisolated struct DeleteAccountResponseDTO: Codable, Sendable, Refusable {
    let success: Bool
    let error: String?
}

nonisolated struct MobileVersionPolicyDTO: Codable, Sendable {
    let status: String
    let minimumVersion: String
    let latestVersion: String
    let updateUrl: String
    let updateMessage: String
}

nonisolated struct FamilyInfoDTO: Codable, Sendable, Identifiable {
    let id: Int
    let name: String
    var inviteCode: String
    @OrZero var role: Int
    @OrZero var isPrimary: Bool

    func withInviteCode(_ inviteCode: String) -> FamilyInfoDTO {
        var copy = self
        copy.inviteCode = inviteCode
        return copy
    }
}

nonisolated struct FamilyInfoResponseDTO: Codable, Sendable {
    let id: Int
    let name: String
    let inviteCode: String
    @OrZero var families: [FamilyInfoDTO]
}

nonisolated struct JoinFamilyRequestDTO: Codable, Sendable {
    let inviteCode: String
}

/// Joining or leaving a family: the refreshed identity, since the account's families and primary family may both have changed.
nonisolated struct FamilyChangeResponseDTO: Codable, Sendable, Refusable {
    let success: Bool
    let error: String?
    let auth: AuthResponseDTO?
}

// MARK: - Membership (backend/membership_procs.go)

nonisolated struct FamilyMemberDTO: Codable, Sendable, Identifiable {
    let userId: Int
    let name: String
    let email: String
    @OrZero var role: Int
    @OrZero var isOwner: Bool
    @OrZero var isSelf: Bool

    var id: Int { userId }
}

nonisolated struct FamilyIdRequestDTO: Codable, Sendable {
    let familyId: Int
}

nonisolated struct ListFamilyMembersResponseDTO: Codable, Sendable {
    @OrZero var familyId: Int
    @OrZero var members: [FamilyMemberDTO]
    @OrZero var callerIsOwner: Bool
}

nonisolated struct RemoveFamilyMemberRequestDTO: Codable, Sendable {
    let familyId: Int
    let userId: Int
}

nonisolated struct RemoveFamilyMemberResponseDTO: Codable, Sendable, Refusable {
    let success: Bool
    let error: String?
    @OrZero var members: [FamilyMemberDTO]
}

// MARK: - Immediate and extended family (backend/family_groups.go)

/// One household's roster with its own choice, which can differ from what the signed-in account sees.
nonisolated struct HouseholdPeopleDTO: Codable, Sendable, Identifiable {
    let familyId: Int
    @OrZero var name: String
    @OrZero var personIds: [Int]
    @OrZero var extendedIds: [Int]

    var id: Int { familyId }
}

nonisolated struct ListHouseholdPeopleResponseDTO: Codable, Sendable {
    @OrZero var households: [HouseholdPeopleDTO]
}

nonisolated struct SetPeopleExtendedRequestDTO: Codable, Sendable {
    let familyId: Int
    let personIds: [Int]
    let extended: Bool
}

nonisolated struct SetPeopleExtendedResponseDTO: Codable, Sendable {
    let household: HouseholdPeopleDTO
}

// MARK: - Family links (backend/family_link_procs.go)

nonisolated struct LinkScopesDTO: Codable, Sendable {
    @OrZero var people: Bool
    @OrZero var milestones: Bool
    @OrZero var photos: Bool
    @OrZero var growth: Bool
    @OrZero var activities: Bool
}

nonisolated struct FamilyLinkDTO: Codable, Sendable, Identifiable {
    /// The backend's `LinkPending`.
    static let pending = 0

    let id: Int
    @OrZero var fromFamilyName: String
    let toFamilyId: Int
    @OrZero var toFamilyName: String
    @OrZero var kind: String
    let scopes: LinkScopesDTO
    let status: Int
    @OrZero var outgoing: Bool
}

nonisolated struct ListFamilyLinksResponseDTO: Codable, Sendable {
    @OrZero var links: [FamilyLinkDTO]
}

nonisolated struct AcceptFamilyLinkRequestDTO: Codable, Sendable {
    let id: Int
    let showOnHome: Bool
}

nonisolated struct FamilyLinkIdRequestDTO: Codable, Sendable {
    let id: Int
}

nonisolated struct FamilyLinkActionResponseDTO: Codable, Sendable, Refusable {
    let success: Bool
    let error: String?
}

nonisolated struct RotateInviteCodeResponseDTO: Codable, Sendable, Refusable {
    let success: Bool
    let error: String?
    @OrZero var familyId: Int
    @OrZero var inviteCode: String
}

nonisolated struct RegisterPushDeviceRequestDTO: Codable, Sendable {
    let token: String
    let platform: String
    let environment: String
    let bundleId: String
}

nonisolated struct RegisterPushDeviceResponseDTO: Codable, Sendable {
    let success: Bool
}

nonisolated struct UnregisterPushDeviceRequestDTO: Codable, Sendable {
    let token: String
}

nonisolated struct UnregisterPushDeviceResponseDTO: Codable, Sendable {
    let success: Bool
}

nonisolated struct PersonDTO: Codable, Sendable {
    let id: Int
    let familyId: Int
    let name: String
    let gender: Int
    /// Year 0001 unless the birth date is a full one. Read `birth` or `fullBirthday` instead.
    let birthday: Date
    /// Absent from a server that only knows full birthdays.
    var statedBirth: StatedDate? = nil
    /// Both absent from a server that doesn't record deaths. Read `death` instead.
    var died: Bool? = nil
    var statedDeath: StatedDate? = nil
    /// The server's own rendering of the age. Not used — `AgeCalculator` computes it locally, because this goes stale the moment a birthday passes.
    @OrZero var age: String
    /// True while `birthday` is a due date rather than a birth date; it keeps deciding weeks-vs-months after the due date passes. Absent from a server predating the field, which reads as "not a pregnancy".
    @OrZero var isPregnancy: Bool = false
    var profilePhotoId: Int? = nil
    var profileCropX: Double? = nil
    var profileCropY: Double? = nil
    var profileCropScale: Double? = nil
    /// In the household's extended family, as resolved for the signed-in account. Filled in only by the roster, `AddPerson` and `UpdatePerson`; elsewhere (the people on a photo, `SetProfilePhoto`) it reads false whoever it is. Absent from a server predating the choice, where everyone is immediate.
    @OrZero var extended: Bool = false
    /// How this person relates to the *caller's* own person, worded by the server ("daughter", "grandfather"). Derived, viewer-relative and `omitempty`: absent whenever the graph does not connect the two.
    var relationship: String? = nil

    var birth: StatedDate {
        if let statedBirth, statedBirth.isValid { return statedBirth }
        let day = StatedDate(day: birthday)
        return day.isValid ? day : .unknown
    }

    /// `nil` for the living, and `unknown` for a date nobody has given or this build can't read.
    var death: StatedDate? {
        guard died == true else { return nil }
        return statedDeath.flatMap { $0.isValid ? $0 : nil } ?? .unknown
    }

    var life: LifeDates {
        LifeDates(birth: birth, isPregnancy: isPregnancy, death: death)
    }

    var anchorBirth: StatedDate? { life.anchorBirth }

    var fullBirthday: Date? { life.fullBirthday }
}

nonisolated struct GrowthDataDTO: Codable, Sendable {
    let id: Int
    let personId: Int
    let familyId: Int
    let measurementType: Int
    let value: Double
    let unit: String
    let measurementDate: Date
    let createdAt: Date
}

nonisolated struct MilestoneDTO: Codable, Sendable {
    let id: Int
    let personId: Int
    let familyId: Int
    let descriptionText: String
    let category: String
    @OrZero var context: String
    let milestoneDate: Date
    let createdAt: Date
    @OrZero var photoIds: [Int]
    /// Tags on this milestone. `TagIds` carries `omitempty`, so absent and empty mean the same thing on the way in — unlike `photoIds` on the way out.
    @OrZero var tagIds: [Int]
    /// Set only on an interview answer (`omitempty`), so every other moment reads 0.
    @OrZero var interviewId: Int
    @OrZero var questionId: Int
    /// What the family said about when it happened. Absent from servers older than approximate dates, where `milestoneDate` is an exact day; otherwise `milestoneDate` is only a sort key unless this is an exact day.
    var recordTime: RecordTime?
    /// A note beside an interview answer, like how it was said. Empty on every other moment.
    @OrZero var note: String

    enum CodingKeys: String, CodingKey {
        case id, personId, familyId, category, context, milestoneDate, createdAt, note
        case descriptionText = "description"
        case photoIds
        case tagIds
        case interviewId, questionId
        case recordTime
    }
}

nonisolated struct ImageDTO: Codable, Sendable {
    let id: Int
    let familyId: Int
    let ownerUserId: Int
    let originalFilename: String
    let mimeType: String
    let fileSize: Int
    let width: Int
    let height: Int
    let filePath: String
    let title: String
    let descriptionText: String
    let photoDate: Date
    let createdAt: Date
    /// 0 ready, 1 processing, 2 failed. A video spends real time at 1, and one the server rejected sits at 2 with `processingError` saying why.
    let status: Int
    @OrZero var tagIds: [Int]
    /// 0 a photo, 1 a video (backend/media.go `MediaKind`). Absent from servers older than video, which only had photos.
    @OrZero var mediaKind: Int
    @OrZero var durationMs: Int
    /// A sentence the server wrote for showing as is, set on a video it could not accept.
    @OrZero var processingError: String
    /// See `MilestoneDTO.recordTime`.
    var recordTime: RecordTime?

    enum CodingKeys: String, CodingKey {
        case id, familyId, ownerUserId, originalFilename, mimeType, fileSize, width, height, filePath, title
        case descriptionText = "description"
        case photoDate, createdAt, status, tagIds
        case mediaKind, durationMs, processingError
        case recordTime
    }
}

nonisolated struct TagDTO: Codable, Sendable, Identifiable {
    let id: Int
    let familyId: Int
    let name: String
    @OrZero var color: String
    /// What photos this tag should be suggested for, e.g. "kids at the lake cabin". Only the Tags screen shows it; it is not mirrored into `FamilyTag`.
    @OrZero var autoPhrase: String
}

// MARK: - Tag vocabulary (backend/tags.go)
// Online only, like membership changes: a duplicate name is refused by the server, so nothing is queued.

nonisolated struct CreateTagRequestDTO: Encodable, Sendable {
    let name: String
    let color: String
    /// 0 lets the server pick the caller's primary family.
    let familyId: Int
    let autoPhrase: String
}

nonisolated struct UpdateTagRequestDTO: Encodable, Sendable {
    let id: Int
    let name: String
    let color: String
    /// A pointer on the server: absent leaves the phrase alone, empty clears it. The Tags screen always sends what its field holds.
    let autoPhrase: String
}

nonisolated struct DeleteTagRequestDTO: Encodable, Sendable {
    let id: Int
}

/// `CreateTag` and `UpdateTag` both answer with the saved tag.
nonisolated struct TagResponseDTO: Decodable, Sendable {
    let tag: TagDTO
}

nonisolated struct ListTagsResponseDTO: Codable, Sendable {
    @OrZero var tags: [TagDTO]
}

nonisolated struct PhotoWithPeopleDTO: Codable, Sendable {
    let image: ImageDTO
    let people: [PersonDTO]
    /// With `collapseSimilar`, the other photos in this cover's group of similar shots. Absent otherwise.
    var similar: [Int]? = nil
    /// For a video a search found, where in it: absent for a photo, or a video matched only by its title.
    var match: MediaMatchDTO? = nil
    /// How many clips a video has; absent for a photo and for a video with none.
    var clipCount: Int? = nil
}

/// Where in a video a search matched (backend/photos.go `MediaMatch`): a frame that looks like the query, or a line of the transcript that says it.
nonisolated struct MediaMatchDTO: Codable, Sendable, Hashable {
    /// `"frame"` or `"transcript"`.
    @OrZero var source: String
    @OrZero var offsetMs: Int
    /// The line, for a transcript match.
    @OrZero var snippet: String

    static let frame = "frame"
    static let transcript = "transcript"
}

nonisolated struct GetPersonResponseDTO: Codable, Sendable {
    let person: PersonDTO?
    @OrZero var growthData: [GrowthDataDTO]
    @OrZero var milestones: [MilestoneDTO]
    @OrZero var photos: [ImageDTO]
}

nonisolated struct ListPeopleResponseDTO: Codable, Sendable {
    let people: [PersonDTO]
}

nonisolated struct AddGrowthDataResponseDTO: Codable, Sendable {
    let growthData: GrowthDataDTO
}

/// Only the values the request sent, height first.
nonisolated struct AddCheckupResponseDTO: Decodable, Sendable {
    @OrZero var growthData: [GrowthDataDTO]
}

nonisolated struct UpdateGrowthDataResponseDTO: Codable, Sendable {
    let growthData: GrowthDataDTO
}

nonisolated struct AddMilestoneResponseDTO: Codable, Sendable {
    let milestone: MilestoneDTO
}

nonisolated struct UpdateMilestoneResponseDTO: Codable, Sendable {
    let milestone: MilestoneDTO
}

nonisolated struct AddPhotoResponseDTO: Codable, Sendable {
    let image: ImageDTO
}

nonisolated struct UpdatePhotoResponseDTO: Codable, Sendable {
    let image: ImageDTO
}

nonisolated struct GetPhotoRequestDTO: Encodable, Sendable {
    let id: Int
}

/// One photo with what the analysis knows about it. The app mirrors photos through `ListFamilyPhotos`, so this is fetched only by the photo page, for `place` and `suggestions`.
nonisolated struct GetPhotoResponseDTO: Decodable, Sendable {
    let image: ImageDTO
    @OrZero var people: [PersonDTO]
    /// Only for members of the family that owns the photo, and only when it carries a location.
    let place: PhotoPlaceDTO?
    /// Pending tag suggestions, for people who can tag the photo. Empty wherever the vision daemon isn't running.
    @OrZero var suggestions: [SuggestedTagDTO]
}

/// The sync pull sends this empty and gets every photo in one page. Search fills `query` and pages through `cursor`.
nonisolated struct ListFamilyPhotosRequestDTO: Encodable, Sendable {
    var query: String? = nil
    /// 0 or absent returns every match in one response.
    var limit: Int? = nil
    var cursor: String? = nil
    /// Any-of, like `PhotoFilter`'s people. A name in `query` narrows to all-of on the server's side.
    var personIds: [Int]? = nil
    var tagIds: [Int]? = nil
    var dateFrom: String? = nil  // "yyyy-MM-dd"
    var dateTo: String? = nil
    /// A key from `ListPhotoPlaces`.
    var placeKey: String? = nil
    /// Lists each group of similar shots as its best photo, with the rest in `similar`. Browsing only; a query ignores it.
    var collapseSimilar: Bool? = nil
}

nonisolated struct ListFamilyPhotosResponseDTO: Decodable, Sendable {
    @OrZero var photos: [PhotoWithPeopleDTO]
    /// Empty on the last page. A search's cursors look like `s60`.
    @OrZero var nextCursor: String
    /// For a search: the people named in the query, whom every result shows.
    @OrZero var matchedPersonIds: [Int]
    /// `"semantic"`, or `"text"` when the vision daemon is unavailable and only titles and descriptions were searched. Empty for a plain listing.
    @OrZero var searchMode: String
}

nonisolated struct FamilyTimelineItemDTO: Codable, Sendable {
    let person: PersonDTO
    @OrZero var growthData: [GrowthDataDTO]
    @OrZero var milestones: [MilestoneDTO]
    @OrZero var photos: [ImageDTO]
}

nonisolated struct GetFamilyTimelineResponseDTO: Decodable, Sendable {
    @OrZero var people: [FamilyTimelineItemDTO]
    /// The stored edges among `people`, the same set `ListPeople` returns. The app syncs through this one proc, so without them the roster would have no way to band a family by generation short of a call per person.
    @OrZero var relations: [RelationDTO] = []
    /// Every year with an entry, newest first, whatever the window — History's **Jump to year** menu.
    @OrZero var years: [Int] = []
    /// Empty unless the request set `includeActivities`. Appearances are not in SwiftData; History fetches them per window and caches them beside the activity snapshots.
    @OrZero var appearances: [TimelineAppearanceDTO] = []
}

// MARK: - Request DTOs

nonisolated struct GoogleTokenLoginRequestDTO: Encodable, Sendable {
    let idToken: String
    /// An invite code to join with; empty means none.
    let familyCode: String
}

/// `AppleTokenLoginRequest` in backend/apple_auth.go. `name` is only ever non-empty on a user's
/// first authorization; the server treats an empty one as absent and names the account itself.
nonisolated struct AppleTokenLoginRequestDTO: Encodable, Sendable {
    let idToken: String
    let name: String
    /// Exchanged server-side for the refresh token account deletion revokes, as App Store Review
    /// Guideline 5.1.1(v) requires. The server treats an empty one as "nothing to exchange".
    let authorizationCode: String
    /// An invite code to join with; empty means none.
    let familyCode: String
}

nonisolated struct AddPersonRequestDTO: Encodable, Sendable {
    let name: String
    let gender: Int
    let birthdate: String  // "yyyy-MM-dd"
    /// True while `birthdate` is a due date. The server keeps the age in weeks off this flag rather than off the date, so an overdue baby still reads 41 weeks.
    let isPregnancy: Bool
    /// What the new person is to `anchorId`, as `StatedRelation` codes it. `0` with `anchorId: 0` records no relationship, which the server reads as "not saying yet".
    let stated: Int
    let anchorId: Int
    /// The same stated relation against more people, so "child of Steven and Ruth" is one write. Ids that are 0, the new person, repeated, or already stored are skipped server-side; one naming somebody the caller cannot see fails the whole call.
    let additionalAnchorIds: [Int]
    /// People the new person is a parent of too, in the same write — a partner added after the children.
    let childIds: [Int]
    let extended: Bool
    /// Replaces `birthdate`, which is empty when the birth date isn't a full one.
    let statedBirth: StatedDate?
    let died: Bool?
    let statedDeath: StatedDate?
    /// Left out to add to the account's own household.
    let familyId: Int?

    nonisolated init(
        name: String,
        gender: Int,
        birthdate: String,
        isPregnancy: Bool = false,
        stated: Int,
        anchorId: Int,
        additionalAnchorIds: [Int] = [],
        childIds: [Int] = [],
        extended: Bool = false,
        statedBirth: StatedDate? = nil,
        died: Bool? = nil,
        statedDeath: StatedDate? = nil,
        familyId: Int? = nil
    ) {
        self.name = name
        self.gender = gender
        self.birthdate = birthdate
        self.isPregnancy = isPregnancy
        self.stated = stated
        self.anchorId = anchorId
        self.additionalAnchorIds = additionalAnchorIds
        self.childIds = childIds
        self.extended = extended
        self.statedBirth = statedBirth
        self.died = died
        self.statedDeath = statedDeath
        self.familyId = familyId
    }
}

nonisolated struct UpdatePersonRequestDTO: Encodable, Sendable {
    let id: Int
    let name: String
    let gender: Int
    let birthdate: String  // "yyyy-MM-dd"
    /// Not optional to send: `UpdatePerson` assigns this unconditionally, so omitting it decodes as `false` on the Go side and quietly un-pregnancies the record.
    let isPregnancy: Bool
    /// Replaces `birthdate`. Left out, the server keeps an incomplete birth date whatever `birthdate` says.
    let statedBirth: StatedDate?
    /// Left out, the server keeps what it holds. `false` clears the date too.
    let died: Bool?
    let statedDeath: StatedDate?

    nonisolated init(
        id: Int,
        name: String,
        gender: Int,
        birthdate: String,
        isPregnancy: Bool = false,
        statedBirth: StatedDate? = nil,
        died: Bool? = nil,
        statedDeath: StatedDate? = nil
    ) {
        self.id = id
        self.name = name
        self.gender = gender
        self.birthdate = birthdate
        self.isPregnancy = isPregnancy
        self.statedBirth = statedBirth
        self.died = died
        self.statedDeath = statedDeath
    }
}

// MARK: - Relationships (backend/relation.go)

/// One relationship as the server words it for a subject: `label` is what `personName` is *to the person asked about*, already gendered from the target, so the same edge reads correctly from either end.
/// A row is either **stored** — somebody typed it, and `relationId` names the row to remove — or **implied**, worked out from the edges: the siblings that follow from a shared parent, a grandmother two parent edges up. Implied rows all arrive with `relationId` 0, which is why `id` is composed rather than taken from the wire: keying a list on the wire id would collapse every implied row into one.
nonisolated struct RelationViewDTO: Codable, Sendable, Identifiable {
    let relationId: Int
    let personId: Int
    let personName: String
    let label: String
    /// False when nobody stated this — there is no row behind it, so it cannot be removed.
    let stored: Bool

    var id: String { stored ? "stored-\(relationId)" : "implied-\(personId)" }

    enum CodingKeys: String, CodingKey {
        case relationId = "id"
        case personId, personName, label, stored
    }

    nonisolated init(relationId: Int, personId: Int, personName: String, label: String, stored: Bool = true) {
        self.relationId = relationId
        self.personId = personId
        self.personName = personName
        self.label = label
        self.stored = stored
    }

    nonisolated init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        relationId = try container.decodeIfPresent(Int.self, forKey: .relationId) ?? 0
        personId = try container.decodeIfPresent(Int.self, forKey: .personId) ?? 0
        personName = try container.decodeIfPresent(String.self, forKey: .personName) ?? ""
        label = try container.decodeIfPresent(String.self, forKey: .label) ?? ""
        // A server predating the split sent only stored rows, so its silence means stored.
        stored = try container.decodeIfPresent(Bool.self, forKey: .stored) ?? true
    }
}

/// One stored edge of the graph as it travels — `Relation` in backend/relation.go, carried by `ListPeople` and `GetFamilyTimeline`.
nonisolated struct RelationDTO: Codable, Sendable, Identifiable {
    @OrZero var id: Int
    @OrZero var fromId: Int
    @OrZero var toId: Int
    /// `RelationKind`'s raw value. Decoded as an `Int` rather than the enum so a kind added server-side is dropped rather than failing the whole pull.
    @OrZero var kind: Int
}

nonisolated struct GetPersonRelationsRequestDTO: Encodable, Sendable {
    let personId: Int
}

nonisolated struct GetPersonRelationsResponseDTO: Codable, Sendable {
    /// A refusal sends the whole struct zero-valued, so every field here defaults.
    @OrZero var personId: Int
    @OrZero var relations: [RelationViewDTO]
    /// False when the caller may see this person but not edit them, which is the server's own answer rather than something the app re-derives.
    @OrZero var manageable: Bool
}

nonisolated struct GetRelationLabelsRequestDTO: Encodable, Sendable {
    let subjectId: Int
}

/// What one visible person is to the subject. Anyone the server can't name is left out.
nonisolated struct RelationLabelDTO: Codable, Sendable {
    @OrZero var personId: Int
    @OrZero var label: String
}

nonisolated struct GetRelationLabelsResponseDTO: Codable, Sendable {
    @OrZero var labels: [RelationLabelDTO]

    var byPersonId: [Int: String] {
        Dictionary(labels.map { ($0.personId, $0.label) }, uniquingKeysWith: { first, _ in first })
    }
}

nonisolated struct AddRelationRequestDTO: Encodable, Sendable {
    let personId: Int
    let anchorId: Int
    /// `StatedRelation`'s raw value: what `personId` is to `anchorId`.
    let stated: Int
    /// More people the same statement applies to, saved in one write. See `AddPersonRequestDTO.additionalAnchorIds` for what the server skips and what it refuses.
    let additionalAnchorIds: [Int]

    nonisolated init(personId: Int, anchorId: Int, stated: Int, additionalAnchorIds: [Int] = []) {
        self.personId = personId
        self.anchorId = anchorId
        self.stated = stated
        self.additionalAnchorIds = additionalAnchorIds
    }
}

nonisolated struct RemoveRelationRequestDTO: Encodable, Sendable {
    let relationId: Int
}

/// `RelationActionResponse`. Refusals arrive as HTTP 200 with `success: false`, and `relations` is a struct, so `omitempty` does nothing for it: a refusal still carries a zero-valued one that must not be mistaken for "this person has no relationships".
nonisolated struct RelationActionResponseDTO: Decodable, Sendable, Refusable {
    let success: Bool
    let error: String?
    let relations: GetPersonRelationsResponseDTO?
}

nonisolated struct AddGrowthDataRequestDTO: Encodable, Sendable {
    let personId: Int
    let measurementType: String  // "height" or "weight"
    let value: Double
    let unit: String             // "cm", "in", "kg", "lbs"
    /// The device's local day, as an exact day.
    let recordTime: RecordTime?
}

/// One value of a checkup. The type is the key it is sent under, not a field.
nonisolated struct CheckupValueDTO: Encodable, Sendable {
    let value: Double
    let unit: String
}

/// `AddCheckup`: a height and a weight for one person on one day, in one transaction. Either value may be left out, never both.
nonisolated struct AddCheckupRequestDTO: Encodable, Sendable {
    let personId: Int
    let recordTime: RecordTime?
    let height: CheckupValueDTO?
    let weight: CheckupValueDTO?
}

nonisolated struct UpdateGrowthDataRequestDTO: Encodable, Sendable {
    let id: Int
    let measurementType: String
    let value: Double
    let unit: String
    let recordTime: RecordTime?
}

nonisolated struct DeleteRequestDTO: Encodable, Sendable {
    let id: Int
}

nonisolated struct SuccessResponseDTO: Decodable, Sendable {
    let success: Bool
}

nonisolated struct AddMilestoneRequestDTO: Encodable, Sendable {
    let personId: Int
    let description: String
    let category: String
    /// Kept only for quotes; the server clears it for any other category.
    let context: String
    /// Photos to attach. `nil` omits the key entirely.
    let photoIds: [Int]?
    /// Tags to attach in the same transaction, so a milestone never lands without them. `nil` omits the key.
    let tagIds: [Int]?
    /// Required: the server refuses a moment without one.
    let recordTime: RecordTime
}

nonisolated struct UpdateMilestoneRequestDTO: Encodable, Sendable {
    let id: Int
    let description: String
    let category: String
    /// Sent every time: an update without it clears the context.
    let context: String
    /// The complete attachment set, not a delta. `nil` vs `[]` is the distinction that matters: absent leaves attachments alone, empty detaches them all.
    let photoIds: [Int]?
    /// The complete tag set, with the same `nil`-vs-`[]` rule as `photoIds`. An editor that did not show the tag picker sends `nil`.
    let tagIds: [Int]?
    /// Sent with every update; the server ignores it only for an interview answer, whose date is the interview's.
    let recordTime: RecordTime
}

nonisolated struct UpdatePhotoRequestDTO: Encodable, Sendable {
    let id: Int
    let title: String
    let description: String
    /// `nil` omits the key, which leaves the photo's date as it is.
    let recordTime: RecordTime?
}

nonisolated struct AddPeopleToPhotoRequestDTO: Encodable, Sendable {
    let photoId: Int
    let personIds: [Int]
}

nonisolated struct RemovePersonFromPhotoRequestDTO: Encodable, Sendable {
    let photoId: Int
    let personId: Int
}

/// The complete tag set for a photo, not a delta. Unlike `photoIds` on a milestone there is no absent-vs-empty distinction to preserve.
nonisolated struct UpdatePhotoTagsRequestDTO: Encodable, Sendable {
    let photoId: Int
    let tagIds: [Int]
}

nonisolated struct UpdateMilestoneTagsRequestDTO: Encodable, Sendable {
    let milestoneId: Int
    let tagIds: [Int]
}

/// A proc whose Go response type has no fields at all, which marshals as the literal body `{}`. `SuccessResponseDTO` would throw on the missing key.
nonisolated struct EmptyResponseDTO: Decodable, Sendable {}

nonisolated struct AddPersonResponseDTO: Decodable, Sendable {
    let person: PersonDTO
    @OrZero var growthData: [GrowthDataDTO]
    @OrZero var milestones: [MilestoneDTO]
    @OrZero var photos: [ImageDTO]
}

/// Also what `GetPerson` answers with, its records aside.
nonisolated struct UpdatePersonResponseDTO: Decodable, Sendable {
    let person: PersonDTO
}

nonisolated struct GetPersonRequestDTO: Encodable, Sendable {
    let id: Int
}

nonisolated struct SetProfilePhotoRequestDTO: Encodable, Sendable {
    let personId: Int
    let photoId: Int
    let cropX: Double
    let cropY: Double
    let cropScale: Double
}

nonisolated struct SetProfilePhotoResponseDTO: Decodable, Sendable {
    let person: PersonDTO
}
