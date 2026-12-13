import Foundation
import SwiftData
import Testing
@testable import Family_Portal_Ios

@MainActor
@Suite("Artwork")
struct ArtworkTests {

    @Test("Artwork comes down from the server as its own category")
    func decodesArtwork() throws {
        let json = try JSONSerialization.data(withJSONObject: Fixture.milestone(
            id: 41, personId: 12, description: "Drew the whole family as dinosaurs", category: "artwork", photoIds: [77]
        ))
        let milestone = applied(try APIClient.decode(MilestoneDTO.self, from: json))

        #expect(milestone.category == .artwork)
        #expect(milestone.category.label == "Artwork")
        #expect(milestone.photoRemoteIds == [77])
        #expect(milestone.displayText == "Drew the whole family as dinosaurs")
    }

    @Test("The form asks what they made")
    func asksWhatTheyMade() {
        #expect(MilestoneCategory.artwork.entryPrompt.label == Copy.milestone.whatTheyMade)
        #expect(MilestoneCategory.quote.entryPrompt.label == Copy.milestone.whatTheySaid)
        #expect(MilestoneCategory.first.entryPrompt.label == Copy.milestone.whatHappened)
    }

    @Test("New photos are tagged and upload before milestones in every category", arguments: MilestoneCategory.allCases)
    func photoUploadsAheadOfMilestone(category: MilestoneCategory) async throws {
        let harness = try TestSync.harness(connected: false)
        let artist = Person(name: "Rowan", gender: .other, birthday: Date())
        artist.remoteId = "12"
        harness.context.insert(artist)
        try harness.context.save()
        harness.server.route("api/upload-photo", respond: .json(["image": Fixture.image(id: 77, title: "")]))
        harness.server.route("rpc/AddMilestone", respond: .json([
            "milestone": Fixture.milestone(id: 41, personId: 12, description: "Drew the whole family as dinosaurs",
                                           category: category.rawValue, photoIds: [77])
        ]))

        var draft = MomentDraft(for: artist, category: category)
        draft.text = "Drew the whole family as dinosaurs"
        draft.newPhotos = [PickedMilestonePhoto(data: Data([0xFF, 0xD8]), captureDate: Date(timeIntervalSince1970: 1_700_000_000))]
        try await harness.records.save(draft)
        let photos = try harness.context.fetch(FetchDescriptor<Photo>())
        #expect(photos.count == 1)
        // The upload is queued ahead of the moment that attaches it.
        #expect(await harness.service.syncQueue.allOperations().map(\.type) == [.uploadPhoto, .createMilestone])
        #expect(photos.first?.taggedPeople.map(\.id) == [artist.id])
        #expect(photos.first?.photoDate == Date(timeIntervalSince1970: 1_700_000_000).localWallClock())

        harness.monitor.isConnected = true
        await harness.service.processQueue()

        #expect(harness.server.requests(for: "api/upload-photo").count == 1)
        let request = try #require(harness.server.requests(for: "rpc/AddMilestone").first)
        let body = try #require(JSONSerialization.jsonObject(with: request.body) as? [String: Any])
        #expect(body["category"] as? String == category.rawValue)
        #expect(body["photoIds"] as? [Int] == [77])
        #expect(await harness.service.syncQueue.count() == 0)
    }
}
