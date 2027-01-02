import SwiftData
import SwiftUI

/// The family's Interviews page — the web's `/interviews`, under More: every child with their last interview, and Start, Continue or "Due soon" around a birthday. Everyone else (adults, mostly) waits behind a disclosure, unless they have been interviewed. Extended people are under More family.
struct FamilyInterviewsView: View {
    @Environment(InterviewService.self) private var service
    @Environment(AuthService.self) private var authService
    @State private var state = ActivityScreenState<GetFamilyInterviewsResponseDTO>()
    @State private var showsOthers = false

    @Query private var people: [Person]

    var body: some View {
        ActivityScreen(state: state, read: { service.familyInterviews(today: WhenEntry.localDateString(Date())) }) { response in
            content(response)
                .padding(.horizontal)
        }
        .navigationTitle(Copy.interview.family.title)
        .navigationBarTitleDisplayMode(.inline)
    }

    private func content(_ response: GetFamilyInterviewsResponseDTO) -> some View {
        let choices = response.people.map { PickablePerson(id: $0.person.id, name: $0.person.name, isExtended: $0.person.extended) }
        func rows(_ shown: [PickablePerson<Int>]) -> [FamilyInterviewRowDTO] {
            shown.compactMap { choice in response.people.first { $0.person.id == choice.id } }
        }
        return VStack(alignment: .leading, spacing: 16) {
            Text(Copy.interview.family.intro)
                .font(.subheadline)
                .foregroundStyle(.secondary)

            NavigationLink {
                InterviewCompareView(questionId: 0)
            } label: {
                Label(Copy.interview.compare.link, systemImage: "person.2")
                    .font(.subheadline)
            }
            if authService.access.canContributeAnywhere {
                NavigationLink {
                    InterviewQuestionsView()
                } label: {
                    Label(Copy.interview.family.editQuestions, systemImage: "list.bullet")
                        .font(.subheadline)
                }
            }

            if response.people.isEmpty {
                Text(Copy.interview.family.empty)
                    .foregroundStyle(.secondary)
            }
            FamilyPicker(people: choices, selected: []) { shown in
                firstRows(rows(shown))
            } more: { shown in
                ForEach(rows(shown)) { row in
                    personRow(row)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func firstRows(_ rows: [FamilyInterviewRowDTO]) -> some View {
        let children = rows.filter { $0.child || $0.count > 0 || $0.inProgress.id > 0 }
        let others = rows.filter { row in !children.contains { $0.id == row.id } }
        ForEach(children) { row in
            personRow(row)
        }
        if !others.isEmpty {
            DisclosureGroup(Copy.interview.family.others, isExpanded: $showsOthers) {
                VStack(alignment: .leading, spacing: 16) {
                    ForEach(others) { row in
                        personRow(row)
                    }
                }
                .padding(.top, 8)
            }
        }
    }

    private func personRow(_ row: FamilyInterviewRowDTO) -> some View {
        let person = row.person
        let local = people.first { $0.serverId == person.id }
        let canContribute = authService.access.canContribute(person.familyId)
        let hasDied = person.life.hasDied || local?.hasDied == true
        return VStack(alignment: .leading, spacing: 8) {
            NavigationLink {
                if let local {
                    PersonDetailView(personId: local.id, tab: .interviews, allowsManagementActions: false)
                }
            } label: {
                HStack(spacing: 12) {
                    if let local {
                        PersonAvatarView(person: local, size: 44)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(person.name)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.primary)
                        Text(row.last.id > 0
                             ? Copy.interview.family.last(
                                age: Interviews.ageYears(birthday: person.life.birthday(on: row.last.date), at: row.last.date),
                                date: row.last.date.displayDay().formatted(date: .long, time: .omitted),
                                count: row.count
                             )
                             : Copy.interview.family.never)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        if row.due && row.inProgress.id == 0 && !hasDied {
                            Text(Copy.interview.family.due)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .buttonStyle(.plain)
            .disabled(local == nil)

            if canContribute {
                AdaptiveActionRow {
                    if row.inProgress.id > 0 {
                        NavigationLink(Copy.interview.family.continue(row.answered, row.inProgress.questionIds.count)) {
                            InterviewAskView(interviewId: row.inProgress.id)
                        }
                        .buttonStyle(.borderedProminent)
                    } else if !hasDied {
                        NavigationLink(Copy.interview.family.start) {
                            InterviewSetupView(personId: person.id)
                        }
                        .buttonStyle(.bordered)
                        .tint(row.due ? MilestoneCategory.interview.color : nil)
                    }

                    NavigationLink(Copy.interview.family.typeIn) {
                        PastInterviewView(personId: person.id)
                    }
                    .buttonStyle(.bordered)
                }
            }
        }
    }
}
