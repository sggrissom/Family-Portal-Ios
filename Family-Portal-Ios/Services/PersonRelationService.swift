import Foundation

/// The relationship graph a person sits in (backend/relation.go). Only three edge kinds are ever stored — parent-of, sibling-of, partner-of — and everything else the app shows, from "grandmother" to "cousin", is the server walking those edges outward.
/// Nothing here goes through `SyncQueue`. A label is derived from edges this device cannot see all of, so the answer has to come from the server anyway; a queued edge would show a relationship the graph had not actually gained.
struct PersonRelationService {
    private let apiClient: APIClient
    private let cache: ActivitySnapshotCache

    init(apiClient: APIClient = .shared, cache: ActivitySnapshotCache = .shared) {
        self.apiClient = apiClient
        self.cache = cache
    }

    func relations(personId: Int) async throws -> GetPersonRelationsResponseDTO {
        try await apiClient.callRPC(
            .getPersonRelations,
            payload: GetPersonRelationsRequestDTO(personId: personId)
        )
    }

    /// What everyone the account can see is to one person. The last answer is kept, so a tree opened once is labelled offline.
    func labels(subjectId: Int) -> ActivityRead<GetRelationLabelsResponseDTO> {
        cache.read(
            .getRelationLabels,
            payload: GetRelationLabelsRequestDTO(subjectId: subjectId),
            key: ActivitySnapshotKey(.getRelationLabels, subjectId),
            apiClient: apiClient
        )
    }

    /// States that `personId` is `stated` of `anchorId` — "Kate is my sister" — and answers with the person's whole relationship list as it now stands.
    /// `additionalAnchorIds` says the same thing about more people in the one write: "daughter of Steven *and* Ruth". The server refuses the whole call over an id the caller cannot see, so pass only ids that came back with the people themselves.
    func addRelation(
        personId: Int,
        anchorId: Int,
        stated: StatedRelation,
        additionalAnchorIds: [Int] = []
    ) async throws -> GetPersonRelationsResponseDTO {
        let response: RelationActionResponseDTO = try await apiClient.callRPC(
            .addRelation,
            payload: AddRelationRequestDTO(
                personId: personId,
                anchorId: anchorId,
                stated: stated.rawValue,
                additionalAnchorIds: additionalAnchorIds
            )
        )
        return try Self.relations(from: response, fallback: "Could not save that relationship.")
    }

    func removeRelation(relationId: Int) async throws -> GetPersonRelationsResponseDTO {
        let response: RelationActionResponseDTO = try await apiClient.callRPC(
            .removeRelation,
            payload: RemoveRelationRequestDTO(relationId: relationId)
        )
        return try Self.relations(from: response, fallback: "Could not remove that relationship.")
    }

    private static func relations(
        from response: RelationActionResponseDTO,
        fallback: String
    ) throws -> GetPersonRelationsResponseDTO {
        // A success always carries the rebuilt list; treating a missing one as an empty roster would wipe every relationship off the screen.
        guard let relations = try response.accepted(or: fallback).relations else {
            throw ServerRefusal(message: fallback)
        }
        return relations
    }
}
