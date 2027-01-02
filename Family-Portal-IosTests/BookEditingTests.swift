import Foundation
import Testing
@testable import Family_Portal_Ios

/// The suggesting cases from frontend/lib/book.test.ts and bookPlans.test.ts.
@MainActor
@Suite("Book editing")
struct BookEditingTests {

    private static func day(_ offset: Int) -> String {
        BookDay.addDays("2024-03-14", offset) + "T00:00:00Z"
    }

    /// A year with a photo every three days, a few milestones (two with photos attached) and a quote.
    private static func sources() -> BookSourcesDTO {
        var photos: [BookImageDTO] = []
        var photoPeople: [Int: [Int]] = [:]
        for (n, offset) in stride(from: 3, through: 330, by: 3).enumerated() {
            let id = 100 + n
            photos.append(BookImageDTO(id: id, width: n.isMultiple(of: 3) ? 600 : 800, height: 700, photoDate: day(offset)))
            photoPeople[id] = [1]
        }
        photos.append(BookImageDTO(id: 900, photoDate: day(45)))
        photos.append(BookImageDTO(id: 901, photoDate: day(200)))
        photoPeople[900] = [1]
        photoPeople[901] = [1]
        return BookSourcesDTO(
            people: [BookPersonDTO(id: 1, name: "Juniper", birthday: "2024-03-14T00:00:00Z")],
            milestones: [
                BookMilestoneDTO(id: 1, personId: 1, description: "First smile", category: "first", milestoneDate: day(45), photoIds: [900]),
                BookMilestoneDTO(id: 2, personId: 1, description: "Sat up", milestoneDate: day(160)),
                BookMilestoneDTO(id: 3, personId: 1, description: "Ba!", category: "quote", milestoneDate: day(250)),
                BookMilestoneDTO(id: 4, personId: 1, description: "Finger painting", category: "artwork", milestoneDate: day(200), photoIds: [901]),
            ],
            photos: photos,
            photoPeople: photoPeople
        )
    }

    private static func plan(categories: [String] = []) -> BookDTO {
        BookDTO(
            personIds: [1],
            preset: BookPreset.firstYear,
            title: "Juniper's first year",
            startDate: "2024-03-14T00:00:00Z",
            endDate: "2025-03-14T00:00:00Z",
            categories: categories,
            items: []
        )
    }

    private static func draft(_ density: BookDensity, categories: [String] = []) -> BookDTO {
        BookAssembler.draft(plan(categories: categories), sources: sources(), density: density)
    }

    private static func photoIds(_ book: BookDTO) -> [Int] {
        book.items.compactMap { item in
            switch item.itemKind {
            case .photo: return item.sourceId
            case .milestone: return item.photoId == 0 ? nil : item.photoId
            case nil: return nil
            }
        }
    }

    @Test("Picks spread across days instead of one busy day")
    func spreadsPicks() {
        let days = Array(repeating: "2024-05-01", count: 10) + ["2024-05-10", "2024-05-20"]
        #expect(BookAssembler.spreadPick(days, day: { $0 }, budget: 3) == ["2024-05-01", "2024-05-10", "2024-05-20"])
    }

    @Test("A draft is deterministic and uses each photo once, never the cover again")
    func draftsDeterministically() {
        let a = Self.draft(.balanced)
        let b = Self.draft(.balanced)
        #expect(a.items == b.items)
        #expect(a.coverPhotoId == b.coverPhotoId)
        let ids = Self.photoIds(a)
        #expect(Set(ids).count == ids.count)
        #expect(a.coverPhotoId != 0)
        #expect(!ids.contains(a.coverPhotoId))
    }

    @Test("A longer book uses more photos, and every milestone is kept")
    func densityAndMilestones() {
        let brief = Self.draft(.brief)
        let detailed = Self.draft(.detailed)
        #expect(Self.photoIds(detailed).count > Self.photoIds(brief).count)
        #expect(brief.items.filter { $0.itemKind == .milestone }.count == 4)
        #expect(brief.items.contains(.milestone(1, photoId: 900)))
    }

