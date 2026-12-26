import Foundation

nonisolated struct EventHighlightsRequestDTO: Encodable, Sendable {
    let eventId: Int
}

nonisolated struct EventHighlightSetDTO: Decodable, Sendable, Identifiable, Equatable {
    let personId: Int
    @OrZero var name: String
    let revision: Int
    @OrZero var clips: [VideoClipDTO]

    var id: Int { personId }
}

nonisolated struct EventHighlightsDTO: Decodable, Sendable, Equatable {
    let eventId: Int
    let show: EventHighlightSetDTO
    @OrZero var people: [EventHighlightSetDTO]
    @OrZero var clips: [VideoClipDTO]

    var sets: [EventHighlightSetDTO] { [show] + people }

    /// Combine cast highlights in performance order as a starting point for the event's set.
    var showSuggestion: [Int] {
        let castClipIds = Set(people.flatMap(\.clips).map(\.id))
        return clips.filter { castClipIds.contains($0.id) }.map(\.id)
    }

    func replacing(_ saved: EventHighlightSetDTO) -> Self {
        Self(
            eventId: eventId,
            show: saved.personId == 0 ? saved : show,
            people: people.map { $0.personId == saved.personId ? saved : $0 },
            clips: clips
        )
    }
}

nonisolated struct SetHighlightsRequestDTO: Encodable, Sendable {
    let eventId: Int
    let personId: Int
    let revision: Int
    let clipIds: [Int]
}

nonisolated struct SetHighlightsResponseDTO: Decodable, Sendable {
    let highlights: EventHighlightSetDTO
}
