import Foundation
import Observation
import os

/// Moving people between immediate and extended family, one household at a time. The lists themselves come from the local roster.
@MainActor
@Observable
final class PeopleModel {
    private(set) var households: [HouseholdPeopleDTO] = []
    private(set) var isMoving = false
    private(set) var familyId = 0
    private(set) var selected: Set<Int> = []
    private(set) var isSaving = false
    private(set) var errorMessage: String?

    private let service: FamilyGroupService

    init(service: FamilyGroupService? = nil) {
        self.service = service ?? FamilyGroupService()
    }

    /// The household being chosen for, while moving.
    var household: HouseholdPeopleDTO? {
        isMoving ? households.first { $0.familyId == familyId } : nil
    }

    /// Empty for anyone who isn't an admin of a household with people in it, and for a server that predates the choice.
    func movable(access: FamilyAccess) -> [HouseholdPeopleDTO] {
        households.filter { access.canAdmin($0.familyId) && !$0.personIds.isEmpty }
    }

    func load() async {
        guard !isSaving else { return }
        await reload()
    }

    private func reload() async {
        do {
            households = try await service.households()
        } catch {
            AppLog.ui.info("Household people unavailable: \(String(describing: error), privacy: .public)")
        }
    }

    func startMoving(access: FamilyAccess) {
        guard let first = movable(access: access).first else { return }
        isMoving = true
        choose(familyId: first.familyId)
    }

    func stopMoving() {
        isMoving = false
        selected = []
        errorMessage = nil
    }

    func choose(familyId: Int) {
        self.familyId = familyId
        selected = []
        errorMessage = nil
    }

    func toggle(_ personId: Int) {
        select([personId], !selected.contains(personId))
    }

    func select(_ personIds: [Int], _ isSelected: Bool) {
        if isSelected {
            selected.formUnion(personIds)
        } else {
            selected.subtract(personIds)
        }
    }

    /// Whoever of the selection would change group.
    func selectedToMove(toExtended extended: Bool) -> [Int] {
        guard let household else { return [] }
        let alreadyExtended = Set(household.extendedIds)
        return household.personIds.filter { selected.contains($0) && alreadyExtended.contains($0) != extended }
    }

    /// `refresh` pulls the roster afterwards: what this account sees can differ from the household's choice, so it is never worked out here.
    func moveSelected(toExtended extended: Bool, refresh: () async -> Void) async {
        let personIds = selectedToMove(toExtended: extended)
        guard !personIds.isEmpty, !isSaving else { return }
        isSaving = true
        defer { isSaving = false }
        errorMessage = nil

        do {
            let moved = try await service.move(personIds, toExtended: extended, familyId: familyId)
            households = households.map { $0.familyId == moved.familyId ? moved : $0 }
            selected.subtract(personIds)
        } catch {
            errorMessage = error.localizedDescription
            return
        }
        await refresh()
        await reload()
    }
}
