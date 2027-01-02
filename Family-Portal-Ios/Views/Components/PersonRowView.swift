import SwiftUI

struct PersonRowView: View {
    let name: String
    /// The server's wording for how this person relates to the signed-in account's own person. `nil` for anyone the relationship graph doesn't reach, which leaves the age standing alone rather than showing a placeholder.
    let relationship: String?
    let life: LifeDates
    let profilePhotoRemoteId: Int?
    let crop: ProfilePhotoCrop
    let avatarSize: CGFloat

    init(
        name: String,
        relationship: String?,
        life: LifeDates,
        profilePhotoRemoteId: Int?,
        crop: ProfilePhotoCrop = .centered,
        avatarSize: CGFloat = 80
    ) {
        self.name = name
        self.relationship = relationship
        self.life = life
        self.profilePhotoRemoteId = profilePhotoRemoteId
        self.crop = crop
        self.avatarSize = avatarSize
    }

    init(person: Person, avatarSize: CGFloat = 80) {
        self.init(
            name: person.name,
            relationship: person.relationship,
            life: person.life,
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
        let age = PersonAge.note(life)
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
