import CoreLocation
import CryptoKit
import UserNotifications
import HealthKit
import ImageIO
import PhotosUI
import SwiftUI
#if OUTWRK_ADMIN
import UniformTypeIdentifiers
import Network
#endif

@main
struct OutworkExportApp: App {
    @UIApplicationDelegateAdaptor(OutwrkPushDelegate.self) private var pushDelegate

    private enum Tab { case today, records, challenges, me, insights }

    @State private var selectedTab = Tab.today
    @State private var recordsScope = RecordsScope.personal
    @AppStorage("records.category") private var recordCategory = RecordBoardCategory.workouts
    @AppStorage("records.workout") private var recordWorkoutKey = "running"
    @State private var showingPersonalGoals = false
    @State private var calorieStandingsRequest = 0
    @State private var groupToken = try? BoardCredential.load()
    @State private var memberships = (try? BoardCredential.memberships()) ?? []
    @State private var managingGroups = false
    @State private var groupError: String?
    @State private var challengeDates: ChallengeAPI.Schedule?
    @State private var editingChallengeDates = false
    #if OUTWRK_ADMIN
    @StateObject private var exporter = WorkoutExporter.admin
    #else
    @StateObject private var exporter = WorkoutExporter()
    #endif
    @StateObject private var healthSync = HealthSync()
    @StateObject private var comparison = ChallengeScores()
    @AppStorage("sisyphusEnrolledDate") private var sisyphusEnrolledDate = ""
    @AppStorage("autoRefreshChallengeCalories") private var wasAutoRefreshing = false
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(BoardRecordSharing.dieselKey) private var autoShareWeightLoss = false
    @AppStorage(BoardRecordSharing.appWideKey) private var autoShareAppWide = false
    @AppStorage(BoardRecordSharing.groupKey) private var autoShareGroup = false
    @State private var syncingAllData = false
    @State private var lastDataSync: Date?
    @State private var unreadActivity = 0
    @AppStorage(OutwrkActivity.cursorKey) private var lastReadActivity = 0
    @State private var automaticShareStatus: String?
    @AppStorage("lastGroupPublication") private var lastGroupPublication: Double = 0
    #if OUTWRK_ADMIN
    @State private var showingExport = false
    #endif

    var body: some Scene {
        WindowGroup {
            TabView(selection: $selectedTab) {
                TodayView(weeklyCalories: healthSync.currentWeekCalories,
                          syncedAt: healthSync.lastSync, publishedAt: lastGroupPublicationDate,
                          healthStatus: healthSync.message, syncing: syncingAllData, token: groupToken,
                          memberships: memberships, selectGroup: selectGroup, manageGroups: { managingGroups = true },
                          onSync: { await syncAll(automaticallyShare: false) }, shareRecords: shareFromToday, openGroup: openWeeklyStandings,
                          readGoal: { try await exporter.personalGoalProgress($0) },
                          openGoals: { selectedTab = .challenges; showingPersonalGoals = true }) {
                    CalorieChallenge(exporter: exporter, model: comparison, healthSync: healthSync,
                                     groupToken: groupToken, refreshID: lastDataSync,
                                     openGroupRecords: openGroupRecords,
                                     openSharingSettings: { selectedTab = .me },
                                     sync: { await syncAll() })
                }
                .tabItem { Label("Today", systemImage: "house.fill") }
                .tag(Tab.today)

                Group {
                    if recordsScope == .personal {
                        NavigationStack {
                            personalRecords(scope: $recordsScope)
                        }
                    } else {
                        recordsBoard(global: recordsScope == .everyone)
                            .id(RecordsIdentity(scope: recordsScope, token: groupToken))
                    }
                }
                .tabItem { Label("Records", systemImage: "trophy.fill") }
                .tag(Tab.records)
                NavigationStack {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 20) {
                            Button {
                                showingPersonalGoals = true
                            } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: "scope").font(.title2).foregroundStyle(.tint)
                                    Text("Personal Goals").font(.headline)
                                    Spacer()
                                    Image(systemName: "chevron.right").font(.footnote).foregroundStyle(.secondary)
                                }
                                .padding()
                                .background(Color(uiColor: .secondarySystemGroupedBackground), in: .rect(cornerRadius: 14))
                            }
                            let activeGames = challengeGames(in: .inProgress)
                            let availableGames = activeGames.filter { $0 == .sisyphus && !sisyphusJoined }
                            let joinedGames = activeGames.filter { !availableGames.contains($0) }
                            if joinedGames.isEmpty {
                                ContentUnavailableView("No active group challenges", systemImage: "flag.checkered")
                            } else {
                                challengeGrid(joinedGames, stage: .inProgress)
                            }
                            if !availableGames.isEmpty {
                                Text("Available to Join").font(.headline)
                                challengeGrid(availableGames, stage: .inProgress)
                            }
                            if challengeDates?.canEdit == true {
                                Button {
                                    editingChallengeDates = true
                                } label: {
                                    Label("Manage Group Challenges", systemImage: "slider.horizontal.3")
                                        .frame(maxWidth: .infinity)
                                }
                                .buttonStyle(.borderedProminent)
                            }
                            ForEach([ChallengeAPI.Stage.proposed, .completed, .archived]) { stage in
                                if !challengeGames(in: stage).isEmpty {
                                    NavigationLink {
                                        ScrollView { challengeGrid(challengeGames(in: stage), stage: stage).padding() }
                                            .navigationTitle(stage.title)
                                    } label: {
                                        Label(stage.listTitle, systemImage: stage.listSymbol)
                                    }
                                }
                            }
                        }
                        .buttonStyle(.plain)
                        .padding()
                    }
                    .navigationTitle("Challenges")
                    .toolbar {
                        ToolbarItem(placement: .topBarLeading) { groupSwitcher }
                    }
                    .navigationDestination(isPresented: $showingPersonalGoals) {
                        PersonalGoalsView(refreshID: lastDataSync,
                                          readProgress: { try await exporter.personalGoalProgress($0) },
                                          priorRun: { try await exporter.personalGoalRun($0, from: nil, until: $1) })
                    }
                    #if OUTWRK_ADMIN
                    .toolbar {
                        Button("Export", systemImage: "square.and.arrow.up") { showingExport = true }
                    }
                    .sheet(isPresented: $showingExport) {
                        NavigationStack {
                            exportForm
                                .navigationTitle("Export")
                                .toolbar {
                                    ToolbarItem(placement: .confirmationAction) {
                                        Button("Done") { showingExport = false }
                                    }
                                }
                        }
                    }
                    #endif
                    .task(id: groupToken) { await refreshChallengeDates() }
                    .refreshable { await refreshChallengeDates() }
                    .onChange(of: selectedTab) { _, tab in
                        if tab == .challenges { Task { await refreshChallengeDates() } }
                    }
                    .sheet(isPresented: $editingChallengeDates) {
                        ChallengeDateEditor(schedule: challengeDates) { await refreshChallengeDates() }
                    }
                }
                .id(groupToken)
                .tabItem { Label("Challenges", systemImage: "flag.checkered") }
                .tag(Tab.challenges)
                OutwrkMeView(visible: selectedTab == .me, token: groupToken, records: { personalRecords() },
                   openGroupRecords: openGroupRecords, manageGroups: { managingGroups = true },
                   activeGroupName: activeGroupName, primaryMembership: isPrimaryMembership, unreadActivity: unreadActivity,
                   activityRead: { latest in
                       lastReadActivity = max(lastReadActivity, latest)
                       unreadActivity = 0
                       Task { await refreshActivityCount() }
                   }, sync: { await syncAll(includeExport: true) }, syncing: syncingAllData,
                   lastSync: healthSync.lastSync, groupPublishedAt: lastGroupPublicationDate, healthMessage: healthSync.message,
                   weightEnabled: healthSync.weightEnabled, shareStatus: automaticShareStatus,
                   dieselStatus: comparison.automaticWeightShareStatus, workoutPush: pushDelegate)
                    .id(groupToken)
                    .tabItem { Label("Me", systemImage: "person.crop.circle") }
                    .badge(unreadActivity)
                    .tag(Tab.me)
                #if OUTWRK_ADMIN
                OutwrkAdminInsights(token: groupToken)
                    .tabItem { Label("Insights", systemImage: "chart.bar.xaxis") }
                    .tag(Tab.insights)
                #endif
            }
            .modifier(OutwrkTint())
            .sheet(isPresented: $managingGroups) {
                OutwrkGroupsView(activeToken: groupToken, onChange: didChangeMembership)
            }
            .alert("Couldn’t switch groups", isPresented: Binding(
                get: { groupError != nil }, set: { if !$0 { groupError = nil } }
            )) { Button("OK", role: .cancel) {} } message: {
                Text(groupError ?? "")
            }
            .task {
                #if OUTWRK_ADMIN
                await exporter.publishDiesel()
                #endif
                if OutworkGroupBoard.hasSavedMembership || wasAutoRefreshing || healthSync.weightEnabled { await syncAll() }
            }
            .task(id: groupToken) {
                let selected = groupToken
                if let selected {
                    try? await BoardCredential.updateGroup(for: selected)
                    guard !Task.isCancelled, selected == groupToken else { return }
                    #if !OUTWRK_ADMIN
                    try? BoardCredential.shareForInsights(selected)
                    #endif
                }
                memberships = (try? BoardCredential.memberships()) ?? []
                await refreshActivityCount()
                await exporter.publishWorkoutAlerts(memberships: memberships)
            }
            .onChange(of: scenePhase) { _, phase in
                guard phase == .active else { return }
                Task {
                    await refreshActivityCount()
                    await exporter.publishWorkoutAlerts(memberships: memberships)
                    if (autoShareWeightLoss || autoShareAppWide || autoShareGroup),
                       healthSync.lastSync.map({ Date().timeIntervalSince($0) > 900 }) ?? true {
                        await syncAll()
                    }
                    #if OUTWRK_ADMIN
                    await exporter.enableDieselAlerts()
                    await exporter.publishDiesel()
                    await exporter.refreshIfConfigured()
                    #endif
                }
            }
        }
    }

    private struct RecordsIdentity: Hashable {
        let scope: RecordsScope
        let token: String?
    }

    private var activeGroupName: String { memberships.first { $0.token == groupToken }?.group ?? "My Group" }
    private var isPrimaryMembership: Bool { groupToken != nil && groupToken == memberships.first?.token }

    private var groupSwitcher: some View {
        GroupSwitcher(memberships: memberships, activeToken: groupToken,
                      select: selectGroup, manage: { managingGroups = true })
            .disabled(syncingAllData)
    }

    private func selectGroup(_ membership: OutwrkMembership) {
        guard !syncingAllData, groupToken != membership.token else { return }
        do {
            try BoardCredential.select(membership.token)
            didChangeMembership(membership.token)
        } catch { groupError = error.localizedDescription }
    }

    private func didChangeMembership(_ token: String?) {
        memberships = (try? BoardCredential.memberships()) ?? []
        guard token != groupToken else { return }
        challengeDates = nil
        editingChallengeDates = false
        showingPersonalGoals = false
        automaticShareStatus = nil
        unreadActivity = 0
        comparison.clearGroup()
        groupToken = token
    }

    private var lastGroupPublicationDate: Date? {
        lastGroupPublication > 0 ? Date(timeIntervalSince1970: lastGroupPublication) : nil
    }

    private var workoutSelection: Binding<WorkoutBoardCategory> {
        Binding(get: { WorkoutBoardCategory.allCases.first { $0.selectionKey == recordWorkoutKey } ?? .running },
                set: { recordWorkoutKey = $0.selectionKey })
    }

    private func openGroupRecords() {
        recordsScope = .group
        selectedTab = .records
    }

    private func openWeeklyStandings() {
        if groupToken != nil {
            recordCategory = .calories
            calorieStandingsRequest += 1
        }
        openGroupRecords()
    }

    private func personalRecords(scope: Binding<RecordsScope>? = nil) -> some View {
        RunningRecordsView(cached: healthSync.cached, weightEnabled: healthSync.weightEnabled,
                           syncMessage: healthSync.message, refreshWorkoutLog: {
                               await syncAll(automaticallyShare: false)
                               return healthSync.cached
                           },
                           scopeSelection: scope,
                           categorySelection: $recordCategory, workoutSelection: workoutSelection)
    }

    private func recordsBoard(global: Bool) -> some View {
        OutworkGroupBoard(
            globalRecords: global, token: Binding(get: { groupToken }, set: didChangeMembership),
            scopeSelection: $recordsScope, categorySelection: $recordCategory, workoutSelection: workoutSelection,
            activeGroupName: activeGroupName,
            activeGroupDescription: memberships.first { $0.token == groupToken }?.description,
            memberships: memberships, selectGroup: selectGroup,
            manageGroups: { managingGroups = true },
            published: {
                if !global { lastGroupPublication = Date().timeIntervalSince1970 }
            },
            calorieStandingsRequest: global ? 0 : calorieStandingsRequest,
            consumeStandingsRequest: { calorieStandingsRequest = 0 },
            syncHealthData: { await syncAll(automaticallyShare: false) }, lastHealthSync: lastDataSync, healthSyncInProgress: syncingAllData,
            running: {
                if let cached = healthSync.cached.running { return cached }
                return try await exporter.runningRecords()
            },
            calories: {
                if let cached = healthSync.cached.calories { return cached }
                return try await exporter.calorieRecords()
            },
            history: { healthSync.cached },
            weightLoss: { healthSync.weightEnabled ? healthSync.cached.weightLoss ?? [:] : [:] },
            periodCalories: { start, end in
                if let score = healthSync.recentScore(from: start) { return score }
                return try await exporter.challengeCalories(from: start, until: end)
            }
        )
    }

    private func refreshChallengeDates() async {
        guard let token = groupToken else {
            challengeDates = nil
            return
        }
        if let refreshed: ChallengeAPI.Schedule = try? await ChallengeAPI.request("challenge-dates", token: token),
           !Task.isCancelled, token == groupToken {
            challengeDates = refreshed
        }
    }

    private var sisyphusJoined: Bool {
        guard let dates = challengeDates?.dates["sisyphus"] else { return false }
        return challengeDates?.lifecycle?["sisyphus"]?.joined == true
            || (isPrimaryMembership && dates.start <= sisyphusEnrolledDate && sisyphusEnrolledDate <= dates.end)
    }

    private func challengeGames(in stage: ChallengeAPI.Stage) -> [ChallengeGame] {
        ChallengeGame.allCases.filter { challengeStage(for: $0) == stage }
    }

    private func challengeGrid(_ games: [ChallengeGame], stage: ChallengeAPI.Stage) -> some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 12)], spacing: 12) {
            ForEach(games) { game in
                challengeLink(game, stage: stage)
            }
        }
        .buttonStyle(.plain)
    }

    private func challengeStage(for game: ChallengeGame) -> ChallengeAPI.Stage {
        if let dates = challengeDates?.dates[game.rawValue] {
            if dates.archivedOn != nil { return .archived }
            let today = ChallengeAPI.DateRange.key(Date())
            if today < dates.start { return .proposed }
            return today <= dates.end ? .inProgress : .completed
        }
        return .available
    }

    @ViewBuilder
    private func challengeLink(_ game: ChallengeGame, stage: ChallengeAPI.Stage) -> some View {
        let dates = challengeDates?.dates[game.rawValue]
        if game == .calories && dates == nil {
            Button {
                openWeeklyStandings()
            } label: {
                challengeTile(game, dates: dates, stage: stage)
            }
        } else {
            NavigationLink {
                if stage == .proposed, let dates {
                    ChallengeSignupView(game: game, dates: dates, exporter: exporter, status: challengeDates?.lifecycle?[game.rawValue]) {
                        await refreshChallengeDates()
                    }
                } else {
                    challengeDestination(game)
                }
            } label: {
                challengeTile(game, dates: dates, stage: stage)
            }
        }
    }

    @ViewBuilder
    private func challengeDestination(_ game: ChallengeGame) -> some View {
        switch game {
        case .sisyphus: everestLog
        case .weakLink: WeakLinkChallenge(exporter: exporter)
        case .roundRobin: RoundRobinChallenge(exporter: exporter)
        case .armyNavy: ArmyNavyChallenge(exporter: exporter)
        case .groupWeight: GroupWeightChallenge(exporter: exporter)
        case .cardio: CardioPointsChallenge(exporter: exporter)
        case .steps: DailyStepsChallenge(exporter: exporter)
        case .calories: CalorieEventView(exporter: exporter)
        }
    }

    private func challengeTile(_ game: ChallengeGame, dates: ChallengeAPI.DateRange?, stage: ChallengeAPI.Stage) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            Image(systemName: game.symbol)
                .font(.title2.weight(.semibold))
                .foregroundStyle(game.color)
                .accessibilityHidden(true)
            Text(game.format).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            Text(game.title).font(.headline)
            Text(dates?.label ?? defaultSchedule(for: game)).font(.caption).foregroundStyle(.secondary)
            let joined = game == .sisyphus && stage == .inProgress
                ? sisyphusJoined
                : challengeDates?.lifecycle?[game.rawValue]?.joined == true
            if joined {
                Label("Joined", systemImage: "checkmark.circle.fill").font(.caption.weight(.medium))
            }
        }
        .frame(maxWidth: .infinity, minHeight: 118, alignment: .topLeading)
        .padding(14)
        .background(game.color.opacity(0.11), in: RoundedRectangle(cornerRadius: 18))
        .contentShape(RoundedRectangle(cornerRadius: 18))
        .accessibilityElement(children: .combine)
    }

    private func defaultSchedule(for game: ChallengeGame) -> String {
        switch game {
        case .sisyphus: "Weekdays"
        case .weakLink: challengeWindow(.day)
        case .roundRobin: challengeWindow(.weekOfYear)
        case .armyNavy, .groupWeight, .cardio, .steps: "Dates to be set"
        case .calories: "Weekly & monthly"
        }
    }

    private func challengeWindow(_ component: Calendar.Component) -> String {
        var calendar = challengeCalendar
        calendar.firstWeekday = 2
        guard let interval = calendar.dateInterval(of: component, for: Date()),
              let lastDay = calendar.date(byAdding: .day, value: -1, to: interval.end) else { return "" }
        var format = Date.FormatStyle().month(.abbreviated).day()
        format.timeZone = calendar.timeZone
        let start = interval.start.formatted(format)
        return component == .day ? start : start + " – " + lastDay.formatted(format)
    }

    private func shareFromToday(_ global: Bool) async -> String? {
        guard !syncingAllData, let token = groupToken, !global || isPrimaryMembership else {
            return "Check your group and try again."
        }
        if healthSync.lastSync == nil { await syncAll(automaticallyShare: false) }
        guard healthSync.lastSync != nil else { return "Connect Apple Health before sharing your records." }
        guard token == groupToken, token == (try? BoardCredential.load()) else { return "Your group changed. Try again." }
        do {
            let count = try await publishRecords(token: token, global: global, manual: true)
            guard count > 0 else { return "Use Sync Apple Health to load eligible records." }
            return nil
        } catch { return error.localizedDescription }
    }

    private func publishRecords(token: String, global: Bool, manual: Bool) async throws -> Int {
        let key = global ? BoardRecordSharing.appWideKey : BoardRecordSharing.groupKey
        let count = try await BoardRecordSharing.publish(token: token, global: global, saved: healthSync.cached,
            weight: healthSync.weightEnabled ? healthSync.cached.weightLoss ?? [:] : [:],
            periodCalories: { start, end in
                if let score = healthSync.recentScore(from: start) { return score }
                return try await exporter.challengeCalories(from: start, until: end)
            }, includeAppWidePeriods: manual, isEnabled: { manual || UserDefaults.standard.bool(forKey: key) })
        if count > 0, !global { lastGroupPublication = Date().timeIntervalSince1970 }
        return count
    }

    private func syncAll(automaticallyShare: Bool = true, includeExport: Bool = false) async {
        guard !syncingAllData else { return }
        let syncMembership = groupToken
        syncingAllData = true
        defer {
            syncingAllData = false
            lastDataSync = Date()
        }
        await healthSync.refresh(using: exporter, comparison: comparison)
        await exporter.publishWorkoutAlerts(memberships: memberships)
        await refreshActivityCount()
        #if OUTWRK_ADMIN
        if includeExport {
            await exporter.publishDiesel()
            await exporter.refreshIfConfigured()
        }
        #endif
        guard automaticallyShare, let token = syncMembership, token == groupToken,
              token == (try? BoardCredential.load()) else { return }
        if autoShareWeightLoss, healthSync.weightEnabled {
            await comparison.shareLatestWeightLoss(using: exporter)
        }
        var status: [String] = []
        for (key, global, label) in [
            (BoardRecordSharing.groupKey, false, "Group Records"),
            (BoardRecordSharing.appWideKey, true, "All-Time Leaderboard"),
        ] {
            guard UserDefaults.standard.bool(forKey: key), token == (try? BoardCredential.load()),
                  !global || token == (try? BoardCredential.primaryToken()) else { continue }
            do {
                let count = try await publishRecords(token: token, global: global, manual: false)
                status.append(count == 0 ? "\(label) has no eligible results to share." : "Shared \(count) results to \(label).")
            } catch {
                status.append("\(label) could not finish sharing. \(error.localizedDescription)")
            }
        }
        if token == (try? BoardCredential.load()) {
            automaticShareStatus = status.isEmpty ? nil : status.joined(separator: "\n")
        }
    }

    private func refreshActivityCount() async {
        guard let token = groupToken else {
            unreadActivity = 0
            return
        }
        let cursor = lastReadActivity
        if let count = try? await OutwrkActivity.unread(token: token, after: cursor),
           token == groupToken, cursor == lastReadActivity, !Task.isCancelled {
            unreadActivity = count
        }
    }

    private var everestLog: some View {
        List {
            Section {
                Text("One climber vs everyone. Each weekday, if a challenger beats the climber’s active workout calories, the climb restarts.")
                    .foregroundStyle(.secondary)
                SisyphusChallenge(exporter: exporter, dates: challengeDates?.dates["sisyphus"],
                                  signup: challengeDates?.lifecycle?["sisyphus"],
                                  membershipToken: groupToken, useLegacyEnrollment: isPrimaryMembership,
                                  refreshSchedule: refreshChallengeDates)
                    .id(groupToken)
                Text(exporter.status)
                if exporter.stairSessions.isEmpty {
                    Button("Allow Health access and refresh") {
                        Task { await loadStairs(requestAccess: true) }
                    }
                    .disabled(exporter.stairsLoading)
                }
            }
            Section("Stair Stepper workouts") {
                if exporter.stairSessions.isEmpty {
                    Text("No Stair Stepper workouts yet.").foregroundStyle(.secondary)
                } else {
                    HStack {
                        Text("Date")
                        Spacer()
                        Text("Floors").padding(.trailing, 20)
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
                    ForEach(exporter.stairSessions.reversed()) { session in
                        NavigationLink {
                            StairWorkoutDetail(session: session, exporter: exporter)
                        } label: {
                            HStack {
                                Text(session.start.formatted(date: .abbreviated, time: .omitted))
                                Spacer()
                                Text(session.challengeFloors?.formatted() ?? "Pending")
                                    .monospacedDigit()
                                    .foregroundStyle(.secondary)
                            }
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel("\(session.start.formatted(date: .abbreviated, time: .omitted)), \(session.challengeFloors.map { "\($0) floors" } ?? "floors pending")")
                        }
                    }
                }
            }
        }
        .navigationTitle("Sisyphus Challenge")
        .task { await loadStairs() }
        .refreshable { await loadStairs(requestAccess: true) }
    }

    private func loadStairs(requestAccess: Bool = false) async {
        #if OUTWRK_ADMIN
        if requestAccess { await exporter.setup() } else { await exporter.refresh() }
        #else
        await exporter.refreshChallengeStairs(requestAccess: requestAccess)
        #endif
    }

    #if OUTWRK_ADMIN
    private var exportForm: some View {
        Form {
            Section("Workout export") {
                Button("Choose iCloud Drive folder") { exporter.choosingFolder = true }
                Button("Allow Health access and export now") {
                    Task { await exporter.setup() }
                }
                .disabled(exporter.busy)
                Text(exporter.status)
            }
            Section {
                Text("Exports daily workout summaries and a separate Everest stair-session file from August 10, 2026 onward.")
            }
        }
        .fileImporter(isPresented: $exporter.choosingFolder, allowedContentTypes: [.folder]) { result in
            do { try exporter.selectFolder(result.get()) }
            catch { exporter.status = error.localizedDescription }
        }
    }
    #endif
}

