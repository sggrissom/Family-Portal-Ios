import AppIntents
import CoreSpotlight
import SwiftUI
import SwiftData
import UIKit
import UserNotifications
import GoogleSignIn

/// SwiftUI has no hook for the APNs token, so registration results still arrive through a UIApplicationDelegate.
final class AppDelegate: NSObject, UIApplicationDelegate {
    /// The notification delegate has to be in place before launch finishes, or a cold launch from a tapped notification never hears which notification it was.
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        UNUserNotificationCenter.current().delegate = PushNotificationService.shared
        // Background task handlers have to be registered before launch finishes, like the notification delegate.
        WidgetBackgroundRefresh.register()
        return true
    }

    /// A cold launch from a quick action names it here; one chosen while running reaches `QuickActionSceneDelegate`.
    func application(
        _ application: UIApplication,
        configurationForConnecting connectingSceneSession: UISceneSession,
        options: UIScene.ConnectionOptions
    ) -> UISceneConfiguration {
        if let shortcutItem = options.shortcutItem {
            QuickActions.handle(shortcutItem)
        }
        let configuration = UISceneConfiguration(name: nil, sessionRole: connectingSceneSession.role)
        configuration.delegateClass = QuickActionSceneDelegate.self
        return configuration
    }

    func application(
        _ application: UIApplication,
        didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data
    ) {
        Task { @MainActor in
            await PushNotificationService.shared.handleDeviceToken(deviceToken)
        }
    }

    func application(
        _ application: UIApplication,
        didFailToRegisterForRemoteNotificationsWithError error: Error
    ) {
        Task { @MainActor in
            PushNotificationService.shared.handleRegistrationFailure(error)
        }
    }
}

