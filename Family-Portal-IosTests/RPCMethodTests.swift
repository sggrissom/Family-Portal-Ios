import Foundation
import Testing
@testable import Family_Portal_Ios

@Suite("RPC method names")
struct RPCMethodTests {

    @Test("Account and family proc names match the backend")
    func accountProcNames() {
        #expect(RPCMethod.createAccount.rawValue == "CreateAccount")
        #expect(RPCMethod.requestPasswordReset.rawValue == "RequestPasswordReset")
        #expect(RPCMethod.getInviteClaims.rawValue == "GetInviteClaims")
        #expect(RPCMethod.getFamilyInfo.rawValue == "GetFamilyInfo")
        #expect(RPCMethod.joinFamily.rawValue == "JoinFamily")
    }

    @Test("Membership proc names match the backend")
    func membershipProcNames() {
        #expect(RPCMethod.listFamilyMembers.rawValue == "ListFamilyMembers")
        #expect(RPCMethod.leaveFamily.rawValue == "LeaveFamily")
        #expect(RPCMethod.removeFamilyMember.rawValue == "RemoveFamilyMember")
        #expect(RPCMethod.rotateInviteCode.rawValue == "RotateInviteCode")
    }

    @Test("Family group and link proc names match the backend")
    func familyGroupProcNames() {
        #expect(RPCMethod.listHouseholdPeople.rawValue == "ListHouseholdPeople")
        #expect(RPCMethod.setPeopleExtended.rawValue == "SetPeopleExtended")
        #expect(RPCMethod.listFamilyLinks.rawValue == "ListFamilyLinks")
        #expect(RPCMethod.acceptFamilyLink.rawValue == "AcceptFamilyLink")
        #expect(RPCMethod.revokeFamilyLink.rawValue == "RevokeFamilyLink")
    }

    @Test("Person and timeline proc names match the backend")
    func personProcNames() {
        #expect(RPCMethod.addPerson.rawValue == "AddPerson")
        #expect(RPCMethod.updatePerson.rawValue == "UpdatePerson")
        #expect(RPCMethod.getPerson.rawValue == "GetPerson")
        #expect(RPCMethod.setProfilePhoto.rawValue == "SetProfilePhoto")
        #expect(RPCMethod.getFamilyTimeline.rawValue == "GetFamilyTimeline")
    }

    @Test("Relationship proc names match the backend")
    func relationProcNames() {
        #expect(RPCMethod.getPersonRelations.rawValue == "GetPersonRelations")
        #expect(RPCMethod.getRelationLabels.rawValue == "GetRelationLabels")
        #expect(RPCMethod.addRelation.rawValue == "AddRelation")
        #expect(RPCMethod.removeRelation.rawValue == "RemoveRelation")
    }

    @Test("Growth data proc names match the backend")
    func growthProcNames() {
        #expect(RPCMethod.addGrowthData.rawValue == "AddGrowthData")
        #expect(RPCMethod.addCheckup.rawValue == "AddCheckup")
        #expect(RPCMethod.updateGrowthData.rawValue == "UpdateGrowthData")
        #expect(RPCMethod.deleteGrowthData.rawValue == "DeleteGrowthData")
    }

    @Test("Milestone proc names match the backend")
    func milestoneProcNames() {
        #expect(RPCMethod.addMilestone.rawValue == "AddMilestone")
        #expect(RPCMethod.updateMilestone.rawValue == "UpdateMilestone")
        #expect(RPCMethod.deleteMilestone.rawValue == "DeleteMilestone")
        #expect(RPCMethod.suggestMilestoneCategory.rawValue == "SuggestMilestoneCategory")
        #expect(RPCMethod.suggestMilestonePhotos.rawValue == "SuggestMilestonePhotos")
        #expect(RPCMethod.getMilestoneMatches.rawValue == "GetMilestoneMatches")
        #expect(RPCMethod.getPersonPhotoInsights.rawValue == "GetPersonPhotoInsights")
    }

    @Test("Photo proc names match the backend")
    func photoProcNames() {
        #expect(RPCMethod.listFamilyPhotos.rawValue == "ListFamilyPhotos")
        #expect(RPCMethod.listPhotoPlaces.rawValue == "ListPhotoPlaces")
        #expect(RPCMethod.getPhoto.rawValue == "GetPhoto")
        #expect(RPCMethod.updatePhoto.rawValue == "UpdatePhoto")
        #expect(RPCMethod.deletePhoto.rawValue == "DeletePhoto")
        #expect(RPCMethod.addPeopleToPhoto.rawValue == "AddPeopleToPhoto")
    }

    @Test("RemovePersonFromPhoto keeps its Proc suffix")
    func removePersonFromPhotoKeepsProcSuffix() {
        #expect(RPCMethod.removePersonFromPhoto.rawValue == "RemovePersonFromPhotoProc")
    }