private struct StairWorkoutDetail: View {
    let session: EverestExport.Session
    @ObservedObject var exporter: WorkoutExporter

    var body: some View {
        let workout = exporter.stairSessions.first { $0.id == session.id } ?? session
        List {
            Section(workout.start.formatted(date: .abbreviated, time: .shortened)) {
                LabeledContent("Duration", value: Duration.seconds(workout.durationSeconds)
                    .formatted(.time(pattern: .hourMinuteSecond)))
                if let calories = workout.activeCalories {
                    LabeledContent("Active calories", value: calories.formatted(.number.precision(.fractionLength(0))) + " kcal")
                }
                if let heartRate = workout.averageHeartRate {
                    LabeledContent("Average heart rate", value: heartRate.formatted(.number.precision(.fractionLength(0))) + " bpm")
                }
                if let flights = workout.flights {
                    LabeledContent("Apple Health flights", value: flights.formatted())
                }
                NavigationLink {
                    FloorEditor(session: workout, exporter: exporter)
                } label: {
                    LabeledContent("Console floors", value: workout.consoleFloors?.formatted() ?? "Add floors")
                }
            }
        }
        .navigationTitle("Stair Stepper")
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct FloorEditor: View {
    let session: EverestExport.Session
    @ObservedObject var exporter: WorkoutExporter
    @Environment(\.dismiss) private var dismiss
    @State private var floors = ""

    var body: some View {
        Form {
            TextField("Console floors", text: $floors).keyboardType(.numberPad)
            Button("Save floors") {
                guard let count = Int(floors), count > 0 else { return }
                Task {
                    if await exporter.saveFloors(count, for: session) { dismiss() }
                }
            }
            .disabled((Int(floors) ?? 0) <= 0)
        }
        .navigationTitle("Console floors")
        .onAppear { floors = session.consoleFloors.map(String.init) ?? "" }
    }
}

private struct Day: Encodable {
    let workoutTypes: [UInt]
    let duration: Double
    let activeCalories: Double?
    let averageHeartRate: Double?
    let workoutCount: Int
    let heartRateMinutes: Double

    enum CodingKeys: String, CodingKey {
        case duration, activeCalories, averageHeartRate, workoutTypes, workoutCount, heartRateMinutes
    }

    func encode(to encoder: Encoder) throws {
        var fields = encoder.container(keyedBy: CodingKeys.self)
        try fields.encode(workoutTypes, forKey: .workoutTypes)
        try fields.encode(duration, forKey: .duration)
        try fields.encode(activeCalories, forKey: .activeCalories)
        try fields.encode(averageHeartRate, forKey: .averageHeartRate)
        try fields.encode(workoutCount, forKey: .workoutCount)
        try fields.encode(heartRateMinutes, forKey: .heartRateMinutes)
    }
}

private struct EverestExport: Encodable {
    struct Session: Encodable, Identifiable {
        let id: String
        let start: Date
        let end: Date
        let flights: Double?
        let consoleFloors: Int?
        var challengeFloors: Double? { consoleFloors.map(Double.init) ?? flights }
        let durationSeconds: Double
        let activeCalories: Double?
        let averageHeartRate: Double?
    }

    let sessions: [Session]
}

@MainActor
private final class WorkoutExporter: ObservableObject {
    @Published private(set) var stairSessions: [EverestExport.Session] = []
    @Published private(set) var stairsLoading = false
    private let floorKey = "everestConsoleFloors"

    #if OUTWRK_ADMIN
    static let admin = WorkoutExporter()
    @Published var status = "Choose a private folder in iCloud Drive."
    @Published private(set) var dieselStatus: String? = UserDefaults.standard.object(forKey: "diesel.pending") == nil
        ? nil : "Diesel update pending. Retrying…"
    @Published private(set) var dieselEnabled = UserDefaults.standard.object(forKey: "diesel.direct") as? Bool
        ?? (UserDefaults.standard.data(forKey: "outworkExportFolder") != nil)
    private var publishingDiesel = false
    private var publishAgain = false
    private var reconnect: NWPathMonitor?
    private let pendingKey = "diesel.pending"
    private var notificationRequested = false
    private let reminderID = "diesel.pending.reminder"

    func enableDieselAlerts() async {
        guard dieselEnabled, !notificationRequested else { return }
        notificationRequested = true
        let center = UNUserNotificationCenter.current()
        guard await center.notificationSettings().authorizationStatus == .notDetermined else { return }
        _ = try? await center.requestAuthorization(options: [.alert, .sound])
    }

    func setDieselEnabled(_ enabled: Bool) async {
        dieselEnabled = enabled
        UserDefaults.standard.set(enabled, forKey: "diesel.direct")
        guard enabled else {
            clearPendingDiesel()
            dieselStatus = nil
            return
        }
        do {
            try await store.requestAuthorization(toShare: [], read: [workoutType, energy, heart])
            observe()
            try await store.enableBackgroundDelivery(for: workoutType, frequency: .immediate)
            await enableDieselAlerts()
            await publishDiesel()
        } catch { dieselStatus = error.localizedDescription }
    }

    private func clearPendingDiesel() {
        reconnect?.cancel()
        reconnect = nil
        UserDefaults.standard.removeObject(forKey: pendingKey)
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [reminderID])
    }

    private func retryDieselOnReconnect() {
        guard reconnect == nil else { return }
        let monitor = NWPathMonitor()
        reconnect = monitor
        monitor.pathUpdateHandler = { [weak self] path in
            guard path.status == .satisfied else { return }
            Task { @MainActor in
                guard let self, self.reconnect != nil else { return }
                await self.publishDiesel()
            }
        }
        monitor.start(queue: .global(qos: .utility))
    }

    private func markDieselPending() async {
        let defaults = UserDefaults.standard
        guard defaults.object(forKey: pendingKey) == nil else { return }
        defaults.set(Date(), forKey: pendingKey)
        let content = UNMutableNotificationContent()
        content.title = "Diesel update pending"
        content.body = "Open Outwrk Admin to retry the workout upload."
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 1800, repeats: false)
        let request = UNNotificationRequest(identifier: reminderID, content: content, trigger: trigger)
        try? await UNUserNotificationCenter.current().add(request)
    }

    func publishDiesel() async {
        guard dieselEnabled else { return }
        guard !publishingDiesel else { publishAgain = true; return }
        publishingDiesel = true
        defer { publishingDiesel = false }
        repeat {
            publishAgain = false
            do {
                let now = Date()
                let today = challengeCalendar.startOfDay(for: now)
                let start = challengeCalendar.date(byAdding: .day, value: -6, to: today)!
                await markDieselPending()
                guard dieselEnabled else { return }
                let days = try await comparisonDays(from: start, until: now, requestAccess: false)
                guard dieselEnabled else { return }
                guard !days.isEmpty else {
                    clearPendingDiesel()
                    dieselStatus = "No workouts visible this week. Check Apple Health access if you expected results."
                    return
                }
                dieselStatus = "Uploading Diesel’s daily totals…"
                let token = try BoardCredential.loadForInsights() ?? BoardCredential.load()
                guard let token else { throw ChallengeError.dieselMembership }
                let payload = try JSONEncoder().encode(["days": days.mapValues(ComparisonDay.init)])
                let data = try await sendGroupRequest("diesel-days", token: token, method: "PUT", body: payload)
                let receipt = try JSONDecoder().decode(DieselReceipt.self, from: data)
                guard dieselEnabled else { return }
                clearPendingDiesel()
                dieselStatus = "Published " + receipt.updated.formatted(date: .abbreviated, time: .shortened)
            } catch {
                guard dieselEnabled else { return }
                dieselStatus = "Diesel update pending. " + error.localizedDescription
                retryDieselOnReconnect()
            }
        } while publishAgain && dieselEnabled
    }

    private struct DieselReceipt: Decodable {
        let updated: Date
        init(from decoder: Decoder) throws {
            let field = try decoder.container(keyedBy: CodingKeys.self)
            updated = try Date.ISO8601FormatStyle(includingFractionalSeconds: true).parse(field.decode(String.self, forKey: .updated))
        }
        private enum CodingKeys: String, CodingKey { case updated }
    }
    @Published var busy = false
    @Published var choosingFolder = false

    func refreshIfConfigured() async {
        guard HKHealthStore.isHealthDataAvailable(),
              UserDefaults.standard.data(forKey: folderKey) != nil else { return }
        await refresh()
    }
    #else
    @Published var status = "Sync stair workouts to log floors."
    #endif

    func saveFloors(_ count: Int, for session: EverestExport.Session) async -> Bool {
        guard let id = UUID(uuidString: session.id) else { return false }
        do {
            var edits = try EditableWorkout.loadEdits()
            edits[id] = Double(count)
            try EditableWorkout.saveEdits(edits)
        } catch {
            status = "Couldn’t save floors. Try again."
            return false
        }
        #if OUTWRK_ADMIN
        await refresh()
        #else
        await refreshChallengeStairs()
        #endif
        return true
    }

    func refreshChallengeStairs(requestAccess: Bool = false) async {
        guard HKHealthStore.isHealthDataAvailable() else {
            status = "Apple Health is unavailable on this device."
            return
        }
        guard !stairsLoading else { return }
        stairsLoading = true
        defer { stairsLoading = false }
        do {
            if requestAccess {
                try await store.requestAuthorization(toShare: [], read: [workoutType, heart, energy, flights])
            }
            let start = challengeCalendar.date(from: DateComponents(year: 2026, month: 8, day: 10))!
            let sessions = try await workoutSessions(from: start, until: Date(), activities: [.stairs, .stairClimbing])
            stairSessions = stairRecords(sessions)
            #if !OUTWRK_ADMIN
            status = stairSessions.isEmpty ? "No stair workouts were visible in Apple Health." : "Stair workouts synced."
            #endif
        } catch { status = error.localizedDescription }
    }

    private let store = HKHealthStore()
    private let workoutType = HKObjectType.workoutType()
    private let heart = HKQuantityType(.heartRate)
    private let energy = HKQuantityType(.activeEnergyBurned)
    private let flights = HKQuantityType(.flightsClimbed)
#if OUTWRK_ADMIN
    private let folderKey = "outworkExportFolder"
    private var observer: HKObserverQuery?
    private var exportAgain = false

    func selectFolder(_ url: URL) throws {
        guard url.startAccessingSecurityScopedResource() else { throw ExportError.folder }
        defer { url.stopAccessingSecurityScopedResource() }
        let bookmark = try url.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil)
        UserDefaults.standard.set(bookmark, forKey: folderKey)
        status = "Folder selected. Allow Health access and run the first export."
    }

    func setup() async {
        guard HKHealthStore.isHealthDataAvailable() else {
            status = "Apple Health is unavailable on this device."
            return
        }
        do {
            try await store.requestAuthorization(toShare: [], read: [workoutType, heart, energy, flights])
            observe()
            await refresh()
            try await store.enableBackgroundDelivery(for: workoutType, frequency: .immediate)
        } catch { status += " " + error.localizedDescription }
    }

    func observe() {
        guard observer == nil, HKHealthStore.isHealthDataAvailable(),
              dieselEnabled || UserDefaults.standard.data(forKey: folderKey) != nil else { return }
        let query = HKObserverQuery(sampleType: workoutType, predicate: nil) { [weak self] _, completion, error in
            Task { @MainActor in
                defer { completion() }
                guard error == nil else { return }
                await self?.publishDiesel()
                await self?.refreshIfConfigured()
            }
        }
        observer = query
        store.execute(query)
    }

    func refresh() async {
        guard HKHealthStore.isHealthDataAvailable() else { return }
        guard !busy else { exportAgain = true; return }
        busy = true
        defer { busy = false }
        repeat {
            exportAgain = false
            do {
                let (days, everest) = try await summaries()
                stairSessions = everest.sessions
                guard !days.isEmpty else {
                    status = "No workouts were visible to the app. Check Apple Health permissions."
                    return
                }
                guard UserDefaults.standard.data(forKey: folderKey) != nil else {
                    status = "Loaded \(stairSessions.count) stair workouts. Choose an iCloud Drive folder in Export to sync them."
                    continue
                }
                try write(days, as: "outwork-workouts.json")
                try write(everest, as: "everest-sessions.json")
                status = "Exported \(days.count) workout days and \(stairSessions.count) stair workouts."
            } catch { status = error.localizedDescription }
        } while exportAgain
    }

