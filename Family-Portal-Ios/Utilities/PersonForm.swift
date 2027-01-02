import Foundation

/// What someone edits about a person in `EditPersonView`.
struct PersonForm {
    var name: String
    var gender: Gender
    var born: StatedDateForm
    var isPregnancy: Bool
    var death: DeathForm

    init(_ person: Person) {
        name = person.name
        gender = person.gender
        born = StatedDateForm(person.birth)
        isPregnancy = person.isPregnancy
        death = DeathForm(person.death)
    }

    private var diedOn: StatedDate? { death.death(isPregnancy: isPregnancy) }

    /// Writes what differs from the form as it was `opened`, leaving anything a sync has brought since.
    /// - Returns: whether the birth date or the death is among it.
    func save(to person: Person, opened: PersonForm) -> (birth: Bool, death: Bool) {
        if name != opened.name { person.name = name }
        if gender != opened.gender { person.gender = gender }

        // Only the flag tells a due date from a birth date, so the two are written together, as the form showed them.
        let birthChanged = born.stated != opened.born.stated || isPregnancy != opened.isPregnancy
        if birthChanged {
            person.birth = born.stated
            person.isPregnancy = isPregnancy
        }

        let deathChanged = diedOn != opened.diedOn
        if deathChanged { person.death = diedOn }
        return (birthChanged, deathChanged)
    }
}
