import Foundation
import SwiftData

/// Saves family records: what a form, Siri or an importer hands over as a draft becomes a stored record and the queued operations that send it, as one step.
///
/// A save writes everything locally, encodes every operation, saves the store once, and queues last. Anything that throws before the queueing rolls the context back, so a failed save leaves no record behind and nothing queued. Queueing comes last, rather than first as tag writes do, because an operation whose record isn't in the store yet is dropped when it runs.
/// The rollback discards every unsaved change in the context, not only this save's; callers save their own changes before they save a record.
@MainActor
@Observable
final class FamilyRecords {
    let modelContext: ModelContext
    private let sync: SyncService

    init(modelContext: ModelContext, sync: SyncService) {
        self.modelContext = modelContext
        self.sync = sync
    }

    nonisolated enum SaveError: LocalizedError, Equatable {
        /// The draft's `problem`, worded for the person who entered it.
        case invalid(String)

        var errorDescription: String? {
            switch self {
            case .invalid(let problem): return problem
            }
        }
    }

    /// Creates the moment, or applies the edit to the one the draft was opened on, and queues it with the uploads of any new photos ahead of it.
    @discardableResult
    func save(_ draft: MomentDraft, now: Date = Date()) async throws -> Milestone {
        if let problem = draft.problem(now: now) {
            throw SaveError.invalid(problem)
        }
        let written: (Milestone, [PendingOperation])
        do {
            written = try write(draft, now: now)
            try modelContext.save()
        } catch {
            modelContext.rollback()
            throw error
        }
        await sync.enqueue(written.1)
        return written.0
    }

    // MARK: - Moments

    /// Every local change the draft makes, and the operations that send it, in queue order. Nothing here awaits, so no other change lands between the writes and the save.
    private func write(_ draft: MomentDraft, now: Date) throws -> (Milestone, [PendingOperation]) {
        var operations: [PendingOperation] = []

        // New photos are tagged to the moment's person and uploaded ahead of the moment that attaches them; the queue runs in order.
        var photos = draft.photos
        if let artist = draft.person, !draft.newPhotos.isEmpty {
            var uploads: [Photo] = []
            for pick in draft.newPhotos {
                let photo = Photo(title: "", descriptionText: "", photoDate: (pick.captureDate ?? now).localWallClock(), imageData: pick.data)
                photo.libraryAssetId = pick.libraryAssetId
                modelContext.insert(photo)
                photo.taggedPeople = [artist]
                operations.append(try SyncService.uploadOperation(for: photo))
                uploads.append(photo)
            }
            photos = (photos ?? []) + uploads
        }

        let recordTime = draft.recordTime(now: now)
        let milestone: Milestone
        if let existing = draft.editing {
            milestone = existing
        } else {
            milestone = Milestone(descriptionText: "", category: draft.category, date: now)
            milestone.person = draft.person
            modelContext.insert(milestone)
        }
        milestone.category = draft.category
        milestone.setEntry(draft.text, context: draft.context)
        if let recordTime {
            milestone.recordTime = recordTime
            milestone.date = recordTime.sortDate(fallback: milestone.date)
        }

        // A new moment says nothing about empty attachments or tags; an edit's `[]` clears them.
        let isNew = draft.editing == nil
        let sentPhotos = isNew && photos?.isEmpty == true ? nil : photos
        let sentTags = isNew && draft.tagRemoteIds?.isEmpty == true ? nil : draft.tagRemoteIds
        // Shown at once, not at the next pull. A photo still uploading has no server id yet, and appears when the server answers.
        if let sentPhotos { milestone.photoRemoteIds = sentPhotos.compactMap(\.serverId) }
        if let sentTags { milestone.tagRemoteIds = sentTags }

        if isNew, let person = draft.person {
            operations.append(try PendingOperation(
                type: .createMilestone,
                localId: milestone.id.uuidString,
                encoding: CreateMilestonePayload(
                    personLocalId: person.id.uuidString,
                    description: milestone.descriptionText,
                    category: milestone.category.rawValue,
                    milestoneDate: dateToAPIString(milestone.date),
                    photoLocalIds: sentPhotos?.map(\.id.uuidString),
                    tagRemoteIds: sentTags,
                    context: milestone.context,
                    recordTime: milestone.recordTime
                ),
                dependsOnLocalId: person.remoteId == nil ? person.id.uuidString : nil
            ))
        } else {
            operations.append(try PendingOperation(
                type: .updateMilestone,
                localId: milestone.id.uuidString,
                encoding: UpdateMilestonePayload(
                    description: milestone.descriptionText,
                    category: milestone.category.rawValue,
                    milestoneDate: dateToAPIString(milestone.date),
                    photoLocalIds: sentPhotos?.map(\.id.uuidString),
                    tagRemoteIds: sentTags,
                    context: milestone.context,
                    // As just stored: the edited one, or an answer's own, left alone.
                    recordTime: milestone.recordTime
                ),
                dependsOnLocalId: nil
            ))
        }
        return (milestone, operations)
    }
}

