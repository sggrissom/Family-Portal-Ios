import Foundation

/// Requests from other households to share their people with this one (backend/family_link_procs.go). Making links and changing what they share stay on the web.
struct FamilyLinkService {
    private let apiClient: APIClient

    init(apiClient: APIClient = .shared) {
        self.apiClient = apiClient
    }

    func links() async throws -> [FamilyLinkDTO] {
        let response: ListFamilyLinksResponseDTO = try await apiClient.callRPC(.listFamilyLinks, payload: FamilyIdRequestDTO(familyId: 0))
        return response.links
    }

    /// `showOnHome` decides whether people shared through the link later arrive as immediate family.
    func accept(_ linkId: Int, showOnHome: Bool) async throws {
        let response: FamilyLinkActionResponseDTO = try await apiClient.callRPC(
            .acceptFamilyLink,
            payload: AcceptFamilyLinkRequestDTO(id: linkId, showOnHome: showOnHome)
        )
        _ = try response.accepted(or: "Could not accept the link")
    }

    func decline(_ linkId: Int) async throws {
        let response: FamilyLinkActionResponseDTO = try await apiClient.callRPC(.revokeFamilyLink, payload: FamilyLinkIdRequestDTO(id: linkId))
        _ = try response.accepted(or: "Could not disconnect")
    }
}