#endif

    func cardioPoints(from start: Date, until end: Date) async throws -> Double? {
        guard HKHealthStore.isHealthDataAvailable() else { throw ChallengeError.healthUnavailable }
        let runningDistance = HKQuantityType(.distanceWalkingRunning)
        let cyclingDistance = HKQuantityType(.distanceCycling)
        try await store.requestAuthorization(toShare: [], read: [workoutType, runningDistance, cyclingDistance])
        let sessions = try await workoutSessions(from: start, until: end)
        let points = sessions.compactMap { group -> Double? in
            guard let activity = group.first?.workoutActivityType else { return nil }
            let workouts = group.sorted { $0.duration > $1.duration }
            switch activity {
            case .running, .cycling:
                let distance = activity == .running ? runningDistance : cyclingDistance
                let meters = workouts.lazy.compactMap {
                    ($0.statistics(for: distance)?.sumQuantity() ?? $0.totalDistance)?.doubleValue(for: .meter())
                }.first { $0.isFinite && $0 > 0 }
                let metersPerPoint = RecordCategory.metersPerMile * (activity == .running ? 1 : 5)
                return meters.map { $0 / metersPerPoint }
            case .swimming, .rowing, .stairClimbing, .stairs:
                return workouts.first.map { $0.duration / (15 * 60) }
            default:
                return nil
            }
        }
        guard !points.isEmpty else { return nil }
        return (points.reduce(0, +) * 100).rounded() / 100
    }

    func dailyStepPoints(from start: Date, until end: Date, goal: Int) async throws -> Int? {
        let totals = try await dailyStepTotals(from: start, until: end)
        return totals.isEmpty ? nil : totals.count { $0 >= Double(goal) }
    }

    private func dailyStepTotals(from start: Date, until end: Date) async throws -> [Double] {
        try await dailyStepStatistics(from: start, until: end).map { $0.total }
    }

    func stepRecords() async throws -> [StepPeriod: [StepTotal]] {
        let start = leaderboardCalendar.date(from: DateComponents(year: 2007, month: 1, day: 1))!
        let days = try await dailyStepStatistics(from: start, until: Date())
        return StepPeriod.records(from: days.map { StepTotal(start: $0.start, count: Int($0.total.rounded())) })
    }

    private func dailyStepStatistics(from start: Date, until end: Date) async throws -> [(start: Date, total: Double)] {
        guard HKHealthStore.isHealthDataAvailable() else { throw ChallengeError.healthUnavailable }
        let steps = HKQuantityType(.stepCount)
        try await store.requestAuthorization(toShare: [], read: [steps])
        let predicate = HKQuery.predicateForSamples(withStart: start, end: end, options: .strictStartDate)
        let interval = DateComponents(calendar: challengeCalendar, timeZone: challengeCalendar.timeZone, day: 1)
        return try await withCheckedThrowingContinuation { continuation in
            let query = HKStatisticsCollectionQuery(quantityType: steps, quantitySamplePredicate: predicate,
                options: .cumulativeSum, anchorDate: start, intervalComponents: interval)
            query.initialResultsHandler = { _, collection, error in
                if let error {
                    continuation.resume(throwing: error)
                    return
                }
                var totals: [(start: Date, total: Double)] = []
                collection?.enumerateStatistics(from: start, to: end.addingTimeInterval(-0.001)) { stats, _ in
                    if let total = stats.sumQuantity()?.doubleValue(for: .count()) { totals.append((stats.startDate, total)) }
                }
                continuation.resume(returning: totals)
            }
            store.execute(query)
        }
    }

    func personalGoalProgress(_ goal: PersonalGoal, now: Date = Date()) async throws -> Double? {
        let end = min(goal.endExclusive, now)
        guard end > goal.start else { return nil }
        switch goal.kind {
        case .weight:
            try await authorizeWeightLoss()
            return try await weightLoss(from: goal.start, until: end)
        case .steps:
            let totals = try await dailyStepTotals(from: goal.start, until: end)
            guard !totals.isEmpty else { return nil }
            let lastDay = challengeCalendar.startOfDay(for: end.addingTimeInterval(-0.001))
            let days = challengeCalendar.dateComponents([.day], from: goal.start, to: lastDay).day ?? 0
            return totals.reduce(0, +) / Double(max(1, days + 1))
        case .calories:
            let measured = try await challengeCalories(from: goal.start, until: end)
            return measured.count > measured.missing ? measured.total : nil
        case .distance, .duration:
            let quantity = goal.kind == .distance ? goal.activity.distanceType : nil
            var types: Set<HKObjectType> = [workoutType]
            if let quantity { types.insert(quantity) }
            try await store.requestAuthorization(toShare: [], read: types)
            let workouts = try await workoutSessions(from: goal.start, until: end, activities: goal.activity.workoutTypes)
            let values = workouts.compactMap { group -> Double? in
                let ordered = group.sorted { $0.duration > $1.duration }
                if goal.kind == .duration { return ordered.first.map { $0.duration / 60 } }
                return workoutMeasurement(ordered) { workout in
                    let stats = quantity.flatMap { workout.statistics(for: $0)?.sumQuantity() }
                    return (stats ?? workout.totalDistance)?.doubleValue(for: .meter())
                }.map { $0.value / RecordCategory.metersPerMile }
            }
            return values.isEmpty ? nil : values.reduce(0, +)
        case .runTime, .runRecord:
            return try await personalGoalRun(goal.distance, from: goal.start, until: end)
        }
    }

    func personalGoalRun(_ distance: RecordCategory, from start: Date?, until end: Date) async throws -> Double? {
        let health = try await runningRecordSet(requestAccess: true, from: start, until: end, only: distance, includeWalks: false).all[distance]
        let entered = try personalEnteredRuns(for: distance).filter { record in
            record.date >= (start ?? .distantPast) && record.date < end
        }
        return (entered + [health].compactMap { $0 }).map(\.seconds).filter { $0.isFinite && $0 > 0 }.min()
    }

    func challengeCalories(from start: Date, until end: Date) async throws -> WorkoutCalories {
        guard HKHealthStore.isHealthDataAvailable() else { throw ChallengeError.healthUnavailable }
        try await store.requestAuthorization(toShare: [], read: [workoutType, energy])
        let sessions = try await workoutSessions(from: start, until: end)
        let calories = sessions.compactMap(activeCalories)
        return (calories.reduce(0, +), sessions.count - calories.count, sessions.count)
    }

    func authorizeHealthSync() async throws {
        guard HKHealthStore.isHealthDataAvailable() else { throw ChallengeError.healthUnavailable }
        var types: Set<HKObjectType> = [
            workoutType, energy, heart, HKQuantityType(.distanceWalkingRunning),
            HKQuantityType(.distanceCycling), flights, HKQuantityType(.stepCount), HKSeriesType.workoutRoute(),
            HKObjectType.activitySummaryType()
        ]
        if let rowingDistance { types.insert(rowingDistance) }
        try await store.requestAuthorization(toShare: [], read: types)
    }

    func moveRingCounts() async throws -> [MoveRingPeriod: [MoveRingCount]] {
        let calendar = leaderboardCalendar
        let end = Date()
        let start = calendar.date(from: DateComponents(year: 2015, month: 1, day: 1))!
        let fields: Set<Calendar.Component> = [.calendar, .year, .month, .day]
        let predicate = HKQuery.predicate(forActivitySummariesBetweenStart: calendar.dateComponents(fields, from: start),
                                          end: calendar.dateComponents(fields, from: end))
        let summaries: [HKActivitySummary] = try await withCheckedThrowingContinuation { continuation in
            let query = HKActivitySummaryQuery(predicate: predicate) { _, summaries, error in
                if let error { continuation.resume(throwing: error) }
                else { continuation.resume(returning: summaries ?? []) }
            }
            store.execute(query)
        }
        var closedByDate: [Date: Bool] = [:]
        for summary in summaries {
            let goal = summary.activeEnergyBurnedGoal.doubleValue(for: .kilocalorie())
            let energy = summary.activeEnergyBurned.doubleValue(for: .kilocalorie())
            guard goal.isFinite, goal > 0, energy.isFinite, energy >= 0,
                  let day = calendar.date(from: summary.dateComponents(for: calendar)),
                  day <= end else { continue }
            closedByDate[calendar.startOfDay(for: day), default: false] =
                closedByDate[calendar.startOfDay(for: day), default: false] || energy >= goal
        }
        guard !closedByDate.isEmpty else { return [:] }
        return Dictionary(uniqueKeysWithValues: MoveRingPeriod.allCases.map { period in
            let grouped = Dictionary(grouping: closedByDate) { day in
                calendar.dateInterval(of: period.component, for: day.key)?.start
            }
            let counts = grouped.compactMap { start, days -> MoveRingCount? in
                guard let start else { return nil }
                return MoveRingCount(start: start, count: days.count(where: { $0.value }))
            }.sorted { (-$0.count, $0.start) < (-$1.count, $1.start) }
            return (period, counts)
        })
    }

    func authorizeWeightLoss() async throws {
        try await store.requestAuthorization(toShare: [], read: [HKQuantityType(.bodyMass)])
    }

    private func weighIns(from start: Date?, until end: Date) async throws -> [HKQuantitySample] {
        let date = HKQuery.predicateForSamples(withStart: start, end: end, options: .strictStartDate)
        let query = HKSampleQueryDescriptor(predicates: [.quantitySample(type: HKQuantityType(.bodyMass), predicate: date)],
                                            sortDescriptors: [SortDescriptor(\.startDate)])
        return try await query.result(for: store).filter {
            let pounds = $0.quantity.doubleValue(for: .pound())
            return pounds.isFinite && pounds > 0 && $0.startDate < end
        }
    }

    private func poundsLost(_ first: HKQuantitySample, _ last: HKQuantitySample) -> Double? {
        guard first.startDate < last.startDate else { return nil }
        let difference = first.quantity.doubleValue(for: .pound()) - last.quantity.doubleValue(for: .pound())
        return max(0, (difference * 10).rounded() / 10)
    }

    func weightLoss(from start: Date, until end: Date) async throws -> Double? {
        let samples = try await weighIns(from: start, until: min(end, Date()))
        guard let first = samples.first, let last = samples.last else { return nil }
        return poundsLost(first, last)
    }

    func weightLossHistory() async throws -> [WeightLossPeriod: [WeightLossRecord]] {
        let samples = try await weighIns(from: nil, until: Date())
        var calendar = challengeCalendar
        calendar.firstWeekday = 2
        calendar.minimumDaysInFirstWeek = 4
        var records: [WeightLossPeriod: [WeightLossRecord]] = [:]
        for period in WeightLossPeriod.allCases {
            let groups = Dictionary(grouping: samples) { period.interval(for: $0.startDate, in: calendar)?.start }
            for (start, group) in groups {
                guard let start, let first = group.first, let last = group.last,
                      let pounds = poundsLost(first, last), pounds > 0 else { continue }
                records[period, default: []].append(WeightLossRecord(pounds: pounds, start: start))
            }
            records[period] = records[period].map {
                $0.sorted { (-$0.pounds, $0.start) < (-$1.pounds, $1.start) }
            }
        }
        return records
    }

    func currentPeriodCalories(until now: Date) async throws -> [Date: WorkoutCalories] {
        var calendar = challengeCalendar
        calendar.firstWeekday = 2
        let starts = Set([.weekOfYear, Calendar.Component.month, .year].compactMap {
            calendar.dateInterval(of: $0, for: now)?.start
        })
        guard let first = starts.min() else { return [:] }
        let groups = try await workoutSessions(from: first, until: now)
        return Dictionary(uniqueKeysWithValues: starts.map { start in
            let eligible = groups.filter { $0[0].startDate >= start }
            let calories = eligible.compactMap(activeCalories)
            return (start, (calories.reduce(0, +), eligible.count - calories.count, eligible.count))
        })
    }

    func comparisonDays(from start: Date, until end: Date, requestAccess: Bool = true) async throws -> [String: Day] {
        guard HKHealthStore.isHealthDataAvailable() else { throw ChallengeError.healthUnavailable }
        if requestAccess { try await store.requestAuthorization(toShare: [], read: [workoutType, energy, heart]) }
        let sessions = try await workoutSessions(from: start, until: end)
        return dailySummaries(sessions)
    }

    func runningRecords(requestAccess: Bool = true) async throws -> [RecordCategory: RunningRecord] {
        try await runningRecordSet(requestAccess: requestAccess).all
    }

    func runningRecordSet(
        requestAccess: Bool, from start: Date? = nil, until end: Date? = nil,
        only distanceGoal: RecordCategory? = nil, includeWalks: Bool = true
    ) async throws -> WorkoutRecordSet<RecordCategory, RunningRecord> {
        guard HKHealthStore.isHealthDataAvailable() else { throw ChallengeError.healthUnavailable }
        let distance = HKQuantityType(.distanceWalkingRunning)
        let routeType = HKSeriesType.workoutRoute()
        if requestAccess { try await store.requestAuthorization(toShare: [], read: [workoutType, distance, routeType]) }
        let running = HKQuery.predicateForWorkouts(with: .running)
        let activities = includeWalks ? NSCompoundPredicate(orPredicateWithSubpredicates: [
            running, HKQuery.predicateForWorkouts(with: .walking),
        ]) : running
        let predicate: NSPredicate
        if start != nil || end != nil {
            let window = HKQuery.predicateForSamples(withStart: start, end: end, options: .strictStartDate)
            predicate = NSCompoundPredicate(andPredicateWithSubpredicates: [activities, window])
        } else {
            predicate = activities
        }
        let query = HKSampleQueryDescriptor(predicates: [.workout(predicate)], sortDescriptors: [])
        let workouts = try await query.result(for: store)
        var records = WorkoutRecordSet<RecordCategory, RunningRecord>()

        let targets = distanceGoal.map { [$0] } ?? RecordCategory.allCases
        for workout in workouts {
            try Task.checkCancellation()
            guard workout.startDate >= (start ?? .distantPast), workout.startDate < (end ?? .distantFuture) else { continue }
            let elapsed = workout.endDate.timeIntervalSince(workout.startDate)
            guard elapsed > 0, workout.endDate <= min(end ?? .distantFuture, Date()) else { continue }
            let walking = workout.workoutActivityType == .walking
            let workoutLabel = walking ? " · logged as a walk" : ""
            let environment = workoutEnvironment(for: [workout])
            let day = leaderboardCalendar.startOfDay(for: workout.startDate)
            let total = (workout.statistics(for: distance)?.sumQuantity() ?? workout.totalDistance)?.doubleValue(for: .meter())
            if workout.duration.isFinite, workout.duration > 0, workout.duration <= elapsed {
                let longest = RunningRecord(seconds: workout.duration, date: workout.startDate, method: "Recorded workout duration" + workoutLabel)
                records.consider(longest, for: .longest, environment: environment, day: day,
                                 ranksBefore: RecordCategory.longest.ranksBefore)
            }
            if let total, total.isFinite, total > 0, total / elapsed <= 13 {
                let farthest = RunningRecord(seconds: elapsed, date: workout.startDate, method: walking ? "Whole walk" : "Whole run", meters: total)
                records.consider(farthest, for: .farthest, environment: environment, day: day,
                                 ranksBefore: RecordCategory.farthest.ranksBefore)
            }
            if let total, total < 995 { continue }

            let associated = HKQuery.predicateForObjects(from: workout)
            let samples = HKSampleQueryDescriptor(
                predicates: [.quantitySample(type: distance, predicate: associated)],
                sortDescriptors: []
            )
            let measurements = try await samples.result(for: store)
            let trace = RunningTrace(measurements.map {
                TimedDistance(start: $0.startDate.timeIntervalSince(workout.startDate),
                              end: $0.endDate.timeIntervalSince(workout.startDate),
                              meters: $0.quantity.doubleValue(for: .meter()))
            }, workoutLength: elapsed)

            var routeTraces: [RunningTrace]?
            for target in targets {
                guard let meters = target.targetMeters, total.map({ $0 + 5 >= meters }) ?? true else { continue }
                let candidate: RunningRecord
                if let time = trace.fastest(meters), target.acceptsEstimatedTime(time) {
                    candidate = RunningRecord(seconds: time, date: workout.startDate, method: "Estimated split" + workoutLabel)
                } else if let total, abs(total - meters) <= 5, total / elapsed <= 13 {
                    candidate = RunningRecord(seconds: elapsed, date: workout.startDate, method: walking ? "Whole walk" : "Whole run")
                } else {
                    if routeTraces == nil {
                        routeTraces = try await runningRouteTraces(for: workout, associated: associated, elapsed: elapsed)
                    }
                    if let time = routeTraces?.compactMap({ $0.fastest(meters) })
                        .filter(target.acceptsEstimatedTime).min() {
                        candidate = RunningRecord(seconds: time, date: workout.startDate, method: "GPS estimated split" + workoutLabel)
                    } else if let total, (meters...(meters * 1.02)).contains(total), total / elapsed <= 13 {
                        candidate = RunningRecord(seconds: elapsed, date: workout.startDate,
                                                  method: walking ? "Full time for a slightly longer walk" : "Full time for a slightly longer run")
                    } else {
                        continue
                    }
                }
                guard target.acceptsEstimatedTime(candidate.seconds) else { continue }
                records.consider(candidate, for: target, environment: environment, day: day, ranksBefore: target.ranksBefore)
            }
        }
        return records
    }

    private func runningRouteTraces(for workout: HKWorkout, associated: NSPredicate, elapsed: Double) async throws -> [RunningTrace] {
        let query = HKSampleQueryDescriptor(predicates: [.workoutRoute(associated)], sortDescriptors: [])
        var traces: [RunningTrace] = []
        do {
            for route in try await query.result(for: store) {
                var points: [CLLocation] = []
                for try await location in HKWorkoutRouteQueryDescriptor(route).results(for: store) {
                    points.append(location)
                }
                let ordered = points.sorted { $0.timestamp < $1.timestamp }
                let samples = zip(ordered, ordered.dropFirst()).map { previous, current in
                    let accurate = [previous, current].allSatisfy {
                        (0...25).contains($0.horizontalAccuracy) && CLLocationCoordinate2DIsValid($0.coordinate)
                    }
                    let start = previous.timestamp.timeIntervalSince(workout.startDate)
                    let end = current.timestamp.timeIntervalSince(workout.startDate)
                    let meters = accurate && end - start <= 15 ? current.distance(from: previous) : 0
                    return TimedDistance(start: start, end: end, meters: meters)
                }
                traces.append(RunningTrace(samples, workoutLength: elapsed))
            }
        } catch {
            try Task.checkCancellation()
            // A missing or unreadable route should not discard other workout results.
        }
        return traces
    }

    func calorieRecords() async throws -> [CaloriePeriod: CalorieRecord] {
        try await calorieHistory().compactMapValues(\.first)
    }

    func calorieHistory(requestAccess: Bool = true) async throws -> [CaloriePeriod: [CalorieRecord]] {
        guard HKHealthStore.isHealthDataAvailable() else { throw ChallengeError.healthUnavailable }
        if requestAccess { try await store.requestAuthorization(toShare: [], read: [workoutType, energy]) }
        let sessions = try await workoutSessions(from: .distantPast, until: Date())
        var calendar = challengeCalendar
        calendar.firstWeekday = 2
        var totals: [CaloriePeriod: [Date: Double]] = [:]
        var samples: [CalorieSample] = []

        for group in sessions {
            try Task.checkCancellation()
            let start = group[0].startDate
            if let calories = activeCalories(group), calories > 0 {
                for period in CaloriePeriod.allCases {
                    guard let component = period.calendarComponent,
                          let interval = calendar.dateInterval(of: component, for: start) else { continue }
                    totals[period, default: [:]][interval.start, default: 0] += calories
                }
            }

            // Select one recording per deduplicated workout for the hour score.
            for workout in group.sorted(by: { $0.duration > $1.duration }) {
                let predicate = HKQuery.predicateForObjects(from: workout)
                let query = HKSampleQueryDescriptor(
                    predicates: [.quantitySample(type: energy, predicate: predicate)],
                    sortDescriptors: []
                )
                let timed = try await query.result(for: store).compactMap { sample -> CalorieSample? in
                    let calories = sample.quantity.doubleValue(for: .kilocalorie())
                    let duration = sample.endDate.timeIntervalSince(sample.startDate)
                    guard duration >= 0, duration <= 300, sample.startDate >= workout.startDate,
                          sample.endDate <= workout.endDate, calories.isFinite, calories > 0 else { return nil }
                    return CalorieSample(end: sample.endDate, calories: calories)
                }
                guard timed.count > 1 else { continue }
                samples.append(contentsOf: timed)
                break
            }
        }
        var records = totals.mapValues { periods in
            periods.sorted { (-$0.value, $0.key) < (-$1.value, $1.key) }
                .map { CalorieRecord(start: $0.key, calories: $0.value) }
        }
        let hours = rankedRollingHours(samples)
        if !hours.isEmpty { records[.hour] = hours }
        return records
    }

    func cyclingRecords() async throws -> WorkoutRecordSet<CyclingMetric, CyclingRecord> {
        let distance = HKQuantityType(.distanceCycling)
        let groups = try await workoutSessions(from: .distantPast, until: Date(), activities: [.cycling])
        var records = WorkoutRecordSet<CyclingMetric, CyclingRecord>()
        for group in groups {
            try Task.checkCancellation()
            let ordered = group.sorted { $0.duration > $1.duration }
            let workout = ordered[0]
            let environment = workoutEnvironment(for: group)
            let meters = ordered.lazy.compactMap {
                ($0.statistics(for: distance)?.sumQuantity() ?? $0.totalDistance)?.doubleValue(for: .meter())
            }.first { $0.isFinite && $0 > 0 }
            let measuredHeartRate = workoutMeasurement(ordered, minimumDuration: WorkoutRecordMetric.heartRate.minimumDuration) {
                $0.statistics(for: self.heart)?.averageQuantity()?.doubleValue(for: .count().unitDivided(by: .minute()))
            }
            let results: [(CyclingMetric, Double?, Double?)] = [
                (.farthest, meters, nil), (.longest, workout.duration, nil), (.calories, activeCalories(ordered), nil),
                (.heartRate, measuredHeartRate?.value, measuredHeartRate?.duration),
            ]
            for (metric, value, duration) in results {
                guard let value, value.isFinite, value > 0 else { continue }
                let candidate = CyclingRecord(value: value, date: group[0].startDate, duration: duration)
                records.consider(candidate, for: metric, environment: environment,
                                 day: leaderboardCalendar.startOfDay(for: candidate.date)) {
                    (-$0.value, $0.date) < (-$1.value, $1.date)
                }
            }
        }
        return records
    }

    func workoutPerformanceRecords() async throws -> (
        records: WorkoutRecordSet<WorkoutPerformanceKey, WorkoutPerformance>, log: [EditableWorkout]
    ) {
        let activities: [HKWorkoutActivityType: WorkoutRecordActivity] = [
            .stairClimbing: .stairmaster, .stairs: .stairmaster, .elliptical: .elliptical,
            .basketball: .basketball, .tennis: .tennis, .highIntensityIntervalTraining: .hiit,
            .rowing: .indoorRowing, .yoga: .yoga,
        ]
        let groups = try await workoutSessions(from: .distantPast, until: Date(), activities: Array(activities.keys))
        let bpm = HKUnit.count().unitDivided(by: .minute())
        let rowingDistance = self.rowingDistance
        let steps = HKQuantityType(.stepCount)
        var records = WorkoutRecordSet<WorkoutPerformanceKey, WorkoutPerformance>()
        var log: [EditableWorkout] = []
        for group in groups {
            try Task.checkCancellation()
            guard let first = group.first, let activity = activities[first.workoutActivityType] else { continue }
            let ordered = group.sorted { $0.duration > $1.duration }
            let workout = ordered[0]
            let heartRate = workoutMeasurement(ordered, minimumDuration: WorkoutRecordMetric.heartRate.minimumDuration(for: activity)) {
                $0.statistics(for: self.heart)?.averageQuantity()?.doubleValue(for: bpm)
            }
            var values: [(WorkoutRecordMetric, Double?, Double)] = [
                (.duration, workout.duration, workout.duration),
                (.calories, activeCalories(ordered), workout.duration),
                (.heartRate, heartRate?.value, heartRate?.duration ?? 0),
            ]
            switch activity {
            case .stairmaster:
                let floors = workoutMeasurement(ordered, value: {
                    ($0.statistics(for: self.flights)?.sumQuantity() ?? $0.totalFlightsClimbed)?
                        .doubleValue(for: .count())
                })
                log.append(EditableWorkout(id: first.uuid, activity: activity, date: first.startDate,
                                           duration: workout.duration, measuredValue: floors?.value,
                                           measuredDuration: floors?.duration,
                                           activeCalories: values.first { $0.0 == .calories }?.1))
                if let floors {
                    values.append((.floors, floors.value, floors.duration))
                    values.append((.floorRate, floors.value * 60 / floors.duration, floors.duration))
                }
            case .indoorRowing, .elliptical:
                let distance: (HKWorkout) -> Double? = { workout in
                    let rowing = activity == .indoorRowing
                        ? rowingDistance.flatMap { workout.statistics(for: $0)?.sumQuantity() } : nil
                    return (rowing ?? workout.totalDistance)?.doubleValue(for: .meter())
                }
                let farthest = workoutMeasurement(ordered, value: distance)
                if let farthest {
                    values.append((.distance, farthest.value, farthest.duration))
                }
                if activity == .indoorRowing {
                    let speed = workoutMeasurement(ordered, minimumDuration: WorkoutRecordMetric.speed.minimumDuration, value: distance)
                        .map { WorkoutPerformance(value: $0.value / $0.duration, date: first.startDate, duration: $0.duration) }
                    log.append(EditableWorkout(id: first.uuid, activity: activity, date: first.startDate,
                                               duration: workout.duration, measuredValue: farthest?.value,
                                               measuredDuration: farthest?.duration, measuredSpeed: speed,
                                               activeCalories: values.first { $0.0 == .calories }?.1))
                    if let speed {
                        values.append((.speed, speed.value, speed.duration))
                    }
                } else if let count = workoutMeasurement(ordered, minimumDuration: WorkoutRecordMetric.stepRate.minimumDuration, value: {
                    $0.statistics(for: steps)?.sumQuantity()?.doubleValue(for: .count())
                }) {
                    values.append((.stepRate, count.value * 60 / count.duration, count.duration))
                }
            default:
                break
            }
            for (metric, value, duration) in values {
                guard let value, value.isFinite, value > 0 else { continue }
                let candidate = WorkoutPerformance(value: value, date: first.startDate, duration: duration)
                records.consider(candidate, for: WorkoutPerformanceKey(activity: activity, metric: metric),
                                 environment: .all, day: leaderboardCalendar.startOfDay(for: first.startDate)) {
                    (-$0.value, $0.date) < (-$1.value, $1.date)
                }
            }
        }
        return (records, log.sorted { $0.date > $1.date })
    }

    private var rowingDistance: HKQuantityType? {
        if #available(iOS 18.0, *) { return HKQuantityType(.distanceRowing) }
        return nil
    }

    private func workoutMeasurement(
        _ workouts: [HKWorkout], minimumDuration: Double? = nil, value: (HKWorkout) -> Double?
    ) -> (value: Double, duration: Double)? {
        for workout in workouts where workout.duration >= (minimumDuration ?? 0) {
            if let measured = value(workout), measured.isFinite, measured > 0 {
                return (measured, workout.duration)
            }
        }
        return nil
    }

    private func workoutEnvironment(for workouts: [HKWorkout]) -> WorkoutEnvironment {
        WorkoutEnvironment(indoorFlags: Set(workouts.compactMap {
            $0.metadata?[HKMetadataKeyIndoorWorkout] as? Bool
        }))
    }

    private func activeCalories(_ group: [HKWorkout]) -> Double? {
        group.sorted { $0.duration > $1.duration }.lazy.compactMap {
            ($0.statistics(for: self.energy)?.sumQuantity() ?? $0.totalEnergyBurned)?.doubleValue(for: .kilocalorie())
        }.first { $0.isFinite && $0 >= 0 }
    }

    private var publishingWorkoutAlerts = false

    func publishWorkoutAlerts(memberships: [OutwrkMembership]) async {
        guard !publishingWorkoutAlerts, !memberships.isEmpty else { return }
        publishingWorkoutAlerts = true
        defer { publishingWorkoutAlerts = false }
        var groups: [(String, Int)] = []
        for membership in memberships {
            guard UserDefaults.standard.bool(forKey: OutwrkWorkoutPush.shareKey(membership.token)),
                  let state = try? await OutwrkWorkoutPush.settings(membership.token),
                  let since = state.shareSince else { continue }
            groups.append((membership.token, since))
        }
        guard !groups.isEmpty else { return }
        let now = Date()
        guard let sessions = try? await workoutSessions(from: now.addingTimeInterval(-172_800), until: now) else { return }
        let recentCutoff = Int(now.timeIntervalSince1970) - 86_400
        for (token, since) in groups {
            let sentKey = "workoutAlertsPublished." + BoardCredential.preferenceID(token)
            var sent = UserDefaults.standard.dictionary(forKey: sentKey) as? [String: Int] ?? [:]
            sent = sent.filter { $0.value > recentCutoff }
            for workout in sessions.compactMap(\.first) {
                guard !Task.isCancelled, UserDefaults.standard.bool(forKey: OutwrkWorkoutPush.shareKey(token)),
                      ((try? BoardCredential.memberships()) ?? []).contains(where: { $0.token == token }) else { break }
                let endedAt = Int(workout.endDate.timeIntervalSince1970)
                guard endedAt > max(since, recentCutoff), workout.duration > 0 else { continue }
                let id = SHA256.hash(data: Data(workout.uuid.uuidString.utf8))
                    .map { String(format: "%02x", $0) }.joined()
                guard sent[id] == nil else { continue }
                let kind = OutwrkWorkoutPush.kind(workout.workoutActivityType)
                let alert = OutwrkWorkoutPush.Workout(id: id, endedAt: endedAt, kind: kind)
                do {
                    _ = try await sendGroupRequest("workout-alerts", token: token, method: "POST",
                                                   body: JSONEncoder().encode(alert))
                    sent[id] = endedAt
                } catch { break }
            }
            UserDefaults.standard.set(sent, forKey: sentKey)
        }
    }

    private func workoutSessions(from start: Date, until end: Date, activities: [HKWorkoutActivityType] = []) async throws -> [[HKWorkout]] {
        let date = HKQuery.predicateForSamples(withStart: start, end: end, options: .strictStartDate)
        let activityPredicates = activities.map { HKQuery.predicateForWorkouts(with: $0) }
        let predicate = activityPredicates.isEmpty ? date : NSCompoundPredicate(andPredicateWithSubpredicates: [
            date, NSCompoundPredicate(orPredicateWithSubpredicates: activityPredicates),
        ])
        let descriptor = HKSampleQueryDescriptor(predicates: [.workout(predicate)], sortDescriptors: [])
        let workouts = try await descriptor.result(for: store)
        // Group near-identical records across sources while preserving separate classes or intervals.
        var sessions: [[HKWorkout]] = []
        for workout in workouts.filter({ $0.duration > 0 && $0.startDate >= start && $0.startDate < end }).sorted(by: { $0.startDate < $1.startDate }) {
            if let index = sessions.lastIndex(where: { group in
                group.contains { candidate in
                    candidate.workoutActivityType == workout.workoutActivityType &&
                    abs(candidate.startDate.timeIntervalSince(workout.startDate)) <= 60 &&
                    abs(candidate.endDate.timeIntervalSince(workout.endDate)) <= 60
                }
            }) {
                sessions[index].append(workout)
            } else {
                sessions.append([workout])
            }
        }

        return sessions
    }

    private func dailySummaries(_ sessions: [[HKWorkout]]) -> [String: Day] {
        let bpm = HKUnit.count().unitDivided(by: .minute())
        let format = DateFormatter()
        format.calendar = challengeCalendar
        format.locale = Locale(identifier: "en_US_POSIX")
        format.timeZone = challengeCalendar.timeZone
        format.dateFormat = "yyyy-MM-dd"

        let byDay = Dictionary(grouping: sessions) { format.string(from: $0[0].startDate) }
        return byDay.mapValues { groups in
            var seconds = 0.0
            var calories = 0.0
            var calorieCount = 0
            var weightedHeartRate = 0.0
            var measuredSeconds = 0.0
            for group in groups {
                let ordered = group.sorted { $0.duration > $1.duration }
                let duration = ordered[0].duration
                seconds += duration
                if let kcal = activeCalories(ordered) {
                    calories += kcal
                    calorieCount += 1
                }
                if let average = ordered.lazy.compactMap({
                    $0.statistics(for: self.heart)?.averageQuantity()?.doubleValue(for: bpm)
                }).first {
                    weightedHeartRate += average * duration
                    measuredSeconds += duration
                }
            }
            let types = Set(groups.map { $0[0].workoutActivityType.rawValue }).sorted()
            let hasCalories = calorieCount == groups.count
            return Day(workoutTypes: types, duration: seconds / 60, activeCalories: hasCalories ? calories : nil,
                       averageHeartRate: measuredSeconds > 0 ? weightedHeartRate / measuredSeconds : nil,
                       workoutCount: groups.count, heartRateMinutes: measuredSeconds / 60)
        }
    }

    private func stairRecords(_ sessions: [[HKWorkout]]) -> [EverestExport.Session] {
        let bpm = HKUnit.count().unitDivided(by: .minute())
        let floors = UserDefaults.standard.dictionary(forKey: floorKey) as? [String: Int] ?? [:]
        let edits = (try? EditableWorkout.loadEdits()) ?? [:]
        return sessions.compactMap { group -> EverestExport.Session? in
            let type = group[0].workoutActivityType
            guard type == .stairClimbing || type == .stairs else { return nil }
            let ordered = group.sorted {
                if $0.startDate != $1.startDate { return $0.startDate < $1.startDate }
                return $0.uuid.uuidString < $1.uuid.uuidString
            }
            let workout = ordered[0]
            guard workout.endDate > workout.startDate else { return nil }
            let count = workoutMeasurement(group.sorted { $0.duration > $1.duration }) {
                ($0.statistics(for: self.flights)?.sumQuantity() ?? $0.totalFlightsClimbed)?.doubleValue(for: .count())
            }?.value
            let editedFloors = ordered.lazy.compactMap { edits[$0.uuid] }.first
                .flatMap { Int(exactly: $0) }
            return EverestExport.Session(id: workout.uuid.uuidString, start: workout.startDate,
                                         end: workout.endDate, flights: count,
                                         consoleFloors: editedFloors ?? ordered.lazy.compactMap { floors[$0.uuid.uuidString] }.first,
                                         durationSeconds: group.map(\.duration).max() ?? workout.duration,
                                         activeCalories: activeCalories(group),
                                         averageHeartRate: ordered.lazy.compactMap {
                                             $0.statistics(for: self.heart)?.averageQuantity()?.doubleValue(for: bpm)
                                         }.first)
        }
    }