    @Test("Tag proc names match the backend")
    func tagProcNames() {
        #expect(RPCMethod.listTags.rawValue == "ListTags")
        #expect(RPCMethod.createTag.rawValue == "CreateTag")
        #expect(RPCMethod.updateTag.rawValue == "UpdateTag")
        #expect(RPCMethod.deleteTag.rawValue == "DeleteTag")
        #expect(RPCMethod.updatePhotoTags.rawValue == "UpdatePhotoTags")
        #expect(RPCMethod.updateMilestoneTags.rawValue == "UpdateMilestoneTags")
        #expect(RPCMethod.getTagSuggestions.rawValue == "GetTagSuggestions")
        #expect(RPCMethod.acceptTagSuggestions.rawValue == "AcceptTagSuggestions")
        #expect(RPCMethod.rejectTagSuggestions.rawValue == "RejectTagSuggestions")
    }

    @Test("Chat proc names match the backend")
    func chatProcNames() {
        #expect(RPCMethod.sendMessage.rawValue == "SendMessage")
        #expect(RPCMethod.getChatMessages.rawValue == "GetChatMessages")
        #expect(RPCMethod.deleteMessage.rawValue == "DeleteMessage")
    }

    @Test("Push notification proc names match the backend")
    func pushProcNames() {
        #expect(RPCMethod.registerPushDevice.rawValue == "RegisterPushDevice")
        #expect(RPCMethod.unregisterPushDevice.rawValue == "UnregisterPushDevice")
    }

    @Test("Activity structure proc names match the backend")
    func activityStructureProcNames() {
        #expect(RPCMethod.listActivities.rawValue == "ListActivities")
        #expect(RPCMethod.createActivity.rawValue == "CreateActivity")
        #expect(RPCMethod.updateActivity.rawValue == "UpdateActivity")
        #expect(RPCMethod.deleteActivity.rawValue == "DeleteActivity")

        #expect(RPCMethod.listSeasons.rawValue == "ListSeasons")
        #expect(RPCMethod.createSeason.rawValue == "CreateSeason")
        #expect(RPCMethod.updateSeason.rawValue == "UpdateSeason")
        #expect(RPCMethod.deleteSeason.rawValue == "DeleteSeason")

        #expect(RPCMethod.createEvent.rawValue == "CreateEvent")
        #expect(RPCMethod.updateEvent.rawValue == "UpdateEvent")
        #expect(RPCMethod.deleteEvent.rawValue == "DeleteEvent")

        #expect(RPCMethod.createEntry.rawValue == "CreateEntry")
        #expect(RPCMethod.updateEntry.rawValue == "UpdateEntry")
        #expect(RPCMethod.deleteEntry.rawValue == "DeleteEntry")
        #expect(RPCMethod.setEntryRoster.rawValue == "SetEntryRoster")
    }

    @Test("Appearance and result proc names match the backend")
    func activityResultProcNames() {
        #expect(RPCMethod.createAppearance.rawValue == "CreateAppearance")
        #expect(RPCMethod.updateAppearance.rawValue == "UpdateAppearance")
        #expect(RPCMethod.deleteAppearance.rawValue == "DeleteAppearance")
        #expect(RPCMethod.setAppearanceResults.rawValue == "SetAppearanceResults")
        #expect(RPCMethod.saveAppearance.rawValue == "SaveAppearance")
    }

    @Test("Activity aggregate read proc names match the backend")
    func activityViewProcNames() {
        #expect(RPCMethod.getSeasonOverview.rawValue == "GetSeasonOverview")
        #expect(RPCMethod.getEventDetail.rawValue == "GetEventDetail")
        #expect(RPCMethod.getEntryHistory.rawValue == "GetEntryHistory")
        #expect(RPCMethod.getPersonSeason.rawValue == "GetPersonSeason")
        #expect(RPCMethod.listActivityVocabulary.rawValue == "ListActivityVocabulary")
        #expect(RPCMethod.getActivitiesHome.rawValue == "GetActivitiesHome")
    }

    @Test("Activity photo proc names match the backend")
    func activityPhotoProcNames() {
        #expect(RPCMethod.setAppearancePhotos.rawValue == "SetAppearancePhotos")
        #expect(RPCMethod.setEventPhotos.rawValue == "SetEventPhotos")
    }

    @Test("Recap link proc names match the backend")
    func recapLinkProcNames() {
        #expect(RPCMethod.createRecapLink.rawValue == "CreateRecapLink")
        #expect(RPCMethod.listRecapLinks.rawValue == "ListRecapLinks")
        #expect(RPCMethod.revokeRecapLink.rawValue == "RevokeRecapLink")
    }