    @Test("A first year's cover is past the first two months")
    func coverIsSettled() {
        let book = Self.draft(.balanced)
        let cover = Self.sources().photos.first { $0.id == book.coverPhotoId }
        #expect(cover.map { BookDay.monthsOld("2024-03-14", BookDay.dayOf($0.photoDate)) >= 2 } == true)
        #expect(cover.map { $0.width >= $0.height } == true)
    }

    @Test("Picking again keeps kept photos and the order, and leaves removed ones out")
    func repicks() {
        let book = Self.draft(.detailed)
        let photos = book.items.filter { $0.itemKind == .photo }
        var pinned = photos[5]
        pinned.pinned = true
        let removed = photos[6]
        let reordered = [pinned] + book.items.filter { $0.key != pinned.key }

        let next = BookAssembler(book: book, sources: Self.sources()).suggest(
            density: .brief,
            current: reordered,
            excluded: [removed],
            coverPhotoId: book.coverPhotoId
        )
        #expect(next.items.first == pinned)
        #expect(!next.items.map(\.key).contains(removed.key))
        #expect(next.items.filter { $0.itemKind == .photo }.count < photos.count)
        #expect(next.coverPhotoId == book.coverPhotoId)
    }

    @Test("Only the chosen kinds of content are suggested")
    func followsCategories() {
        let book = Self.draft(.balanced, categories: ["quotes"])
        #expect(book.items == [.milestone(3)])
    }

    @Test("Records created after the last review are offered, and only until they are placed")
    func offersAdditions() {
        let base = Self.sources()
        var book = Self.draft(.balanced)
        book.reviewedAt = "2026-06-01T00:00:00-05:00"
        #expect(BookAssembler(book: book, sources: base).additions(since: book.reviewedAt, items: book.items, excluded: []).isEmpty)

        let late = BookMilestoneDTO(id: 99, personId: 1, description: "Waved", milestoneDate: Self.day(100), createdAt: "2026-06-02T00:00:00.123456789Z")
        let withLate = BookSourcesDTO(people: base.people, milestones: base.milestones + [late], photos: base.photos, photoPeople: base.photoPeople)
        let assembler = BookAssembler(book: book, sources: withLate)
        let fresh = assembler.additions(since: book.reviewedAt, items: book.items, excluded: [])
        #expect(fresh == [.milestone(99)])
        #expect(assembler.additions(since: book.reviewedAt, items: book.items, excluded: fresh).isEmpty)
    }

    @Test("An item added by hand lands where its day says")
    func insertsByDay() {
        let book = Self.draft(.brief)
        let assembler = BookAssembler(book: book, sources: Self.sources())
        let candidate = Self.sources().photos.first { photo in !book.items.contains(.photo(photo.id)) && photo.id != book.coverPhotoId }!
        var items = book.items
        assembler.insertByDay(&items, .photo(candidate.id))
        let at = items.firstIndex(of: .photo(candidate.id))!
        let day = BookDay.dayOf(candidate.photoDate)
        #expect(items[..<at].allSatisfy { (assembler.itemDay($0) ?? "") <= day })
        if at + 1 < items.count {
            #expect((assembler.itemDay(items[at + 1]) ?? "") > day)
        }
    }

    @Test("A save sends every category as none, and a subset in order")
    func normalisesCategories() {
        var book = Self.plan()
        book.categories = ["photos", "quotes", "artwork", "milestones"]
        #expect(book.content(reviewedAt: nil).categories == [])
        book.categories = ["quotes", "artwork"]
        #expect(book.content(reviewedAt: nil).categories == ["artwork", "quotes"])
    }

    @Test("Go's times parse with nanoseconds and offsets")
    func parsesServerTimes() {
        let plain = BookTime.parse("2026-06-02T00:00:00Z")
        #expect(plain != nil)
        #expect(BookTime.parse("2026-06-02T00:00:00.123456789Z") == plain)
        #expect(BookTime.parse("2026-06-01T19:00:00-05:00") == plain)
        #expect(BookTime.parse("") == nil)
    }

    // MARK: - Plans

