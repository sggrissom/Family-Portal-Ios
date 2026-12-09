import Foundation
import SwiftData
import Testing
@testable import Family_Portal_Ios

/// Saving a moment through `FamilyRecords`: what is stored, what is queued, and that a refused draft leaves neither behind.
@MainActor
@Suite("Family records: moments")
struct FamilyRecordsTests {

    private static func person(in harness: TestSync.Harness, remoteId: String? = "12") throws -> Person {
        let person = Person(name: "Rowan", gender: .other, birthday: DaySummaries.date(of: "2020-03-01"))
        person.remoteId = remoteId
        harness.context.insert(person)
        try harness.context.save()
        return person
    }

    private static func moments(in harness: TestSync.Harness) throws -> [Milestone] {
        try harness.context.fetch(FetchDescriptor<Milestone>())
    }

    private static func queued<Payload: Decodable>(_ type: Payload.Type, in harness: TestSync.Harness) async throws -> (PendingOperation, Payload) {
        let operations = await harness.service.syncQueue.allOperations()
        let operation = try #require(operations.last)
        return (operation, try JSONDecoder().decode(Payload.self, from: operation.payload))
    }

    // MARK: - Create

    @Test("A new moment is stored with its record time, and queued with the same one")
    func createStoresAndQueues() async throws {
        let harness = try TestSync.harness(connected: false)
        let person = try Self.person(in: harness)
        let now = try #require(DaySummaries.date(of: "2026-11-05"))

        var draft = MomentDraft(for: person)
        draft.text = "First steps"
        let milestone = try await harness.records.save(draft, now: now)

        #expect(try Self.moments(in: harness).map(\.id) == [milestone.id])
        let recordTime = try #require(milestone.recordTime)
        #expect(recordTime.isExactDay)
        #expect(recordTime.from == "2026-11-05")
        #expect(milestone.date == DaySummaries.date(of: "2026-11-05"))
        #expect(milestone.person?.id == person.id)

        let (operation, payload) = try await Self.queued(CreateMilestonePayload.self, in: harness)
        #expect(await harness.service.syncQueue.count() == 1)
        #expect(operation.type == .createMilestone)
        #expect(operation.localId == milestone.id.uuidString)
        #expect(payload.recordTime == recordTime)
        #expect(payload.personLocalId == person.id.uuidString)
        // The person is on the server, so nothing waits on it.
        #expect(operation.dependsOnLocalId == nil)
    }

    @Test("A moment for someone not synced yet waits for them")
    func createWaitsForUnsyncedPerson() async throws {
        let harness = try TestSync.harness(connected: false)
        let person = try Self.person(in: harness, remoteId: nil)

        try await harness.saveMoment(for: person)

        let (operation, _) = try await Self.queued(CreateMilestonePayload.self, in: harness)
        #expect(operation.dependsOnLocalId == person.id.uuidString)
    }

    @Test("An approximate moment sorts at the start of its range and is not an exact day")
    func approximateDateSortsAtRangeStart() async throws {
        let harness = try TestSync.harness(connected: false)
        let person = try Self.person(in: harness)

        var draft = MomentDraft(for: person)
        draft.text = "Loved trains"
        draft.when.setMode(.year)
        draft.when.year = 2023
        let milestone = try await harness.records.save(draft)

        let recordTime = try #require(milestone.recordTime)
        #expect(recordTime.precision == "year")
        #expect(!milestone.hasExactDate)
        #expect(milestone.date == RecordWhenEntry.sortDate(recordTime))

        let (_, payload) = try await Self.queued(CreateMilestonePayload.self, in: harness)
        #expect(payload.recordTime == recordTime)
    }

