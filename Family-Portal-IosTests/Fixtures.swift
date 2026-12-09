import Foundation
import SwiftData
@testable import Family_Portal_Ios

nonisolated enum Fixture {

    // MARK: - Sync

    static func person(
        id: Int,
        name: String = "Rowan",
        gender: Int = 0,
        birthday: String = "2019-08-04T00:00:00Z",
        familyId: Int = 7,
        profilePhotoId: Int? = nil,
        profileCropX: Double? = nil,
        profileCropY: Double? = nil,
        profileCropScale: Double? = nil,
        relationship: String? = nil,
        isPregnancy: Bool = false
    ) -> [String: Any] {
        var person: [String: Any] = [
            "id": id,
            "familyId": familyId,
            "name": name,
            "gender": gender,
            "birthday": birthday,
            "age": "6 years",
            "isPregnancy": isPregnancy
        ]
        if let profilePhotoId {
            person["profilePhotoId"] = profilePhotoId
        }
        if let profileCropX {
            person["profileCropX"] = profileCropX
        }
        if let profileCropY {
            person["profileCropY"] = profileCropY
        }
        if let profileCropScale {
            person["profileCropScale"] = profileCropScale
        }
        // Derived and viewer-relative, so the server omits it for anyone the graph doesn't reach.
        if let relationship {
            person["relationship"] = relationship
        }
        return person
    }

    static func personWithUnsetProfilePhoto(id: Int, name: String = "Rowan") -> [String: Any] {
        var person = self.person(id: id, name: name)
        person["profilePhotoId"] = 0
        person["profileCropX"] = 0
        person["profileCropY"] = 0
        person["profileCropScale"] = 0
        return person
    }

    static func growthData(
        id: Int,
        personId: Int,
        measurementType: Int = 0,
        value: Double = 104.5,
        unit: String = "cm",
        measurementDate: String = "2026-01-05T00:00:00Z",
        familyId: Int = 7
    ) -> [String: Any] {
        [
            "id": id,
            "personId": personId,
            "familyId": familyId,
            "measurementType": measurementType,
            "value": value,
            "unit": unit,
            "measurementDate": measurementDate,
            "createdAt": measurementDate
        ]
    }

    static func milestone(
        id: Int,
        personId: Int,
        description: String = "First steps",
        category: String = "development",
        milestoneDate: String = "2026-01-05T00:00:00Z",
        familyId: Int = 7,
        photoIds: [Int] = [],
        tagIds: [Int]? = nil,
        context: String? = nil
    ) -> [String: Any] {
        var milestone: [String: Any] = [
            "id": id,
            "personId": personId,
            "familyId": familyId,
            "description": description,
            "category": category,
            "milestoneDate": milestoneDate,
            "createdAt": milestoneDate,
            "photoIds": photoIds
        ]
        if let tagIds {
            milestone["tagIds"] = tagIds
        }
        if let context {
            milestone["context"] = context
        }
        return milestone
    }

    static func image(
        id: Int,
        title: String = "Beach",
        description: String = "",
        photoDate: String = "2026-01-05T00:00:00Z",
        familyId: Int = 7,
        tagIds: [Int]? = nil
    ) -> [String: Any] {
        var image: [String: Any] = [
            "id": id,
            "familyId": familyId,
            "ownerUserId": 1,
            "originalFilename": "photo.jpg",
            "mimeType": "image/jpeg",
            "fileSize": 1024,
            "width": 800,
            "height": 600,
            "filePath": "photos/\(id).jpg",
            "title": title,
            "description": description,
            "photoDate": photoDate,
            "createdAt": photoDate,
            "status": 0
        ]
        if let tagIds {
            image["tagIds"] = tagIds
        }
        return image
    }

    // MARK: - Tags

    static func tag(
        id: Int,
        name: String = "Holiday",
        color: String = "#4A90D9",
        familyId: Int = 7
    ) -> [String: Any] {
        [
            "id": id,
            "familyId": familyId,
            "name": name,
            "color": color,
            "createdAt": "2025-11-02T09:00:00Z"
        ]
    }

    static func tags(_ tags: [[String: Any]]) -> [String: Any] {
        ["tags": tags]
    }

    static func timelineItem(
        person: [String: Any],
        growthData: [[String: Any]] = [],
        milestones: [[String: Any]] = [],
        photos: [[String: Any]] = []
    ) -> [String: Any] {
        [
            "person": person,
            "growthData": growthData,
            "milestones": milestones,
            "photos": photos
        ]
    }

    static func timeline(_ items: [[String: Any]], relations: [[String: Any]] = []) -> [String: Any] {
        ["people": items, "relations": relations]
    }

    /// One stored edge as `ListPeople` and `GetFamilyTimeline` carry it. `kind` is `RelationKind`'s raw value: parent 0, sibling 1, partner 2.
    static func relation(id: Int, fromId: Int, toId: Int, kind: Int = 0) -> [String: Any] {
        ["id": id, "fromId": fromId, "toId": toId, "kind": kind]
    }

    /// One row of `GetPersonRelations`. An implied row is the graph answering rather than something somebody typed, so it carries no id to remove.
    static func relationView(
        id: Int,
        personId: Int,
        personName: String,
        label: String,
        stored: Bool = true
    ) -> [String: Any] {
        [
            "id": stored ? id : 0,
            "personId": personId,
            "personName": personName,
            "label": label,
            "stored": stored
        ]
    }

    static func familyPhotos(_ photos: [(image: [String: Any], people: [[String: Any]])]) -> [String: Any] {
        ["photos": photos.map { ["image": $0.image, "people": $0.people] }]
    }

    // MARK: - Chat

    static func chatMessage(
        id: Int,
        userId: Int = 1,
        userName: String = "Ada",
        content: String = "hello",
        createdAt: String = "2026-01-05T12:00:00Z",
        clientMessageId: String = "",
        familyId: Int = 7
    ) -> [String: Any] {
        [
            "id": id,
            "familyId": familyId,
            "userId": userId,
            "userName": userName,
            "content": content,
            "createdAt": createdAt,
            "clientMessageId": clientMessageId
        ]
    }

    static func chatMessageDTO(
        id: Int,
        userId: Int = 1,
        userName: String = "Ada",
        content: String = "hello",
        createdAt: String = "2026-01-05T12:00:00Z",
        clientMessageId: String = ""
    ) throws -> ChatMessageDTO {
        let json = chatMessage(
            id: id,
            userId: userId,
            userName: userName,
            content: content,
            createdAt: createdAt,
            clientMessageId: clientMessageId
        )
        return try APIClient.decode(ChatMessageDTO.self, from: JSONSerialization.data(withJSONObject: json))
    }
}