@main
struct Family_Portal_IosApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    let container: ModelContainer
    @State private var authService = AuthService()
    @State private var mobileVersionService = MobileVersionService()
    @State private var errorPresenter = ErrorPresenter()
    @State private var activityService = ActivityService()
    @State private var bookService = BookService()
    @State private var interviewService = InterviewService()
    @State private var deepLinkRouter = DeepLinkRouter.shared
    @State private var navigator = AppNavigator()
    @State private var addFlow = AddFlow()
    @State private var networkMonitor: NetworkMonitor
    @State private var syncService: SyncService
    @State private var familyRecords: FamilyRecords
    @State private var chatService: ChatService?
    @Environment(\.scenePhase) private var scenePhase

    init() {
        container = DataStore.shared.container
        CalendarDateMigration.runIfNeeded(container.mainContext)
        let monitor = NetworkMonitor()
        _networkMonitor = State(initialValue: monitor)
        let sync = SyncService(
            modelContext: container.mainContext,
            apiClient: APIClient.shared,
            networkMonitor: monitor
        )
        _syncService = State(initialValue: sync)
        let records = FamilyRecords(modelContext: container.mainContext, sync: sync)
        _familyRecords = State(initialValue: records)
        // Before any intent can run: the system builds the app first when it launches it to perform one.
        IntentServices.familyRecords = records
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                // Ordered before `.environment(errorPresenter)`: the modifier reads the presenter from its own environment, and a value injected later wraps everything earlier.
                .appErrorAlert()
                .environment(errorPresenter)
                .environment(authService)
                .environment(mobileVersionService)
                .environment(networkMonitor)
                .environment(syncService)
                .environment(familyRecords)
                .environment(activityService)
                .environment(bookService)
                .environment(interviewService)
                .environment(deepLinkRouter)
                .environment(navigator)
                .environment(addFlow)
                .environment(chatService)
                .task {
                    await setupServices()
                }
                .onChange(of: scenePhase) { _, newPhase in
                    if newPhase == .background {
                        publishWidgets(onlyIfStale: true)
                    }
                    if newPhase == .active {
                        Task {
                            await PushNotificationService.shared.clearBadge()
                            guard authService.isAuthenticated else { return }
                            await APIClient.shared.ensureFreshAccessToken()
                            guard authService.isAuthenticated else { return }
                            await syncService.performFullSync()
                            await drainShareInbox()
                        }
                    }
                }
                .onChange(of: authService.isAuthenticated) { _, isAuthenticated in
                    QuickActions.update(signedIn: isAuthenticated)
                    if isAuthenticated {
                        Task {
                            // A session restored from the cache may be holding an expired token; refreshing first saves every request below a 401 round trip.
                            await APIClient.shared.ensureFreshAccessToken()
                            await syncService.performFullSync()
                            await drainShareInbox()
                            await initializeChatService()
                            await PushNotificationService.shared.registerForPushNotifications()
                        }
                    } else {
                        // Logout, an expired session and a deleted account all land here: the widgets must not keep showing the family.
                        WidgetPublisher.shared.clear()
                        // Shares made under this account wait for it alone; the next one to sign in must not import them.
                        ShareInbox.shared()?.removeAll()
                        // System search must not keep offering the family once nobody is signed in.
                        Task { await SpotlightIndexer.shared.removeAll() }
                        retireChatService()
                        // The next account starts on Home with empty stacks, not on the last one's screens.
                        navigator = AppNavigator()
                        addFlow = AddFlow()
                    }
                }
                .onOpenURL { url in
                    if authService.handleGoogleSignInURL(url) { return }
                    deepLinkRouter.open(url: url)
                }
                .onContinueUserActivity(CSSearchableItemActionType) { activity in
                    guard let link = SpotlightIndexer.link(forActivity: activity) else { return }
                    deepLinkRouter.open(link)
                }
                .onContinueUserActivity(NSUserActivityTypeBrowsingWeb) { activity in
                    guard let url = activity.webpageURL else { return }
                    deepLinkRouter.open(url: url)
                }
        }
        .modelContainer(container)
    }

    @MainActor
    private func setupServices() async {
        PushNotificationService.shared.router = deepLinkRouter

        // A cold launch from a tapped notification never crosses a scenePhase change, so the .active handler alone would leave the badge standing.
        await PushNotificationService.shared.clearBadge()

        networkMonitor.onConnectivityRestored = { [weak syncService] in
            Task { @MainActor in
                if self.authService.isAuthenticated {
                    await syncService?.performFullSync()
                }
            }
        }

        // Retiring the device token needs a valid session, so it has to happen before logout clears it.
        authService.onWillLogout = {
            await PushNotificationService.shared.unregisterForPushNotifications()
        }

        syncService.onFullSyncFinished = {
            self.publishWidgets()
            self.reindexSpotlight()
        }

        // Results queued offline go under the account that saved them, and only while it is signed in.
        syncService.drainActivityOutbox = {
            guard self.authService.isAuthenticated, let user = self.authService.currentUser else { return }
            await ActivityOutboxSender.shared.drain(userId: user.id, username: user.email)
        }

        // Siri learns the people its phrases name from the snapshot `PersonQuery` reads, so it hears again whenever that may have changed.
        // Chained onto the background refresh's own hook, set in `didFinishLaunching`.
        let scheduleRefresh = WidgetPublisher.shared.onPublished
        WidgetPublisher.shared.onPublished = {
            scheduleRefresh?()
            FamilyRecordShortcuts.updateAppShortcutParameters()
        }

        authService.onUnownedLocalData = { scope in
            await self.eraseLocalData(scope)
        }

        authService.onAccountDeleted = {
            await self.eraseLocalData(.everything, discardingActivitiesOf: self.authService.currentUser?.id)
        }

        // Local only, so the tabs are up before anything touches the network. Signing in here fires the `isAuthenticated` handler, which starts sync, chat and push — they are not started again below.
        await authService.restoreSession()

        // Both run behind the tabs rather than in front of them: neither is a reason to keep someone from their own family's data.
        async let versionCheck: Void = mobileVersionService.check()
        await authService.revalidateSession()
        await versionCheck
    }

    @MainActor
    private func eraseLocalData(_ scope: LocalDataResetScope, discardingActivitiesOf deletedUserId: Int? = nil) async {
        retireChatService()
        await LocalDataReset.erase(
            scope,
            context: container.mainContext,
            syncQueue: syncService.syncQueue,
            photoCache: .shared,
            widgets: .shared,
            shareInbox: ShareInbox.shared(),
            activityStore: .shared,
            discardingActivitiesOf: deletedUserId
        )
        deepLinkRouter.clear()
    }

    /// Imports what was shared to Family Record from other apps while it wasn't open. After the sync, so the people a share names are in the store.
    @MainActor
    private func drainShareInbox() async {
        guard authService.isAuthenticated, let userId = authService.currentUser?.id else { return }
        await ShareInboxDrain.shared.drain(
            userId: userId,
            access: authService.access,
            addFlow: addFlow,
            isConnected: networkMonitor.isConnected,
            context: container.mainContext,
            syncService: syncService,
            errorPresenter: errorPresenter
        )
    }

    /// Sends system search what changed in the store. Not awaited, like the widgets.
    @MainActor
    private func reindexSpotlight() {
        guard authService.isAuthenticated else { return }
        let domain = SpotlightIndexer.domain(for: authService.currentUser)
        let context = container.mainContext
        Task { await SpotlightIndexer.shared.reindex(context: context, domain: domain) }
    }

    /// Rebuilds the widgets' snapshot from the store, for whoever is signed in. Not awaited by the caller: downloading the images is nobody's reason to wait.
    @MainActor
    private func publishWidgets(onlyIfStale: Bool = false) {
        guard let userId = authService.currentUser?.id else { return }
        WidgetPublisher.shared.ownFamilyId = authService.currentUser?.familyId
        let context = container.mainContext
        // Asked for on the way to the background, where the run would otherwise be suspended halfway through its downloads.
        let backgroundTask = UIApplication.shared.beginBackgroundTask(withName: "widget-snapshot")
        Task {
            defer {
                if backgroundTask != .invalid {
                    UIApplication.shared.endBackgroundTask(backgroundTask)
                }
            }
            if onlyIfStale {
                await WidgetPublisher.shared.publishIfStale(context: context, ownerUserId: userId)
            } else {
                await WidgetPublisher.shared.publish(context: context, ownerUserId: userId)
            }
        }
    }

    /// Closes the socket before letting the service go. Dropping it alone left the connection open, still authenticated as whoever it was opened for, because the socket's receive loop keeps its owner alive.
    @MainActor
    private func retireChatService() {
        guard let service = chatService else { return }
        chatService = nil
        Task { await service.disconnect() }
    }

    @MainActor
    private func initializeChatService() async {
        guard let user = authService.currentUser else { return }
        retireChatService()
        let service = await ChatService(
            modelContext: container.mainContext,
            apiClient: APIClient.shared,
            currentUserId: user.id,
            currentUserName: user.name,
            primaryFamilyId: user.familyId ?? 0
        )
        chatService = service
        await service.connect()
        await service.loadMessages()
    }
}