    @Test("Online, the server is sent the moment's record time")
    func createSendsRecordTime() async throws {
        let harness = try TestSync.harness(connected: false)
        let person = try Self.person(in: harness)
        harness.server.route("rpc/AddMilestone", respond: .json([
            "milestone": Fixture.milestone(id: 40, personId: 12)
        ]))

        var draft = MomentDraft(for: person)
        draft.text = "Loved trains"
        draft.when.setMode(.year)
        draft.when.year = 2023
        try await harness.records.save(draft)

        harness.monitor.isConnected = true
        await harness.service.processQueue()

        let request = try #require(harness.server.requests(for: "rpc/AddMilestone").first)
        let body = try #require(JSONSerialization.jsonObject(with: request.body) as? [String: Any])
        let sent = try #require(body["recordTime"] as? [String: Any])
        #expect(sent["precision"] as? String == "year")
        #expect(sent["from"] as? String == "2023")
        #expect(await harness.service.syncQueue.count() == 0)
    }

    // MARK: - Refused drafts

    @Test("A draft with nobody chosen is refused, and nothing is stored or queued")
    func noPersonIsRefused() async throws {
        let harness = try TestSync.harness(connected: false)
        var draft = MomentDraft(for: nil)
        draft.text = "First steps"

        await #expect(throws: FamilyRecords.SaveError.invalid(Copy.milestone.pickPerson)) {
            try await harness.records.save(draft)
        }
        #expect(try Self.moments(in: harness).isEmpty)
        #expect(await harness.service.syncQueue.count() == 0)
    }

    @Test("A draft with no text is refused, and nothing is stored or queued")
    func emptyTextIsRefused() async throws {
        let harness = try TestSync.harness(connected: false)
        let person = try Self.person(in: harness)
        var draft = MomentDraft(for: person)
        draft.text = "   "

        await #expect(throws: FamilyRecords.SaveError.invalid(Copy.milestone.needsText)) {
            try await harness.records.save(draft)
        }
        #expect(try Self.moments(in: harness).isEmpty)
        #expect(await harness.service.syncQueue.count() == 0)
    }

    @Test("A date that hasn't happened yet is refused with the control's own wording")
    func futureDateIsRefused() async throws {
        let harness = try TestSync.harness(connected: false)
        let person = try Self.person(in: harness)
        let now = try #require(DaySummaries.date(of: "2026-11-05"))
        var draft = MomentDraft(for: person)
        draft.text = "First steps"
        draft.when.setMode(.year)
        draft.when.year = 2030

        #expect(draft.problem(now: now) == "That date hasn't happened yet")
        await #expect(throws: FamilyRecords.SaveError.self) {
            try await harness.records.save(draft, now: now)
        }
        #expect(try Self.moments(in: harness).isEmpty)
        #expect(await harness.service.syncQueue.count() == 0)
    }

    @Test("A refused edit leaves the moment as it was")
    func refusedEditChangesNothing() async throws {
        let harness = try TestSync.harness(connected: false)
        let person = try Self.person(in: harness)
        let milestone = try await harness.saveMoment("First steps", for: person)
        let queuedBefore = await harness.service.syncQueue.count()

        var draft = MomentDraft(editing: milestone)
        draft.text = ""
        await #expect(throws: FamilyRecords.SaveError.invalid(Copy.milestone.needsText)) {
            try await harness.records.save(draft)
        }

        #expect(milestone.descriptionText == "First steps")
        #expect(await harness.service.syncQueue.count() == queuedBefore)
    }

    // MARK: - Edit

    @Test("An edit is applied to the moment and queued")
    func editAppliesAndQueues() async throws {
        let harness = try TestSync.harness(connected: false)
        let person = try Self.person(in: harness)
        let milestone = Milestone(descriptionText: "First steps", category: .development, date: Date())
        milestone.person = person
        milestone.remoteId = "40"
        milestone.recordTime = RecordTime.exact(day: "2026-10-01")
        harness.context.insert(milestone)
        try harness.context.save()

        var draft = MomentDraft(editing: milestone)
        draft.text = "First steps, unaided"
        draft.category = .first
        try await harness.records.save(draft)

        #expect(milestone.descriptionText == "First steps, unaided")
        #expect(milestone.category == .first)
        let (operation, payload) = try await Self.queued(UpdateMilestonePayload.self, in: harness)
        #expect(operation.type == .updateMilestone)
        #expect(payload.description == "First steps, unaided")
        #expect(payload.category == MilestoneCategory.first.rawValue)
        // The date was left alone, so the moment's own record time goes, not one rebuilt from the control.
        #expect(payload.recordTime == RecordTime.exact(day: "2026-10-01"))
        #expect(milestone.date == DaySummaries.date(of: "2026-10-01"))
    }

    @Test("A changed date is rebuilt from the control and stored")
    func editChangesDate() async throws {
        let harness = try TestSync.harness(connected: false)
        let person = try Self.person(in: harness)
        let milestone = Milestone(descriptionText: "First steps", category: .development, date: Date())
        milestone.person = person
        milestone.remoteId = "40"
        milestone.recordTime = RecordTime.exact(day: "2026-10-01")
        harness.context.insert(milestone)
        try harness.context.save()

        var draft = MomentDraft(editing: milestone)
        draft.when.setMode(.year)
        draft.when.year = 2024
        try await harness.records.save(draft)

        let recordTime = try #require(milestone.recordTime)
        #expect(recordTime.precision == "year")
        #expect(!milestone.hasExactDate)
        let (_, payload) = try await Self.queued(UpdateMilestonePayload.self, in: harness)
        #expect(payload.recordTime == recordTime)
    }

    @Test("Editing an interview answer leaves its date to the interview")
    func answerKeepsItsDate() async throws {
        let harness = try TestSync.harness(connected: false)
        let person = try Self.person(in: harness)
        let asked = try #require(DaySummaries.date(of: "2026-06-01"))
        let answer = Milestone(descriptionText: "Dinosaurs", category: .interview, date: asked)
        answer.person = person
        answer.remoteId = "41"
        answer.context = "What do you love most?"
        harness.context.insert(answer)
        try harness.context.save()

        var draft = MomentDraft(editing: answer)
        draft.text = "Dinosaurs and trains"
        try await harness.records.save(draft)

        #expect(answer.descriptionText == "Dinosaurs and trains")
        #expect(answer.context == "What do you love most?")
        #expect(answer.date == asked)
        #expect(answer.recordTime == nil)
        let (_, payload) = try await Self.queued(UpdateMilestonePayload.self, in: harness)
        #expect(payload.recordTime == nil)
    }

    // MARK: - One way in

    @Test("A quote said to Siri is stored and queued exactly as the form saves it")
    func siriMatchesTheForm() async throws {
        let harness = try TestSync.harness(connected: false)
        let person = try Self.person(in: harness)
        person.familyRemoteId = 9
        try harness.context.save()
        let now = try #require(DaySummaries.date(of: "2026-11-05"))
        let user = try JSONDecoder().decode(AuthResponseDTO.self, from: Data("""
        {"id": 1, "name": "Sam", "email": "sam@example.com", "isAdmin": false, "familyId": 9,
         "families": [{"id": 9, "name": "Ours", "role": \(FamilyAccess.contribute), "isPrimary": true}]}
        """.utf8))

        var form = MomentDraft(for: person, category: .quote)
        form.text = "Bye bye moon"
        let fromForm = try await harness.records.save(form, now: now)
        let fromSiri = try await QuickQuote.save("Bye bye moon", personRemoteId: 12, records: harness.records, user: user, today: now).milestone

        #expect(fromSiri.descriptionText == fromForm.descriptionText)
        #expect(fromSiri.category == fromForm.category)
        #expect(fromSiri.recordTime == fromForm.recordTime)
        #expect(fromSiri.date == fromForm.date)

        let payloads = try await harness.service.syncQueue.allOperations().map {
            try JSONDecoder().decode(CreateMilestonePayload.self, from: $0.payload)
        }
        #expect(payloads.count == 2)
        #expect(payloads[0].recordTime == payloads[1].recordTime)
        #expect(payloads[0].description == payloads[1].description)
        #expect(payloads[0].milestoneDate == payloads[1].milestoneDate)
    }
}
