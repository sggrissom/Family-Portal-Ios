import SwiftUI

struct PersonRowView: View {
    let name: String
    /// The server's wording for how this person relates to the signed-in account's own person. `nil` for anyone the relationship graph doesn't reach, which leaves the age standing alone rather than showing a placeholder.
    let relationship: String?
    let birth: StatedDate
    /// Travels with `birth`, which it qualifies: the same date is a due date or a birth date depending on it.
    let isPregnancy: Bool
    let profilePhotoRemoteId: Int?
    let crop: ProfilePhotoCrop
    let avatarSize: CGFloat

    init(
        name: String,
        relationship: String?,
        birth: StatedDate,
        isPregnancy: Bool = false,
        profilePhotoRemoteId: Int?,
        crop: ProfilePhotoCrop = .centered,
        avatarSize: CGFloat = 80
    ) {
        self.name = name
        self.relationship = relationship
        self.birth = birth
        self.isPregnancy = isPregnancy
        self.profilePhotoRemoteId = profilePhotoRemoteId
        self.crop = crop
        self.avatarSize = avatarSize
    }

    init(person: Person, avatarSize: CGFloat = 80) {
        self.init(
            name: person.name,
            relationship: person.relationship,
            birth: person.birth,
            isPregnancy: person.isPregnancy,
            profilePhotoRemoteId: person.profilePhotoId,
            crop: ProfilePhotoCrop(
                x: person.profileCropX,
                y: person.profileCropY,
                scale: person.profileCropScale
            ),
            avatarSize: avatarSize
        )
    }

    var body: some View {
        let age = PersonAge.note(birth, isPregnancy: isPregnancy)
        HStack(spacing: 12) {
            PersonAvatarView(
                name: name,
                profilePhotoRemoteId: profilePhotoRemoteId,
                crop: crop,
                size: avatarSize
            )

            VStack(alignment: .leading, spacing: 2) {
                Text(name)
                    .font(.body)

                HStack(spacing: 8) {
                    if let relationship {
                        Text(relationship.capitalized)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    if !age.isEmpty {
                        Text(age)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .padding(.vertical, 4)
    }
}