/// A moment as it is being entered or edited, before it is saved. It knows what is wrong with it, and what record time it would be saved with.
struct MomentDraft {
    /// The moment being edited; `nil` for a new one.
    let editing: Milestone?
    var person: Person?
    var category: MilestoneCategory
    var text = ""
    /// Where or why a quote was said. Ignored for every other category.
    var context = ""
    var when = RecordWhenEntry()
    /// The complete set of attached photos, or `nil` to say nothing about attachments. The new photos join it.
    var photos: [Photo]?
    /// Read from the library on this form, not yet photos: they become photos on save.
    var newPhotos: [PickedMilestonePhoto] = []
    /// `nil` leaves the tags alone; on an edit `[]` clears them.
    var tagRemoteIds: [Int]?

    /// The date control as the editor opened, so an untouched one resends the moment's own record time rather than one rebuilt from the control.
    private let openedWhen: RecordWhenEntry?

    init(for person: Person?, category: MilestoneCategory = .development) {
        editing = nil
        self.person = person
        self.category = category
        openedWhen = nil
    }

    init(editing milestone: Milestone) {
        editing = milestone
        person = milestone.person
        category = milestone.category
        text = milestone.descriptionText
        context = milestone.context
        let opened = RecordWhenEntry(recordTime: milestone.recordTime, date: milestone.date)
        when = opened
        openedWhen = opened
    }

    /// An interview answer: its question and date belong to the interview, so only the answer is edited, and its date is not sent.
    var isAnswer: Bool { editing?.category == .interview }

    /// The person's birthday, which a due date is not.
    var birthday: Date? {
        person?.isPregnancy == true ? nil : person?.birthday
    }

    /// Why it can't be saved yet, or `nil`.
    func problem(now: Date = Date()) -> String? {
        if editing == nil, person == nil { return Copy.milestone.pickPerson }
        if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return Copy.milestone.needsText }
        return changedWhen?.problem(isMoment: true, birthday: birthday, now: now)
    }

    /// The record time it is saved and sent with: the moment's own when the date was left alone, `nil` for an interview answer.
    func recordTime(now: Date = Date()) -> RecordTime? {
        if isAnswer { return nil }
        if let changedWhen { return changedWhen.recordTime(now: now, isMoment: true, birthday: birthday) }
        return editing?.recordTime
    }

    /// The date control as it is checked and built, with whose age it is filled in; `nil` when there is nothing to rebuild.
    private var changedWhen: RecordWhenEntry? {
        if isAnswer { return nil }
        if let openedWhen, when == openedWhen, editing?.recordTime != nil { return nil }
        var entry = when
        entry.anchorPersonId = person?.serverId ?? 0
        return entry
    }
}

extension RecordTime {
    /// Where a record with this time sorts on this device: its exact day, or the start of its range. `fallback` is kept for an exact day that doesn't parse.
    func sortDate(fallback: Date) -> Date {
        isExactDay ? (DaySummaries.date(of: from) ?? fallback) : RecordWhenEntry.sortDate(self)
    }
}
