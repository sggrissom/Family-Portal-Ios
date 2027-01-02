import Foundation

/// Wire names for the backend's vbeam procs, called as `POST rpc/{rawValue}`.
/// vbeam dispatches on the Go function name it registered, so a typo compiles cleanly and fails only at runtime. Collecting the names here makes them auditable in one pass, and `RPCMethodTests` pins the strings.
nonisolated enum RPCMethod: String, Sendable, CaseIterable {

    // MARK: - Account & family (backend/users.go, backend/password_reset.go)

    case createAccount = "CreateAccount"
    case requestPasswordReset = "RequestPasswordReset"
    /// Public: the adults without an account in the family an invite code names (backend/invite_claims.go), so sign-up can link to one instead of adding a duplicate.
    case getInviteClaims = "GetInviteClaims"
    case getFamilyInfo = "GetFamilyInfo"
    case joinFamily = "JoinFamily"

    // MARK: - Membership (backend/membership_procs.go)

    case listFamilyMembers = "ListFamilyMembers"
    case leaveFamily = "LeaveFamily"
    case removeFamilyMember = "RemoveFamilyMember"
    case rotateInviteCode = "RotateInviteCode"

    // MARK: - Immediate and extended family (backend/family_groups.go)
    // Online only and never queued.

    case listHouseholdPeople = "ListHouseholdPeople"
    case setPeopleExtended = "SetPeopleExtended"

    // MARK: - Family links (backend/family_link_procs.go)
    // Online only and never queued: accepting one is a permission change.

    case listFamilyLinks = "ListFamilyLinks"
    case acceptFamilyLink = "AcceptFamilyLink"
    case revokeFamilyLink = "RevokeFamilyLink"

    // MARK: - People (backend/person.go)

    case addPerson = "AddPerson"
    case updatePerson = "UpdatePerson"
    case getPerson = "GetPerson"
    case setProfilePhoto = "SetProfilePhoto"
    case getFamilyTimeline = "GetFamilyTimeline"

    // MARK: - Relationships (backend/relation.go)

    case getPersonRelations = "GetPersonRelations"
    case getRelationLabels = "GetRelationLabels"
    case addRelation = "AddRelation"
    case removeRelation = "RemoveRelation"

    // MARK: - Growth data (backend/growth.go)

    case addGrowthData = "AddGrowthData"
    /// A height and a weight on one day, saved both or neither.
    case addCheckup = "AddCheckup"
    case updateGrowthData = "UpdateGrowthData"
    case deleteGrowthData = "DeleteGrowthData"

    // MARK: - Milestones (backend/milestone.go)

    case addMilestone = "AddMilestone"
    case updateMilestone = "UpdateMilestone"
    case deleteMilestone = "DeleteMilestone"

    // MARK: - Milestone analysis (backend/milestone_analysis.go)
    // Online reads, never queued. Each comes back empty where the vision daemon isn't running.

    case suggestMilestoneCategory = "SuggestMilestoneCategory"
    case suggestMilestonePhotos = "SuggestMilestonePhotos"
    case getMilestoneMatches = "GetMilestoneMatches"

    // MARK: - Person photo insights (backend/person_photo_insights.go)
    // Face data, not the vision daemon, so this one answers in production too. Online read, never queued.

    case getPersonPhotoInsights = "GetPersonPhotoInsights"

    // MARK: - Photos (backend/photos.go)

    case listFamilyPhotos = "ListFamilyPhotos"
    /// Photo counts per place, for the gallery's place filter (backend/places.go).
    case listPhotoPlaces = "ListPhotoPlaces"
    /// Fetched by the photo page only, for the place and tag suggestions the mirrored list doesn't carry.
    case getPhoto = "GetPhoto"
    case updatePhoto = "UpdatePhoto"
    case deletePhoto = "DeletePhoto"
    case addPeopleToPhoto = "AddPeopleToPhoto"

    /// The one registration that does not match its own DTO names: the plain identifier is taken by a transaction helper, so the proc is `RemovePersonFromPhotoProc`.
    case removePersonFromPhoto = "RemovePersonFromPhotoProc"

    // MARK: - Tags (backend/tags.go)

    case listTags = "ListTags"
    case createTag = "CreateTag"
    case updateTag = "UpdateTag"
    case deleteTag = "DeleteTag"

    case updatePhotoTags = "UpdatePhotoTags"
    case updateMilestoneTags = "UpdateMilestoneTags"

    // MARK: - Tag suggestions (backend/tag_suggestions.go)
    // Online only and never queued, like membership changes: the server owns the outcome (accepting a catalog label can create a family tag).

    case getTagSuggestions = "GetTagSuggestions"
    case acceptTagSuggestions = "AcceptTagSuggestions"
    case rejectTagSuggestions = "RejectTagSuggestions"

    // MARK: - Chat (backend/chat.go)

    case sendMessage = "SendMessage"
    case getChatMessages = "GetChatMessages"
    case deleteMessage = "DeleteMessage"

    // MARK: - Push notifications (backend/push_notifications.go)

    case registerPushDevice = "RegisterPushDevice"
    case unregisterPushDevice = "UnregisterPushDevice"

    // MARK: - Activities: structure (backend/activity_procs.go)
    // Every activities proc is registered under its own Go function name, with no `…Proc` suffix anywhere, so the `RemovePersonFromPhotoProc` trap does not recur here.

    case listActivities = "ListActivities"
    case createActivity = "CreateActivity"
    case updateActivity = "UpdateActivity"
    case deleteActivity = "DeleteActivity"

    case listSeasons = "ListSeasons"
    case createSeason = "CreateSeason"
    case updateSeason = "UpdateSeason"
    case deleteSeason = "DeleteSeason"

    case createEvent = "CreateEvent"
    case updateEvent = "UpdateEvent"
    case deleteEvent = "DeleteEvent"

    case createEntry = "CreateEntry"
    case updateEntry = "UpdateEntry"
    case deleteEntry = "DeleteEntry"
    case setEntryRoster = "SetEntryRoster"

    // MARK: - Activities: appearances and results (backend/activity_results.go)

    case createAppearance = "CreateAppearance"
    case updateAppearance = "UpdateAppearance"
    case deleteAppearance = "DeleteAppearance"
    case setAppearanceResults = "SetAppearanceResults"
    /// A whole performance — the appearance, its results sheet and its photos — in one transaction; nothing is written if any part is refused.
    case saveAppearance = "SaveAppearance"
    /// Queued, offline-safe writes (backend/activity_mutations.go): deduplicated by mutation id, refused with a "conflict" outcome when the performance changed since the revision they name. Send only to a server whose `GetActivitySyncSupport` reports the version this build speaks.
    case getActivitySyncSupport = "GetActivitySyncSupport"
    case syncSaveAppearance = "SyncSaveAppearance"
    case syncDeleteAppearance = "SyncDeleteAppearance"

    // MARK: - Activities: aggregate reads (backend/activity_views.go)

    case getSeasonOverview = "GetSeasonOverview"
    case getEventDetail = "GetEventDetail"
    case getEntryHistory = "GetEntryHistory"
    case getPersonSeason = "GetPersonSeason"
    case listActivityVocabulary = "ListActivityVocabulary"
    /// The activities page in one call: the family's programs and every season with its events (and how many performances each has) and entries.
    case getActivitiesHome = "GetActivitiesHome"

    // MARK: - Activities: photos (backend/activity_photos.go)

    case setAppearancePhotos = "SetAppearancePhotos"
    case setEventPhotos = "SetEventPhotos"
    case getEventHighlights = "GetEventHighlights"
    case setHighlights = "SetHighlights"

    // MARK: - Activities: recap links (backend/recap_links.go)

    /// An account-free page holding one approved recap. Online only; the response's URL is the only copy of the link.
    case createRecapLink = "CreateRecapLink"
    case listRecapLinks = "ListRecapLinks"
    case revokeRecapLink = "RevokeRecapLink"

    // MARK: - Family page (backend/family_page.go)

    /// The one public page a family can publish at /f/<slug>. Online only; publishing needs admin access.
    case getFamilyPageSettings = "GetFamilyPageSettings"
    case publishFamilyPage = "PublishFamilyPage"
    case unpublishFamilyPage = "UnpublishFamilyPage"

    // MARK: - Overviews (backend/dashboard.go, backend/same_age.go)
    // Read-only aggregates. Cached like the activity reads, never queued.

    case getDashboard = "GetDashboard"
    case listOpenEvents = "ListOpenEvents"
    case getSameAge = "GetSameAge"
    case getMemories = "GetMemories"

    // MARK: - Books (backend/book.go)
    // Reads are cached like the overviews; writes are online only. `GetBook` returns the records the book draws on with it, filtered to what the viewer may see.

    case listBooks = "ListBooks"
    case getBook = "GetBook"
    case getBookSources = "GetBookSources"
    case createBook = "CreateBook"
    case updateBook = "UpdateBook"
    case deleteBook = "DeleteBook"

    // MARK: - Faces (backend/faces.go)
    // Online only and never queued: naming a face makes the server re-match the family.

    case getFaceReview = "GetFaceReview"
    case getFaceReviewCount = "GetFaceReviewCount"
    case assignFaces = "AssignFaces"
    case rejectFaces = "RejectFaces"
    case dismissFaces = "DismissFaces"

    // MARK: - Notification preferences (backend/notification_preferences.go)
    // Account settings, not device ones: online only and never queued, since a change means nothing until the server holds it.

    case getNotificationPreferences = "GetNotificationPreferences"
    case updateNotificationPreferences = "UpdateNotificationPreferences"

    // MARK: - Annual interview (backend/interview*.go)
    // Reads are cached like books; writes are online only and never queued. Answers are moments, but only these procs create them.

    case getInterviewSetup = "GetInterviewSetup"
    case startInterview = "StartInterview"
    case getInterview = "GetInterview"
    case saveInterviewAnswer = "SaveInterviewAnswer"
    case addInterviewQuestion = "AddInterviewQuestion"
    case updateInterview = "UpdateInterview"
    case deleteInterview = "DeleteInterview"
    case getPersonInterviews = "GetPersonInterviews"
    case getFamilyInterviews = "GetFamilyInterviews"
    case compareInterviewAnswers = "CompareInterviewAnswers"
    case saveHistoricalInterview = "SaveHistoricalInterview"
    case getInterviewQuestions = "GetInterviewQuestions"
    case saveInterviewQuestions = "SaveInterviewQuestions"
    case mergeInterviewQuestions = "MergeInterviewQuestions"
    case setInterviewAnswerNote = "SetInterviewAnswerNote"
    case setInterviewCadence = "SetInterviewCadence"

    // MARK: - Global search (backend/search.go)
    // An online read, never cached or queued. Offline, the search screen searches the SwiftData mirror instead.

    case search = "Search"

    // MARK: - Video (backend/video_uploads.go, backend/video_playback.go, backend/video_transcripts.go)
    // Online only and never queued: an upload reserves quota and is handed a URL that expires, and a playback link is minted per viewing.

    case getVideoSupport = "GetVideoSupport"
    case beginVideoUpload = "BeginVideoUpload"
    case completeVideoUpload = "CompleteVideoUpload"
    case cancelVideoUpload = "CancelVideoUpload"
    case getVideoPlayback = "GetVideoPlayback"
    /// Read only: fixing or removing a transcript stays on the web.
    case getVideoTranscript = "GetVideoTranscript"

    // MARK: - Video clips (backend/video_clips.go)
    // Online only and never queued.

    case listVideoClips = "ListVideoClips"
    case createVideoClip = "CreateVideoClip"
    case updateVideoClip = "UpdateVideoClip"
    case deleteVideoClip = "DeleteVideoClip"
}
