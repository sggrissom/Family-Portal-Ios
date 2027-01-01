import Foundation

/// Each household's own choice of immediate and extended family (backend/family_groups.go). Online only and never queued: the server works out what each account then sees.
struct FamilyGroupService {
    private let apiClient: APIClient

    init(apiClient: APIClient = .shared) {
        self.apiClient = apiClient
    }

    /// Every household the account belongs to, primary first.
    func households() async throws -> [HouseholdPeopleDTO] {
        let response: ListHouseholdPeopleResponseDTO = try await apiClient.callRPC(.listHouseholdPeople, payload: EmptyRequestDTO())
        return response.households
    }

    /// Moves everyone named or nobody. Needs admin access in the household.
    func move(_ personIds: [Int], toExtended extended: Bool, familyId: Int) async throws -> HouseholdPeopleDTO {
        let response: SetPeopleExtendedResponseDTO = try await apiClient.callRPC(
            .setPeopleExtended,
            payload: SetPeopleExtendedRequestDTO(familyId: familyId, personIds: personIds, extended: extended)
        )
        return response.household
    }
}
