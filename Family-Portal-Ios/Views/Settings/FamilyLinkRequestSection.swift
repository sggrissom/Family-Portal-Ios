import Observation
import SwiftUI
import os

/// Requests from other households waiting for an answer, and the answer to "Show people they share on your Home?" for each.
@MainActor
@Observable
final class FamilyLinkRequests {
    private(set) var links: [FamilyLinkDTO] = []
    private(set) var isBusy = false
    private(set) var failure: (linkId: Int, message: String)?
    private var showOnHome: [Int: Bool] = [:]

    private let service: FamilyLinkService

    init(service: FamilyLinkService? = nil) {
        self.service = service ?? FamilyLinkService()
    }

    /// Only an admin of the receiving household can answer.
    func answerable(access: FamilyAccess) -> [FamilyLinkDTO] {
        links.filter { $0.status == FamilyLinkDTO.pending && !$0.outgoing && access.canAdmin($0.toFamilyId) }
    }

    func showsOnHome(_ linkId: Int) -> Bool {
        showOnHome[linkId] ?? true
    }

    func setShowsOnHome(_ linkId: Int, _ shows: Bool) {
        showOnHome[linkId] = shows
    }

    func load() async {
        do {
            links = try await service.links()
        } catch {
            AppLog.ui.info("Family links unavailable: \(String(describing: error), privacy: .public)")
        }
    }

    /// Whether the link was accepted.
    func accept(_ linkId: Int) async -> Bool {
        await answer(linkId) { try await self.service.accept(linkId, showOnHome: self.showsOnHome(linkId)) }
    }

    func decline(_ linkId: Int) async {
        _ = await answer(linkId) { try await self.service.decline(linkId) }
    }

    private func answer(_ linkId: Int, _ send: () async throws -> Void) async -> Bool {
        guard !isBusy else { return false }
        isBusy = true
        defer { isBusy = false }
        failure = nil
        do {
            try await send()
        } catch {
            failure = (linkId, error.localizedDescription)
            return false
        }
        links.removeAll { $0.id == linkId }
        return true
    }
}

struct FamilyLinkRequestSection: View {
    let link: FamilyLinkDTO
    let requests: FamilyLinkRequests

    @Environment(SyncService.self) private var syncService
    @State private var isConfirmingDecline = false

    var body: some View {
        Section {
            VStack(alignment: .leading, spacing: 4) {
                Text(Copy.familyLink.from(link.fromFamilyName, to: link.toFamilyName))
                if !link.kind.isEmpty {
                    Text(link.kind)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Text(Copy.familyLink.shares(link.scopes))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            VStack(alignment: .leading, spacing: 8) {
                Text(Copy.familyLink.showOnHome)
                    .accessibilityHidden(true)
                Picker(Copy.familyLink.showOnHome, selection: Binding(
                    get: { requests.showsOnHome(link.id) },
                    set: { requests.setShowsOnHome(link.id, $0) }
                )) {
                    Text(Copy.familyLink.yes).tag(true)
                    Text(Copy.familyLink.no).tag(false)
                }
                .pickerStyle(.segmented)
                .disabled(requests.isBusy)
            }

            Button(Copy.familyLink.accept) {
                Task {
                    if await requests.accept(link.id) {
                        await syncService.pullFamilyData()
                    }
                }
            }
            .disabled(requests.isBusy)

            Button(Copy.familyLink.decline, role: .destructive) {
                isConfirmingDecline = true
            }
            .disabled(requests.isBusy)
            .confirmationDialog(Copy.familyLink.decline, isPresented: $isConfirmingDecline) {
                Button(Copy.familyLink.decline, role: .destructive) {
                    Task { await requests.decline(link.id) }
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text(Copy.familyLink.declineMessage)
            }

            if let failure = requests.failure, failure.linkId == link.id {
                Text(failure.message)
                    .font(.callout)
                    .foregroundStyle(.red)
            }
        } header: {
            Text(Copy.familyLink.requestHeader)
        } footer: {
            Text(Copy.familyLink.showOnHomeHint)
        }
    }
}
