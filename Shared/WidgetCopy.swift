import Foundation

/// The widgets' words, kept apart from `Copy` because the extension does not compile the app's utilities.
nonisolated enum WidgetCopy {
    static let onThisDayName = "On This Day"
    static let onThisDayDescription = "A photo or milestone from this day in an earlier year."
    static let onThisDay = "On this day"
    static let aroundThisDay = "Around this day"
    static let memoryName = "Memory"
    static let memoryDescription = "A photo, milestone or quote from your family's record, changing through the day."
    static let shuffle = "Shuffle"
    static let quoteName = "Quote"
    static let quoteDescription = "Something your family said, changing through the day."
    static let noQuotes = "No quotes yet"
    static let noQuotesDetail = "Quotes saved in Family Record appear here."
    /// The gallery's name. The widget's kind stays `FamilyAges`, so widgets already placed survive the rename.
    static let agesName = "Family"
    static let agesDescription = "Your family's ages and the next birthday. Medium shows six people at a glance; choose People to pick who."
    static let family = "Family"
    static let familySpotlight = "Family spotlight"
    static let birthdayLabel = "Birthday"
    static let noAges = "No birthdays yet"
    static let noAgesDetail = "Add birthdays in Family Record."
    /// A chosen person with no birthday in the record.
    static let noAge = "No birthday"

    /// "Turns 12".
    static func turns(_ age: Int) -> String { "Turns \(age)" }

    /// "12 today!"
    static func ageToday(_ age: Int) -> String { "\(age) today!" }

    /// "Today", "Tomorrow", "In 4 days".
    static func countdown(_ days: Int) -> String {
        switch days {
        case 0: "Today"
        case 1: "Tomorrow"
        default: "In \(days) days"
        }
    }

    /// "+1 more birthday", "+2 more birthdays".
    static func moreBirthdays(_ n: Int) -> String {
        n == 1 ? "+1 more birthday" : "+\(n) more birthdays"
    }

    /// "+3 more": the people a full grid could not show.
    static func morePeople(_ n: Int) -> String { "+\(n) more" }
    static let openFamily = "Open family"
    static let addQuoteControl = "Add Quote"
    static let addQuoteControlDescription = "Write down something someone said."
    static let addPhotosControl = "Add Photos"
    static let addPhotosControlDescription = "Choose photos to add to Family Record."

    /// "Theo & Mia: birthdays tomorrow" — two or more birthdays on one day, in one line.
    static func sharedBirthday(_ names: [String], inDays days: Int) -> String {
        let when = switch days {
        case 0: "today"
        case 1: "tomorrow"
        default: "in \(days) days"
        }
        return "\(Self.names(names)): birthdays \(when)"
    }

    /// How far ahead a birthday is mentioned.
    static let birthdayLookaheadDays = 14

    /// "Theo turns 5 today", "Theo turns 5 tomorrow", "Theo turns 5 in 5 days".
    static func birthday(_ name: String, turning: Int, inDays days: Int) -> String {
        switch days {
        case 0: "\(name) turns \(turning) today"
        case 1: "\(name) turns \(turning) tomorrow"
        default: "\(name) turns \(turning) in \(days) days"
        }
    }
    static let nothingMatches = "Nothing to show yet"
    static let nothingMatchesDetail = "Nothing in the record matches this widget's choices."
    static let memory = "A memory"
    static let signedOut = "Sign in to Family Record"
    static let signedOutDetail = "Your family's memories will appear here."
    static let nothing = "Nothing here yet"
    static let stale = "Open Family Record to refresh"
    static let nothingDetail = "Add photos and milestones in Family Record."

    static func yearsAgo(_ n: Int) -> String {
        n == 1 ? "1 year ago" : "\(n) years ago"
    }

    /// "Clara", "Clara & Mia", "Clara, Mia & Theo", "Clara, Mia +2".
    static func names(_ names: [String]) -> String {
        switch names.count {
        case 0: ""
        case 1: names[0]
        case 2: "\(names[0]) & \(names[1])"
        case 3: "\(names[0]), \(names[1]) & \(names[2])"
        default: "\(names[0]), \(names[1]) +\(names.count - 2)"
        }
    }

    /// "Oct 13, 2023" for a `YYYY-MM-DD` day. The day is a calendar day, not an instant, so it is formatted in UTC where it was built.
    static func date(_ day: String, locale: Locale = .current) -> String {
        let parts = day.split(separator: "-").compactMap { Int($0) }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        guard parts.count == 3,
              let date = calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
        else { return day }
        var style = Date.FormatStyle(date: .abbreviated, time: .omitted, locale: locale, calendar: calendar)
        style.timeZone = .gmt
        return date.formatted(style)
    }

    /// "Clara · Oct 13, 2023": who and when, either of which may be missing.
    static func attribution(_ names: [String], _ when: String) -> String {
        [Self.names(names), when].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    /// Whether stored words already carry their own quotation marks (`Quotes.display` adds them), so a widget does not add a decorative pair.
    static func isQuoted(_ text: String) -> Bool {
        guard let first = text.first else { return false }
        return "\"“„«‘'".contains(first)
    }
}

/// The share extension's words. Beside the widgets' because the extension does not compile the app's `Copy` either; the form's own labels match `Copy.photos`.
nonisolated enum ShareCopy {
    static let title = "Family Record"
    static let cancel = "Cancel"
    static let add = "Add"
    static let whoIsIn = "Who's in these?"
    static let caption = "Caption"
    static let captionPlaceholder = "Optional"
    static let tags = "Tags"
    static let signedOut = "Sign in to Family Record"
    static let signedOutDetail = "Open Family Record and sign in, then share again."
    static let nothingReadable = "These couldn't be read"
    static let nothingReadableDetail = "If they're stored in iCloud, open them in Photos first and try again."
    static let addedLater = "They're added the next time you open Family Record."

    /// "3 photos and 1 video".
    static func summary(photos: Int, videos: Int) -> String {
        let photoText = photos == 1 ? "1 photo" : "\(photos) photos"
        let videoText = videos == 1 ? "1 video" : "\(videos) videos"
        switch (photos, videos) {
        case (_, 0): return photoText
        case (0, _): return videoText
        default: return "\(photoText) and \(videoText)"
        }
    }

    /// "Preparing 3 of 11…".
    static func preparing(_ done: Int, of total: Int) -> String {
        "Preparing \(min(done + 1, total)) of \(total)…"
    }

    /// "2 couldn't be read and won't be added."
    static func skipped(_ n: Int) -> String {
        n == 1 ? "1 couldn't be read and won't be added." : "\(n) couldn't be read and won't be added."
    }
}