#if OUTWRK_ADMIN
    private func summaries() async throws -> ([String: Day], EverestExport) {
        let start = challengeCalendar.date(from: DateComponents(year: 2026, month: 8, day: 10))!
        let sessions = try await workoutSessions(from: start, until: Date())
        return (dailySummaries(sessions), EverestExport(sessions: stairRecords(sessions)))
    }

    private func write<T: Encodable>(_ payload: T, as filename: String) throws {
        guard let bookmark = UserDefaults.standard.data(forKey: folderKey) else { throw ExportError.folder }
        var stale = false
        let folder = try URL(resolvingBookmarkData: bookmark, options: [.withoutUI],
                             relativeTo: nil, bookmarkDataIsStale: &stale)
        guard !stale, folder.startAccessingSecurityScopedResource() else { throw ExportError.folder }
        defer { folder.stopAccessingSecurityScopedResource() }

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(payload)
        var coordinationError: NSError?
        var writeError: Error?
        let destination = folder.appendingPathComponent(filename)
        NSFileCoordinator().coordinate(writingItemAt: destination, options: .forReplacing,
                                       error: &coordinationError) { url in
            do { try data.write(to: url, options: .atomic) }
            catch { writeError = error }
        }
        if let error = writeError { throw error }
        if let error = coordinationError { throw error }
    }
#endif


}

#if OUTWRK_ADMIN
private enum ExportError: LocalizedError {
    case folder
    var errorDescription: String? { "Choose an accessible folder in iCloud Drive." }
}

#endif

let challengeCalendar: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "America/Los_Angeles")!
    return calendar
}()

private struct SisyphusClimbArtwork: View {
    let progress: Double
    let portrait: UIImage?

    var body: some View {
        Canvas { context, size in
            func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
                CGPoint(x: size.width * x, y: size.height * y)
            }
            func polygon(_ points: [CGPoint]) -> Path {
                Path { path in
                    path.addLines(points)
                    path.closeSubpath()
                }
            }

            let base = point(0.24, 0.87)
            let summit = point(0.72, 0.25)
            let foothill = point(0, 0.95)
            let farSlope = point(0.83, 0.68)
            let ascent = CGFloat(progress)
            let anchor = CGPoint(x: base.x + (summit.x - base.x) * ascent,
                                 y: base.y + (summit.y - base.y) * ascent)
            let ochre = Color(red: 0.96, green: 0.70, blue: 0.38)
            let pale = Color(red: 1.0, green: 0.85, blue: 0.62)
            let sun = point(0.77, 0.28)
            context.fill(Path(ellipseIn: CGRect(x: sun.x - 26, y: sun.y - 26, width: 52, height: 52)),
                         with: .color(ochre.opacity(0.82)))
            context.fill(polygon([point(0, 0.88), point(0.16, 0.52), point(0.39, 0.82),
                                  point(0.58, 0.45), point(0.76, 0.67), point(0.91, 0.45),
                                  point(1, 0.62), point(1, 1), point(0, 1)]),
                         with: .color(.white.opacity(0.17)))
            context.fill(polygon([foothill, base, summit, farSlope, point(1, 0.88),
                                  point(1, 1), point(0, 1)]),
                         with: .color(Color(red: 0.31, green: 0.21, blue: 0.20)))
            context.fill(polygon([summit, point(0.63, 0.37), point(0.69, 0.35), point(0.72, 0.44),
                                  point(0.76, 0.40)]), with: .color(pale.opacity(0.8)))
            let trail = Path { path in
                path.move(to: base)
                path.addLine(to: summit)
            }
            context.stroke(trail, with: .color(pale.opacity(0.7)), style: StrokeStyle(lineWidth: 1, dash: [3, 4]))

            let scale = min(size.width / 290, 1.25)
            func pose(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
                CGPoint(x: anchor.x + x * scale, y: anchor.y + y * scale)
            }
            func limb(_ points: [CGPoint], width: CGFloat) {
                let path = Path { $0.addLines(points) }
                context.stroke(path, with: .color(pale),
                               style: StrokeStyle(lineWidth: width * scale, lineCap: .round, lineJoin: .round))
            }
            func ground(_ x: CGFloat) -> CGPoint {
                let (left, right) = x < base.x ? (foothill, base)
                    : x <= summit.x ? (base, summit) : (summit, farSlope)
                let offset = (x - left.x) / (right.x - left.x)
                return CGPoint(x: x, y: left.y + (right.y - left.y) * offset)
            }

            // Anchor the rock and both feet to the illustrated terrain at every elevation.
            let contact = pose(6, -13)
            let rockOffset = ground(contact.x).y - contact.y
            func rock(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
                let original = pose(x, y)
                return CGPoint(x: original.x, y: original.y + rockOffset)
            }
            func foot(_ offset: CGFloat) -> CGPoint {
                ground(pose(offset, 0).x)
            }

            context.fill(polygon([rock(-3, -34), rock(8, -37), rock(16, -33), rock(19, -24),
                                  rock(16, -16), rock(6, -13), rock(-4, -18), rock(-8, -26)]),
                         with: .color(ochre))
            context.fill(polygon([rock(8, -37), rock(16, -33), rock(19, -24), rock(16, -16),
                                  rock(6, -13), rock(9, -24)]), with: .color(.black.opacity(0.25)))
            limb([pose(-22, -23), pose(-29, -13), foot(-37), foot(-43)], width: 3.5)
            limb([pose(-22, -23), pose(-15, -16), foot(-23), foot(-17)], width: 3.5)
            limb([pose(-23, -23), pose(-14, -34)], width: 6)
            limb([pose(-15, -33), rock(-9, -30), rock(-5, -31)], width: 3)
            limb([pose(-14, -35), rock(-8, -37), rock(-3, -36)], width: 3)
            if let portrait {
                let side = 24 * scale
                let head = CGRect(origin: pose(-26, -58), size: CGSize(width: side, height: side))
                let outline = Path(ellipseIn: head)
                var clipped = context
                clipped.clip(to: outline)
                clipped.draw(Image(uiImage: portrait).resizable(), in: head)
                context.stroke(outline, with: .color(pale), lineWidth: max(1, scale))
            } else {
                context.fill(Path(ellipseIn: CGRect(origin: pose(-19, -45), size: CGSize(width: 8 * scale, height: 9 * scale))),
                             with: .color(pale))
            }
        }
        .frame(height: 174)
        .background(
            LinearGradient(colors: [Color(red: 0.19, green: 0.15, blue: 0.24), Color(red: 0.56, green: 0.32, blue: 0.24)],
                           startPoint: .top, endPoint: .bottom),
            in: RoundedRectangle(cornerRadius: 12)
        )
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .accessibilityHidden(true)
    }
}

enum ChallengeGame: String, CaseIterable, Identifiable {
    case sisyphus, roundRobin = "round-robin", weakLink = "weak-link", armyNavy = "army-navy"
    case groupWeight = "group-weight", calories = "calorie-standings", cardio = "cardio-points", steps = "daily-steps"
    var id: Self { self }

    var title: String {
        switch self {
        case .sisyphus: "Sisyphus"
        case .weakLink: "Weak Link"
        case .roundRobin: "Round-Robin"
        case .calories: "Calorie Standings"
        case .armyNavy: "Army vs Navy"
        case .groupWeight: "Group Weight Goal"
        case .cardio: "Cardio Points"
        case .steps: "Daily Steps"
        }
    }

    var format: String {
        switch self {
        case .sisyphus: "1 vs All"
        case .weakLink: "Teams of 2"
        case .roundRobin: "1 vs 1"
        case .calories: "Winner Takes All"
        case .armyNavy: "Team vs Team"
        case .groupWeight: "Shared Goal"
        case .cardio: "Individual, teams, or partners"
        case .steps: "Everyone vs Everyone"
        }
    }

    var description: String {
        switch self {
        case .sisyphus: "Face everyone each weekday. If anyone beats your workout calories, your climb restarts."
        case .weakLink: "Pair up. The lower of the two daily workout calorie totals becomes the team score."
        case .roundRobin: "Draw a random opponent each week and compete head to head on workout calories."
        case .armyNavy: "Join Army Red or Navy Blue. The team with the most combined workout calories wins."
        case .groupWeight: "Work toward a shared pounds-lost goal. Members choose whether to contribute."
        case .cardio: "Earn points for distance or workout time. Compete individually, on two teams, or in pairs."
        case .calories: "Compete for the highest active workout calorie total during the event."
        case .steps: "Hit the daily step goal to earn one point. The most points at the end wins."
        }
    }

    var symbol: String {
        switch self {
        case .sisyphus: "mountain.2.fill"
        case .weakLink: "link"
        case .roundRobin: "arrow.triangle.2.circlepath"
        case .calories: "trophy.fill"
        case .armyNavy: "flag.2.crossed.fill"
        case .groupWeight: "target"
        case .cardio: "figure.run.circle.fill"
        case .steps: "figure.walk.circle.fill"
        }
    }

    var color: Color {
        switch self {
        case .sisyphus: .green
        case .weakLink: .orange
        case .roundRobin: .blue
        case .calories: .purple
        case .armyNavy: .red
        case .groupWeight: .teal
        case .cardio: .indigo
        case .steps: .mint
        }
    }
}

private enum CardioFormat: String, Codable, CaseIterable, Identifiable {
    case individual, teams, partners
    var id: Self { self }

    var title: String {
        switch self {
        case .individual: "Everyone vs Everyone"
        case .teams: "Two Teams"
        case .partners: "Partners"
        }
    }
}

private struct ChallengeGroupContext {
    let token = try? BoardCredential.load()

    func check() throws {
        guard !Task.isCancelled, token == (try BoardCredential.load()) else { throw CancellationError() }
    }
}

private enum ChallengeAPI {
    struct DateRange: Codable {
        let start: String
        let end: String
        let goal: Int?
        let balanceByCalories: Bool?
        let climber: GroupMember?
        let isClimber: Bool?
        let cardioFormat: CardioFormat?
        let archivedOn: String?

        var label: String {
            "Starts " + Self.short(start) + " · Ends " + Self.short(end)
        }

        static func parse(_ day: String) -> Date? {
            try? Date(day, strategy: format)
        }

        static func key(_ date: Date) -> String { date.formatted(format) }

        private static let format = Date.ISO8601FormatStyle(timeZone: challengeCalendar.timeZone)
            .year().month().day().dateSeparator(.dash)

        private static func short(_ day: String) -> String {
            var format = Date.FormatStyle().month(.abbreviated).day().year()
            format.timeZone = challengeCalendar.timeZone
            return parse(day)?.formatted(format) ?? day
        }
    }

    enum Stage: String, Decodable, Identifiable {
        case available = "available", proposed = "proposed", inProgress = "in-progress", completed = "completed", archived
        var id: Self { self }

        var listTitle: String {
            self == .proposed ? "Upcoming Challenges" : title + " Challenges"
        }

        var listSymbol: String {
            switch self {
            case .proposed: "calendar"
            case .archived: "archivebox"
            default: "clock.arrow.circlepath"
            }
        }

        var title: String {
            switch self {
            case .available: "Available"
            case .proposed: "Proposed"
            case .inProgress: "In Progress"
            case .completed: "Completed"
            case .archived: "Archived"
            }
        }
    }

    struct Lifecycle: Decodable {
        let phase: Stage
        let joined: Bool
        let members: Int
        let joinedOn: String?
    }

    struct GroupMember: Codable, Identifiable {
        let id: String
        let name: String
    }

    struct Schedule: Decodable {
        let canEdit: Bool
        let members: [GroupMember]?
        let dates: [String: DateRange]
        let lifecycle: [String: Lifecycle]?
    }

    struct Saved: Decodable { let saved: Bool }
    private struct Failure: Decodable { let error: String }