    @Test("Family page proc names match the backend")
    func familyPageProcNames() {
        #expect(RPCMethod.getFamilyPageSettings.rawValue == "GetFamilyPageSettings")
        #expect(RPCMethod.publishFamilyPage.rawValue == "PublishFamilyPage")
        #expect(RPCMethod.unpublishFamilyPage.rawValue == "UnpublishFamilyPage")
    }

    @Test("Overview proc names match the backend")
    func overviewProcNames() {
        #expect(RPCMethod.getDashboard.rawValue == "GetDashboard")
        #expect(RPCMethod.listOpenEvents.rawValue == "ListOpenEvents")
        #expect(RPCMethod.getSameAge.rawValue == "GetSameAge")
        #expect(RPCMethod.getFaceReview.rawValue == "GetFaceReview")
    }

    @Test("Face proc names match the backend")
    func faceProcNames() {
        #expect(RPCMethod.getFaceReviewCount.rawValue == "GetFaceReviewCount")
        #expect(RPCMethod.assignFaces.rawValue == "AssignFaces")
        #expect(RPCMethod.rejectFaces.rawValue == "RejectFaces")
        #expect(RPCMethod.dismissFaces.rawValue == "DismissFaces")
    }

    @Test("Notification preference proc names match the backend")
    func notificationProcNames() {
        #expect(RPCMethod.getNotificationPreferences.rawValue == "GetNotificationPreferences")
        #expect(RPCMethod.updateNotificationPreferences.rawValue == "UpdateNotificationPreferences")
    }

    @Test("Interview proc names match the backend")
    func interviewProcNames() {
        #expect(RPCMethod.getInterviewSetup.rawValue == "GetInterviewSetup")
        #expect(RPCMethod.startInterview.rawValue == "StartInterview")
        #expect(RPCMethod.getInterview.rawValue == "GetInterview")
        #expect(RPCMethod.saveInterviewAnswer.rawValue == "SaveInterviewAnswer")
        #expect(RPCMethod.addInterviewQuestion.rawValue == "AddInterviewQuestion")
        #expect(RPCMethod.updateInterview.rawValue == "UpdateInterview")
        #expect(RPCMethod.deleteInterview.rawValue == "DeleteInterview")
        #expect(RPCMethod.getPersonInterviews.rawValue == "GetPersonInterviews")
        #expect(RPCMethod.getFamilyInterviews.rawValue == "GetFamilyInterviews")
        #expect(RPCMethod.compareInterviewAnswers.rawValue == "CompareInterviewAnswers")
        #expect(RPCMethod.saveHistoricalInterview.rawValue == "SaveHistoricalInterview")
        #expect(RPCMethod.getInterviewQuestions.rawValue == "GetInterviewQuestions")
        #expect(RPCMethod.setInterviewAnswerNote.rawValue == "SetInterviewAnswerNote")
        #expect(RPCMethod.setInterviewCadence.rawValue == "SetInterviewCadence")
        #expect(RPCMethod.saveInterviewQuestions.rawValue == "SaveInterviewQuestions")
        #expect(RPCMethod.mergeInterviewQuestions.rawValue == "MergeInterviewQuestions")
    }

    @Test("Search proc name matches the backend")
    func searchProcName() {
        #expect(RPCMethod.search.rawValue == "Search")
    }

    @Test("Video proc names match the backend")
    func videoProcNames() {
        #expect(RPCMethod.getVideoSupport.rawValue == "GetVideoSupport")
        #expect(RPCMethod.beginVideoUpload.rawValue == "BeginVideoUpload")
        #expect(RPCMethod.completeVideoUpload.rawValue == "CompleteVideoUpload")
        #expect(RPCMethod.cancelVideoUpload.rawValue == "CancelVideoUpload")
        #expect(RPCMethod.getVideoPlayback.rawValue == "GetVideoPlayback")
        #expect(RPCMethod.getVideoTranscript.rawValue == "GetVideoTranscript")
    }

    @Test("Video clip proc names match the backend")
    func videoClipProcNames() {
        #expect(RPCMethod.listVideoClips.rawValue == "ListVideoClips")
    }

    @Test("Every proc name is distinct and non-empty")
    func procNamesAreDistinct() {
        let names = RPCMethod.allCases.map(\.rawValue)
        #expect(names.allSatisfy { !$0.isEmpty })
        #expect(Set(names).count == names.count)
    }

    @Test("Proc names are bare identifiers")
    func procNamesAreBareIdentifiers() {
        for method in RPCMethod.allCases {
            let name = method.rawValue
            #expect(!name.contains("/"), "\(name) contains a slash")
            #expect(!name.contains(" "), "\(name) contains whitespace")
            #expect(name.first?.isUppercase == true, "\(name) is not capitalized")
        }
    }
}
