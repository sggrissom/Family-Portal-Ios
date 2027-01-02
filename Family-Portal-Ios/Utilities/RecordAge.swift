import Foundation

/// What a photo or moment says about how old someone was — the port of `frontend/lib/recordAge.ts`. Every record's age text comes from here.
nonisolated enum RecordAge {
    /// `short` is "5 yr 2 mo", `long` is "5 years 2 months" and to the day under two, and `years` drops the months from two up.
    enum Style: Sendable, CaseIterable { case short, long, years }

    /// An age, "about 7" when the birth date leaves it uncertain, or empty when it is unknown, the record has no one day or they had died by then.
    static func text(_ life: LifeDates?, recordTime: RecordTime?, date: Date, style: Style = .short) -> String {
        guard let life, !life.isAfterDeath(date), let birth = life.anchorBirth, recordTime?.isExactDay ?? true, let age = birth.age(on: Civil(date)) else { return "" }

        if birth.isYearOnly {
            let years = age.months / 12
            return years > 0 ? Copy.recordAge.about(String(years)) : Copy.recordAge.underOne
        }
        if style == .long {
            if age.about {
                return age.months > 0 ? Copy.recordAge.about(AgeSteps.ageTitle(age.months)) : Copy.recordAge.underOneMonth
            }
            guard let born = birth.days?.first else { return "" }
            return AgeSteps.photoAge(birthday: born.recordDate, at: date)
        }
        if age.about {
            return age.months > 0 ? Copy.recordAge.about(short(age.months)) : Copy.recordAge.underOneMo
        }
        return short(style == .years && age.months >= 24 ? age.months - age.months % 12 : age.months)
    }

    private static func short(_ months: Int) -> String {
        GrowthPercentiles.formatAge(months: Double(months))
    }
}

/// How old someone is now, as lists and the profile word it.
nonisolated enum PersonAge {

    /// Under a name in a list: an age, a due date, "Born 1950" when only the year is known, the years of someone who has died, or nothing — `personAgeNote`.
    static func note(_ life: LifeDates, today: Date = Date().localRecordDay()) -> String {
        if life.hasDied { return life.years }
        let birth = life.birth
        if life.isPregnancy { return dueSummary(birth, today: today) }
        if birth.isYearOnly { return birth.isValid ? "Born \(birth.value)" : "" }
        guard let age = birth.age(on: Civil(today)), let born = birth.days?.first else { return "" }
        if age.about { return age.months == 0 ? "< 1m" : "about \(age.months)m" }
        return FamilyStrip.compactAge(birthday: born.recordDate, today: today)
    }

    /// Under the name on a profile: "3 years · born May 2, 2023", "About 8 months · born January 2026", "Born 1950" — the web's `ageLine`.
    static func profileLine(_ life: LifeDates, today: Date = Date().localRecordDay()) -> String {
        if life.hasDied { return life.years }
        let birth = life.birth
        if life.isPregnancy { return dueSummary(birth, today: today) }
        guard let first = birth.days?.first else { return "" }

        let date: String
        switch birth.kind {
        case .day: date = first.recordDate.displayDay().formatted(date: .long, time: .omitted)
        case .year, .around: date = birth.value
        case .month, .unknown: date = birth.label
        }
        guard let age = birth.age(on: Civil(today)), !birth.isYearOnly else { return "Born \(date)" }

        let title = AgeSteps.ageTitle(age.months >= 216 ? age.months - age.months % 12 : age.months)
        return "\(age.about && age.months > 0 ? "About \(title)" : title) · \(Copy.person.born(date))"
    }

    private static func dueSummary(_ birth: StatedDate, today: Date) -> String {
        birth.fullDate.map { FamilyStrip.dueSummary(dueDate: $0, today: today) } ?? ""
    }
}