    static func request<Result: Decodable>(_ route: String, body: Data? = nil,
                                            token suppliedToken: String? = nil,
                                            context: ChallengeGroupContext? = nil) async throws -> Result {
        try context?.check()
        guard let token = try suppliedToken ?? context?.token ?? BoardCredential.load() else {
            throw NSError(domain: "OutwrkChallenge", code: 1,
                          userInfo: [NSLocalizedDescriptionKey: "Join a private group in Records first."])
        }
        let url = URL(string: "https://cloudrouzan.com/api/outwork/" + route)!
        var request = URLRequest(url: url, timeoutInterval: 15)
        request.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
        if let body {
            request.httpMethod = "PUT"
            request.httpBody = body
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        let (data, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else {
            let text = (try? JSONDecoder().decode(Failure.self, from: data))?.error ?? "Challenge details are unavailable."
            throw NSError(domain: "OutwrkChallenge", code: 1, userInfo: [NSLocalizedDescriptionKey: text])
        }
        return try JSONDecoder().decode(Result.self, from: data)
    }
}

private struct ChallengeSignupView: View {
    @State private var groupContext = ChallengeGroupContext()
    let game: ChallengeGame
    let dates: ChallengeAPI.DateRange
    let exporter: WorkoutExporter
    let status: ChallengeAPI.Lifecycle?
    let updated: () async -> Void

    fileprivate struct Signup: Encodable {
        let challenge: String
        let join: Bool
        let start: String
        let end: String
        let goal: Int?
        let averageCalories: Double?
        let cardioFormat: CardioFormat?
    }

    @State private var working = false
    @State private var latest: ChallengeAPI.Lifecycle?
    @State private var message: String?
    @State private var shareBaseline = false

    var body: some View {
        let current = latest ?? status
        let joined = current?.joined ?? false
        List {
            Section("Proposed") {
                Text(dates.label)
                LabeledContent("Members signed up", value: (current?.members ?? 0).formatted())
                if let format = dates.cardioFormat { LabeledContent("Format", value: format.title) }
                if let goal = dates.goal {
                    if game == .steps { LabeledContent("Daily step goal", value: goal.formatted() + " steps") }
                    else { LabeledContent("Group goal", value: "\(goal) lb") }
                }
                if let climber = dates.climber { LabeledContent("Sisyphus", value: climber.name) }
                if dates.balanceByCalories == true {
                    Text("Teams are assigned at the start by alternating members ranked by their last 30 days of workout calories.")
                        .font(.footnote)
                }
            }
            Section {
                if current?.phase == .proposed || current == nil {
                    Button(joined ? "Withdraw signup" : "Join challenge") {
                        if !joined, dates.balanceByCalories == true { shareBaseline = true }
                        else { Task { await changeSignup(join: !joined) } }
                    }
                    .disabled(working)
                    if game == .sisyphus {
                        Text("Joining allows Outwrk to share your completed weekday workout calorie totals with this group during the event. Floor totals stay on your device.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                } else {
                    Text("Return to Challenges to open the event.")
                }
                if joined { Text("You’re signed up.") }
                if let message { Text(message).foregroundStyle(.secondary) }
                if working { ProgressView() }
            }
        }
        .navigationTitle(game.title)
        .refreshable { await refreshStatus() }
        .task { await refreshStatus() }
        .confirmationDialog("Use your workout history to balance the teams?", isPresented: $shareBaseline, titleVisibility: .visible) {
            Button("Share average and join") { Task { await changeSignup(join: true, withBaseline: true) } }
            Button("Join without an average") { Task { await changeSignup(join: true) } }
        } message: {
            Text("Outwrk shares only your average daily active workout calories from the last 30 completed Pacific days for team assignment. Members without an average are placed after ranked participants.")
        }
    }

    private func changeSignup(join: Bool, withBaseline: Bool = false) async {
        guard !working else { return }
        working = true
        message = nil
        defer { working = false }
        do {
            var baseline: Double?
            if withBaseline {
                let end = leaderboardCalendar.startOfDay(for: Date())
                let start = leaderboardCalendar.date(byAdding: .day, value: -30, to: end)!
                let score = try await exporter.challengeCalories(from: start, until: end)
                guard score.count > 0, score.missing == 0 else {
                    message = "No complete calorie history is available. You can still join without an average."
                    return
                }
                baseline = score.total / 30
            }
            let signup = Signup(challenge: game.rawValue, join: join, start: dates.start, end: dates.end,
                                goal: dates.goal, averageCalories: baseline, cardioFormat: dates.cardioFormat)
            let _: ChallengeAPI.Saved = try await ChallengeAPI.request("challenge-signup", body: JSONEncoder().encode(signup), context: groupContext)
            await refreshStatus()
            await updated()
        } catch { message = error.localizedDescription }
    }

    private func refreshStatus() async {
        do {
            let schedule: ChallengeAPI.Schedule = try await ChallengeAPI.request("challenge-dates", context: groupContext)
            latest = schedule.lifecycle?[game.rawValue]
        } catch { message = error.localizedDescription }
    }
}

private enum ChallengePickerSection: String, CaseIterable, Identifiable {
    case oneVsAll = "One vs All"
    case everyone = "Everyone vs Everyone"
    case twoTeams = "Two Big Teams"
    case partners = "Teams of Two"
    case headToHead = "Head to Head"
    case sharedGoal = "Shared Goal"

    var id: Self { self }

    var games: [ChallengeGame] {
        switch self {
        case .oneVsAll: [.sisyphus]
        case .everyone: [.steps, .calories]
        case .twoTeams: [.armyNavy]
        case .partners: [.weakLink]
        case .headToHead: [.roundRobin]
        case .sharedGoal: [.groupWeight]
        }
    }

    var cardioFormat: CardioFormat? {
        switch self {
        case .everyone: .individual
        case .twoTeams: .teams
        case .partners: .partners
        default: nil
        }
    }
}

private struct ChallengeDateEditor: View {
    @State private var groupContext = ChallengeGroupContext()
    let schedule: ChallengeAPI.Schedule?
    let updated: () async -> Void

    private struct Update: Encodable {
        let challenge: String
        let start: String
        let end: String
        let goal: Int?
        let climber: String?
        let balanceByCalories: Bool?
        let cardioFormat: CardioFormat?
    }

    private struct Archive: Encodable {
        let action = "archive"
        let challenge: String
        let start: String
        let end: String
        let goal: Int?
        let cardioFormat: CardioFormat?
    }

    @Environment(\.dismiss) private var dismiss
    @State private var game: ChallengeGame?
    @State private var start = Date()
    @State private var end = Date()
    @State private var goal = 50
    @State private var stepGoal = 10_000
    @State private var climber: String?
    @State private var balanceByCalories = true
    @State private var cardioFormat = CardioFormat.individual
    @State private var saving = false
    @State private var confirmingArchive = false
    @State private var error: String?

    var body: some View {
        NavigationStack {
            Form {
                if let game {
                    Text(game.description).foregroundStyle(.secondary)
                    if game == .groupWeight {
                        Picker("Group goal", selection: $goal) {
                            ForEach([50, 75, 100], id: \.self) { Text("\($0) lb").tag($0) }
                        }
                    }
                    if game == .steps {
                        TextField("Steps per day", value: $stepGoal, format: .number)
                            .keyboardType(.numberPad)
                    }
                    if game == .sisyphus {
                        Picker("Who is Sisyphus?", selection: $climber) {
                            Text("Choose a member").tag(String?.none)
                            ForEach(schedule?.members ?? []) { member in
                                Text(member.name).tag(Optional(member.id))
                            }
                        }
                    }
                    if game == .armyNavy {
                        Toggle("Balance teams by 30-day calories", isOn: $balanceByCalories)
                        Text("At the start, the ranked list alternates across Army and Navy. Ranked events close signup when play begins.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                    if game == .cardio {
                        Picker("Format", selection: $cardioFormat) {
                            ForEach(CardioFormat.allCases) { Text($0.title).tag($0) }
                        }
                        Text("Signups close at the start. Outwrk draws teams or pairs from the members who joined.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                    DatePicker("Start date", selection: $start, displayedComponents: .date)
                    DatePicker("End date", selection: $end, displayedComponents: .date)
                    Text("Dates are inclusive and use Pacific time. Group members can find the event in Challenges and choose to join.")
                        .font(.footnote).foregroundStyle(.secondary)
                    if let existing = schedule?.dates[game.rawValue], existing.archivedOn == nil {
                        Button("Archive challenge", role: .destructive) { confirmingArchive = true }
                            .disabled(saving)
                    }
                    if let error { Text(error) }
                } else {
                    ForEach(ChallengePickerSection.allCases) { section in
                        Section(section.rawValue) {
                            ForEach(section.games) { option in
                                challengeOption(option)
                            }
                            if let format = section.cardioFormat,
                               existingCardioFormat == nil || existingCardioFormat == format {
                                challengeOption(.cardio, format: format)
                            }
                        }
                    }
                }
            }
            .environment(\.timeZone, challengeCalendar.timeZone)
            .navigationTitle(game?.title ?? "Choose a Challenge")
            .confirmationDialog("Archive this challenge?", isPresented: $confirmingArchive, titleVisibility: .visible) {
                Button("Archive challenge", role: .destructive) { Task { await archive() } }
            } message: {
                Text("This closes signup and scoring for everyone in your group. Existing results are kept.")
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(game == nil ? "Cancel" : "Back") {
                        if game == nil { dismiss() } else { game = nil; error = nil }
                    }.disabled(saving)
                }
                if game != nil {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Save") { Task { await save() } }
                            .disabled(saving || challengeCalendar.startOfDay(for: end) < challengeCalendar.startOfDay(for: start)
                                      || (game == .sisyphus && climber == nil)
                                      || (game == .steps && !(1...100_000).contains(stepGoal)))
                    }
                }
            }
        }
    }

    private var existingCardioFormat: CardioFormat? {
        guard let dates = schedule?.dates[ChallengeGame.cardio.rawValue], dates.archivedOn == nil else { return nil }
        return dates.cardioFormat ?? .individual
    }

    private func challengeOption(_ option: ChallengeGame, format: CardioFormat? = nil) -> some View {
        Button {
            game = option
            loadDates(for: option)
            if let format { cardioFormat = format }
        } label: {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: option.symbol).foregroundStyle(option.color)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(option.title).font(.headline)
                    Text(option.description).font(.subheadline).foregroundStyle(.secondary)
                    if let dates = schedule?.dates[option.rawValue], dates.archivedOn == nil {
                        Text(dates.label).font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
        }
        .buttonStyle(.plain)
    }

    private func archive() async {
        guard !saving, let game, let dates = schedule?.dates[game.rawValue] else { return }
        saving = true
        error = nil
        defer { saving = false }
        do {
            let archive = Archive(challenge: game.rawValue, start: dates.start, end: dates.end,
                                  goal: dates.goal, cardioFormat: dates.cardioFormat)
            let _: ChallengeAPI.Saved = try await ChallengeAPI.request("challenge-dates", body: JSONEncoder().encode(archive), context: groupContext)
            await updated()
            dismiss()
        } catch {
            self.error = error.localizedDescription
        }
    }

    private func loadDates(for game: ChallengeGame) {
        let dates = schedule?.dates[game.rawValue]
        let defaultStart = (game == .cardio || game == .steps) ? leaderboardCalendar.date(byAdding: .day, value: 1, to: Date()) ?? Date() : Date()
        start = dates.flatMap { ChallengeAPI.DateRange.parse($0.start) } ?? defaultStart
        end = dates.flatMap { ChallengeAPI.DateRange.parse($0.end) }
            ?? challengeCalendar.date(byAdding: .day, value: 6, to: start) ?? start
        goal = game == .groupWeight ? dates?.goal ?? 50 : 50
        stepGoal = game == .steps ? dates?.goal ?? 10_000 : 10_000
        climber = dates?.climber?.id
        balanceByCalories = dates.map { $0.balanceByCalories == true } ?? true
        cardioFormat = dates?.cardioFormat ?? .individual
    }

    private func save() async {
        guard let game else { return }
        saving = true
        defer { saving = false }
        do {
            let update = Update(challenge: game.rawValue, start: ChallengeAPI.DateRange.key(start),
                                end: ChallengeAPI.DateRange.key(end), goal: game == .steps ? stepGoal : (game == .groupWeight ? goal : nil),
                                climber: game == .sisyphus ? climber : nil,
                                balanceByCalories: game == .armyNavy ? balanceByCalories : nil,
                                cardioFormat: game == .cardio ? cardioFormat : nil)
            let _: ChallengeAPI.Saved = try await ChallengeAPI.request("challenge-dates", body: JSONEncoder().encode(update), context: groupContext)
            await updated()
            dismiss()
        } catch { self.error = error.localizedDescription }
    }
}

enum ChallengeMedal: Int {
    case gold = 1, silver, bronze

    static func place<Score: Comparable>(for score: Score?, among scores: [Score]) -> Self? {
        guard let score else { return nil }
        return Self(rawValue: scores.count { $0 > score } + 1)
    }

    var icon: String {
        switch self {
        case .gold: "🥇"
        case .silver: "🥈"
        case .bronze: "🥉"
        }
    }

    var accessibilityLabel: String {
        switch self {
        case .gold: "First place"
        case .silver: "Second place"
        case .bronze: "Third place"
        }
    }
}

struct ChallengeStandingName: View {
    let name: String
    let medal: ChallengeMedal?

    var body: some View {
        HStack(spacing: 5) {
            if let medal {
                Text(medal.icon).font(.footnote)
            }
            Text(name)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(medal.map { "\($0.accessibilityLabel), \(name)" } ?? name)
    }
}

private struct DailyStepsChallenge: View {
    @State private var groupContext = ChallengeGroupContext()
    let exporter: WorkoutExporter

    private struct Standing: Decodable, Identifiable {
        let id: String
        let name: String
        let points: Int?
    }

    private struct Board: Decodable {
        let dates: ChallengeAPI.DateRange?
        let open: Bool
        let joined: Bool
        let rows: [Standing]
    }

    private struct Score: Encodable {
        let start: String
        let end: String
        let goal: Int
        let points: Int
    }

    @State private var board: Board?
    @State private var working = false
    @State private var confirmingShare = false
    @State private var message: String?

    var body: some View {
        List {
            if let board, let dates = board.dates, let goal = dates.goal {
                Section {
                    Text(dates.label)
                    LabeledContent("Daily step goal", value: goal.formatted() + " steps")
                    Text("Earn one point each Pacific day you hit the goal. The most points wins. Ties share first place.")
                        .font(.footnote).foregroundStyle(.secondary)
                    if dates.archivedOn != nil {
                        Text("This challenge is archived.")
                    } else if board.open && board.joined {
                        Button("Sync and share points") { confirmingShare = true }.disabled(working)
                        Text("You can still sync through the day after the event ends.")
                            .font(.footnote).foregroundStyle(.secondary)
                    } else if board.open {
                        Text("You didn’t sign up before the start.")
                    } else {
                        Text("Scoring is closed.")
                    }
                }
                Section("Standings") {
                    if board.rows.isEmpty { Text("No entries yet.") }
                    let scores = board.rows.compactMap(\.points)
                    ForEach(board.rows) { row in
                        LabeledContent {
                            Text(row.points.map { $0.formatted() + " pts" } ?? "Waiting for sync")
                        } label: {
                            ChallengeStandingName(name: row.name, medal: .place(for: row.points, among: scores))
                        }
                    }
                    if !board.open, let top = board.rows.first?.points {
                        let winners = board.rows.filter { $0.points == top }.map(\.name)
                        LabeledContent(winners.count == 1 ? "Winner" : "Tied for first",
                                       value: winners.formatted(.list(type: .and)))
                    }
                }
            } else if board != nil {
                Text("Ask your group organizer to create a Daily Steps challenge.")
            }
            if working { ProgressView() }
            if let message { Text(message).foregroundStyle(.secondary) }
        }
        .navigationTitle("Daily Steps")
        .task { await refresh() }
        .refreshable { await refresh() }
        .confirmationDialog("Share your Daily Steps points?", isPresented: $confirmingShare, titleVisibility: .visible) {
            Button("Sync & Share") { Task { await refresh(sharing: true) } }
        } message: {
            Text("Your group sees your points. Your step counts stay on your iPhone.")
        }
    }

    private func refresh(sharing: Bool = false) async {
        guard !working else { return }
        working = true
        message = nil
        defer { working = false }
        do {
            if sharing, let dates = board?.dates, let goal = dates.goal,
               let start = ChallengeAPI.DateRange.parse(dates.start), let last = ChallengeAPI.DateRange.parse(dates.end),
               let end = challengeCalendar.date(byAdding: .day, value: 1, to: last) {
                guard let points = try await exporter.dailyStepPoints(from: start, until: min(Date(), end), goal: goal) else {
                    message = "No step data available. Check that Outwrk can read Steps in Apple Health."
                    return
                }
                let score = Score(start: dates.start, end: dates.end, goal: goal, points: points)
                let _: ChallengeAPI.Saved = try await ChallengeAPI.request("daily-steps", body: JSONEncoder().encode(score), context: groupContext)
            }
            board = try await ChallengeAPI.request("daily-steps", context: groupContext)
        } catch {
            message = error.localizedDescription
        }
    }
}

private struct CardioPointsChallenge: View {
    @State private var groupContext = ChallengeGroupContext()
    let exporter: WorkoutExporter

    private struct Standing: Decodable, Identifiable {
        let id: String
        let name: String
        let points: Double
        let members: Int
        let submitted: Int
    }

    private struct Board: Decodable {
        let dates: ChallengeAPI.DateRange?
        let open: Bool
        let joined: Bool
        let team: String?
        let bye: Bool
        let rows: [Standing]
    }

    private struct Score: Encodable {
        let start: String
        let end: String
        let format: CardioFormat
        let points: Double
    }

    @State private var board: Board?
    @State private var working = false
    @State private var confirmShare = false
    @State private var message: String?

    var body: some View {
        List {
            Section("How to earn points") {
                LabeledContent("Running", value: "1 point per mile")
                LabeledContent("Biking", value: "1 point per 5 miles")
                LabeledContent("Swimming", value: "1 point per 15 min")
                LabeledContent("StairMaster", value: "1 point per 15 min")
                LabeledContent("Rowing", value: "1 point per 15 min")
            }
            if let board {
                if let dates = board.dates {
                    Section(dates.cardioFormat?.title ?? "Cardio Points") {
                        Text(dates.label)
                        if !board.open { Text("Scoring is closed.") }
                        else if board.bye { Text("You drew a bye.") }
                        else if !board.joined { Text("You didn’t sign up before the start.") }
                        else { Button("Sync and share points") { confirmShare = true }.disabled(working) }
                    }
                    Section("Standings") {
                        if board.rows.isEmpty { Text("No entries yet.") }
                        let scores = board.rows.filter { $0.submitted > 0 }.map(\.points)
                        ForEach(board.rows) { row in
                            VStack(alignment: .leading, spacing: 4) {
                                LabeledContent {
                                    Text(row.submitted > 0
                                         ? row.points.formatted(.number.precision(.fractionLength(0...2))) + " pts"
                                         : "Waiting for sync")
                                } label: {
                                    let medal: ChallengeMedal? = dates.cardioFormat == .individual && row.submitted > 0
                                        ? .place(for: row.points, among: scores) : nil
                                    ChallengeStandingName(name: row.name + (row.id == board.team ? " (You)" : ""), medal: medal)
                                }
                                if row.members > 1 {
                                    Text("\(row.submitted) of \(row.members) members synced")
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                } else {
                    Text("Ask your group organizer to create a Cardio Points challenge.")
                }
            }
            if let message { Text(message) }
            if working { ProgressView() }
        }
        .navigationTitle("Cardio Points")
        .refreshable { await refresh() }
        .task { await refresh() }
        .confirmationDialog("Share your Cardio Points with your group?", isPresented: $confirmShare, titleVisibility: .visible) {
            Button("Sync & Share") { Task { await refresh(sharing: true) } }
        }
    }

    private func refresh(sharing: Bool = false) async {
        guard !working else { return }
        working = true
        message = nil
        defer { working = false }
        do {
            if sharing, let dates = board?.dates, let format = dates.cardioFormat,
               let start = ChallengeAPI.DateRange.parse(dates.start),
               let end = ChallengeAPI.DateRange.parse(dates.end),
               let dayAfterEnd = leaderboardCalendar.date(byAdding: .day, value: 1, to: end) {
                guard let points = try await exporter.cardioPoints(from: start, until: min(Date(), dayAfterEnd)) else {
                    message = "No qualifying workouts with usable distance or duration were found."
                    return
                }
                let score = Score(start: dates.start, end: dates.end, format: format, points: points)
                let _: ChallengeAPI.Saved = try await ChallengeAPI.request("cardio-points", body: JSONEncoder().encode(score), context: groupContext)
            }
            board = try await ChallengeAPI.request("cardio-points", context: groupContext)
        } catch { message = error.localizedDescription }
    }
}

private struct GroupWeightChallenge: View {
    @State private var groupContext = ChallengeGroupContext()
    let exporter: WorkoutExporter

    private struct Board: Decodable {
        let dates: ChallengeAPI.DateRange?
        let open: Bool
        let pounds: Double?
        let contributors: Int
        let yours: Double?
        let reached: String?
    }

    private struct Submission: Encodable {
        let start: String
        let end: String
        let goal: Int
        let pounds: Double
    }

    @State private var board: Board?
    @State private var preview: Submission?
    @State private var working = false
    @State private var confirmShare = false
    @State private var message: String?

    var body: some View {
        List {
            if let board {
                if let dates = board.dates, let goal = dates.goal {
                    Section("Group progress") {
                        Text(dates.label)
                        LabeledContent("Goal", value: "\(goal) lb")
                        if let pounds = board.pounds {
                            ProgressView(value: min(pounds, Double(goal)), total: Double(goal)) {
                                Text(WeightLossRecord.display(pounds) + " pooled")
                            }
                        } else {
                            Text("The group total appears after two members share.")
                        }
                        LabeledContent("Contributors", value: board.contributors.formatted())
                        if let reached = board.reached, let start = ChallengeAPI.DateRange.parse(dates.start),
                           let finish = ChallengeAPI.DateRange.parse(reached),
                           let days = leaderboardCalendar.dateComponents([.day], from: start, to: finish).day {
                            Text("Goal first reached on day \(days + 1).").font(.headline)
                        }
                    }
                    Section("Your contribution") {
                        if let yours = board.yours {
                            LabeledContent("Last shared", value: WeightLossRecord.display(yours))
                        }
                        if board.open {
                            Button("Review my pounds lost") { Task { await prepare(dates, goal: goal) } }
                                .disabled(working)
                        } else {
                            Text("Contributions are accepted during the scheduled dates.")
                        }
                    }
                } else {
                    Text("Your organizer can set a goal and dates under Challenges → Dates.")
                }
            }
            if let message { Text(message) }
            if working { ProgressView() }
        }
        .navigationTitle("Group Weight Goal")
        .task { await refresh() }
        .refreshable { await refresh() }
        .confirmationDialog("Add your pounds lost to the group goal?", isPresented: $confirmShare, titleVisibility: .visible) {
            if let preview {
                Button("Share " + WeightLossRecord.display(preview.pounds)) { Task { await refresh(sharing: preview) } }
            }
        } message: {
            Text("The group sees the pooled total and contribution count. This replaces your last contribution. Your individual weigh-ins stay in Apple Health.")
        }
    }

    private func prepare(_ dates: ChallengeAPI.DateRange, goal: Int) async {
        guard !working, let start = ChallengeAPI.DateRange.parse(dates.start),
              let end = ChallengeAPI.DateRange.parse(dates.end),
              let endExclusive = leaderboardCalendar.date(byAdding: .day, value: 1, to: end) else { return }
        working = true
        message = nil
        defer { working = false }
        do {
            try await exporter.authorizeWeightLoss()
            guard let pounds = try await exporter.weightLoss(from: start, until: endExclusive) else {
                message = "Two Apple Health weigh-ins within the challenge dates are needed."
                return
            }
            preview = Submission(start: dates.start, end: dates.end, goal: goal, pounds: pounds)
            confirmShare = true
        } catch { message = error.localizedDescription }
    }

    private func refresh(sharing: Submission? = nil) async {
        guard !working else { return }
        working = true
        message = nil
        defer { working = false }
        do {
            if let sharing {
                let _: ChallengeAPI.Saved = try await ChallengeAPI.request("group-weight", body: JSONEncoder().encode(sharing), context: groupContext)
            }
            board = try await ChallengeAPI.request("group-weight", context: groupContext)
        } catch { message = error.localizedDescription }
    }
}

private struct ArmyNavyChallenge: View {
    @State private var groupContext = ChallengeGroupContext()
    let exporter: WorkoutExporter

    private enum Side: String, CaseIterable, Decodable, Identifiable {
        case army, navy

        var id: Self { self }
        var title: String { self == .army ? "Army Red" : "Navy Blue" }
        var color: Color { self == .army ? .red : .blue }
    }

    private struct Total: Decodable, Identifiable {
        let id: Side
        let members: Int
        let submitted: Int
        let calories: Double
    }

    private struct Board: Decodable {
        let dates: ChallengeAPI.DateRange?
        let open: Bool
        let canJoin: Bool
        let completed: Bool?
        let team: Side?
        let yours: Double?
        let teams: [Total]
    }

    private enum Action: String, Encodable { case join, score }
    private struct Submission: Encodable {
        let action: Action
        let start: String
        let end: String
        let calories: Double?
    }

    @State private var board: Board?
    @State private var working = false
    @State private var confirmShare = false
    @State private var message: String?

    var body: some View {
        List {
            Section {
                Text("Join to be assigned to one of two balanced teams. The team with the higher total of active workout calories wins.")
                if let dates = board?.dates {
                    Text(dates.label).font(.subheadline).foregroundStyle(.secondary)
                } else if board != nil {
                    Text("Your group organizer hasn’t set dates yet.").foregroundStyle(.secondary)
                }
            }
            if let board, board.dates != nil {
                Section("Team totals") {
                    ForEach(Side.allCases) { side in
                        let total = board.teams.first { $0.id == side }
                        VStack(alignment: .leading, spacing: 6) {
                            LabeledContent {
                                Text(formatted(total?.calories ?? 0)).monospacedDigit()
                            } label: {
                                Label(side.title, systemImage: "flag.fill").foregroundStyle(side.color)
                            }
                            Text("\(total?.submitted ?? 0) of \(total?.members ?? 0) members synced")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
                if let army = board.teams.first(where: { $0.id == .army }), army.submitted > 0,
                   let navy = board.teams.first(where: { $0.id == .navy }), navy.submitted > 0 {
                    let side = army.calories > navy.calories ? Side.army : Side.navy
                    Text(army.calories == navy.calories ? "Tied" :
                            "\(side.title) \(board.completed == true ? "wins" : "leads")")
                        .font(.headline)
                }
                Section("Your entry") {
                    if let team = board.team {
                        LabeledContent("Your team", value: team.title)
                        if let yours = board.yours { LabeledContent("Your contribution", value: formatted(yours)) }
                        if board.open {
                            Button("Sync and share event calories") { confirmShare = true }.disabled(working)
                        }
                    } else if board.canJoin {
                        Button("Join and get a team") { Task { await refresh(.join) } }.disabled(working)
                    }
                    if !board.open && board.canJoin { Text("Calorie sharing opens on the start date.") }
                    if board.completed == true { Text("This challenge has ended.") }
                    else if board.team == nil && !board.canJoin {
                        Text("This event’s teams were assigned from the members who signed up before the start.")
                    }
                }
            }
            if working { ProgressView() }
            if let message { Text(message) }
            Button("Refresh team totals") { Task { await refresh() } }.disabled(working)
        }
        .navigationTitle("Army vs Navy")
        .task { await refresh() }
        .refreshable { await refresh() }
        .confirmationDialog("Share your event calories with your team?", isPresented: $confirmShare, titleVisibility: .visible) {
            Button("Share calories") { Task { await refresh(.score) } }
        } message: {
            Text("Your private group can see the team totals.")
        }
    }

    private func formatted(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(0...2))) + " kcal"
    }

    private func refresh(_ action: Action? = nil) async {
        guard !working else { return }
        working = true
        message = nil
        defer { working = false }
        do {
            if let action, let dates = board?.dates {
                var calories: Double?
                if action == .score, let start = ChallengeAPI.DateRange.parse(dates.start),
                   let end = ChallengeAPI.DateRange.parse(dates.end),
                   let endExclusive = leaderboardCalendar.date(byAdding: .day, value: 1, to: end) {
                    let total = try await exporter.challengeCalories(from: start, until: min(Date(), endExclusive))
                    guard total.count > 0, total.missing == 0 else {
                        message = "A complete workout calorie total is needed to share your score."
                        return
                    }
                    calories = total.total
                }
                let submission = Submission(action: action, start: dates.start, end: dates.end, calories: calories)
                let _: ChallengeAPI.Saved = try await ChallengeAPI.request("army-navy", body: JSONEncoder().encode(submission), context: groupContext)
            }
            board = try await ChallengeAPI.request("army-navy", context: groupContext)
        } catch { message = error.localizedDescription }
    }
}

private struct CalorieEventView: View {
    @State private var groupContext = ChallengeGroupContext()
    let exporter: WorkoutExporter

    private struct Standing: Decodable, Identifiable {
        let name: String
        let value: Double
        var id: String { name }
    }
    private struct Board: Decodable {
        let dates: ChallengeAPI.DateRange
        let open: Bool
        let rows: [Standing]
    }
    private struct Submission: Encodable {
        let start: String
        let end: String
        let calories: Double
    }

    @State private var board: Board?
    @State private var confirmShare = false
    @State private var syncing = false
    @State private var message: String?

    var body: some View {
        List {
            if let board {
                Text(board.dates.label)
                if board.open {
                    Button("Sync and share event calories") { confirmShare = true }.disabled(syncing)
                }
                Section("Top 25") {
                    if board.rows.isEmpty { Text("No results shared yet.") }
                    let scores = board.rows.map(\.value)
                    ForEach(board.rows) { row in
                        LabeledContent {
                            Text(row.value.formatted(.number.precision(.fractionLength(0...2))) + " kcal")
                        } label: {
                            ChallengeStandingName(name: row.name, medal: .place(for: row.value, among: scores))
                        }
                    }
                }
            }
            if let message { Text(message) }
            if syncing { ProgressView() }
        }
        .navigationTitle("Calorie Standings")
        .task { await refresh() }
        .refreshable { await refresh() }
        .confirmationDialog("Share event calories with your group?", isPresented: $confirmShare, titleVisibility: .visible) {
            Button("Share calories") { Task { await refresh(sharing: true) } }
        }
    }

    private func refresh(sharing: Bool = false) async {
        guard !syncing else { return }
        syncing = true
        defer { syncing = false }
        message = nil
        do {
            if sharing, let dates = board?.dates, let start = ChallengeAPI.DateRange.parse(dates.start),
               let end = ChallengeAPI.DateRange.parse(dates.end),
               let endExclusive = challengeCalendar.date(byAdding: .day, value: 1, to: end) {
                let total = try await exporter.challengeCalories(from: start, until: min(Date(), endExclusive))
                guard total.count > 0, total.missing == 0 else {
                    message = "A complete workout calorie total is needed to share your score."
                    return
                }
                let score = Submission(start: dates.start, end: dates.end, calories: total.total)
                let _: ChallengeAPI.Saved = try await ChallengeAPI.request("calorie-event", body: JSONEncoder().encode(score), context: groupContext)
            }
            board = try await ChallengeAPI.request("calorie-event", context: groupContext)
        } catch { message = error.localizedDescription }
    }
}

private struct RoundRobinChallenge: View {
    let exporter: WorkoutExporter

    private struct PreviousMatch: Decodable {
        let opponent: String
        let yours: Double?
        let theirs: Double?
    }

    private struct Board: Decodable {
        let week: String
        let nextWeek: String
        let scoreStart: String
        let canEnter: Bool
        let open: Bool
        let phase: ChallengeAPI.Stage?
        let enrolled: Bool
        let opponent: String?
        let bye: Bool
        let opponentLeft: Bool
        let previous: PreviousMatch?
        let yours: Double?
        let theirs: Double?
    }

    private struct Enrollment: Encodable {
        let week: String
        let join: Bool
    }

    private struct Score: Encodable {
        let week: String
        let calories: Double
    }

    private struct Failure: Decodable { let error: String }

    @State private var board: Board?
    @State private var working = false
    @State private var confirmScore = false
    @State private var message: String?

    var body: some View {
        List {
            Text("Join for next week and get randomly matched with one person in your private group. The higher active workout calorie total wins. Weeks start Monday in Pacific time.")
            if let board {
                Section((board.phase == .completed ? "Final week · " : "This week · ") + board.week) {
                    if let opponent = board.opponent {
                        LabeledContent("You", value: calories(board.yours))
                        LabeledContent(opponent, value: calories(board.theirs))
                        if let yours = board.yours, let theirs = board.theirs {
                            Text(yours == theirs ? "Tied" :
                                 (yours > theirs ? (board.phase == .completed ? "You won" : "You’re ahead") :
                                    (board.phase == .completed ? "\(opponent) won" : "\(opponent) is ahead")))
                        }
                        if board.open {
                            Button("Sync and share weekly calories") { confirmScore = true }.disabled(working)
                        } else {
                            Text("This challenge is outside its scheduled dates.")
                        }
                    } else if board.bye {
                        Text("You have a bye this week.")
                    } else if board.opponentLeft {
                        Text("Your opponent left the group.")
                    } else {
                        Text("You didn’t enter this week’s draw.")
                    }
                }
                if let previous = board.previous {
                    Section("Last week") {
                        LabeledContent("You", value: calories(previous.yours))
                        LabeledContent(previous.opponent, value: calories(previous.theirs))
                        if let yours = previous.yours, let theirs = previous.theirs {
                            Text(yours == theirs ? "Tied" : (yours > theirs ? "You won" : "\(previous.opponent) won"))
                        } else {
                            Text("Match ended with a missing score.")
                        }
                    }
                }
                Section("Next week · " + board.nextWeek) {
                    Button(board.enrolled ? "Withdraw from next week" : "Join next week") {
                        Task { await refresh(enrollment: !board.enrolled) }
                    }.disabled(working || (!board.canEnter && !board.enrolled))
                    if board.enrolled { Text("You’re entered in the Monday draw.") }
                    if !board.canEnter { Text("Next week is outside this challenge’s scheduled dates.") }
                }
            }
            if let message { Text(message) }
            if working { ProgressView() }
            Button("Refresh matchup") { Task { await refresh() } }.disabled(working)
        }
        .navigationTitle("Round-Robin")
        .refreshable { await refresh() }
        .task { await refresh() }
        .confirmationDialog("Share your active workout calories with your opponent?", isPresented: $confirmScore, titleVisibility: .visible) {
            Button("Share calories") { Task { await refresh(shareScore: true) } }
        }
    }

    private func calories(_ value: Double?) -> String {
        value.map { $0.formatted(.number.precision(.fractionLength(0...2))) + " kcal" } ?? "Waiting for sync"
    }

    private func refresh(enrollment: Bool? = nil, shareScore: Bool = false) async {
        guard !working else { return }
        working = true
        message = nil
        defer { working = false }
        do {
            guard let token = try BoardCredential.load() else {
                board = nil
                message = "Join a private group in Records to play Round-Robin."
                return
            }
            if let enrollment, let board {
                let body = try JSONEncoder().encode(Enrollment(week: board.nextWeek, join: enrollment))
                _ = try await request(token, method: "PUT", body: body)
            }
            if shareScore, let board, let week = try? Date(
                board.scoreStart, strategy: Date.ISO8601FormatStyle(timeZone: challengeCalendar.timeZone)
                    .year().month().day().dateSeparator(.dash)
            ) {
                let total = try await exporter.challengeCalories(from: week, until: Date())
                guard total.count > 0, total.missing == 0 else {
                    message = "A complete workout calorie total is needed to share your score."
                    return
                }
                let body = try JSONEncoder().encode(Score(week: board.week, calories: total.total))
                _ = try await request(token, method: "POST", body: body)
            }
            board = try JSONDecoder().decode(Board.self, from: await request(token))
        } catch { message = error.localizedDescription }
    }

    private func request(_ token: String, method: String = "GET", body: Data? = nil) async throws -> Data {
        let url = URL(string: "https://cloudrouzan.com/api/outwork/round-robin")!
        var request = URLRequest(url: url, timeoutInterval: 15)
        request.httpMethod = method
        request.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
        if let body {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = body
        }
        let (data, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else {
            let description = (try? JSONDecoder().decode(Failure.self, from: data))?.error
            throw NSError(domain: "RoundRobin", code: 1,
                          userInfo: [NSLocalizedDescriptionKey: description ?? "Round-Robin is unavailable. Try again."])
        }
        return data
    }
}

private struct WeakLinkChallenge: View {
    let exporter: WorkoutExporter

    private struct Member: Decodable, Identifiable {
        let id: String
        let name: String
    }

    private struct Team: Decodable, Identifiable {
        let id: String
        let first: String
        let second: String
        let score: Double?
    }

    private struct Board: Decodable {
        let date: String
        let open: Bool
        let partner: String?
        let members: [Member]
        let teams: [Team]
    }

    private struct Submission: Encodable {
        let date: String
        let partner: String
        var calories: Double?
    }

    private struct Failure: Decodable { let error: String }

    @State private var board: Board?
    @State private var partner: String?
    @State private var working = false
    @State private var confirmPartner = false
    @State private var confirmScore = false
    @State private var confirmRestDay = false
    @State private var message: String?

    var body: some View {
        List {
            if let board {
                Section {
                    if !board.open {
                        Text("Weak Link is outside its scheduled dates.")
                    } else if let locked = board.partner {
                        LabeledContent("Your partner", value: board.members.first { $0.id == locked }?.name ?? "Unavailable")
                        Button("Sync and share today’s calories") { confirmScore = true }
                            .disabled(working || !board.members.contains { $0.id == locked })
                        Button("Share a rest day (0 kcal)") { confirmRestDay = true }
                            .disabled(working || !board.members.contains { $0.id == locked })
                    } else if board.members.isEmpty {
                        Text("Invite another member to your private group to form a team.")
                    } else {
                        Picker("Partner", selection: $partner) {
                            Text("Choose a partner").tag(String?.none)
                            ForEach(board.members) { member in
                                Text(member.name).tag(Optional(member.id))
                            }
                        }
                        Button("Confirm partner") { confirmPartner = true }
                            .disabled(working || partner == nil)
                    }
                } header: {
                    Text(board.date + " · Pacific time")
                } footer: {
                    Text("Choose each other to form a team for the day. Both partners must share calories before your score appears.")
                }
                Section("Daily standings") {
                    if board.teams.isEmpty { Text("No confirmed pairs yet.") }
                    ForEach(board.teams) { team in
                        LabeledContent(team.first + " & " + team.second,
                                       value: team.score.map { $0.formatted(.number.precision(.fractionLength(0...2))) + " kcal" }
                                           ?? "Waiting for sync")
                    }
                }
            }
            if let message { Text(message) }
            if working { ProgressView() }
            Button("Refresh standings") { Task { await update() } }.disabled(working)
        }
        .navigationTitle("Weak Link")
        .refreshable { await update() }
        .task { await update() }
        .confirmationDialog("Lock this partner for today?", isPresented: $confirmPartner, titleVisibility: .visible) {
            Button("Confirm partner") { Task { await update(submit: true) } }
        }
        .confirmationDialog("Share zero calories for today?", isPresented: $confirmRestDay, titleVisibility: .visible) {
            Button("Share rest day") { Task { await update(submit: true, restDay: true) } }
        }
        .confirmationDialog("Share today’s workout calories?", isPresented: $confirmScore, titleVisibility: .visible) {
            Button("Share calories") { Task { await update(submit: true, shareCalories: true) } }
        } message: {
            Text("Your team’s score is the lower of the two totals. Group members can see the team result.")
        }
    }

    private func update(submit: Bool = false, shareCalories: Bool = false, restDay: Bool = false) async {
        guard !working else { return }
        working = true
        message = nil
        defer { working = false }
        do {
            guard let token = try BoardCredential.load() else {
                board = nil
                message = "Join a private group in Records to play Weak Link."
                return
            }
            if submit, let board, let selected = board.partner ?? partner {
                var entry = Submission(date: board.date, partner: selected)
                if shareCalories {
                    let now = Date()
                    let start = challengeCalendar.startOfDay(for: now)
                    let score = try await exporter.challengeCalories(from: start, until: now)
                    guard score.count > 0, score.missing == 0 else {
                        message = "No complete workout calorie total is available. Log a workout or share a rest day."
                        return
                    }
                    entry.calories = score.total
                }
                if restDay { entry.calories = 0 }
                _ = try await request(token: token, submission: entry)
            }
            board = try JSONDecoder().decode(Board.self, from: await request(token: token))
        } catch { message = error.localizedDescription }
    }

    private func request(token: String, submission: Submission? = nil) async throws -> Data {
        let url = URL(string: "https://cloudrouzan.com/api/outwork/weak-link")!
        var request = URLRequest(url: url, timeoutInterval: 15)
        request.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
        if let submission {
            request.httpMethod = "PUT"
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONEncoder().encode(submission)
        }
        let (data, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else {
            let description = (try? JSONDecoder().decode(Failure.self, from: data))?.error
            throw NSError(domain: "WeakLink", code: 1,
                          userInfo: [NSLocalizedDescriptionKey: description ?? "Weak Link is unavailable. Try again."])
        }
        return data
    }
}

private struct SisyphusChallenge: View {
    @ObservedObject var exporter: WorkoutExporter
    let dates: ChallengeAPI.DateRange?
    let signup: ChallengeAPI.Lifecycle?
    let membershipToken: String?
    let useLegacyEnrollment: Bool
    let refreshSchedule: () async -> Void
    @State private var joinedLocally: Bool?
    @AppStorage("sisyphusEnrolledDate") private var enrolledDate = ""
    @AppStorage("sisyphusLastLoss") private var lastLoss = ""
    @AppStorage("sisyphusRestartHistory") private var storedRestarts = Data()
    @AppStorage("sisyphusPortrait") private var portraitData = Data()
    @State private var portraitSelection: PhotosPickerItem?
    @State private var portraitError: String?
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("autoShareDieselWeightLoss") private var autoShareWeightLoss = false
    @State private var confirming = false
    @State private var confirmingLeave = false
    @State private var syncing = false
    @State private var status: String?
    @State private var sharedRestarts: [Restart] = []

    private struct DailyScore: Encodable {
        let date: String
        let calories: Double
    }

    private struct ScoreBatch: Encodable { let days: [DailyScore] }
    private struct Restart: Codable, Identifiable {
        let date: String
        let challenger: String?
        var id: String { date }
    }

    private struct Result: Decodable {
        let lastLoss: String?
        let restarts: [Restart]?
    }

    private var isClimber: Bool { dates?.isClimber ?? true }
    private var legacyDate: String? {
        useLegacyEnrollment && !enrolledDate.isEmpty && matchesEvent(enrolledDate) ? enrolledDate : nil
    }

    private var joined: Bool { joinedLocally ?? (signup?.joined == true || legacyDate != nil) }
    private var canSync: Bool { dates?.archivedOn == nil }

    private var restartHistory: [Restart] {
        if dates?.climber != nil || !useLegacyEnrollment { return sharedRestarts }
        var entries = (try? JSONDecoder().decode([Restart].self, from: storedRestarts)) ?? []
        if !lastLoss.isEmpty && !entries.contains(where: { $0.date == lastLoss }) {
            entries.append(Restart(date: lastLoss, challenger: nil))
        }
        for restart in sharedRestarts where !entries.contains(where: { $0.date == restart.date }) { entries.append(restart) }
        return entries.filter { matchesEvent($0.date) }.sorted { $0.date > $1.date }
    }

    private func displayDate(_ key: String) -> String {
        guard let date = Self.dateFormat.date(from: key) else { return key }
        let format = DateFormatter()
        format.timeZone = challengeCalendar.timeZone
        format.dateStyle = .medium
        return format.string(from: date)
    }

    private static let dateFormat: DateFormatter = {
        let format = DateFormatter()
        format.calendar = challengeCalendar
        format.locale = Locale(identifier: "en_US_POSIX")
        format.timeZone = challengeCalendar.timeZone
        format.dateFormat = "yyyy-MM-dd"
        return format
    }()

    private func dateKey(_ date: Date) -> String { Self.dateFormat.string(from: date) }

    private func matchesEvent(_ date: String) -> Bool {
        dates.map { $0.start <= date && date <= $0.end } ?? true
    }

    private var floorTotals: (current: Double, total: Double) {
        guard isClimber, let start = dates?.start ?? (joined ? enrolledDate : nil) else { return (0, 0) }
        let lastRestart = restartHistory.first?.date ?? ""
        var current = 0.0
        var total = 0.0
        for session in exporter.stairSessions {
            let day = dateKey(session.start)
            guard let floors = session.challengeFloors, day >= start, matchesEvent(day),
                  dates?.archivedOn.map({ day <= $0 }) ?? true, Self.isWeekday(session.start) else { continue }
            total += floors
            if day > lastRestart { current += floors }
        }
        return (current, total)
    }

    private static func isWeekday(_ date: Date) -> Bool {
        (2...6).contains(challengeCalendar.component(.weekday, from: date))
    }

    var body: some View {
        let floors = floorTotals
        let feetPerFloor = 10.0
        let summitFeet = 8848.86 / 0.3048
        let floorsToVictory = Int(ceil(summitFeet / feetPerFloor))
        let feet = floors.current * feetPerFloor
        let progress = min(feet / summitFeet, 1)
        VStack(alignment: .leading, spacing: 12) {
            if let climber = dates?.climber {
                LabeledContent("Sisyphus", value: isClimber ? "You" : climber.name)
                if !isClimber {
                    Text("You’re a challenger. Share your weekday workout calories to compete against the climber.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            if isClimber {
                SisyphusClimbArtwork(progress: progress, portrait: UIImage(data: portraitData))
                HStack {
                    PhotosPicker(selection: $portraitSelection, matching: .images) {
                        Label(portraitData.isEmpty ? "Add your photo" : "Change your photo", systemImage: "person.crop.circle")
                    }
                    if !portraitData.isEmpty {
                        Spacer(minLength: 8)
                        Button("Remove photo") {
                            portraitSelection = nil
                            portraitData = Data()
                            portraitError = nil
                        }
                    }
                }
                .font(.footnote)
                .buttonStyle(.borderless)
                if let portraitError {
                    Text(portraitError).font(.footnote).foregroundStyle(.secondary)
                }
                Text("\(feet.formatted(.number.precision(.fractionLength(0)))) ft · \(progress.formatted(.percent.precision(.fractionLength(1)))) of Everest")
                    .font(.headline)
                LabeledContent("Floors on this climb", value: floors.current.formatted(.number.precision(.fractionLength(0...1))))
                LabeledContent("Total challenge floors", value: floors.total.formatted(.number.precision(.fractionLength(0...1))))
                LabeledContent("Floors to victory", value: floorsToVictory.formatted())
                if !joined && dates != nil {
                    Text("Preview from your logged workouts. Join to sync scores with the group.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                Text("Weekday floors from your workout log move the boulder. A higher active workout calorie score from a group challenger sends it back to base the next challenge day. Ties keep your progress.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            Text("Monday–Friday · Pacific time · Estimated at 10 ft per floor")
                .font(.caption).foregroundStyle(.secondary)
            if !Self.isWeekday(Date()) { Text("Weekend pause").font(.subheadline.bold()) }
            LabeledContent("Restarts", value: restartHistory.count.formatted())
            if !restartHistory.isEmpty {
                DisclosureGroup("Restart history") {
                    ForEach(restartHistory) { restart in
                        if let challenger = restart.challenger {
                            Text("Knocked down by \(challenger) on \(displayDate(restart.date))")
                        } else {
                            Text("Restart recorded on \(displayDate(restart.date))")
                        }
                    }
                    .font(.footnote)
                }
            }
            if dates?.archivedOn != nil {
                Text("This challenge is archived.").foregroundStyle(.secondary)
            } else if !joined {
                Button("Join Sisyphus Challenge") { confirming = true }
                    .disabled(!matchesEvent(dateKey(Date())))
            } else {
                Button(syncing ? "Syncing…" : "Sync challenge scores") {
                    Task { await sync() }
                }.disabled(syncing)
                Button("Leave challenge", role: .destructive) { confirmingLeave = true }.disabled(syncing)
            }
            if let status { Text(status).font(.footnote).foregroundStyle(.secondary) }
        }
        .confirmationDialog("Share weekday calorie totals with your private group?", isPresented: $confirming, titleVisibility: .visible) {
            Button("Join and share") { Task { await sync(enrolling: true) } }
        } message: {
            Text("Outwrk shares completed weekdays’ active workout calories after you join. Floor totals stay on your device.")
        }
        .confirmationDialog("Leave Sisyphus Challenge?", isPresented: $confirmingLeave, titleVisibility: .visible) {
            Button("Leave challenge", role: .destructive) {
                Task { await leaveChallenge() }
            }
        } message: {
            Text("Future scores stop syncing. Previously shared results stay with the group, and you can rejoin during the event.")
        }
        .onChange(of: joined && isClimber && progress >= 1, initial: true) { _, reached in
            if reached, let token = try? BoardCredential.load(), token == membershipToken {
                UserDefaults.standard.set(dateKey(Date()), forKey: "outwrk.sisyphusBadge")
            }
        }
        .task(id: portraitSelection) {
            guard let selection = portraitSelection else { return }
            portraitError = nil
            do {
                guard let selected = try await selection.loadTransferable(type: Data.self),
                      let thumbnail = Self.cropPortrait(selected) else {
                    if !Task.isCancelled { portraitError = "Choose a different photo and try again." }
                    return
                }
                guard !Task.isCancelled else { return }
                portraitData = thumbnail
            } catch {
                if !Task.isCancelled { portraitError = "Couldn’t load your photo. Try again." }
            }
        }
        .task {
            if canSync && joined { await sync() }
            else if joined, let token = try? BoardCredential.load(),
                    let data = try? await request(token: token),
                    let result = try? JSONDecoder().decode(Result.self, from: data) {
                sharedRestarts = result.restarts ?? []
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active && canSync && joined { Task { await sync() } }
        }
    }

    private static func cropPortrait(_ data: Data) -> Data? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: 512,
              ] as CFDictionary) else { return nil }

        let side = min(thumbnail.width, thumbnail.height)
        let square = CGRect(x: (thumbnail.width - side) / 2, y: (thumbnail.height - side) / 2,
                            width: side, height: side)
        guard let cropped = thumbnail.cropping(to: square) else { return nil }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let size = CGSize(width: 128, height: 128)
        return UIGraphicsImageRenderer(size: size, format: format).jpegData(withCompressionQuality: 0.85) { _ in
            UIImage(cgImage: cropped).draw(in: CGRect(origin: .zero, size: size))
        }
    }

    @MainActor
    private func sync(enrolling: Bool = false) async {
        guard !syncing, canSync, enrolling || joined else { return }
        syncing = true
        defer { syncing = false }
        do {
            guard let token = try BoardCredential.load() else {
                status = "Join a private group in Records first."
                return
            }
            let now = Date()
            await exporter.refreshChallengeStairs(requestAccess: enrolling)
            guard token == (try BoardCredential.load()), !Task.isCancelled else { return }
            if enrolling, let dates {
                try await setSignup(true, dates: dates, token: token)
                guard token == (try BoardCredential.load()), !Task.isCancelled else { return }
                joinedLocally = true
                await refreshSchedule()
            }
            let start = enrolling ? dateKey(now) : (signup?.joinedOn ?? legacyDate ?? dateKey(now))
            let midnight = challengeCalendar.startOfDay(for: now)
            let scoreDates = (0..<14).reversed().compactMap {
                challengeCalendar.date(byAdding: .day, value: -$0, to: midnight)
            }.filter { $0 < midnight && Self.isWeekday($0) && dateKey($0) >= start && matchesEvent(dateKey($0)) }
            let summaries = try await exporter.comparisonDays(from: scoreDates.first ?? midnight, until: now)
            let days = scoreDates.compactMap { date -> DailyScore? in
                let key = dateKey(date)
                if let summary = summaries[key] {
                    return summary.activeCalories.map { DailyScore(date: key, calories: $0) }
                }
                // A blank HealthKit result can mean access was denied.
                return summaries.isEmpty ? nil : DailyScore(date: key, calories: 0)
            }
            guard token == (try BoardCredential.load()), !Task.isCancelled else { return }
            _ = try await request(token: token, body: JSONEncoder().encode(ScoreBatch(days: days)))
            let result = try JSONDecoder().decode(Result.self, from: await request(token: token))
            guard token == (try BoardCredential.load()), !Task.isCancelled else { return }
            if enrolling && dates == nil { enrolledDate = start }
            if dates?.climber != nil || !useLegacyEnrollment {
                sharedRestarts = result.restarts ?? []
            } else {
                var entries = Dictionary(uniqueKeysWithValues: restartHistory.map { ($0.date, $0) })
                for restart in result.restarts ?? [] where restart.date >= start {
                    entries[restart.date] = restart
                }
                storedRestarts = try JSONEncoder().encode(entries.values.sorted { $0.date > $1.date })
                if let loss = result.lastLoss, loss >= start {
                    lastLoss = matchesEvent(lastLoss) ? max(lastLoss, loss) : loss
                }
            }
            status = days.isEmpty ? "No complete weekday calorie totals to share yet." : "Weekday scores synced."
        } catch {
            status = "Couldn’t sync challenge scores. Try again when Apple Health and the leaderboard are available."
        }
    }

    private func setSignup(_ join: Bool, dates: ChallengeAPI.DateRange, token: String) async throws {
        let signup = ChallengeSignupView.Signup(challenge: "sisyphus", join: join, start: dates.start,
                                               end: dates.end, goal: dates.goal, averageCalories: nil, cardioFormat: nil)
        let _: ChallengeAPI.Saved = try await ChallengeAPI.request("challenge-signup",
            body: JSONEncoder().encode(signup), token: token)
    }

    private func leaveChallenge() async {
        guard !syncing else { return }
        syncing = true
        defer { syncing = false }
        do {
            if let dates {
                guard let token = try BoardCredential.load() else { return }
                try await setSignup(false, dates: dates, token: token)
                guard token == (try BoardCredential.load()), !Task.isCancelled else { return }
            }
            joinedLocally = false
            if useLegacyEnrollment { enrolledDate = "" }
            status = nil
            await refreshSchedule()
        } catch { status = error.localizedDescription }
    }

    private func request(token: String, body: Data? = nil) async throws -> Data {
        var request = URLRequest(url: URL(string: "https://cloudrouzan.com/api/outwork/sisyphus")!, timeoutInterval: 20)
        request.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
        if let body {
            request.httpMethod = "PUT"
            request.httpBody = body
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let code = (response as? HTTPURLResponse)?.statusCode, (200..<300).contains(code) else {
            throw URLError(.badServerResponse)
        }
        return data
    }
}

private enum ChallengeError: LocalizedError {
    case dieselMembership
    case healthUnavailable, feedUnavailable, weightGroupRequired, weightShareFailed, weightResultUnavailable

    var errorDescription: String? {
        switch self {
        case .dieselMembership: "Open Outwrk to restore your admin membership."
        case .healthUnavailable: "Apple Health is unavailable on this device."
        case .weightResultUnavailable: "Sync Apple Health to calculate pounds lost for the selected week."
        case .weightGroupRequired: "Join your private group in Leaderboard to share a comparison."
        case .weightShareFailed: "Could not share pounds lost. Use the Diesel display name in your group and try again."
        case .feedUnavailable: "Diesel’s published calories are temporarily unavailable."
        }
    }
}

private struct CalorieChallenge: View {
    @AppStorage(BoardRecordSharing.dieselKey) private var autoShareWeightLoss = false
    @State private var confirmWeightShare = false
    @State private var weightShareStatus: String?

    @ObservedObject var exporter: WorkoutExporter
    @ObservedObject var model: ChallengeScores
    @ObservedObject var healthSync: HealthSync
    let groupToken: String?
    let refreshID: Date?
    let openGroupRecords: () -> Void
    let openSharingSettings: () -> Void
    let sync: () async -> Void

    private let yourColor = OutwrkPalette.lime
    private let dieselColor = OutwrkPalette.ember

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                #if !OUTWRK_ADMIN
                OutwrkParticipationPrompt(token: groupToken, refreshID: refreshID,
                                          join: openGroupRecords, sharing: openSharingSettings)
                #endif
                fightCard
                #if OUTWRK_ADMIN
                Toggle("Publish Diesel automatically", isOn: Binding(
                    get: { exporter.dieselEnabled },
                    set: { enabled in Task { await exporter.setDieselEnabled(enabled) } }
                ))
                if exporter.dieselEnabled {
                    Text("Shares daily workout totals, including average heart rate, with anyone using Me vs Diesel.")
                        .font(.footnote).foregroundStyle(.secondary)
                    if let status = exporter.dieselStatus { Text(status).font(.footnote) }
                    Button("Retry Diesel upload") {
                        Task { await exporter.publishDiesel() }
                    }
                    Button("Check delayed upload alerts") {
                        Task {
                            let center = UNUserNotificationCenter.current()
                            let granted = (try? await center.requestAuthorization(options: [.alert, .sound])) == true
                            weightShareStatus = granted ? "Alerts enabled for uploads pending over 30 minutes."
                                : "Allow notifications for Outwrk Admin in iPhone Settings."
                        }
                    }
                }
                #endif
                Toggle("Use Apple Health weight for comparisons", isOn: $healthSync.weightEnabled)
                    .onChange(of: healthSync.weightEnabled) { _, enabled in
                        if enabled { Task { await sync() } }
                        else {
                            autoShareWeightLoss = false
                            model.clearWeight()
                        }
                    }
                if healthSync.weightEnabled {
                    Text("Pounds lost uses the first and last weigh-ins within the selected week. Diesel’s result appears after he shares it with your group.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                #if OUTWRK_ADMIN
                if healthSync.weightEnabled, model.localWeightLoss != nil {
                    Button("Share this week’s pounds lost with my group") { confirmWeightShare = true }
                }
                #endif
                DatePicker("Week ending", selection: $model.endDate, in: ...Date(), displayedComponents: .date)
                if let message = healthSync.message {
                    Text(message).font(.footnote).foregroundStyle(.secondary)
                }
                if let weightShareStatus { Text(weightShareStatus).font(.footnote) }
                if let note = model.note {
                    Text(note).font(.footnote).foregroundStyle(.secondary)
                }
                #if OUTWRK_ADMIN
                Text("Only daily comparison totals are published. Weight sharing is separate.")
                    .font(.footnote).foregroundStyle(.secondary)
                #else
                Text("Your workout data stays on this iPhone.")
                    .font(.footnote).foregroundStyle(.secondary)
                #endif
            }
            .padding()
        }
        .environment(\.timeZone, challengeCalendar.timeZone)
        .navigationTitle("Me vs Diesel")
        .task(id: groupToken) {
            #if OUTWRK_ADMIN
            await exporter.enableDieselAlerts()
            #endif
            if healthSync.authorized, healthSync.weightEnabled {
                _ = await model.compare(using: exporter, requestAccess: false, includeWeight: true)
            }
        }
        .confirmationDialog("Share this week’s pounds lost?", isPresented: $confirmWeightShare, titleVisibility: .visible) {
            Button("Share with group") {
                Task {
                    do {
                        try await model.shareWeightLoss()
                        weightShareStatus = "Weekly pounds lost shared with your group."
                    } catch { weightShareStatus = error.localizedDescription }
                }
            }
        } message: {
            Text("Your group will see the week ending date and pounds lost.")
        }
        .onChange(of: model.endDate) { _, _ in
            model.clear()
            if healthSync.authorized {
                Task {
                    await model.compare(using: exporter, requestAccess: false, includeWeight: healthSync.weightEnabled)
                }
            }
        }
    }

    private var fightCard: some View {
        VStack(spacing: 16) {
            Text("TALE OF THE TAPE")
                .font(.system(.caption, design: .monospaced, weight: .heavy))
                .tracking(3)
            Text("Active workout calories")
                .font(.headline)
            Text(model.periodDescription)
                .font(.caption).foregroundStyle(.white.opacity(0.75))
            HStack(spacing: 8) {
                fighter("You", symbol: "bolt.fill", score: model.yourScore, color: yourColor)
                Text("VS").font(.system(.caption, design: .monospaced, weight: .black))
                fighter("Diesel", symbol: "tram.fill", score: model.nateScore, color: dieselColor)
            }
            comparisonLine("Workouts", yours: model.yourWorkouts, diesel: model.nateWorkouts)
            comparisonLine("Avg workout HR", yours: model.yourHeartRate, diesel: model.nateHeartRate)
            if healthSync.weightEnabled {
                comparisonLine("Pounds lost", yours: model.localWeightLoss.map(WeightLossRecord.display) ?? "—",
                               diesel: model.dieselWeightLoss.map(WeightLossRecord.display) ?? "—")
            }
            if let result = model.result { Text(result).font(.subheadline.bold()).multilineTextAlignment(.center) }
            if !model.dailyRows.isEmpty {
                Rectangle().fill(.white.opacity(0.18)).frame(height: 1).accessibilityHidden(true)
                dailyBreakdown
            }
        }
        .frame(maxWidth: .infinity)
        .padding(20)
        .foregroundStyle(OutwrkPalette.warmWhite)
        .background(OutwrkPalette.charcoal, in: RoundedRectangle(cornerRadius: 22))
    }

    private func comparisonLine(_ name: String, yours: String, diesel: String) -> some View {
        HStack(spacing: 6) {
            Text(yours).frame(maxWidth: .infinity)
            Text(name).foregroundStyle(.white.opacity(0.75)).frame(maxWidth: .infinity)
            Text(diesel).frame(maxWidth: .infinity)
        }
        .font(.subheadline)
        .monospacedDigit()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name). You: \(yours). Diesel: \(diesel).")
    }

    private var dailyBreakdown: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Daily active calories")
                .font(.headline)
                .frame(maxWidth: .infinity)
                .multilineTextAlignment(.center)
            Grid(alignment: .center, horizontalSpacing: 10, verticalSpacing: 10) {
                GridRow {
                    Text("You").foregroundStyle(yourColor).frame(maxWidth: .infinity)
                    Text("Day").frame(maxWidth: .infinity)
                    Text("Diesel").foregroundStyle(dieselColor).frame(maxWidth: .infinity)
                }
                .font(.subheadline.bold())
                Rectangle().fill(.white.opacity(0.12)).frame(height: 1).accessibilityHidden(true)
                ForEach(model.dailyRows) { row in
                    GridRow {
                        Text(row.yours).frame(maxWidth: .infinity)
                        Text(row.title).foregroundStyle(.white.opacity(0.75))
                            .multilineTextAlignment(.center).frame(maxWidth: .infinity)
                        Text(row.diesel).frame(maxWidth: .infinity)
                    }
                    .font(.subheadline)
                    .monospacedDigit()
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(row.title). You: \(row.yours). Diesel: \(row.diesel).")
                }
            }
        }
    }

    private func fighter(_ name: String, symbol: String, score: String, color: Color) -> some View {
        VStack(spacing: 8) {
            Image(systemName: symbol).font(.title2.bold()).accessibilityHidden(true)
            Text(name.uppercased()).font(.system(.headline, design: .monospaced, weight: .black))
            Text(score).font(.system(.title3, design: .monospaced, weight: .heavy))
                .lineLimit(1).minimumScaleFactor(0.55)
        }
        .foregroundStyle(color)
        .padding(.vertical, 16)
        .frame(maxWidth: .infinity)
        .background(color.opacity(0.1), in: RoundedRectangle(cornerRadius: 14))
        .accessibilityElement(children: .combine)
    }
}

private struct ComparisonDay: Codable {
    let activeCalories: Double?
    let averageHeartRate: Double?
    let duration: Double
    let workoutCount: Int?
    let heartRateMinutes: Double?

    init(_ day: Day) {
        activeCalories = day.activeCalories
        averageHeartRate = day.averageHeartRate
        duration = day.duration
        workoutCount = day.workoutCount
        heartRateMinutes = day.heartRateMinutes
    }
}

private struct DailyComparisonRow: Identifiable {
    let id: String
    let title: String
    let yours: String
    let diesel: String
}

@MainActor
private final class ChallengeScores: ObservableObject {
    @Published var endDate = Date()
    @Published var yourScore = "—"
    @Published var nateScore = "—"
    @Published var result: String?
    @Published var note: String?
    @Published var dailyRows: [DailyComparisonRow] = []
    @Published var yourWorkouts = "—"
    @Published var nateWorkouts = "—"
    @Published var yourHeartRate = "—"
    @Published var nateHeartRate = "—"
    @Published private(set) var localWeightLoss: Double?
    @Published private(set) var dieselWeightLoss: Double?
    private var weightDate: Date?
    private var weightRefreshID = UUID()
    private var refreshID = UUID()

    var periodDescription: String {
        let day = challengeCalendar.startOfDay(for: endDate)
        let start = challengeCalendar.date(byAdding: .day, value: -6, to: day)!
        let format = DateFormatter()
        format.calendar = challengeCalendar
        format.timeZone = challengeCalendar.timeZone
        format.setLocalizedDateFormatFromTemplate("MMM d")
        return format.string(from: start) + " – " + format.string(from: day) + " · Pacific time"
    }

    func clear() {
        clearWeight()
        yourScore = "—"
        nateScore = "—"
        dailyRows = []
        yourWorkouts = "—"
        nateWorkouts = "—"
        yourHeartRate = "—"
        nateHeartRate = "—"
        result = nil
        note = nil
    }

    func clearGroup() {
        clearWeight()
        automaticWeightShareStatus = nil
    }

    func clearWeight() {
        weightRefreshID = UUID()
        localWeightLoss = nil
        dieselWeightLoss = nil
        weightDate = nil
    }

    private func compareWeight(using exporter: WorkoutExporter, start: Date, end: Date, selected: Date) async {
        let id = UUID()
        weightRefreshID = id
        async let opponent = try? weightComparison(date: selected)
        let local = try? await exporter.weightLoss(from: start, until: end)
        let shared = await opponent
        guard endDate == selected, weightRefreshID == id, !Task.isCancelled else { return }
        localWeightLoss = local
        dieselWeightLoss = shared
        weightDate = selected
    }

    @Published private(set) var automaticWeightShareStatus: String?
    private var automaticWeightShareInProgress = false

    func shareLatestWeightLoss(using exporter: WorkoutExporter) async {
        guard !automaticWeightShareInProgress else { return }
        automaticWeightShareInProgress = true
        defer { automaticWeightShareInProgress = false }
        let now = Date()
        let today = challengeCalendar.startOfDay(for: now)
        let start = challengeCalendar.date(byAdding: .day, value: -6, to: today)!
        do {
            let membership = try BoardCredential.load()
            guard let pounds = try await exporter.weightLoss(from: start, until: now) else {
                automaticWeightShareStatus = "Two weigh-ins in the last seven days are needed to share a result."
                return
            }
            guard !Task.isCancelled, UserDefaults.standard.bool(forKey: BoardRecordSharing.dieselKey),
                  membership == (try BoardCredential.load()) else { return }
            _ = try await weightComparison(date: today, pounds: pounds)
            if challengeCalendar.isDate(endDate, inSameDayAs: today) { dieselWeightLoss = pounds }
            automaticWeightShareStatus = "Latest pounds lost shared with your group."
        } catch {
            if !Task.isCancelled { automaticWeightShareStatus = error.localizedDescription }
        }
    }

    private struct SharedWeightLoss: Codable { let pounds: Double? }

    func shareWeightLoss() async throws {
        guard let pounds = localWeightLoss, let date = weightDate, date == endDate else {
            throw ChallengeError.weightResultUnavailable
        }
        _ = try await weightComparison(date: date, pounds: pounds)
        if endDate == date { dieselWeightLoss = pounds }
    }

    private func weightComparison(date: Date, pounds: Double? = nil) async throws -> Double? {
        guard let token = try BoardCredential.load() else {
            throw ChallengeError.weightGroupRequired
        }
        var url = URLComponents(string: "https://cloudrouzan.com/api/outwork/diesel-weight-loss")!
        url.queryItems = [URLQueryItem(name: "date", value: date.formatted(
            Date.ISO8601FormatStyle(timeZone: challengeCalendar.timeZone).year().month().day().dateSeparator(.dash)
        ))]
        var request = URLRequest(url: url.url!, timeoutInterval: 15)
        request.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
        if let pounds {
            request.httpMethod = "PUT"
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONEncoder().encode(SharedWeightLoss(pounds: pounds))
        }
        let (data, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw ChallengeError.weightShareFailed }
        return try JSONDecoder().decode(SharedWeightLoss.self, from: data).pounds
    }

    @discardableResult
    func compare(using exporter: WorkoutExporter, requestAccess: Bool = true, includeWeight: Bool = false) async -> Bool {
        let selectedDate = endDate
        let day = challengeCalendar.startOfDay(for: selectedDate)
        let start = challengeCalendar.date(byAdding: .day, value: -6, to: day)!
        let end = challengeCalendar.date(byAdding: .day, value: 1, to: day)!
        let id = UUID()
        refreshID = id
        if includeWeight {
            async let weight: Void = compareWeight(using: exporter, start: start, end: end, selected: selectedDate)
            let success = await compareWorkouts(using: exporter, requestAccess: requestAccess, start: start, end: end, selectedDate: selectedDate, id: id)
            await weight
            return success
        }
        return await compareWorkouts(using: exporter, requestAccess: requestAccess, start: start, end: end, selectedDate: selectedDate, id: id)
    }

    private func compareWorkouts(using exporter: WorkoutExporter, requestAccess: Bool, start: Date, end: Date,
                                 selectedDate: Date, id: UUID) async -> Bool {
        do {
            async let published = dieselDays()
            let yours = try await exporter.comparisonDays(from: start, until: end, requestAccess: requestAccess).mapValues(ComparisonDay.init)
            let (feed, updated) = try await published
            guard selectedDate == endDate, refreshID == id else { return false }
            let format = DateFormatter()
            format.locale = Locale(identifier: "en_US_POSIX")
            format.calendar = challengeCalendar
            format.timeZone = challengeCalendar.timeZone
            format.dateFormat = "yyyy-MM-dd"
            let weekday = DateFormatter()
            weekday.calendar = challengeCalendar
            weekday.timeZone = challengeCalendar.timeZone
            weekday.setLocalizedDateFormatFromTemplate("EEE MMM d")
            let dates = (0..<7).compactMap { challengeCalendar.date(byAdding: .day, value: $0, to: start) }
            let keys = dates.map { format.string(from: $0) }
            let diesel = keys.compactMap { feed[$0] }
            let local = keys.compactMap { yours[$0] }
            dailyRows = zip(dates, keys).map { date, key in
                DailyComparisonRow(id: key, title: weekday.string(from: date),
                                   yours: yours[key]?.activeCalories.map(kcal) ?? "—",
                                   diesel: feed[key]?.activeCalories.map(kcal) ?? "—")
            }
            let yourCalories = local.compactMap(\.activeCalories)
            let dieselCalories = diesel.compactMap(\.activeCalories)
            let yoursTotal = yourCalories.reduce(0, +)
            let dieselTotal = dieselCalories.reduce(0, +)
            yourScore = yourCalories.isEmpty ? "—" : kcal(yoursTotal)
            nateScore = dieselCalories.isEmpty ? "—" : kcal(dieselTotal)
            yourWorkouts = workoutCount(local)
            nateWorkouts = workoutCount(diesel)
            yourHeartRate = heartRate(local)
            nateHeartRate = heartRate(diesel)
            var notes: [String] = []
            if local.isEmpty { notes.append("No workouts were visible in Apple Health for this week.") }
            if local.count > yourCalories.count || diesel.count > dieselCalories.count {
                notes.append("Calorie totals exclude days with incomplete calorie data.")
            }
            if diesel.contains(where: { $0.workoutCount == nil }) {
                notes.append("Some of Diesel’s older days don’t have workout counts.")
            }
            if diesel.contains(where: { $0.averageHeartRate != nil && $0.heartRateMinutes == nil }) {
                notes.append("Diesel’s older heart-rate averages are weighted by total workout duration.")
            }
            if let updated {
                notes.append("Diesel last synced " + updated.formatted(date: .abbreviated, time: .shortened) + ".")
            }
            if let latest = feed.keys.max() { notes.append("Diesel’s latest published workout: \(latest).") }
            note = notes.joined(separator: " ")
            result = nil
            if !yourCalories.isEmpty && !dieselCalories.isEmpty {
                let difference = yoursTotal.rounded() - dieselTotal.rounded()
                result = difference == 0 ? "Tied on available calories" :
                    "\(difference > 0 ? "You lead" : "Diesel leads") by \(kcal(abs(difference))) on available calories"
            }
            return true
        } catch {
            if selectedDate == endDate, refreshID == id, !Task.isCancelled { note = error.localizedDescription }
            return false
        }
    }

    private func kcal(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(0))) + " kcal"
    }

    private func workoutCount(_ days: [ComparisonDay]) -> String {
        let counts = days.compactMap(\.workoutCount)
        return days.isEmpty || counts.count != days.count ? "—" : counts.reduce(0, +).formatted()
    }

    private func heartRate(_ days: [ComparisonDay]) -> String {
        var total = 0.0
        var minutes = 0.0
        for day in days {
            guard let bpm = day.averageHeartRate else { continue }
            let weight = day.heartRateMinutes ?? day.duration
            total += bpm * weight
            minutes += weight
        }
        return minutes > 0 ? (total / minutes).formatted(.number.precision(.fractionLength(0))) + " bpm" : "—"
    }

    private struct DirectFeed: Decodable {
        let days: [String: ComparisonDay]
        let updated: String?
    }

    private func directDieselDays() async throws -> DirectFeed {
        let data = try await sendGroupRequest("diesel-days", token: nil)
        return try JSONDecoder().decode(DirectFeed.self, from: data)
    }

    private func legacyDieselDays() async throws -> [String: ComparisonDay] {
        let url = URL(string: "https://cloudrouzan.com/OutworkNate/comparison-days.json")!
        let (data, response) = try await URLSession.shared.data(from: url)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw ChallengeError.feedUnavailable }
        return try JSONDecoder().decode([String: ComparisonDay].self, from: data)
    }

    private func dieselDays() async throws -> ([String: ComparisonDay], Date?) {
        async let direct = try? directDieselDays()
        async let legacy = try? legacyDieselDays()
        let (latest, history) = await (direct, legacy)
        guard let latest, !latest.days.isEmpty else {
            guard let history else { throw ChallengeError.feedUnavailable }
            return (history, nil)
        }
        let updated = latest.updated.flatMap { try? Date.ISO8601FormatStyle(includingFractionalSeconds: true).parse($0) }
        return ((history ?? [:]).merging(latest.days) { _, direct in direct }, updated)
    }
}


private typealias WorkoutCalories = (total: Double, missing: Int, count: Int)

@MainActor
private final class HealthSync: ObservableObject {
    @Published private(set) var cached: CachedHealthRecords
    @Published var weightEnabled = UserDefaults.standard.bool(forKey: "compareWeightLoss") {
        didSet {
            UserDefaults.standard.set(weightEnabled, forKey: "compareWeightLoss")
            if !weightEnabled {
                cached.weightLoss = nil
                cached.weightLossHistory = nil
                cached.recentWeightLoss = nil
                do { try cached.save() }
                catch { message = "Saved weight-loss records could not be removed." }
            }
        }
    }
    @Published private(set) var running = false
    @Published private(set) var message: String?
    @Published private(set) var lastSync: Date?
    private(set) var authorized = false
    private var periodScores: [Date: WorkoutCalories] = [:]

    init() {
        do {
            cached = try CachedHealthRecords.load()
            lastSync = cached.lastHealthCheck
        } catch {
            cached = CachedHealthRecords()
            message = "Saved Apple Health results could not be opened."
        }
    }

    var currentWeekCalories: Double? {
        var calendar = challengeCalendar
        calendar.firstWeekday = 2
        guard let start = calendar.dateInterval(of: .weekOfYear, for: Date())?.start else { return nil }
        if let score = periodScores[start], score.count > score.missing { return score.total }
        guard cached.weekCaloriesStart == start else { return nil }
        return cached.weekCalories
    }

    func recentScore(from start: Date) -> WorkoutCalories? {
        guard let lastSync, Date().timeIntervalSince(lastSync) < 300 else { return nil }
        return periodScores[start]
    }

    func refresh(using exporter: WorkoutExporter, comparison: ChallengeScores) async {
        guard !running else { return }
        running = true
        message = nil
        defer { running = false }

        do {
            try await exporter.authorizeHealthSync()
            authorized = true
        } catch {
            if !Task.isCancelled { message = error.localizedDescription }
            return
        }

        async let runningResults = exporter.runningRecordSet(requestAccess: false)
        async let calorieResults = exporter.calorieHistory(requestAccess: false)
        async let stepResults = exporter.stepRecords()
        async let ringResults = exporter.moveRingCounts()
        async let cyclingResults = exporter.cyclingRecords()
        async let workoutResults = exporter.workoutPerformanceRecords()
        async let periods = exporter.currentPeriodCalories(until: Date())
        let weightAuthorized: Bool
        let weightAccessFailed: Bool
        if weightEnabled {
            do {
                try await exporter.authorizeWeightLoss()
                weightAuthorized = weightEnabled
                weightAccessFailed = false
            } catch {
                weightAuthorized = false
                weightAccessFailed = true
            }
        } else {
            weightAuthorized = false
            weightAccessFailed = false
        }
        async let weightResults = weightAuthorized ? exporter.weightLossHistory() : [:]
        let comparisonUpdated = await comparison.compare(using: exporter, requestAccess: false, includeWeight: weightAuthorized)

        var next = cached
        let recentStart = PersonalRecordPeriod.pastYear.start(at: Date())
        let yearStart = PersonalRecordPeriod.year.start(at: Date())
        let cutoff = min(recentStart, yearStart)
        var problems: [String] = comparisonUpdated ? [] : ["Me vs Diesel could not be refreshed."]
        if weightAccessFailed { problems.append("Apple Health weight access could not be requested.") }
        do {
            let refreshed = try await runningResults
            if refreshed.all.isEmpty, let previous = cached.running, !previous.isEmpty {
                problems.append("Showing saved running records.")
            } else {
                next.running = refreshed.all
                next.runningHistory = refreshed.byDay.reduce(into: [:]) { history, entry in
                    history[entry.key] = Array(entry.value.values.sorted(by: entry.key.ranksBefore).prefix(25))
                }
                next.runningByEnvironment = refreshed.byEnvironment
                next.recentRunning = refreshed.history.mapValues { metrics in
                    metrics.reduce(into: [:]) { history, entry in
                        history[entry.key] = entry.value.values.filter { $0.date >= cutoff }.sorted(by: entry.key.ranksBefore)
                    }
                }
            }
        } catch { problems.append("Running records could not be refreshed.") }
        do {
            let refreshed = try await calorieResults
            if refreshed.isEmpty, let previous = cached.calories, !previous.isEmpty {
                problems.append("Showing saved calorie records.")
            } else {
                next.calories = refreshed.compactMapValues(\.first)
                next.calorieHistory = refreshed.mapValues { Array($0.prefix(25)) }
                next.recentCalories = refreshed.mapValues { $0.filter { $0.start >= cutoff } }
            }
        } catch { problems.append("Calorie records could not be refreshed.") }
        do { next.stepHistory = try await stepResults }
        catch { problems.append("Step records could not be refreshed.") }
        do { next.moveRings = try await ringResults }
        catch { problems.append("Move ring counts could not be refreshed.") }
        do {
            let refreshed = try await cyclingResults
            if refreshed.all.isEmpty, let previous = cached.cycling, !previous.isEmpty {
                problems.append("Showing saved biking records.")
            } else {
                next.cycling = refreshed.all
                next.cyclingByEnvironment = refreshed.byEnvironment
                next.cyclingHistory = refreshed.history[.all]?.mapValues { entries in
                    Array(entries.values.sorted { (-$0.value, $0.date) < (-$1.value, $1.date) }.prefix(25))
                }
                next.recentCycling = refreshed.history.mapValues { metrics in
                    metrics.mapValues { entries in
                        entries.values.filter { $0.date >= cutoff }.sorted { (-$0.value, $0.date) < (-$1.value, $1.date) }
                    }
                }
            }
        } catch { problems.append("Biking records could not be refreshed.") }
        do {
            let (workouts, log) = try await workoutResults
            if workouts.byDay.isEmpty, log.isEmpty, let previous = cached.workoutHistory, !previous.isEmpty {
                problems.append("Showing saved workout records.")
            } else {
                let histories = workouts.byDay.mapValues { entries in
                    entries.values.sorted { (-$0.value, $0.date) < (-$1.value, $1.date) }
                }
                next.editableWorkouts = log
                next.workoutHistory = histories.mapValues { Array($0.prefix(25)) }
                next.recentWorkouts = histories.mapValues { $0.filter { $0.date >= cutoff } }
            }
        } catch { problems.append("Workout records could not be refreshed.") }
        do {
            let weight = try await weightResults
            if weightAuthorized, weightEnabled {
                next.weightLoss = weight.compactMapValues(\.first)
                next.weightLossHistory = weight.mapValues { Array($0.prefix(25)) }
                next.recentWeightLoss = weight.mapValues { $0.filter { $0.start >= cutoff } }
            }
        } catch { problems.append("Weight-loss records could not be refreshed.") }
        do {
            periodScores = try await periods
            var calendar = challengeCalendar
            calendar.firstWeekday = 2
            if let start = calendar.dateInterval(of: .weekOfYear, for: Date())?.start {
                next.weekCaloriesStart = start
                next.weekCalories = periodScores[start].flatMap { $0.count > $0.missing ? $0.total : nil }
            }
        } catch {
            periodScores = [:]
            problems.append("Weekly and monthly totals could not be refreshed.")
        }

        guard !Task.isCancelled else { return }
        let checkedAt = Date()
        next.lastHealthCheck = checkedAt
        do {
            if !weightEnabled {
                next.weightLoss = nil
                next.weightLossHistory = nil
                next.recentWeightLoss = nil
            }
            try next.save()
            cached = next
        } catch {
            cached = next
            problems.append("Updated records could not be saved on this iPhone.")
        }
        lastSync = checkedAt
        message = problems.isEmpty ? "Health data synced." : problems.joined(separator: " ")
    }
}

@MainActor
final class OutwrkPushDelegate: NSObject, UIApplicationDelegate, ObservableObject {
    @Published var registration: Result<String, Error>?
    private let health = HKHealthStore()
    private let exporter = WorkoutExporter()
    private var workoutObserver: HKObserverQuery?

    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        #if OUTWRK_ADMIN
        WorkoutExporter.admin.observe()
        #else
        if !sharingMemberships().isEmpty {
            installWorkoutObserver()
        }
        if !receivingMemberships().isEmpty {
            application.registerForRemoteNotifications()
        }
        #endif
        return true
    }

    private func sharingMemberships() -> [OutwrkMembership] {
        ((try? BoardCredential.memberships()) ?? []).filter {
            UserDefaults.standard.bool(forKey: OutwrkWorkoutPush.shareKey($0.token))
        }
    }

    private func receivingMemberships() -> [OutwrkMembership] {
        ((try? BoardCredential.memberships()) ?? []).filter {
            UserDefaults.standard.bool(forKey: OutwrkWorkoutPush.receiveKey($0.token))
        }
    }

    func updateBackgroundDelivery() async throws {
        guard HKHealthStore.isHealthDataAvailable() else { return }
        let type = HKObjectType.workoutType()
        if sharingMemberships().isEmpty {
            if let workoutObserver { health.stop(workoutObserver) }
            workoutObserver = nil
            _ = try await health.disableBackgroundDelivery(for: type)
        } else {
            try await health.requestAuthorization(toShare: [], read: [type])
            installWorkoutObserver()
            _ = try await health.enableBackgroundDelivery(for: type, frequency: .immediate)
        }
    }

    private func installWorkoutObserver() {
        guard workoutObserver == nil, HKHealthStore.isHealthDataAvailable() else { return }
        let observer = HKObserverQuery(sampleType: HKObjectType.workoutType(), predicate: nil) { [weak self] _, complete, error in
            Task { @MainActor in
                defer { complete() }
                guard let self, error == nil else { return }
                await self.exporter.publishWorkoutAlerts(memberships: self.sharingMemberships())
            }
        }
        workoutObserver = observer
        health.execute(observer)
    }

    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken token: Data) {
        let device = token.map { String(format: "%02x", $0) }.joined()
        registration = .success(device)
        #if !OUTWRK_ADMIN
        Task {
            for membership in receivingMemberships() {
                guard let settings = try? await OutwrkWorkoutPush.settings(membership.token), settings.receiving,
                      UserDefaults.standard.bool(forKey: OutwrkWorkoutPush.receiveKey(membership.token)) else { continue }
                _ = try? await sendGroupRequest("workout-alert-settings", token: membership.token, method: "PUT",
                                               body: JSONEncoder().encode(OutwrkWorkoutPush.Device(deviceToken: device)))
            }
        }
        #endif
    }

    func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {
        registration = .failure(error)
    }
}

enum OutwrkWorkoutPush {
    struct Settings: Decodable {
        let shareSince: Int?
        let receiving: Bool
    }
    struct Workout: Encodable {
        let id: String
        let endedAt: Int
        let kind: String
    }
    struct Device: Encodable {
        let deviceToken: String?
        enum CodingKeys: CodingKey { case deviceToken }
        func encode(to encoder: Encoder) throws {
            var fields = encoder.container(keyedBy: CodingKeys.self)
            try fields.encode(deviceToken, forKey: .deviceToken)
        }
    }
    struct Sharing: Encodable { let share: Bool }

    static func shareKey(_ token: String) -> String {
        "workoutAlertsShare." + BoardCredential.preferenceID(token)
    }

    static func receiveKey(_ token: String) -> String {
        "workoutAlertsReceive." + BoardCredential.preferenceID(token)
    }

    static func settings(_ token: String) async throws -> Settings {
        try JSONDecoder().decode(Settings.self, from: await sendGroupRequest("workout-alert-settings", token: token))
    }

    static func kind(_ activity: HKWorkoutActivityType) -> String {
        switch activity {
        case .running: "running"
        case .cycling: "cycling"
        case .rowing: "rowing"
        case .swimming: "swimming"
        case .walking: "walking"
        case .hiking: "hiking"
        case .stairClimbing, .stairs: "stairs"
        case .elliptical: "elliptical"
        case .traditionalStrengthTraining, .functionalStrengthTraining: "strength"
        case .yoga: "yoga"
        case .highIntensityIntervalTraining: "hiit"
        default: "workout"
        }
    }
}

struct OutwrkWorkoutAlertSettings: View {
    let token: String
    let group: String
    @ObservedObject var push: OutwrkPushDelegate
    @State private var settings: OutwrkWorkoutPush.Settings?
    @State private var working = false
    @State private var waitingForDevice = false
    @State private var message: String?
    @AppStorage private var shareOnThisPhone: Bool

    init(token: String, group: String, push: OutwrkPushDelegate) {
        self.token = token
        self.group = group
        self.push = push
        _shareOnThisPhone = AppStorage(wrappedValue: false, OutwrkWorkoutPush.shareKey(token))
    }

    var body: some View {
        Form {
            if let settings {
                Section {
                    Toggle("Share my completed workouts", isOn: Binding(get: {
                        shareOnThisPhone && settings.shareSince != nil
                    }, set: { enabled in
                        Task { await setSharing(enabled) }
                    }))
                    Toggle("Receive workout alerts", isOn: Binding(get: {
                        settings.receiving
                    }, set: { enabled in
                        Task { await setReceiving(enabled) }
                    }))
                } header: {
                    Text(group)
                } footer: {
                    Text("When this iPhone syncs a new workout, members who opted in may see your display name and workout type. Alerts start with workouts completed after you turn on sharing.")
                }
                .disabled(working)
            }
            if let message { Text(message).foregroundStyle(.secondary) }
            if working { ProgressView() }
        }
        .navigationTitle("Workout Alerts")
        .task { await reload() }
        .onReceive(push.$registration) { registration in
            guard waitingForDevice, let registration else { return }
            waitingForDevice = false
            Task {
                switch registration {
                case let .success(device): await saveDevice(device)
                case .failure:
                    working = false
                    message = "Couldn’t register this iPhone for alerts. Try again."
                }
            }
        }
        .onDisappear {
            waitingForDevice = false
            working = false
        }
    }

    private func reload() async {
        do { settings = try await OutwrkWorkoutPush.settings(token) }
        catch { message = error.localizedDescription }
    }

    private func setSharing(_ enabled: Bool) async {
        working = true
        message = nil
        defer { working = false }
        if !enabled { shareOnThisPhone = false }
        do {
            _ = try await sendGroupRequest("workout-alert-settings", token: token, method: "PUT",
                                           body: JSONEncoder().encode(OutwrkWorkoutPush.Sharing(share: enabled)))
            shareOnThisPhone = enabled
            await reload()
            do { try await push.updateBackgroundDelivery() }
            catch {
                if enabled { message = "Workout alerts will share when Outwrk opens or syncs. Background delivery is unavailable." }
            }
        } catch { message = error.localizedDescription }
    }

    private func setReceiving(_ enabled: Bool) async {
        working = true
        message = nil
        if !enabled {
            await saveDevice(nil)
            return
        }
        do {
            guard try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) else {
                working = false
                message = "Allow Outwrk notifications in iPhone Settings, then try again."
                return
            }
            guard (try? BoardCredential.load()) == token else { working = false; return }
            push.registration = nil
            waitingForDevice = true
            UIApplication.shared.registerForRemoteNotifications()
        } catch {
            working = false
            message = error.localizedDescription
        }
    }

    private func saveDevice(_ device: String?) async {
        defer { working = false }
        guard (try? BoardCredential.load()) == token else { return }
        if device == nil { UserDefaults.standard.set(false, forKey: OutwrkWorkoutPush.receiveKey(token)) }
        do {
            _ = try await sendGroupRequest("workout-alert-settings", token: token, method: "PUT",
                                           body: JSONEncoder().encode(OutwrkWorkoutPush.Device(deviceToken: device)))
            UserDefaults.standard.set(device != nil, forKey: OutwrkWorkoutPush.receiveKey(token))
            await reload()
        } catch { message = error.localizedDescription }
    }
}