    @Test("Titles follow the preset")
    func titles() {
        let year = BookPlans.calendarYear(2025)
        #expect(BookPlans.defaultTitle(preset: BookPreset.firstYear, names: ["Juniper"], period: year, yearKind: .calendar, age: 0) == "Juniper's first year")
        #expect(BookPlans.defaultTitle(preset: BookPreset.year, names: ["James"], period: year, yearKind: .calendar, age: 0) == "James' 2025")
        #expect(BookPlans.defaultTitle(preset: BookPreset.year, names: ["Theo"], period: year, yearKind: .age, age: 7) == "Theo at seven")
        #expect(BookPlans.defaultTitle(preset: BookPreset.year, names: ["Theo"], period: year, yearKind: .past, age: 0) == "Theo's year")
        #expect(BookPlans.defaultTitle(preset: BookPreset.familyYear, names: ["Ava", "Ben"], period: year, yearKind: .calendar, age: 0) == "Our 2025")
        let spring = BookPlans.Period(start: "2025-02-01", end: "2025-05-01")
        #expect(BookPlans.defaultTitle(preset: BookPreset.custom, names: ["Ava", "Ben"], period: spring, yearKind: .calendar, age: 0) == "Ava and Ben, February – April 2025")
    }

    @Test("Periods are half-open and concrete")
    func periods() {
        #expect(BookPlans.calendarYear(2025) == BookPlans.Period(start: "2025-01-01", end: "2026-01-01"))
        #expect(BookPlans.pastYear(today: "2026-10-01") == BookPlans.Period(start: "2025-10-02", end: "2026-10-02"))
        #expect(BookPlans.yearOfAge(birthday: "2021-06-01T00:00:00Z", age: 4) == BookPlans.Period(start: "2025-06-01", end: "2026-06-01"))
        #expect(BookPlans.firstYear(birthday: "2024-02-29T00:00:00Z") == BookPlans.Period(start: "2024-02-29", end: "2025-03-01"))
        #expect(BookPlans.ageNow(birthday: "2021-06-01T00:00:00Z", today: "2026-05-31") == 4)
    }

    // MARK: - Who a book can be about

    private static func candidate(_ id: Int, _ name: String, _ kind: StatedDate.Kind, _ value: String = "", isExtended: Bool = false, isPregnancy: Bool = false, died: StatedDate? = nil) -> BookPlans.Candidate {
        BookPlans.Candidate(id: id, name: name, life: LifeDates(birth: StatedDate(kind: kind, value: value), isPregnancy: isPregnancy, death: died), isExtended: isExtended)
    }

    private static let june = candidate(1, "June", .day, "2024-03-14")
    private static let gran = candidate(2, "Gran", .year, "1950")
    private static let pearl = candidate(3, "Pearl", .around, "1931", died: StatedDate(kind: .year, value: "2004"))
    private static let ada = candidate(4, "Ada", .unknown)
    private static let baby = candidate(5, "Baby", .day, "2026-09-20", isPregnancy: true)

    @Test("Only a first year and a year of age go by exact age")
    func exactAge() {
        #expect(BookPlans.goesByExactAge(BookPreset.firstYear, .calendar))
        #expect(BookPlans.goesByExactAge(BookPreset.year, .age))
        #expect(!BookPlans.goesByExactAge(BookPreset.year, .calendar))
        #expect(!BookPlans.goesByExactAge(BookPreset.year, .past))
        #expect(!BookPlans.goesByExactAge(BookPreset.familyYear, .age))
        #expect(!BookPlans.goesByExactAge(BookPreset.custom, .calendar))
    }

    @Test("Everyone but an expected baby is offered, however well their birth date is known")
    func eligible() {
        let everyone = [Self.june, Self.gran, Self.pearl, Self.ada, Self.baby]
        #expect(BookPlans.eligible(everyone, today: "2026-10-01", exactAge: false).map(\.name) == ["June", "Gran", "Pearl", "Ada"])
        #expect(BookPlans.eligible(everyone, today: "2026-10-01", exactAge: true).map(\.name) == ["June"])
        #expect(!Self.gran.isBorn(by: "1950-01-01"))
        #expect(Self.gran.isBorn(by: "1951-01-01"))
        #expect(Self.ada.isBorn(by: "1900-01-01"))
    }

    @Test("Years go back to the earliest birth, and a century for an unknown one")
    func yearsToOffer() {
        func years(_ people: BookPlans.Candidate...) -> [Int] { BookPlans.yearsToOffer(people, today: "2026-10-01") }
        #expect(years(Self.june) == [2026, 2025, 2024])
        #expect(years(Self.june, Self.gran).last == 1950)
        #expect(years(Self.june, Self.ada).last == 1926)
        #expect(years() == [2026])
    }

