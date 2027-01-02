import Foundation

// swiftlint:disable type_name

/// Every user-facing string the web also has words for — a port of `frontend/lib/copy.ts`, keeping its nesting so `copy.home.turned(name, age)` there is `Copy.home.turned(name:age:)` here.
/// **This file and `copy.ts` are the same list.** When the web's wording changes, this changes in the same week; views don't inline a string the web has words for.
/// The namespaces are lowercase on purpose, so a line of Swift reads like the TypeScript it mirrors.
nonisolated enum Copy {

    enum nav {
        static let home = "Home"
        static let photos = "Photos"
        static let growth = "Growth"
        static let history = "Timeline"
        static let chat = "Chat"
        static let books = "Books"
        static let sameAge = "Same age"
        static let activities = "Activities"
        static let explore = "Explore"
        static let add = "Add"
        static let account = "Account"
        static let interviews = "Interviews"
        static let people = "People"
    }

    /// The web's `explore`: the directory's destinations, each with a line saying what it is for.
    enum explore {
        static let title = "Explore"
        static let lede = "Everything your family has kept, in one place."
        static let photos = "Every photo and video"
        static let history = "Everything, day by day"
        static let growth = "Height and weight by age"
        static let activities = "Seasons, meets and results"
        static let interviews = "Same questions each year"
        static let books = "Turn memories into a story"
        static let sameAge = "Family at one age"
        static let chat = "Family messages"
        static let people = "Immediate and extended family"
        static let previews = "Something to look through"
        static let said = "Things they said"
        static let compare = "Compare"
        static let seeStory = "See their story"

        static func throughTheYears(_ name: String) -> String {
            "\(name) through the years"
        }
    }

    enum account {
        static let signedInAs = "Signed in as"
        static let activities = "Activities"
        static let books = "Books"
        static let tags = "Tags"
        static let faceReview = "Face review"
        static let settings = "Settings"
        static let importExport = "Import/Export"
        static let admin = "Admin"
        static let logOut = "Log out"
    }

    enum faces {
        static let whoIsThis = "Who is this?"
        static let cancel = "Cancel"
    }

    /// The People page: who is in immediate and extended family.
    enum people {
        static let title = "People"
        static let lede = "Immediate family appear first. Everyone's record is just as complete."
        static let immediate = "Immediate family"
        static let extended = "Extended family"
        static let nobodyImmediate = "Nobody is in immediate family."
        static let nobodyExtended = "Nobody is in extended family."
        static let nobody = "Nobody here yet."
        static let move = "Move people"
        static let done = "Done"
        static let household = "Household"
        static let householdHint = "You are choosing for everyone in this household. What you see yourself follows your main household for anyone on its list."
        static let selectAll = "Select all"
        static let clear = "Clear"
        static let toImmediate = "Move to immediate"
        static let toExtended = "Move to extended"
        static let add = "Add person"
        static let group = "Family group"
        static let groupHint = "Immediate family appear first. An admin can move people later."

        static func selected(_ n: Int) -> String {
            "\(n) selected"
        }
    }

    /// The family tree around one person.
    enum tree {
        static let title = "Family tree"
        static let open = "See in tree"
        static let lede = "Pick someone to see the family around them."
        static let openProfile = "Open profile"
        static let parents = "Parents"
        static let siblings = "Siblings"
        static let partners = "Partners and former partners"
        static let children = "Children"
        static let formerPartners = "Former partners"
        static let addParent = "Add parent"
        static let addPartner = "Add partner"
        static let addSibling = "Add sibling"
        static let addChild = "Add child"
        static let alsoRelated = "Also related"
        static let notConnected = "Not connected yet"
        static let notConnectedHint = "Nobody in this tree is linked to them."
        static let link = "Link"
        static let linkExisting = "Link to someone already here"

        static func parentsOf(_ name: String) -> String { "\(name)'s parents" }
        static func alone(_ name: String) -> String { "Nobody is linked to \(name) yet." }
        static func addTo(_ name: String) -> String { "Add to \(name)'s family" }
        static func linkPerson(_ name: String, to center: String) -> String { "Link \(name) to \(center)" }

        // iOS only.
        static let currentPartners = "Partners"
        static let formerPartner = "former partner"
        static let recenterHint = "Shows the family around them."
        static let linkOffline = "Connect to the internet to link people."
        static let labelsOffline = "You're offline. How everyone is related shows once you're back online."
        static let labelsFailed = "Couldn't load how everyone is related. Pull down to try again."

        static func linkTitle(_ name: String) -> String { "Link \(name)" }
        static func waiting(_ names: [String]) -> String {
            "Not in the tree until synced: \(names.joined(separator: ", "))."
        }
    }

    /// Another household asking to share its people with this one. The web also makes and edits links, under Connected Families.
    enum familyLink {
        static let showOnHome = "Show people they share on your Home?"
        static let yes = "Yes"
        static let no = "No"
        static let showOnHomeHint = "You can move individual people on the People page."
        static let accept = "Accept"
        static let decline = "Decline"
        /// iOS only: the web lists every link under one heading.
        static let requestHeader = "Connection Request"
        static let declineMessage = "Nothing they chose to share will appear here."

        static func from(_ name: String, to mine: String) -> String {
            "\(name) wants to share with \(mine)"
        }

        static func shares(_ scopes: LinkScopesDTO) -> String {
            let names = [
                (scopes.people, "People"), (scopes.milestones, "Moments"), (scopes.photos, "Photos"),
                (scopes.growth, "Measurements"), (scopes.activities, "Activities"),
            ].filter(\.0).map(\.1)
            return "They share: \(names.isEmpty ? "nothing" : names.joined(separator: ", "))."
        }
    }

    enum addSheet {
        static let title = "Add"
        static let whoFor = "Who is this for?"
        static let photos = "Photos"
        static let photosAndVideos = "Photos or videos"
        static let measurement = "Measurement"
        static let milestone = "Moment"
        /// iOS only: the document camera.
        static let scanArtwork = "Scan artwork"
        static let interview = "Interview"
        static let close = "Close"
    }

    /// Settings' system-search switch. iOS only.
    enum spotlight {
        static let header = "Search"
        static let toggle = "Show in iPhone Search"
        static let footer = "People, moments and quotes appear when you search from the Home Screen. Anyone using this iPhone while it's unlocked can see them there."
    }

    /// The Home Screen icon's long-press menu. iOS only: the web has nothing like it.
    enum quickActions {
        static let addPhotos = "Add Photos"
        static let addQuote = "Add Quote"
        static let search = "Search"
    }

    enum when {
        static let ageInFuture = "That age hasn't happened yet"
        static let label = "When"
        static let today = "Today"
        static let yesterday = "Yesterday"
        static let pickDate = "Pick a date…"
        static let byAge = "By age…"
        static let date = "Date"
        static let years = "Age in years"
        static let months = "and months"
        static let needsFullBirthday = "Add a full birthday to date this by age"
    }

    enum recordAge {
        static func about(_ age: String) -> String { "about \(age)" }
        static let underOne = "under 1"
        static let underOneMo = "under 1 mo"
        static let underOneMonth = "under 1 month"
    }

    enum statedDate {
        static let dontKnow = "I don't know the exact date"
        static let known = "How exactly you know it"
        static let chooseDay = "Choose a date"
        static let month = "Month"
        static let year = "Year"
        static let yearHint = "Four digits, like 1950"

        static func kind(_ kind: StatedDate.Kind) -> String {
            switch kind {
            case .day: "Full date"
            case .month: "Month and year"
            case .year: "Year"
            case .around: "Around a year"
            case .unknown: "Unknown"
            }
        }
    }

    enum birth {
        static let date = "Birth date"
    }

    enum death {
        static let mark = "This person has died"
        static let date = "Date of death"
        static let hint = "Their photos, moments and everything else stay as they are."
        static let inFuture = "The date of death can't be in the future"
        static let beforeBirth = "The date of death can't be before the birth date"

        static func years(born: String, died: String) -> String {
            if !born.isEmpty && !died.isEmpty { return born == died ? born : "\(born)–\(died)" }
            if !died.isEmpty { return "Died \(died)" }
            return born.isEmpty ? "Has died" : "Born \(born), has died"
        }

        static func died(_ date: String, age: String) -> String {
            "Died \(date)\(age.isEmpty ? "" : ", aged \(age)")"
        }
    }

    enum relations {
        static let toFormerPartner = "Change to former partner"
        static let toPartner = "Change to partner"
    }

    enum fullBirthday {
        static let why = "This goes by exact age."
        static let add = "Add a full birthday for"
        static func none(_ count: Int) -> String { "\(count == 1 ? "has" : "have") no full birthday." }
    }

    enum measurement {
        static let title = "Measurement"
        static let who = "Who was measured?"
        static let height = "Height"
        static let weight = "Weight"
        static let heightUnit = "Height unit"
        static let weightUnit = "Weight unit"
        static let feet = "Feet"
        static let inches = "Inches"
        static let pounds = "Pounds"
        static let ounces = "Ounces"
        static let save = "Save"
        static let saving = "Saving…"
        static let cancel = "Cancel"
        static let pickPerson = "Pick who was measured"
    }

    /// The approximate-date choices — `copy.recordWhen` on the web.
    enum recordWhen {
        static let month = "A month…"
        static let year = "A year…"
        static let range = "Between…"
        static let unknown = "Not sure"
        static let rangeFrom = "From"
        static let rangeTo = "To"
        static let ageFrom = "From age"
        static let ageTo = "Up to age"
        static let withMonths = "And months"
        static let ageRange = "A range of ages"
        static let whoseAge = "Whose age?"
        static let choosePerson = "Choose…"
        static let meaning = "What does this date mean?"
        static let happened = "Happened sometime then"
        static let describes = "Describes that time"
        static let estimate = "This is a guess"
        static let bestGuess = "Best guess"

        static func basedOn(_ birth: StatedDate, span: String) -> String {
            switch birth.kind {
            case .day: "Based on birthday: \(span)"
            case .around: "An estimate, based on birth \(birth.label.lowercased()): \(span)"
            case .month, .year, .unknown: "Based on birth in \(birth.label): \(span)"
            }
        }
    }

    enum milestone {
        static let title = "Moment"
        static let who = "Who is this about?"
        static let whatHappened = "What happened?"
        static let placeholder = "Wrote her name for the first time"
        static let whatTheySaid = "What did they say?"
        static let whatTheyMade = "What did they make?"
        static let artworkPlaceholder = "Drew the whole family as dinosaurs"
        static let artworkPhotos = "Photos of it"
        static let addArtworkPhoto = "Add a photo of it"
        // iOS only: the web has no document camera or subject lifting.
        static let scan = "Scan"
        static let scanArtwork = "Scan it"
        static let liftFromBackground = "Lift from Background"
        static let liftFailed = "Couldn't find a drawing to lift from that photo."
        static let lifting = "Lifting…"
        static let quotePlaceholder = "The moon is following our car!"
        static let context = "Context (optional)"
        static let contextPlaceholder = "On the drive home from Grandma's"
        static let category = "Category"
        static let more = "Add photos / tags"
        static let photos = "Photos"
        static let tags = "Tags"
        static let save = "Save"
        static let saving = "Saving…"
        static let cancel = "Cancel"
        static let pickPerson = "Pick who this is about"
        static let needsText = "Say what happened"
        static let suggested = "suggested"
        static let photosAroundThen = "Photos from around then. Attach any?"
        static let attachPhoto = "Attach this photo"
        static let detachPhoto = "Don't attach this photo"
    }

    enum photos {
        static let title = "Photos"
        static let choose = "Choose photos"
        static let addMore = "Add more"
        static let whoIsIn = "Who's in these?"
        static let caption = "Caption"
        static let captionPlaceholder = "Optional"
        static let tags = "Tags"
        static let taken = "Taken"
        static let change = "change"
        static let done = "Done"
        static let finishing = "Saving…"
        static let uploading = "Uploading"
        static let uploaded = "Uploaded"
        static let videoProcessing = "Processing"
        static let failed = "Failed"
        static let dropHint = "or drop them here"
    }

    /// The web's `memory`: a resurfaced record and the words around it.
    enum memory {
        static let featured = "A memory"
        static let another = "Another memory"
        static let open = "Open"
        static let kinds: [String: String] = [
            "moment": "Moment",
            "quote": "They said",
            "artwork": "Artwork",
            "interview": "Interview",
            "event": "Event",
            "photo": "Photo",
        ]
        static let addedFromEarlier = "Added from earlier"
    }

    enum home {
        static let seeAll = "See all"
        static let history = "History"
        static let addPerson = "Add family member"
        static let inSeason = "In season"
        static let moreFamily = "More family"
        static let choosePeople = "Choose who appears here"
        static let choosePeopleNote = "Nobody is in immediate family yet. Pick the people Home should show."
        static let onThisDay = "On this day"
        static let recent = "Recent"
        static let nothingRecent = "Nothing added in the last two weeks."
        static let dismiss = "Dismiss"
        static let whenYouHaveAMinute = "When you have a minute"
        static let checkup = "measured"
        static let checkupTitle = "Measured"
        static let addPhotos = "Add photos"
        static let addResults = "Add results"
        static let viewEvent = "View event"

        static func turned(name: String, age: Int) -> String {
            "\(name) turned \(age)"
        }

        static func photoCount(_ n: Int) -> String {
            n == 1 ? "1 photo" : "\(n) photos"
        }

        static func yearsAgo(_ n: Int) -> String {
            n == 1 ? "1 year ago" : "\(n) years ago"
        }

        static let eventTiming: [String: String] = ["now": "Today", "next": "Next", "last": "Last"]
    }

    static let result = "Result"

    enum sameAge {
        static let title = "Same age"
        static let at = "At"
        static let older = "Older"
        static let younger = "Younger"
        static let now = "now"
        static let noRecords = "no records at this age"
        static let seeAll = "See everything at this age →"
        static let nobodyElse = "Nobody else has anything from this age yet."
        static let empty = "Add birthdays to compare everyone at the same age."
        static let viewPhoto = "View photo"
        static let anotherPhoto = "Another photo"
        static let views = "View"
        static let portraits = "Portraits"
        static let details = "Details"
        static let shortcuts = "Common ages"
        static let chooseAge = "Choose an age"
        static let newbornHelp = "Newborn means from birth through day 27."
        static let retry = "Try again"
        static let loadFailed = "Could not load records. Please try again."
        static let offline = "You're offline, and this age hasn't been opened yet."
        static let onlyOne = "Try another age to compare more people."
        static let noSavedRecords = "No photos, moments or measurements to compare yet. Add records to a family member’s profile to get started."
        static let nothingAtAge = "No saved records near this age. Try another age."
        static let tryAnotherAge = "Pick another age above, or see Details for other records."
        static let openPhotoPage = "Open photo page"
        static let close = "Close"

        static func atThisAge(_ age: String) -> String {
            age == "Newborn" ? "At birth" : "At \(age)"
        }

        static func pictured(_ n: Int) -> String { "\(n) pictured" }
        static func withRecords(_ n: Int) -> String { "\(n) with records" }
        static func loading(_ age: String) -> String { "Loading \(age)…" }

        static func peopleWithRecords(_ n: Int) -> String {
            "\(n) \(n == 1 ? "person has" : "people have") records"
        }

        static func missingRecords(_ n: Int) -> String {
            "\(n) other \(n == 1 ? "person has" : "people have") no records near this age."
        }

        static func noPortraits(_ age: String) -> String {
            age == "Newborn" ? "No newborn photos yet." : "No photos from around \(age) yet."
        }

        static func onlyPictured(_ name: String) -> String {
            "Only \(name) has a photo at this age so far."
        }

        static func missingPhotos(_ age: String, _ n: Int) -> String {
            "No \(age == "Newborn" ? "newborn" : age) photo for \(n) \(n == 1 ? "person" : "people")"
        }

        static func openPortrait(_ name: String, _ age: String) -> String { "\(name), \(age): open photo" }
        static func photoOf(_ name: String) -> String { "Photo of \(name)" }
        static func photoCount(_ i: Int, _ n: Int) -> String { "Photo \(i) of \(n)" }
    }

    /// Settings' Notifications section — the web's on `settings.tsx`, plus what only the phone can say: whether iOS lets them through.
    enum notifications {
        static let title = "Notifications"
        static let accountNote = "These follow your account, not this iPhone, so they apply on every device you sign in on."
        static let chat = "Chat messages"
        static let chatDetail = "Notify me when someone in my family sends a message while I am away from the app."
        static let showText = "Show message text on the lock screen"
        static let showTextDetail = "Off by default: a notification says only that a message arrived, and you see who sent it and what it says after unlocking. Turn this on to show the sender and the message itself on the lock screen."
        static let saved = "Notification settings saved."
        static let saveFailed = "Could not save your notification settings."
        static let offline = "You're offline. Notification settings change on the server, so connect to change them."
        static let loadFailed = "Couldn't load your notification settings."
        static let retry = "Try Again"
        static let systemOff = "Notifications are turned off for Family Record in iOS Settings, so none will arrive on this iPhone whatever is chosen here."
        static let systemNotAsked = "This iPhone hasn't been asked to allow notifications yet."
        static let openSystemSettings = "Open iOS Settings"
    }

    /// The photo page's original-photo actions — the web's "Download original" on `view-photo.tsx`.
    enum originalPhoto {
        static let menu = "Share or save original"
        static let share = "Share Original"
        static let save = "Save to Photos"
        static let cancel = "Cancel download"
        static let saved = "Saved to Photos"
        static let notUploaded = "The original can be shared once this photo has uploaded."
        static let offline = "You're offline. The original photo downloads from the server."
        static let shareFailed = "Couldn't Share Photo"
        static let saveFailed = "Couldn't Save Photo"
    }

    /// Sharing a measurement or a competition's results from its page.
    enum share {
        static let action = "Share"
        static let previewTitle = "Share preview"
        static let include = "Include"
        static let comparisons = "Comparisons"
        static let allComparisons = "All comparisons"
        static let noComparisons = "There are no comparisons to include."
        static let copyText = "Copy text"
        static let copied = "Copied"
        static let shareImage = "Share image"
        static let sharePDF = "Share PDF"
        static let forwarding = "Anyone you send this to can save it or forward it."
        static let pendingSync = "Not synced yet. The image and text use what's on this phone."
        static let showNames = "Show names"
        static let resultsSoFar = "Results so far"
        static func asOf(_ day: String) -> String { "Results so far, as of \(day)" }
        static let individual = "Individual"
        static let nothingIncluded = "Choose at least one to share."
        static let renderFailed = "Couldn't make the file to share."
        static let partial = "This phone may not have every result yet. Only the results shown here will be shared."
        static let shareAvailable = "Share the results shown"
        static let copyLink = "Copy family link"
        static let linkNote = "The link opens only for people who can already see this family."
        static let linkAfterSync = "A family link is available once this has synced."
        static let measurementTitle = "Measurement"

        /// A hosted, account-free recap page (web: copy.share.recapLink).
        enum recapLink {
            static let title = "Recap link"
            static let explain = "A page anyone with the link can open, no account needed. It shows what's in this preview, and later edits won't change it."
            static let lasts = "Link works for"
            static let expiryOptions: [(days: Int, label: String)] = [
                (7, "7 days"), (30, "30 days"), (90, "90 days"), (0, "Until turned off"),
            ]
            static let create = "Create recap link"
            static func confirm(_ included: String, showsNames: Bool, lasts: String) -> String {
                "Publish \(included) \(showsNames ? "with names" : "without names"), working \(lasts)?"
            }
            static let untilTurnedOff = "until you turn it off"
            static func forDays(_ days: Int) -> String { "for \(days) days" }
            static let publish = "Publish link"
            static let cancel = "Cancel"
            static let created = "Copy or send this link now. For privacy it isn't stored, so it can't be shown again."
            static let copy = "Copy link"
            static let turnOffNote = "Turning a link off ends access through it. Copies people saved, and previews kept by messaging apps, stay with them."
            static let existing = "Links for this event"
            static func createdBy(_ day: String, _ name: String) -> String {
                name.isEmpty ? "Created \(day)" : "Created \(day) by \(name)"
            }
            static func expires(_ day: String) -> String { "Expires \(day)" }
            static let noExpiry = "No expiry"
            static let expired = "Expired"
            static let turnOff = "Turn off"
            static let remove = "Remove"
            static let loadFailed = "Couldn't load this event's recap links."
            static let offline = "Connect to the internet to create a recap link."
            static let waitingForSync = "A recap link can be made once every result here has synced."
            static let mediaTitle = "Photos in the link"
            static let mediaTitleWithVideos = "Photos and videos in the link"
            static let mediaNote = "Ticked photos and videos go out with the link. Anything you later delete or take off its performance drops out of it."
            static func photoLabel(_ n: Int, _ place: String) -> String { "Photo \(n), \(place)" }
            static func videoLabel(_ n: Int, _ place: String) -> String { "Video \(n), \(place)" }
            static func photoCount(_ n: Int) -> String { n == 1 ? "1 photo" : "\(n) photos" }
            static func videoCount(_ n: Int) -> String { n == 1 ? "1 video" : "\(n) videos" }
            static let highlightsTitle = "Highlights in the link"
            static let loadingHighlights = "Loading highlights…"
            static let highlightsFailed = "Couldn’t load this event’s highlights."
            static func highlightsOutsideRoutines(_ count: String) -> String {
                "\(count) · Includes clips from routines left out of this recap"
            }
            static let showPortraits = "Show cast profile photos"
            static let allowDownloads = "Allow media downloads"
            static let downloadsEnabled = "Downloads enabled"
            static let downloadsNote = "Anyone with this link can save the shared photos, videos, and clips."
            static let stillUploading = "Still uploading"
            static let previewTitle = "Preview picture"
            static let previewNote = "Shown with the event name when the link is posted on social media."
            static let noImage = "No image"
        }
    }

    enum highlights {
        static let title = "Highlights"
        static let loadFailed = "Couldn’t load highlights."
        static let edit = "Edit highlights"
        static let empty = "No clips selected."
        static let add = "Add clips"
        static let useCast = "Start with the cast’s highlights"
        static let reload = "Reload highlights"
        static let changed = "Someone else changed these highlights after you opened them. Reload to see their changes."
        static let previous = "Previous clip"
        static let next = "Next clip"

        static func name(personId: Int, name: String, eventWord: String) -> String {
            personId == 0 ? "The \(eventWord.lowercased())’s highlights" : "\(name)’s highlights"
        }
    }

    /// The public family page at /f/<slug> (web: copy.familyPage).
    enum familyPage {
        static let settingsTitle = "Family page"
        static let settingsExplain = "One public page about your family, to hand to people you meet: who's in it and a few photos. Nothing else from the app appears on it."
        static let published = "Published at"
        static let notPublished = "Not published."
        static let edit = "Edit family page"
        static let adminsOnly = "Only a family admin can publish or change it."
        static let title = "Family page"
        static let intro = "Everything here is public to anyone with the address. The page shows only what you choose below, and later edits in the app won't change it until you publish again."
        static let address = "Address"
        static let addressHint = "Lowercase letters, numbers and hyphens."
        static let pageTitle = "Title"
        static let introLabel = "Introduction"
        static let introPlaceholder = "A few lines about your family"
        static let people = "People"
        static let peopleHint = "Choose who appears. Birth dates are never shown; at most, an age in years."
        static let noPeople = "No one in this family yet."
        static let shownName = "Name shown"
        static let line = "One line about them"
        static let showAge = "Show age"
        static let showPhoto = "Show profile photo"
        static let noProfilePhoto = "No profile photo"
        static func photos(_ max: Int) -> String { "Photos (up to \(max))" }
        static let photosHint = "Finished photos from this family's library. Videos can't be added."
        static let noPhotos = "No photos in this family yet."
        static let indexable = "Let search engines list this page"
        static let indexableHint = "Off by default. With it off, the page is still public to anyone with the address."
        static let publish = "Publish"
        static let republish = "Publish changes"
        static let publishing = "Publishing…"
        static func confirmPublish(_ url: String) -> String { "Publish this page at \(url)? Anyone with the address can see it." }
        static let unpublish = "Unpublish"
        static let confirmUnpublish = "Take the page down now? The address stops working right away."
        static let copyLink = "Copy address"
        static let copied = "Copied"
        static func publishedBy(_ day: String, _ name: String) -> String {
            name.isEmpty ? "Published \(day)" : "Published \(day) by \(name)"
        }
        static let caching = "People can save or screenshot what they see, and link previews may be kept by messaging apps after you unpublish."
        static let loadFailed = "Couldn't load the family page settings."
        static func age(_ years: Int) -> String {
            years == 0 ? "Under a year old" : years == 1 ? "1 year old" : "\(years) years old"
        }
        static let preview = "Preview"
        static let offline = "Connect to the internet to change the family page."
    }

    /// **Find in your library** (`LibraryFinderView`). iOS only: the web has no photo library to look through.
    enum libraryFinder {
        static let entry = "Find in your library"
        static let title = "Find in Library"
        static let done = "Done"
        static let openSettings = "Open Settings"
        static let noAccessTitle = "No Access to Photos"
        static let noAccess = "Allow Family Record to read your photo library in Settings to look through it for photos to add."
        static let limited = "Family Record can see only the photos you've allowed. To look through your whole library, allow Full Access in Settings."
        static let onDevice = "Your library is looked through on this iPhone. Only the photos you add are uploaded."
        static let nothingInRange = "No Ages to Look Through"
        static let noneYet = "None yet"
        static let reading = "Reading your library…"
        static let nothingFound = "Nothing New to Suggest"
        static let nothingFoundDetail = "No photos with people in them from this age that aren't already in Family Record."
        static let galleryEntry = "Find in Library"
        static let coverageTitle = "Photos at each age"
        static let coverageFooter = "Each square is an age, from birth to 18. Tap one to look through your library for it. Outlined ages are older than your library."
        static let othersTitle = "Everyone else"
        static let nobody = "Add a birthday to someone to look for photos of them."
        static let legendNone = "None"

        static func inLibrary(_ n: Int) -> String { n == 1 ? "1 in library" : "\(n) in library" }
        static func gaps(_ n: Int) -> String { n == 1 ? "1 age with none" : "\(n) ages with none" }
        static func cellLabel(name: String, age: String, count: Int) -> String { "\(name), \(age): \(inApp(count))" }

        static func chooseAge(_ name: String) -> String { "\(name) at each age" }
        static func inApp(_ n: Int) -> String { n == 1 ? "1 photo" : "\(n) photos" }
        static func libraryStarts(_ month: String) -> String { "Your library starts in \(month), so earlier ages aren't shown." }
        static func add(_ n: Int) -> String { n == 0 ? "Add" : "Add \(n)" }
        static func looking(photos: Int, moments: Int) -> String { "Looking through \(photos) photos from \(moments) moments…" }
        static func summary(candidates: Int, moments: Int) -> String {
            "The best photo with people from \(candidates) of \(moments) moments. Tap a photo to select it, or tap the stack count to see the other shots."
        }
        static func alreadyAdded(_ n: Int) -> String { n == 1 ? "1 photo already in Family Record or skipped." : "\(n) photos already in Family Record or skipped." }
        static let searchIn = "Search in Album"
        static let selectPhoto = "Select Photo"
        static let deselectPhoto = "Deselect Photo"
        static let wholeLibrary = "All Photos"
        static let nothingInAlbum = "This album has no new photos from this age."
        static let albumSummary = "Tap a photo to select it, or tap the stack count to see the other shots."

        static func browseGroup(_ n: Int) -> String { "Browse \(n) photos in this group" }
        static func dontSuggest(_ name: String) -> String { "Don't Suggest for \(name)" }
        static func range(from: Date, to: Date) -> String {
            let style = Date.FormatStyle.dateTime.month(.abbreviated).year()
            // `to` is exclusive; the last day in the window is the one before it.
            return "\(from.displayDay().formatted(style)) – \(to.addingTimeInterval(-1).displayDay().formatted(style))"
        }
    }

    /// Video wording shared with the web's `VideoPlayer`, `VideoBadge` and `videoFiles.ts`.
    enum video {
        static let badge = "Video"
        static func badgeLabel(_ duration: String) -> String { "Video, \(duration)" }
        static let deleteTitle = "Delete Video"
        static let deleteMessage = "This video will be permanently deleted."
        /// Says how many clips go with it, as the web's `videoDeleteWarning` does.
        static func deleteWarning(clipCount: Int) -> String {
            clipCount > 0 ? "\(deleteMessage) Its \(ClipTimes.countText(clipCount)) will be deleted too." : deleteMessage
        }
        static let delete = "Delete Video"
        static let notUploaded = "The original can be shared once this video has uploaded."
        static let noOriginal = "The original of this video isn't kept, so there is nothing to download."
        static let offline = "You're offline. The original video downloads from the server."
        static let shareFailed = "Couldn't Share Video"
        static let saveFailed = "Couldn't Save Video"
        static let processingTitle = "Still processing"
        static let processingBody = "This video is being prepared for playback. A long video can take a few minutes; this page will update when it's ready."
        static let failedTitle = "This video can't be played"
        static let failedFallback = "It couldn't be prepared for playback."
        static let unsupportedTitle = "This video can't be played here"
        static let unsupportedBody = "It was recorded in a format this device doesn't support. Share or save the original from the menu above to watch it another way."
        static let stoppedTitle = "Playback stopped"
        static let stoppedBody = "The connection to the video was lost."
        static let unavailableTitle = "Couldn't load this video"
        static let unavailableBody = "Check your connection and try again."
        static let offlineTitle = "You're offline"
        static let offlineBody = "Videos play from the server. This one will play once you're back online."
        static let tryAgain = "Try again"
        static let unreadable = "That video couldn't be read. If it's stored in iCloud, open it in Photos first and try again."
        static let needsConnection = "Videos upload only while you're online, and the connection dropped. Try again once you're connected."
        static let unsupported = "Videos can't be added here right now."
        static let transcript = "Transcript"
        static let transcriptAutomatic = "Automatic — may contain mistakes"
        static let transcriptPending = "A transcript will appear here once the video has been listened to."
        static func transcriptLine(_ time: String) -> String { "Play from \(time)" }
        static let captions = "Captions"
        static let captionsOn = "Show captions"
        static let captionsOff = "Hide captions"
    }

    /// Clip wording shared with the web's `video-clips.tsx` and `VideoPlayer`.
    enum clips {
        static let heading = "Clips"
        static let watchFullVideo = "Watch full video"
        static let play = "Play"
        static let pause = "Pause"
        static let position = "Clip position"
        static let copyLink = "Copy link"
        static let linkCopied = "Link copied"
        static let notFound = "Clip Not Found"
        static let notFoundBody = "Clip not found or access denied"
        static func addedBy(_ name: String) -> String { "Added by \(name)" }
        static func copyLinkTo(_ label: String) -> String { "Copy link to \(label)" }
        static func time(_ at: String, of length: String) -> String { "\(at) / \(length)" }
        static let create = "Create clip"
        static let lastSeconds = "Clip last 10 seconds"
        static let newClip = "New clip"
        static let editClip = "Edit clip"
        static let deleteClip = "Delete clip"
        static let edit = "Edit"
        static let delete = "Delete"
        static func manage(_ label: String) -> String { "Edit or delete \(label)" }
        static func deleteConfirm(_ label: String) -> String { "Delete the clip \(label)? The video stays." }
        static let unplayable = "Unplayable"
        static let clipStart = "Clip start"
        static let clipEnd = "Clip end"
        static func edgeName(_ edge: ClipEdge) -> String { edge == .start ? "Start" : "End" }
        static func nudge(_ edge: ClipEdge, later: Bool) -> String { "\(edgeName(edge)) 0.1 seconds \(later ? "later" : "earlier")" }
        static let nudgeEarlier = "−0.1 s"
        static let nudgeLater = "+0.1 s"
        static func setAtPlayhead(_ edge: ClipEdge) -> String { "Set \(edge == .start ? "start" : "end") at playhead" }
        static func startReadout(_ time: String) -> String { "Start \(time)" }
        static func endReadout(_ time: String) -> String { "End \(time)" }
        static func lengthReadout(_ time: String) -> String { "Length \(time)" }
        static let loopPreview = "Loop preview"
        static let posterFrame = "Poster frame"
        static func posterReadout(_ time: String) -> String { "Poster \(time)" }
        static let setPosterAtPlayhead = "Set poster at playhead"
        static let title = "Title"
        static let titlePrompt = "Optional"
        static let people = "People in this clip"
        static let cast = "Cast"
        static let restOfFamily = "Rest of the family"
        static func peopleInClip(_ names: String) -> String { "In this clip: \(names)" }
        static let save = "Save clip"
        static let saving = "Saving…"
        static let cancel = "Cancel"
        static let tryAgain = "Try again"
        static let reload = "Reload clips"
        static let needsConnection = "Saving a clip needs a connection."
        static let saveFailed = "The clip couldn't be saved."
        static let deleteFailed = "The clip couldn't be deleted."
        static let reloadFailed = "The clips couldn't be reloaded."
    }

    /// Similar-photo groups and place filters on `family-photos.tsx`.
    enum photoBrowse {
        static let similarHeading = "Similar photos"
        static let showSimilar = "Show similar photos separately"
        static let similarHelp = "Similar shots are grouped by default. Tap a photo’s similar badge to browse the group. Search always shows individual matches."
        static let similarCaption = "Similar photos taken around the same time"
        static let placeHeading = "Place"
        static let anyPlace = "Any place"
        static let noPlaces = "No photo places yet."
        static let placesOffline = "Places need a connection."
        static let placeOffline = "You're offline, and the photos at this place haven't been loaded on this device yet."
        static let placeFailed = "Couldn't load the photos at this place."
        static let clearPlace = "Clear Place"
        static let notSyncedPhoto = "Photo not on this device yet"
        static let notSyncedNote = "This photo hasn't synced to this device yet, so only the photo itself is shown."

        static func similarTitle(_ n: Int) -> String { "\(n) similar photos" }
        static func similarBadge(_ n: Int) -> String { "\(n) similar \(n == 1 ? "photo" : "photos")" }
        static func notSyncedHeading(_ n: Int) -> String {
            "\(n) more \(n == 1 ? "photo" : "photos") from this place, not on this device yet"
        }
    }

    /// The web's search box on `family-photos.tsx`.
    enum photoSearch {
        static let prompt = "Search names, places, moments…"
        static let offlinePrompt = "Title or description"
        static let offlineNote = "Offline, so only titles and descriptions on this device were searched."
        static let textOnlyNote = "Image search is unavailable right now, so only titles and descriptions were searched."
        static let searching = "Searching…"
        static let failed = "Search didn't go through, so only titles and descriptions on this device were searched."
        static let clear = "Clear search"
        static let more = "Show more"

        static func bestMatches(_ query: String, with names: String) -> String {
            let base = "Best matches for \u{201C}\(query)\u{201D}"
            return names.isEmpty ? base : "\(base) with \(names)"
        }
    }

    /// The web's `copy.search`: global search, from the magnifying glass on every tab.
    enum search {
        /// VoiceOver for a video found by what is said in it.
        static func saidInVideo(_ line: String) -> String { "Video where someone says “\(line)”" }
        static let title = "Search"
        static let label = "Search everything"
        static let placeholder = "Search people, moments, photos…"
        static func remove(_ label: String) -> String { "Remove \(label)" }
        static let understood = "Searching for"

        enum groups {
            static let people = "People"
            static let moments = "Moments"
            static let photos = "Photos"
            static let tags = "Tags"
            static let places = "Places"
            static let activities = "Activities"
            static let books = "Books"
        }

        enum quick {
            static let moments = "Moments"
            static let photos = "Photos"
            static let growth = "Growth"
        }

        static let seeAllPhotos = "See all photos"
        static func showAllMoments(_ n: Int) -> String { "Show all \(n) moments" }
        static let tagPhotos = "Photos with this tag"
        static let family = "Family"
        static let recent = "Recent searches"
        static let clearRecent = "Clear"
        static func nothing(_ query: String) -> String { "Nothing matched \u{201C}\(query)\u{201D}." }
        static func tryWithout(_ label: String) -> String { "Try without \(label)" }
        static let textOnly = "Matching words only. Searching by meaning is unavailable right now."
        static let searching = "Searching…"
        static let failed = "Search failed. Try again."
        static let offline = "Offline: searching what's on this phone"
        /// Above the phone's own results when the server couldn't be reached.
        static let failedLocal = "Search failed, so this is what's on this phone."
        static func by(_ names: [String]) -> String { names.joined(separator: ", ") }

        /// Chip labels for categories that read better plural (`CATEGORY_CHIPS`).
        static let categoryChips: [String: String] = [
            "quote": "Quotes",
            "artwork": "Artwork",
            "interview": "Interview answers",
        ]
    }

    /// The web's `suggestions.tsx` and the suggested-tag chips on `view-photo.tsx`.
    enum tagSuggestions {
        static let title = "Suggested Tags"
        static let subtitle = "Tags the app thinks fit your photos. Nothing is tagged until you say so, and anything you turn down won't be suggested again."
        static let onPhotoTitle = "Suggested tags"
        static let hint = "Tap a photo to leave it out."
        static let notThis = "Not this"
        static let emptyEnabled = "No suggestions right now. New photos are checked after they upload. You can teach the app your own tags by describing them on the tags page."
        static let emptyDisabled = "Photo analysis isn't running on this server, so there's nothing to suggest."
        static let offline = "Suggestions need a connection."
        static let acceptFailed = "Couldn't Add Tag"
        static let rejectFailed = "Couldn't Dismiss Suggestion"
        static let loadFailed = "Failed to reload suggestions"

        static func addTag(_ label: String) -> String {
            "Add tag \u{201C}\(label)\u{201D}"
        }

        static func suggestedLabel(_ label: String) -> String {
            "Suggested tag \(label)"
        }

        static func tagPhotos(_ count: Int) -> String {
            "Tag \(count) photo\(count == 1 ? "" : "s")"
        }

        /// "Not these" while every shown photo is included, "Not the selected" once some are left out.
        static func reject(all: Bool) -> String {
            all ? "Not these" : "Not the selected"
        }

        static func tagged(_ count: Int, label: String) -> String {
            "Tagged \(count) photo\(count == 1 ? "" : "s") \u{201C}\(label)\u{201D}."
        }

        static func more(_ count: Int) -> String {
            "\(count) more after these."
        }
    }

    enum milestoneDetail {
        static let back = "Back"
        static let edit = "Edit"
        static let delete = "Delete"
        static let notFound = "That moment could not be found."

        static func confirmDelete(_ text: String) -> String {
            "Delete this moment: \"\(text)\"?"
        }

        static func atAge(_ age: String) -> String {
            "at \(age)"
        }

        static let matchesTitle = "The same moment in the family"

        /// "Clara at 14 mo" — first name only, as the web writes it, and no age when it isn't known.
        static func match(name: String, age: String) -> String {
            age.isEmpty ? name.firstName : "\(name.firstName) \(atAge(age))"
        }
    }

    enum person {
        static let futureBirthday = "That birthday is in the future. For an expected baby, turn on \"Baby isn't born yet\"."
        enum tabs {
            static let story = "Story"
            static let quotes = "Quotes"
            static let artwork = "Artwork"
            static let interviews = "Interviews"
            static let photos = "Photos"
            static let growth = "Growth"
            static let activities = "Activities"
        }

        static let noPhotos = "No photos yet."
        static let contextLabel = "Context"
        static let openInPhotos = "Open in Photos →"
        static let growingUp = "Growing up"
        static let seeGrowingUp = "See the full timeline →"
        static let highlights = "Highlights"
        static let fromInterview = "From the interview"
        static let allInterviews = "All interviews →"

        static func theySaid(_ name: String) -> String {
            "\(name) said"
        }

        static func allQuotes(_ n: Int) -> String {
            n == 1 ? "The quote →" : "All \(n) quotes →"
        }

        static func artworkCount(_ n: Int) -> String {
            n == 1 ? "1 piece →" : "All \(n) pieces →"
        }

        static func photoCount(_ n: Int) -> String {
            n == 1 ? "1 photo" : "\(n) photos"
        }

        static func momentCount(_ n: Int) -> String {
            n == 1 ? "1 moment" : "\(n) moments"
        }

        static let measuredThen = "Measured"

        static func othersAtAge(_ age: Int) -> String {
            age == 0 ? "Family in their first year" : "Family at \(age)"
        }
        static let oftenWith = "Often photographed with"
        static let useAsProfilePhoto = "Use as Profile Photo"
        static let metric = "Measurement"
        static let showSiblings = "Show siblings"
        static let measure = "Measure"
        static let addMeasurement = "Add a past measurement"
        static let noMeasurements = "No measurements of this kind yet."

        static func born(_ date: String) -> String {
            "born \(date)"
        }

        static func measured(_ ago: String) -> String {
            "Measured \(ago)"
        }

        static func siblingThen(name: String, value: String) -> String {
            "\(name) was \(value) at this age"
        }

        static func entries(_ n: Int) -> String {
            n == 1 ? "1 entry" : "\(n) entries"
        }

        static func next(_ event: String) -> String {
            "next: \(event)"
        }

        static func nothingYet(_ name: String) -> String {
            "Nothing recorded for \(name) yet. Use + to add something."
        }

        static func noQuotes(_ name: String) -> String {
            "No quotes from \(name) yet."
        }

        static func noArtwork(_ name: String) -> String {
            "No artwork from \(name) yet."
        }
    }

    enum history {
        static let people = "People"
        static let more = "More"
        static let show = "Show"
        static let tags = "Tags"
        static let manageTags = "Manage tags →"
        static let clear = "Clear"
        static let search = "Search moments"
        static let searchPlaceholder = "Search moments"
        static let years = "Jump to year"
        static let empty = "Nothing recorded yet. Use + to add the first thing."
        static let noMatches = "Nothing matches these filters."

        static func loadYear(_ year: Int) -> String {
            "Load \(year)"
        }

        static func resultsFor(_ query: String, _ n: Int) -> String {
            "\(n == 1 ? "1 moment" : "\(n) moments") matching \"\(query)\""
        }

        enum types {
            static let milestones = "Moments"
            static let measurements = "Measurements"
            static let photos = "Photos"
            static let activities = "Activities"
            static let birthdays = "Birthdays"
        }
    }

    enum ageChart {
        static let zoomHint = "Drag across the chart to zoom"
        static let resetZoom = "Reset zoom"
    }

    enum growthPage {
        static let title = "Growth"
        static let people = "People"
        static let metric = "Measurement"
        static let bands = "Percentile bands"
        static let bandsOff = "Off"
        static let girls = "Girls"
        static let boys = "Boys"
        static let measure = "Measure"
        static let empty = "Pick people with measurements to see them here."
        static let noData = "No measurements yet."
    }

    /// `copy.interview`. The paste importer's words are left out: importing stays on the web.
    enum interview {
        static let title = "Annual interview"
        static let editAnswer = "Edit answer"
        static let answerDateHint = "The date follows the interview. Change it from the interview page."

        static func answerOf(_ title: String) -> String { "Part of \(title) →" }
        static let previousAnswer = "← Previous answer"
        static let nextAnswer = "Next answer →"

        enum questions {
            static let title = "Interview questions"
            static let intro = "The questions you ask at each interview. Rewording one keeps its answers from earlier years lined up."
            static let save = "Save changes"
            static let saving = "Saving…"
            static let saved = "All changes saved"
            static let unsaved = "Unsaved changes"
            static let addQuestion = "Add a question"
            static let addQuestionPlaceholder = "What's your favorite…?"
            static let addSection = "Add a section"
            static let sectionPlaceholder = "Section name"
            static func renameSection(_ name: String) -> String { "Rename section \(name)" }
            static let questionText = "Question"
            static let ages = "Ages"
            static let minAge = "Youngest age"
            static let maxAge = "Oldest age"
            static let anyAge = "any age"
            static func ageRange(min: Int, max: Int) -> String {
                if min > 0 && max > 0 { return "ages \(min)–\(max)" }
                if min > 0 { return "ages \(min)+" }
                if max > 0 { return "up to age \(max)" }
                return "any age"
            }
            static let moveUp = "Move up"
            static let moveDown = "Move down"
            static let moveTo = "Move to section"
            static let retire = "Retire"
            static let restore = "Restore"
            static let delete = "Delete"
            static let mergeInto = "Merge into…"
            static let mergeHint = "Save your changes before merging."
            static func confirmMerge(from: String, into: String) -> String {
                "Move every answer to \"\(from)\" onto \"\(into)\" and retire \"\(from)\"? Answers keep the wording they were asked with."
            }
            static func retired(_ n: Int) -> String { "Retired questions (\(n))" }
            static let retiredHint = "Retired questions aren't offered for new interviews. Their answers stay."
            static func asked(_ n: Int) -> String { n == 0 ? "never asked" : n == 1 ? "asked once" : "asked \(n) times" }
            static func suggested(_ n: Int) -> String { n == 1 ? "1 new suggested question" : "\(n) new suggested questions" }
            static let add = "Add"
            static let addAll = "Add all"
            static let reset = "Reset to defaults"
            static let confirmReset = "Restore every retired built-in question and add any that are missing? Your own questions stay."
            static let placeholders = "Use {name} and {age} to fill in the child's name and age."
            static let emptySection = "No questions in this section yet."
            static let edit = "Edit"
            static let cadence = "Suggest an interview"
            static let cadenceHint = "Home shows a reminder for each child at this time of year."
            static func cadenceOption(_ kind: String) -> String {
                switch kind {
                case "school-start": return "When school starts"
                case "new-year": return "At New Year"
                case "off": return "Don't suggest"
                default: return "Around each birthday"
                }
            }
            static let schoolMonth = "School starts in"
        }

        enum setup {
            static func title(_ name: String) -> String { "Interview \(name)" }
            static func inProgress(_ name: String, answered: Int, total: Int) -> String {
                "\(name) has an interview in progress (\(answered) of \(total) answered)."
            }
            static let `continue` = "Continue it"
            static let date = "Date"
            static func age(_ name: String, _ age: Int) -> String { "\(name) is \(age) on this day" }
            static let showPrevious = "Show earlier answers while asking"
            static func questions(_ n: Int) -> String { n == 1 ? "1 question" : "\(n) questions" }
            static let editList = "Edit the question list"
            static let all = "All"
            static let none = "None"
            static let outsideAges = "outside the usual ages"
            static let justThisTime = "Just for this time"
            static let addOneOff = "Add a question just for this time"
            static let add = "Add"
            static let remove = "Remove"
            static let cancel = "Cancel"
            static func start(_ n: Int) -> String { "Start · \(n) \(n == 1 ? "question" : "questions")" }
            static let starting = "Starting…"
            static func hasDied(_ name: String) -> String { "You can still add interviews \(name) gave in the past." }
        }

        enum ask {
            static func progress(_ i: Int, _ n: Int) -> String { "\(i) of \(n)" }
            static let done = "Done"
            static let allQuestions = "All questions"
            static let answerPlaceholder = "Their answer"
            static let wasSkipped = "Skipped"
            static func atAge(_ age: Int) -> String { "Age \(age)" }
            static let back = "Back"
            static let skip = "Skip"
            static let next = "Next"
            static let retrying = "Not saved yet. Retrying…"
            static let addFollowUp = "+ Add a follow-up question"
            static let followUpText = "Follow-up question"
            static let justOnce = "Just this once"
            static let keepIt = "Keep it for next year"
            static let addQuestion = "Add question"
            static let cancel = "Cancel"
            static let takePortrait = "Take a portrait"
            static let retakePortrait = "Retake the portrait"
            static let uploading = "Uploading…"
            static let showPrevious = "Show earlier answers"
            static let statusAnswered = "answered"
            static let statusSkipped = "skipped"
            static let statusPending = "not asked yet"
            static func allDone(_ name: String) -> String { "That's everything for \(name)" }
            static func answeredCount(_ n: Int, _ total: Int) -> String { "\(n) of \(total) questions answered." }
            static func pendingIntro(_ n: Int) -> String {
                n == 1 ? "1 question hasn't been asked yet:" : "\(n) questions haven't been asked yet:"
            }
            static let askNow = "Ask now"
            static let leaveBlank = "Anything you don't ask stays blank."
            static let finish = "Finish interview"
            static let finishing = "Finishing…"
            static let unsavedOnFinish = "Some answers haven't saved yet. Check your connection and try again."
        }

        enum view {
            static func portraitOf(_ name: String) -> String { "Portrait of \(name)" }
            static func age(_ age: Int) -> String { "age \(age)" }
            static let inProgress = "in progress"
            static let `continue` = "Continue the interview"
            static let skipped = "skipped"
            static let notAsked = "not asked"
            static let delete = "Delete interview"
            static let confirmDelete = "Delete this interview and all of its answers? This can't be undone."
            static let deleteFailed = "The interview could not be deleted."
            static let whatChanged = "What changed since last time"
            static let editAnswers = "Edit answers"
            static let notePlaceholder = "Add a note, like how it was said"
            static let doneEditing = "Done"
            static let editDetails = "Edit details"
            static let title = "Title"
            static let titlePlaceholder = "7th birthday interview"
            static let date = "Date"
            static let notes = "Notes"
            static let notesPlaceholder = "At the kitchen table, very silly mood"
            static let portrait = "Portrait"
            static let changePortrait = "Change portrait"
            static let addPortrait = "Add a portrait"
            static let removePortrait = "Remove portrait"
            static let save = "Save"
            static let saving = "Saving…"
            static let cancel = "Cancel"
            static let saveFailed = "That could not be saved. Please try again."
            static let answerSaved = "Saved"
            static let reopen = "Reopen to keep asking"
        }

        enum tab {
            static func empty(_ name: String) -> String { "\(name) hasn't had an interview yet." }
            static let startFirst = "Start the first interview"
            static let start = "New interview"
            static let typeIn = "Type in a past one"
            static let `continue` = "Continue interview"
            static let inProgress = "in progress"
            static let years = "Years"
            static let questions = "Questions"
            static let question = "Question"
            static let skipped = "skipped"
            static let legendChanged = "New answer"
            static let legendSame = "faded answers are the same as the year before"
            static let filter = "Find a question or answer"
            static let sortLabel = "Sort"
            static let sortList = "List order"
            static let sortConsistent = "Most consistent"
            static let sortChanged = "Most changed"
            static let noMatches = "Nothing matches."
        }

        enum family {
            static let title = "Interviews"
            static let intro = "Ask the same questions every year and watch the answers change."
            static let editQuestions = "Edit questions"
            static let typeIn = "Type in a past one"
            static let start = "Start"
            static func `continue`(_ answered: Int, _ total: Int) -> String { "Continue · \(answered) of \(total)" }
            static let due = "Due soon"
            static let view = "See answers"
            static let never = "No interviews yet"
            static func last(age: Int?, date: String, count: Int) -> String {
                "Last \(age.map { "at \($0)," } ?? "on") \(date)\(count > 1 ? " · \(count) interviews" : "")"
            }
            static let others = "Everyone else"
            static let empty = "Add family members to interview them."
        }

        enum past {
            static func title(_ name: String) -> String { "Type in a past interview for \(name)" }
            static let intro = "Fill in whatever was asked. Leave the rest blank."
            static let when = "When was it?"
            static let retired = "retired"
            static func showRetired(_ n: Int) -> String { "Show retired questions (\(n))" }
            static let notOnList = "Questions that aren't on your list"
            static let question = "Question"
            static let answer = "Answer"
            static let addToList = "Add to my list"
            static let addQuestion = "+ Add a question"
            static let titleAndNotes = "Title and notes"
            static func save(_ n: Int) -> String { n == 1 ? "Save 1 answer" : "Save \(n) answers" }
            static let saving = "Saving…"
            static let saveFailed = "The interview could not be saved."
        }

        enum card {
            static let title = "Annual interview"
            static func whose(_ name: String) -> String { "\(name)'s annual interview" }
            static func age(_ age: Int) -> String { "age \(age)" }
            static let inProgress = "in progress"
            static func answers(_ n: Int) -> String { n == 1 ? "1 answer" : "\(n) answers" }
            static func someAnswers(_ n: Int, _ total: Int) -> String { "\(n) of \(total) answers" }
        }

        enum compare {
            static let title = "Compare at the same age"
            static let intro = "One question, everyone's answers, lined up by how old they were."
            static let question = "Question"
            static let who = "Who to compare"
            static func atAge(_ age: Int) -> String { "At \(age)" }
            static let noAge = "Age not known"
            static let allSame = "Everyone said the same thing."
            static let noAnswers = "Nobody has answered this one yet."
            static let empty = "There are no interview answers to compare yet."
            static let link = "Compare at the same age"
        }
    }
}

// swiftlint:enable type_name