nonisolated enum TestStore {

    static func makeContext() throws -> ModelContext {
        let schema = DataStore.makeSchema()
        let container = try ModelContainer(
            for: schema,
            configurations: [ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)]
        )
        return ModelContext(container)
    }

    static func makeQueue() -> SyncQueue {
        let name = "FamilyPortalTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent(name, isDirectory: true)
            .appendingPathComponent("SyncQueue.json", isDirectory: false)
        return SyncQueue(store: SyncQueueStore(fileURL: url, legacyDefaults: defaults))
    }
}

@MainActor
enum TestSync {

    struct Harness {
        let server: FakeHTTPServer
        let service: SyncService
        let context: ModelContext
        let monitor: NetworkMonitor
        let records: FamilyRecords

        /// A new moment saved the way the form saves one, dated today.
        @discardableResult
        func saveMoment(
            _ text: String = "First steps",
            category: MilestoneCategory = .development,
            context quoteContext: String = "",
            for person: Person,
            photos: [Photo]? = nil,
            tagRemoteIds: [Int]? = nil
        ) async throws -> Milestone {
            var draft = MomentDraft(for: person, category: category)
            draft.text = text
            draft.context = quoteContext
            draft.photos = photos
            draft.tagRemoteIds = tagRemoteIds
            return try await records.save(draft)
        }

        /// The moment edited the way its editor saves one, with only the attachments changed.
        func saveEdit(of milestone: Milestone, photos: [Photo]? = nil) async throws {
            var draft = MomentDraft(editing: milestone)
            draft.photos = photos
            try await records.save(draft)
        }
    }

    static func harness(connected: Bool = true) throws -> Harness {
        let server = FakeHTTPServer()
        let context = try TestStore.makeContext()
        let monitor = NetworkMonitor(startMonitoring: false)
        monitor.isConnected = connected

        let service = SyncService(
            modelContext: context,
            apiClient: server.apiClient(),
            networkMonitor: monitor,
            syncQueue: TestStore.makeQueue()
        )
        let records = FamilyRecords(modelContext: context, sync: service)
        return Harness(server: server, service: service, context: context, monitor: monitor, records: records)
    }
}

// MARK: - Mapping, as the pull does it

/// A blank record with the DTO applied: what the pull does with a record it has not seen, so a test of the mapping exercises the code the app runs.
func applied(_ dto: PersonDTO) -> Person {
    let person = Person(name: "", gender: .other)
    applyPersonDTO(dto, to: person)
    return person
}

func applied(_ dto: GrowthDataDTO) -> GrowthData {
    let data = GrowthData(measurementType: .height, value: 0, unit: .centimeters, date: Date())
    applyGrowthDataDTO(dto, to: data)
    return data
}

func applied(_ dto: MilestoneDTO) -> Milestone {
    let milestone = Milestone(descriptionText: "", category: .other, date: Date())
    applyMilestoneDTO(dto, to: milestone)
    return milestone
}

func applied(_ dto: ImageDTO) -> Photo {
    let photo = Photo(title: "", descriptionText: "", photoDate: Date())
    applyPhotoDTO(dto, to: photo)
    return photo
}