    @Test("A book about one person starts on the youngest whose birth date is known")
    func youngest() {
        #expect(BookPlans.youngest([Self.ada, Self.gran, Self.june])?.name == "June")
        #expect(BookPlans.youngest([Self.ada, Self.pearl, Self.gran])?.name == "Gran")
        #expect(BookPlans.youngest([Self.ada])?.name == "Ada")
        #expect(BookPlans.youngest([]) == nil)
    }

    private static let household = [
        candidate(11, "Kid", .year, "2015"),
        candidate(12, "Mom", .year, "1985"),
        candidate(13, "Aunt", .year, "1980", isExtended: true),
        candidate(14, "Grandpa", .year, "1931", died: StatedDate(kind: .year, value: "2004")),
        candidate(15, "Pearl", .year, "1935", died: .unknown),
    ]

    private static func ticked(_ year: Int, _ choices: [Int: Bool] = [:], among people: [BookPlans.Candidate] = BookEditingTests.household) -> [String] {
        let ids = BookPlans.yearbookPeople(people, year: year, choices: choices)
        return ids.compactMap { id in people.first { $0.id == id }?.name }
    }

    @Test("A yearbook starts with immediate people who could have been alive that year")
    func yearbook() {
        #expect(Self.ticked(2025) == ["Kid", "Mom", "Pearl"])
        #expect(Self.ticked(2004) == ["Mom", "Grandpa", "Pearl"])
        #expect(Self.ticked(2005) == ["Mom", "Pearl"])
    }

    @Test("What was ticked and unticked by hand survives a change of year")
    func yearbookChoices() {
        let choices = [14: true, 13: true, 12: false]
        #expect(Self.ticked(2025, choices) == ["Kid", "Aunt", "Grandpa", "Pearl"])
        #expect(Self.ticked(2004, choices) == ["Aunt", "Grandpa", "Pearl"])
    }

    @Test("A yearbook is never more than twelve, and leaves a gap where someone was unticked")
    func yearbookLimit() {
        let many = (0..<15).map { Self.candidate($0 + 1, "P\($0)", .year, String(1950 + $0)) }
        #expect(Self.ticked(2025, among: many) == many.dropFirst(3).map(\.name))
        #expect(Self.ticked(2025, [15: false], among: many).count == 11)
        let chosen = Self.ticked(2025, [1: true], among: many)
        #expect(chosen.count == 12)
        #expect(chosen.contains("P0"))
    }

    @Test("Book write proc names match the backend")
    func procNames() {
        #expect(RPCMethod.getBookSources.rawValue == "GetBookSources")
        #expect(RPCMethod.createBook.rawValue == "CreateBook")
        #expect(RPCMethod.updateBook.rawValue == "UpdateBook")
        #expect(RPCMethod.deleteBook.rawValue == "DeleteBook")
    }

    @Test("An update sends the revision and the whole content")
    func encodesUpdate() throws {
        var book = Self.plan()
        book.items = [.photo(5), .milestone(2, photoId: 7)]
        let request = UpdateBookRequestDTO(id: 3, revision: 4, content: book.content(reviewedAt: "2026-10-01T12:00:00Z"))
        let object = try JSONSerialization.jsonObject(with: JSONEncoder().encode(request)) as! [String: Any]
        #expect(object["revision"] as? Int == 4)
        let content = object["content"] as! [String: Any]
        #expect(content["reviewedAt"] as? String == "2026-10-01T12:00:00Z")
        let items = content["items"] as! [[String: Any]]
        #expect(items.map { $0["kind"] as? Int } == [1, 0])
        #expect(items[1]["photoId"] as? Int == 7)
        #expect(items[0]["key"] == nil)

        let create = CreateBookRequestDTO(personIds: [1], preset: "first-year", startDate: "2024-03-14", endDate: "2025-03-14", content: book.content(reviewedAt: nil))
        let createObject = try JSONSerialization.jsonObject(with: JSONEncoder().encode(create)) as! [String: Any]
        #expect((createObject["content"] as! [String: Any])["reviewedAt"] == nil)
    }
}
