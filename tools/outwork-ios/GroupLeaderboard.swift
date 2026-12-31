import CryptoKit
import ImageIO
import PhotosUI
import Security
import SwiftUI
import UIKit

protocol RecordCategoryOption: Hashable, Identifiable {
    var title: String { get }
    var symbol: String { get }
}

enum RecordBoardCategory: String, CaseIterable, RecordCategoryOption {
    case calories = "Calories Burned", workouts = "Workouts", steps = "Steps", weight = "Weight Loss"

    var id: Self { self }
    var title: String { rawValue }

    var symbol: String {
        switch self {
        case .calories: "flame.fill"
        case .workouts: "figure.strengthtraining.traditional"
        case .steps: "figure.walk"
        case .weight: "scalemass"
        }
    }
}

enum WorkoutBoardCategory: RecordCategoryOption, CaseIterable {
    case running, biking, activity(WorkoutRecordActivity)

    static let allCases: [Self] = [.running, .biking] + WorkoutRecordActivity.allCases.map(Self.activity)

    var id: Self { self }

    var title: String {
        switch self {
        case .running: "Running"
        case .biking: "Biking"
        case .activity(let activity): activity.title
        }
    }

    var selectionKey: String {
        switch self {
        case .running: "running"
        case .biking: "biking"
        case .activity(let activity): activity.rawValue
        }
    }

    var symbol: String {
        switch self {
        case .running: "figure.run"
        case .biking: "bicycle"
        case .activity(let activity):
            switch activity {
            case .stairmaster: "figure.stair.stepper"
            case .elliptical: "figure.elliptical"
            case .basketball: "basketball"
            case .tennis: "tennis.racket"
            case .hiit: "figure.highintensity.intervaltraining"
            case .indoorRowing: "figure.rower"
            case .yoga: "figure.yoga"
            }
        }
    }
}

struct RecordCategoryBar<Option: RecordCategoryOption>: View {
    let options: [Option]
    @Binding var selection: Option
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6),
                                count: typeSize.isAccessibilitySize ? 2 : (options.count == 4 ? 4 : 3)), spacing: 6) {
            ForEach(options) { option in
                Button {
                    selection = option
                } label: {
                    VStack(spacing: 5) {
                        Image(systemName: option.symbol).font(.title3)
                            .accessibilityHidden(true)
                        Text(option.title).font(.caption.weight(.semibold))
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .foregroundStyle(selection == option ? OutwrkPalette.accent(colorScheme) : Color.primary)
                    .background(selection == option ? OutwrkPalette.accent(colorScheme).opacity(0.12) : .clear,
                                in: RoundedRectangle(cornerRadius: 10))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selection == option ? .isSelected : [])
            }
        }
    }
}

private enum BoardMetric: Hashable, Identifiable {
    case run(RecordCategory)
    case bike(CyclingMetric)
    case workout(WorkoutPerformanceKey)
    case calorie(CaloriePeriod)
    case steps(StepPeriod)
    case moveRings(MoveRingPeriod, current: Bool)
    case weightLoss(WeightLossPeriod)
    case week
    case month
    case year

    static let records = RecordCategory.allCases.map(Self.run) + CyclingMetric.allCases.map(Self.bike)
        + StepPeriod.allCases.map(Self.steps) + CaloriePeriod.allCases.map(Self.calorie) + MoveRingPeriod.allCases.map { .moveRings($0, current: false) } + workoutRecords

    static func workouts(for activity: WorkoutRecordActivity) -> [Self] {
        activity.metrics.map { .workout(WorkoutPerformanceKey(activity: activity, metric: $0)) }
    }

    private static let workoutRecords = WorkoutRecordActivity.allCases.flatMap { workouts(for: $0) }

    static func records(in category: WorkoutBoardCategory) -> [Self] {
        switch category {
        case .running: RecordCategory.allCases.map(Self.run)
        case .biking: CyclingMetric.allCases.map(Self.bike)
        case .activity(let activity): workouts(for: activity)
        }
    }
    static let currentPeriods: [Self] = [.week, .month, .year]
        + MoveRingPeriod.allCases.map { .moveRings($0, current: true) }

    var calendarPeriod: Calendar.Component? {
        switch self {
        case .week: .weekOfYear
        case .month: .month
        case .year: .year
        case .moveRings(let period, current: true): period.component
        default: nil
        }
    }

    var title: String {
        switch self {
        case .run(let category): category.recordTitle
        case .bike(let metric): metric.rawValue
        case .workout(let key): "\(key.activity.title) · \(key.metric.title)"
        case .steps(let period): period.title
        case .calorie(let period): period.title
        case .moveRings(let period, let current): current ? period.currentTitle : period.recordTitle
        case .weightLoss(let period): period.title
        case .week: "Calories This Week"
        case .month: "Calories This Month"
        case .year: "Calories This Year"
        }
    }

    var id: Self { self }

    var key: String {
        switch self {
        case .run(let category): category.rawValue
        case .bike(let metric): metric.boardKey
        case .workout(let key): key.boardKey
        case .steps(let period): "steps-" + period.rawValue
        case .calorie(let period): period.rawValue
        case .moveRings(let period, let current): (current ? "move-rings-current-" : "move-rings-record-") + period.rawValue
        case .weightLoss(let period): period.key
        case .week: "week-calories"
        case .month: "month-calories"
        case .year: "year-calories"
        }
    }

    func dateLabel(_ key: String) -> String {
        if case .steps(let period) = self {
            let style = Date.ISO8601FormatStyle(timeZone: leaderboardCalendar.timeZone).year().month().day().dateSeparator(.dash)
            return (try? style.parse(key)).map(period.dateLabel) ?? key
        }
        if case .moveRings(let period, _) = self {
            let style = Date.ISO8601FormatStyle(timeZone: leaderboardCalendar.timeZone).year().month().day().dateSeparator(.dash)
            return (try? style.parse(key)).map(period.dateLabel) ?? key
        }
        let quarter: Bool
        switch self {
        case .weightLoss(.quarter): quarter = true
        case .weightLoss(.month), .calorie(.month), .month: quarter = false
        default: return key
        }
        let style = Date.ISO8601FormatStyle(timeZone: leaderboardCalendar.timeZone).year().month().day().dateSeparator(.dash)
        return (try? style.parse(key)).map { recordPeriodLabel($0, quarter: quarter) } ?? key
    }

    func display(_ value: Double) -> String {
        switch self {
        case .run(let category):
            category.display(RunningRecord(seconds: value, date: .distantPast, method: "", meters: value))
        case .bike(let metric):
            metric.display(value)
        case .workout(let key):
            key.metric.display(value)
        case .weightLoss:
            WeightLossRecord.display(value)
        case .steps:
            value.formatted(.number.precision(.fractionLength(0))) + (value == 1 ? " step" : " steps")
        case .moveRings:
            value.formatted(.number.precision(.fractionLength(0))) + (value == 1 ? " ring" : " rings")
        default:
            value.formatted(.number.precision(.fractionLength(0))) + " kcal"
        }
    }
}

struct OutworkGroupBoard: View {
    static var hasSavedMembership: Bool { (try? BoardCredential.load()) != nil }

    let globalRecords: Bool
    @Binding var token: String?
    @Binding var scopeSelection: RecordsScope
    @Binding var categorySelection: RecordBoardCategory
    @Binding var workoutSelection: WorkoutBoardCategory
    let activeGroupName: String
    let activeGroupDescription: String?
    let memberships: [OutwrkMembership]
    let selectGroup: (OutwrkMembership) -> Void
    let manageGroups: () -> Void
    let published: () -> Void
    let calorieStandingsRequest: Int
    let consumeStandingsRequest: () -> Void
    let syncHealthData: () async -> Void
    let lastHealthSync: Date?
    let healthSyncInProgress: Bool
    let running: () async throws -> [RecordCategory: RunningRecord]
    let calories: () async throws -> [CaloriePeriod: CalorieRecord]
    let history: () -> CachedHealthRecords
    let weightLoss: () -> [WeightLossPeriod: WeightLossRecord]
    let periodCalories: (Date, Date) async throws -> (total: Double, missing: Int, count: Int)

    @State private var selectedMetric: BoardMetric?
    @State private var recordRange = RecordRange.allTime

    private enum RecordRange: String, CaseIterable {
        case allTime = "All Time"
        case week = "This Week"
        case month = "This Month"
        case year = "This Year"
        case pastYear = "Past 365 Days"

        var queryValue: String? {
            switch self {
            case .allTime: nil
            case .week: "week"
            case .month: "month"
            case .year: "year"
            case .pastYear: "past-year"
            }
        }

        var personalPeriod: PersonalRecordPeriod {
            switch self {
            case .allTime: .allTime
            case .week: .week
            case .month: .month
            case .year: .year
            case .pastYear: .pastYear
            }
        }
    }

    private var category: RecordBoardCategory { categorySelection }
    private var workoutCategory: WorkoutBoardCategory { workoutSelection }
    @State private var code = ""
    @State private var name = ""
    @State private var board: GroupBoard?
    @State private var loading = false
    @State private var submitting = false
    @State private var confirmShare = false
    @State private var confirmBulkShare = false
    @State private var sharingAll = false
    @State private var message: String?
    @State private var requestID = UUID()

    var body: some View {
        NavigationStack {
            List {
                RecordScopePicker(selection: $scopeSelection)
                if !globalRecords, let activeGroupDescription, !activeGroupDescription.isEmpty {
                    Section(activeGroupName) { Text(activeGroupDescription).font(.subheadline).foregroundStyle(.secondary) }
                }
                if token == nil {
                    Section("Join a private group") {
                        Button("Create a Group", systemImage: "plus", action: manageGroups)
                        TextField("Display name", text: $name)
                            .autocorrectionDisabled()
                        SecureField("Invite code", text: $code)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                        Button("Join group") { Task { await join() } }
                            .disabled(submitting || name.trimmingCharacters(in: .whitespaces).isEmpty || code.isEmpty)
                    }
                } else {
                    Section {
                        RecordCategoryBar(options: RecordBoardCategory.allCases,
                                          selection: Binding(get: { category }, set: selectCategory))
                            .disabled(submitting)
                    }
                    if category == .calories {
                        Section("Current Period Standings") {
                            ForEach(BoardMetric.currentPeriods) { metric in
                                boardDisclosure(metric)
                            }
                        }
                    }
                    if !globalRecords {
                        Section {
                            Picker("Record period", selection: $recordRange) {
                                ForEach(RecordRange.allCases, id: \.self) { range in
                                    Text(range.rawValue).tag(range)
                                }
                            }
                            .disabled(submitting)
                        }
                    }
                    if category == .workouts {
                        Section {
                            RecordCategoryBar(options: WorkoutBoardCategory.allCases, selection: $workoutSelection)
                                .disabled(submitting)
                        }
                        if case .activity(let activity) = workoutCategory,
                           activity == .stairmaster || activity == .indoorRowing {
                            Section {
                                NavigationLink {
                                    RunningRecordsView(cached: history(), weightEnabled: false, syncMessage: nil,
                                                       workoutLogOnly: activity, refreshWorkoutLog: {
                                                           await syncHealthData()
                                                           return history()
                                                       })
                                } label: {
                                    Label("My Workout Log", systemImage: "list.bullet.clipboard")
                                }
                            }
                        }
                        if workoutCategory == .running || workoutCategory == .biking {
                            Section {
                                NavigationLink {
                                    RunningRecordsView(cached: history(), weightEnabled: false, syncMessage: nil,
                                                       evidenceRunningOnly: workoutCategory == .running)
                                } label: {
                                    Label("My Evidence Entries", systemImage: "paperclip")
                                }
                            }
                        }
                        Section(workoutCategory.title) {
                            ForEach(BoardMetric.records(in: workoutCategory)) { metric in
                                if case .workout(let key) = metric {
                                    boardDisclosure(metric, title: key.metric.title)
                                } else {
                                    boardDisclosure(metric)
                                }
                            }
                        }
                    } else if category == .calories {
                        Section(recordRange == .allTime ? "All-Time Calorie Records" : "Calorie Records") {
                            ForEach(CaloriePeriod.allCases) { period in
                                boardDisclosure(.calorie(period))
                            }
                            ForEach(MoveRingPeriod.allCases) { period in
                                boardDisclosure(.moveRings(period, current: false))
                            }
                        }
                    } else if category == .steps {
                        Section("Steps") {
                            ForEach(StepPeriod.allCases) { period in
                                boardDisclosure(.steps(period))
                            }
                        }
                    } else {
                        Section(category.title) {
                            ForEach(WeightLossPeriod.allCases) { period in
                                boardDisclosure(.weightLoss(period))
                            }
                        }
                    }
                }
                if let message { Text(message) }
                Section {
                    Link("Privacy & support", destination: URL(string: "https://cloudrouzan.com/OutworkNate/privacy/")!)
                }
            }
            .navigationTitle("Records")
            .toolbar {
                if !globalRecords {
                    ToolbarItem(placement: .topBarLeading) {
                        GroupSwitcher(memberships: memberships, activeToken: token, select: selectGroup, manage: manageGroups)
                            .disabled(submitting || healthSyncInProgress)
                    }
                }
                if token != nil {
                    ToolbarItem(placement: .primaryAction) {
                        Menu("Sharing and Membership", systemImage: "ellipsis.circle") {
                            Button(bulkShareTitle) { confirmBulkShare = true }
                                .disabled(healthSyncInProgress)
                            Button("Manage Groups", action: manageGroups)
                        }
                        .disabled(submitting)
                    }
                }
            }
            .refreshable { await refresh() }
            .task(id: token) {
                requestID = UUID()
                board = nil
                loading = false
                if token != nil { await refresh() }
            }
            .onChange(of: workoutCategory) { _, _ in showBoard(nil) }
            .onChange(of: lastHealthSync) { _, _ in
                if token != nil, !submitting { Task { await refresh() } }
            }
            .onChange(of: calorieStandingsRequest, initial: true) { _, request in
                if request > 0 {
                    selectCategory(.calories)
                    showBoard(.week)
                    consumeStandingsRequest()
                }
            }
            .onChange(of: recordRange) {
                guard let metric = selectedMetric, metric.calendarPeriod == nil else { return }
                requestID = UUID()
                board = nil
                Task { await refresh() }
            }
            .onChange(of: selectedMetric) { _, expanded in
                if expanded != nil { Task { await refresh() } }
            }
            .confirmationDialog(globalRecords ? "Share this result with all Outwrk users?" : "Share this result with \(activeGroupName)?", isPresented: $confirmShare, titleVisibility: .visible) {
                Button(globalRecords ? "Share Result" : "Share with " + activeGroupName) { Task { await share() } }
            } message: {
                Text(globalRecords
                     ? "All signed-in Outwrk users can see your display name, result, date, and source."
                     : "Group members can see your display name, result, date, and source.")
            }
            .confirmationDialog(globalRecords ? "Share all eligible records with all users?" : "Share all eligible results with \(activeGroupName)?",
                                isPresented: $confirmBulkShare, titleVisibility: .visible) {
                Button(globalRecords ? "Share All Results" : "Share with " + activeGroupName) { Task { await shareAll() } }
            } message: {
                Text("Shares up to 25 results per metric for each available record period, including qualifying pounds-lost records if enabled. Individual weigh-ins and evidence photos stay on your iPhone.")
            }

        }
    }

    private func selectCategory(_ next: RecordBoardCategory) {
        guard next != category else { return }
        categorySelection = next
        showBoard(nil)
    }

    private func showBoard(_ metric: BoardMetric?) {
        guard selectedMetric != metric else { return }
        requestID = UUID()
        board = nil
        loading = false
        message = nil
        selectedMetric = metric
    }

    private func boardDisclosure(_ metric: BoardMetric, title: String? = nil) -> some View {
        DisclosureGroup(title ?? metric.title, isExpanded: Binding(
            get: { selectedMetric == metric },
            set: { expanded in
                if expanded { showBoard(metric) }
                else if selectedMetric == metric { showBoard(nil) }
            }
        )) {
            standings(for: metric)
        }
        .disabled(submitting)
    }

    @ViewBuilder
    private func standings(for metric: BoardMetric) -> some View {
        if loading { ProgressView("Loading standings") }
        if let board {
            if board.period != "all" { Text("Period starts \(board.period) · Pacific time") }
            if board.rows.isEmpty {
                Text(globalRecords ? "No results published to Everyone for this record yet."
                     : "No results shared with \(activeGroupName) for this record yet.")
                    .font(.subheadline).foregroundStyle(.secondary)
            }
            if board.rows.contains(where: { $0.mine == 1 }) {
                Label(globalRecords ? "Published to Everyone" : "Shared with " + activeGroupName,
                      systemImage: globalRecords ? "globe" : "person.2.fill")
                    .font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            }
            ForEach(board.rows) { row in
                if row.rank > 25 { Text("Your rank").font(.caption).foregroundStyle(.secondary) }
                NavigationLink {
                    resultDetail(row, category: metric)
                } label: {
                    HStack(alignment: .top, spacing: 10) {
                        BoardAvatar(photo: row.mine == 1 ? (board.avatar ?? row.avatar) : row.avatar, name: row.name)
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 4) {
                            ViewThatFits(in: .horizontal) {
                                HStack(alignment: .firstTextBaseline, spacing: 8) {
                                    standingName(row).lineLimit(1).fixedSize(horizontal: true, vertical: false)
                                    Spacer(minLength: 4)
                                    Text(metric.display(row.value)).monospacedDigit().fontWeight(.semibold)
                                        .fixedSize(horizontal: true, vertical: false)
                                }
                                VStack(alignment: .leading, spacing: 3) {
                                    standingName(row)
                                    Text(metric.display(row.value)).monospacedDigit().fontWeight(.semibold)
                                }
                            }
                            HStack(spacing: 8) {
                                Text(metric.dateLabel(row.achieved))
                                if row.evidence != nil {
                                    Label("Evidence", systemImage: "paperclip")
                                }
                            }
                            .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 3)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Rank \(row.rank), \(row.mine == 1 ? "You" : row.name), \(metric.dateLabel(row.achieved)), \(metric.display(row.value))\(row.evidence == nil ? "" : ", Evidence attached")")
                }
            }
        }
        if !hasLocalWorkoutResult(metric), case .workout(let key) = metric {
            if let duration = key.metric.minimumDuration(for: key.activity) {
                Text("A recorded value from a workout of at least \(Int(duration / 60)) minutes is required.")
                    .font(.caption).foregroundStyle(.secondary)
            } else {
                Text("Sync Apple Health to look for a personal result.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Button("Sync Apple Health", systemImage: "arrow.clockwise") {
                Task { await syncHealthData() }
            }
            .disabled(healthSyncInProgress)
        }
        Button(globalRecords ? "Publish to Everyone" : "Share with " + activeGroupName) { confirmShare = true }
            .disabled(healthSyncInProgress || !hasLocalWorkoutResult(metric))
    }

    private func hasLocalWorkoutResult(_ metric: BoardMetric) -> Bool {
        if case .workout(let key) = metric { return history().workoutHistory?[key]?.first != nil }
        return true
    }

    private func standingName(_ row: BoardRow) -> some View {
        ChallengeStandingName(name: "#\(row.rank) \(row.mine == 1 ? "You" : row.name)",
                              medal: row.medalRank.flatMap(ChallengeMedal.init(rawValue:)))
    }

    private var bulkShareTitle: String {
        return sharingAll ? "Sharing Results…" : "Share All Results"
    }

    private func resultDetail(_ row: BoardRow, category: BoardMetric) -> some View {
        let localEvidence = matchingEvidence(for: row, category: category)
        return List {
            if row.mine == 1 {
                Section {
                    Label(globalRecords ? "Published to Everyone" : "Shared with " + activeGroupName,
                          systemImage: globalRecords ? "globe" : "person.2.fill")
                }
            }
            Section("Result") {
                LabeledContent("Athlete", value: row.mine == 1 ? "You" : row.name)
                LabeledContent("Rank", value: row.rank.formatted())
                LabeledContent("Score", value: category.display(row.value))
                LabeledContent(category.calendarPeriod != nil ? "Period started" : "Record date",
                               value: category.dateLabel(row.achieved))
                LabeledContent("Last updated", value: String(row.updated.prefix(10)))
            }
            Section("Source") {
                Text(localEvidence?.sourceName ?? row.sourceLabel)
                if case .workout(let key) = category {
                    Text(key.metric.method(for: key.activity)).font(.footnote).foregroundStyle(.secondary)
                } else if case .steps = category {
                    Text(StepPeriod.method).font(.footnote).foregroundStyle(.secondary)
                } else if case .moveRings = category {
                    Text("Counts days you met your Apple Health Move goal for that day.").font(.footnote).foregroundStyle(.secondary)
                } else if case .bike(.heartRate) = category {
                    Text(CyclingMetric.heartRate.method).font(.footnote).foregroundStyle(.secondary)
                }
                if row.source == "screenshot" {
                    Text("Entered manually with a screenshot.").font(.footnote).foregroundStyle(.secondary)
                }
            }
            if let evidence = row.evidence {
                Section("Evidence") {
                    NavigationLink {
                        SharedWorkoutEvidenceView(id: evidence, token: token)
                    } label: {
                        Label("Evidence attached", systemImage: "paperclip")
                    }
                }
            }
            if row.source == "screenshot" {
                Section("Evidence") {
                    if let localEvidence, let photo = UIImage(data: localEvidence.evidence) {
                        Image(uiImage: photo)
                            .resizable()
                            .scaledToFit()
                            .accessibilityLabel("Screenshot supporting this leaderboard result")
                    } else {
                        Text(row.mine == 1 ? "The matching screenshot isn’t available on this iPhone."
                             : "The athlete’s screenshot is stored on their device.")
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .navigationTitle(category.title)
        .navigationBarTitleDisplayMode(.inline)
    }

    private func matchingEvidence(for row: BoardRow, category: BoardMetric) -> ManualRunRecord? {
        guard row.mine == 1, row.source == "screenshot", case .run(let distance) = category,
              let entry = try? ManualRunRecord.load()[distance.title],
              BoardRecordSharing.boardDate(entry.record.date) == row.achieved else { return nil }
        let value = distance == .farthest ? entry.record.meters ?? 0 : entry.record.seconds
        return (value * 100).rounded() / 100 == row.value ? entry : nil
    }

    @MainActor
    private func join() async {
        submitting = true
        defer { submitting = false }
        message = nil
        do {
            token = try await BoardCredential.join(name: name, code: code).token
            code = ""
            async let sync: Void = syncHealthData()
            await refresh()
            await sync
        } catch { message = error.localizedDescription }
    }

    @MainActor
    private func refresh() async {
        guard let token, let requested = selectedMetric else { return }
        let scope = globalRecords
        let range = scope || requested.calendarPeriod != nil ? nil : recordRange.queryValue
        let id = UUID()
        requestID = id
        loading = true
        message = nil
        defer { if requestID == id { loading = false } }
        do {
            var query = [URLQueryItem(name: "metric", value: requested.key)]
            if scope { query.append(URLQueryItem(name: "scope", value: "all-users")) }
            if let range { query.append(URLQueryItem(name: "range", value: range)) }
            let data = try await send("board", query: query)
            guard requestID == id, requested == selectedMetric, token == self.token, !Task.isCancelled else { return }
            board = try JSONDecoder().decode(GroupBoard.self, from: data)
        } catch {
            if requestID == id, !Task.isCancelled { message = error.localizedDescription }
        }
    }

    @MainActor
    private func share() async {
        guard !submitting, let selected = selectedMetric, let membership = token else { return }
        if globalRecords, membership != (try? BoardCredential.primaryToken()) {
            message = "Switch to your first group to publish on the Everyone leaderboard."
            return
        }
        let scope = globalRecords ? "all-users" : nil
        submitting = true
        defer { submitting = false }
        message = nil
        do {
            let payload: ScorePayload
            if !globalRecords && recordRange != .allTime && selected.calendarPeriod == nil {
                let scores = BoardRecordSharing.historyScores(for: selected, saved: history(),
                    manual: (try? ManualRunRecord.load()) ?? [:], weight: weightLoss(),
                    since: recordRange.personalPeriod.start(at: Date()))
                guard !scores.isEmpty else {
                    throw BoardError.message("No results for this period. Use Sync All Data in Me to refresh your records.")
                }
                payload = ScorePayload(scores: scores, scope: nil, history: true)
            } else {
                let score = try await score(for: selected)
                let dailyResult: Bool
                if case .run = selected { dailyResult = true } else { dailyResult = false }
                payload = ScorePayload(scores: [score], scope: scope, history: dailyResult)
            }
            guard membership == (try? BoardCredential.load()), !Task.isCancelled else { return }
            _ = try await sendGroupRequest("scores", token: membership, method: "PUT",
                                           body: JSONEncoder().encode(payload))
            if membership == (try? BoardCredential.load()) { published() }
            await refresh()
        } catch { message = error.localizedDescription }
    }

    @MainActor
    private func shareAll() async {
        guard !submitting, let token else { return }
        if globalRecords, token != (try? BoardCredential.primaryToken()) {
            message = "Switch to your first group to publish on the Everyone leaderboard."
            return
        }
        guard !healthSyncInProgress else {
            message = "Health data is syncing. Try again when it finishes."
            return
        }
        submitting = true
        sharingAll = true
        defer {
            sharingAll = false
            submitting = false
        }
        message = nil
        guard !Task.isCancelled else { return }
        do {
            let count = try await BoardRecordSharing.publish(token: token, global: globalRecords,
                saved: history(), weight: weightLoss(), periodCalories: periodCalories, includeAppWidePeriods: true)
            if count > 0, token == (try? BoardCredential.load()) { published() }
            await refresh()
            if message == nil {
                message = count == 0 ? "No eligible results to share. Use Sync All Data in Me to refresh your records." : "Shared \(count) results."
            }
        } catch { message = error.localizedDescription }
    }

    @MainActor
    private func score(for metric: BoardMetric) async throws -> BoardScore {
        switch metric {
        case .run(let category):
            let manual = try ManualRunRecord.load()[category.title]?.record
            let health: RunningRecord?
            do { health = try await running()[category] }
            catch {
                if manual == nil { throw error }
                health = nil
            }
            let candidates = [(manual, "screenshot"), (health, health.map(BoardRecordSharing.source(for:)) ?? "health")]
            guard let result = candidates.compactMap({ item in item.0.map { ($0, item.1) } })
                .min(by: { category.ranksBefore($0.0, $1.0) }) else { throw BoardError.message("No qualifying result yet.") }
            return BoardScore(metric: metric.key, value: category == .farthest ? result.0.meters ?? 0 : result.0.seconds,
                              achieved: BoardRecordSharing.boardDate(result.0.date), source: result.1)
        case .bike(let ride):
            guard let record = history().cycling?[ride] else {
                throw BoardError.message("Use Sync All Data in Me to load your biking records.")
            }
            return BoardScore(metric: metric.key, value: record.value, achieved: BoardRecordSharing.boardDate(record.date), source: "health",
                              workoutDuration: record.duration)
        case .workout(let key):
            guard let record = history().workoutHistory?[key]?.first else {
                throw BoardError.message("Sync All Data to check for qualifying workouts.")
            }
            return BoardRecordSharing.workoutScore(record, key: key)
        case .steps(let period):
            guard let record = history().stepHistory?[period]?.first else {
                throw BoardError.message("Use Sync All Data in Me and allow Apple Health step access.")
            }
            return BoardRecordSharing.stepScore(record, key: metric.key)
        case .calorie(let period):
            guard let record = try await calories()[period] else { throw BoardError.message("No calorie result yet.") }
            return BoardScore(metric: metric.key, value: record.calories, achieved: BoardRecordSharing.boardDate(record.start), source: "health")
        case .moveRings(let period, let current):
            guard let record = history().ringCounts(period, current: current).first, record.count > 0 else {
                throw BoardError.message("Use Sync All Data in Me to load your closed Move rings.")
            }
            return BoardRecordSharing.ringScore(record, key: metric.key)
        case .weightLoss(let period):
            guard let record = weightLoss()[period] else {
                throw BoardError.message("Enable Apple Health weight in Me vs Diesel and sync at least two weigh-ins in the period.")
            }
            return BoardScore(metric: metric.key, value: record.pounds, achieved: BoardRecordSharing.boardDate(record.start), source: "health")
        case .week, .month, .year:
            return try await BoardRecordSharing.periodScore(metric, calories: periodCalories)
        }
    }

    private func send(_ path: String, method: String = "GET", query: [URLQueryItem] = [], body: Data? = nil) async throws -> Data {
        try await sendGroupRequest(path, token: token, method: method, query: query, body: body)
    }
}

enum BoardRecordSharing {
    static let appWideKey = "autoShareAppWideRecords"
    static let groupKey = "autoShareGroupRecords"
    static let dieselKey = "autoShareDieselWeightLoss"

    @MainActor
    static func publish(token: String, global: Bool, saved: CachedHealthRecords,
                        weight: [WeightLossPeriod: WeightLossRecord],
                        periodCalories: (Date, Date) async throws -> (total: Double, missing: Int, count: Int),
                        includeAppWidePeriods: Bool = false,
                        isEnabled: () -> Bool = { true }) async throws -> Int {
        let scope = global ? "all-users" : nil
        let manual = (try? ManualRunRecord.load()) ?? [:]
        let categories = BoardMetric.records + WeightLossPeriod.allCases.map(BoardMetric.weightLoss)
        let now = Date()
        var pending = categories.flatMap { category -> [ScorePayload] in
            var scores = historyScores(for: category, saved: saved, manual: manual, weight: weight)
            if !global {
                var dates = Set(scores.map(\.achieved))
                for period in PersonalRecordPeriod.allCases where period != .allTime {
                    let recent = historyScores(for: category, saved: saved, manual: manual, weight: weight,
                                               since: period.start(at: now))
                    scores.append(contentsOf: recent.filter { dates.insert($0.achieved).inserted })
                }
            }
            return stride(from: 0, to: scores.count, by: 25).map { offset in
                ScorePayload(scores: Array(scores[offset..<min(offset + 25, scores.count)]), scope: scope, history: true)
            }
        }
        if !global || includeAppWidePeriods {
            var totals: [BoardScore] = []
            for metric in BoardMetric.currentPeriods {
                if case .moveRings(let period, _) = metric {
                    if let record = saved.ringCounts(period, current: true).first, record.count > 0 {
                        totals.append(ringScore(record, key: metric.key))
                    }
                } else if let score = try? await periodScore(metric, calories: periodCalories) {
                    totals.append(score)
                }
            }
            if !totals.isEmpty { pending.append(ScorePayload(scores: totals, scope: scope, history: nil)) }
        }
        var shared = 0
        for batch in pending {
            guard !Task.isCancelled, isEnabled(), token == (try BoardCredential.load()) else { break }
            do {
                _ = try await sendGroupRequest("scores", token: token, method: "PUT", body: JSONEncoder().encode(batch))
                shared += batch.scores.count
            } catch {
                if shared == 0 { throw error }
                throw BoardError.message("Shared \(shared) results before an error. \(error.localizedDescription)")
            }
        }
        return shared
    }

    fileprivate static func stepScore(_ record: StepTotal, key: String) -> BoardScore {
        BoardScore(metric: key, value: Double(record.count), achieved: boardDate(record.start), source: "health")
    }

    fileprivate static func ringScore(_ record: MoveRingCount, key: String) -> BoardScore {
        BoardScore(metric: key, value: Double(record.count), achieved: boardDate(record.start), source: "health")
    }

    fileprivate static func periodScore(_ metric: BoardMetric,
        calories: (Date, Date) async throws -> (total: Double, missing: Int, count: Int)) async throws -> BoardScore {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Los_Angeles")!
        calendar.firstWeekday = 2
        let now = Date()
        guard let period = metric.calendarPeriod, let interval = calendar.dateInterval(of: period, for: now) else {
            throw BoardError.message("Couldn’t determine the current period.")
        }
        let score = try await calories(interval.start, now)
        guard score.total > 0 else { throw BoardError.message("No active workout calories this period.") }
        return BoardScore(metric: metric.key, value: score.total, achieved: BoardRecordSharing.boardDate(interval.start), source: "health")
    }

    fileprivate static func runningScores(_ category: RecordCategory, saved: CachedHealthRecords,
                                          entered: RunningRecord?, since cutoff: Date? = nil) -> [BoardScore] {
        let allTime = saved.runningHistory?[category] ?? saved.running?[category].map { [$0] } ?? []
        let health = cutoff == nil ? allTime : (saved.recentRunning?[.all]?[category] ?? []) + allTime
        var candidates = health.filter { category.acceptsEstimatedTime($0.seconds) }.map { ($0, source(for: $0)) }
        if let entered { candidates.append((entered, "screenshot")) }
        var dates: Set<String> = []
        return candidates.filter { $0.0.date >= (cutoff ?? .distantPast) }
            .sorted { category.ranksBefore($0.0, $1.0) }
            .compactMap { record, source -> BoardScore? in
                let date = boardDate(record.date)
                guard dates.insert(date).inserted else { return nil }
                return BoardScore(metric: category.rawValue, value: category == .farthest ? record.meters ?? 0 : record.seconds,
                                  achieved: date, source: source)
            }.prefix(25).map { $0 }
    }

    fileprivate static func historyScores(
        for metric: BoardMetric, saved: CachedHealthRecords, manual: [String: ManualRunRecord],
        weight: [WeightLossPeriod: WeightLossRecord], since cutoff: Date? = nil
    ) -> [BoardScore] {
        switch metric {
        case .run(let category):
            return runningScores(category, saved: saved, entered: manual[category.title]?.record, since: cutoff)
        case .bike(let ride):
            let results = saved.cyclingHistory?[ride] ?? saved.cycling?[ride].map { [$0] } ?? []
            let records = cutoff == nil ? results : saved.recentCycling?[.all]?[ride] ?? results
            return records.filter { $0.date >= (cutoff ?? .distantPast) }.prefix(25).map {
                BoardScore(metric: metric.key, value: $0.value, achieved: boardDate($0.date), source: "health",
                           workoutDuration: $0.duration)
            }
        case .workout(let key):
            let results = saved.workoutHistory?[key] ?? []
            let records = cutoff == nil ? results : saved.recentWorkouts?[key] ?? results
            return records.filter { $0.date >= (cutoff ?? .distantPast) }.prefix(25).map { workoutScore($0, key: key) }
        case .steps(let period):
            return (saved.stepHistory?[period] ?? []).filter { $0.start >= (cutoff ?? .distantPast) }
                .prefix(25).map { stepScore($0, key: metric.key) }
        case .calorie(let period):
            let results = saved.calorieHistory?[period] ?? saved.calories?[period].map { [$0] } ?? []
            let records = cutoff == nil ? results : saved.recentCalories?[period] ?? results
            return records.filter { $0.start >= (cutoff ?? .distantPast) }.prefix(25).map {
                BoardScore(metric: metric.key, value: $0.calories, achieved: boardDate($0.start), source: "health")
            }
        case .moveRings(let period, let current):
            return saved.ringCounts(period, current: current).filter { $0.count > 0 && $0.start >= (cutoff ?? .distantPast) }.prefix(25)
                .map { ringScore($0, key: metric.key) }
        case .weightLoss(let period):
            guard let best = weight[period] else { return [] }
            let results = saved.weightLossHistory?[period] ?? [best]
            let records = cutoff == nil ? results : saved.recentWeightLoss?[period] ?? results
            return records.filter { $0.start >= (cutoff ?? .distantPast) }.prefix(25).map {
                BoardScore(metric: metric.key, value: $0.pounds, achieved: boardDate($0.start), source: "health")
            }
        case .week, .month, .year:
            return []
        }
    }

    fileprivate static func workoutScore(_ record: WorkoutPerformance, key: WorkoutPerformanceKey) -> BoardScore {
        BoardScore(metric: key.boardKey, value: record.value, achieved: boardDate(record.date), source: "health",
                   workoutDuration: key.metric.minimumDuration(for: key.activity) != nil ? record.duration : nil)
    }

    static func source(for record: RunningRecord) -> String {
        if record.loggedAsWalk { return record.method.hasPrefix("GPS") ? "walk-gps" : "walk-health" }
        if record.method.hasPrefix("GPS") { return "gps" }
        return record.method.hasPrefix("Full time") ? "whole-run" : "health"
    }

    static func boardDate(_ date: Date) -> String {
        let format = DateFormatter()
        format.locale = Locale(identifier: "en_US_POSIX")
        format.calendar = Calendar(identifier: .gregorian)
        format.timeZone = TimeZone(identifier: "America/Los_Angeles")
        format.dateFormat = "yyyy-MM-dd"
        return format.string(from: date)
    }

}

func sendGroupRequest(_ path: String, token: String?, method: String = "GET", query: [URLQueryItem] = [], body: Data? = nil) async throws -> Data {
    var url = URLComponents(string: "https://cloudrouzan.com/api/outwork/" + path)!
    if !query.isEmpty { url.queryItems = query }
    var request = URLRequest(url: url.url!, timeoutInterval: 20)
    request.httpMethod = method
    request.httpBody = body
    if body != nil { request.setValue("application/json", forHTTPHeaderField: "Content-Type") }
    if let token { request.setValue("Bearer " + token, forHTTPHeaderField: "Authorization") }
    let (data, response) = try await URLSession.shared.data(for: request)
    guard let status = (response as? HTTPURLResponse)?.statusCode, (200...299).contains(status) else {
        let failure = try? JSONDecoder().decode(BoardFailure.self, from: data)
        throw BoardError.message(failure?.error ?? "The leaderboard is unavailable right now.")
    }
    return data
}

private struct BadgeIcon: View {
    let index: Int
    let earned: Bool

    // The approved artwork is a 4 × 3 sheet. Crop each coin once and reuse it.
    private static let coins: [UIImage] = {
        guard let sheet = UIImage(named: "OutwrkBadges")?.cgImage else { return [] }
        let centersX = [194, 546, 896, 1247]
        let centersY = [193, 540, 886]
        return (0..<12).compactMap { index in
            let rect = CGRect(x: centersX[index % 4] - 170, y: centersY[index / 4] - 170, width: 340, height: 340)
            return sheet.cropping(to: rect).map { UIImage(cgImage: $0) }
        }
    }()

    var body: some View {
        if Self.coins.indices.contains(index) {
            Image(uiImage: Self.coins[index]).resizable().scaledToFit()
                .frame(width: 64, height: 64).clipShape(Circle())
                .saturation(earned ? 1 : 0).opacity(earned ? 1 : 0.4)
                .accessibilityHidden(true)
        }
    }
}

private struct OutwrkBadges: View {
    enum Destination: Hashable {
        case medal(title: String, records: [Medal])
        case challenge(title: String, index: Int, date: String?, detail: String)

        @ViewBuilder
        var content: some View {
            switch self {
            case .medal(let title, let records):
                List {
                    ForEach(records) { medal in
                        if let board = medal.board {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(board.title).font(.headline)
                                Text(board.display(medal.value) + " · " + board.dateLabel(medal.achieved))
                                    .font(.subheadline).foregroundStyle(.secondary)
                            }
                        }
                    }
                    if records.isEmpty { Text("No records at this rank yet.") }
                }.navigationTitle(title)
            case .challenge(let title, let index, let date, let detail):
                List {
                    VStack(spacing: 15) {
                        BadgeIcon(index: index, earned: date != nil)
                        Text(date.map { "Earned " + $0 } ?? "Locked").font(.headline)
                        Text(detail).foregroundStyle(.secondary)
                    }.frame(maxWidth: .infinity).padding()
                }.navigationTitle(title)
            }
        }
    }

    @Binding var destination: Destination?
    let token: String?
    let primary: String?
    let refreshDate: Date?
    let visible: Bool
    private struct RefreshKey: Equatable {
        let visible: Bool
        let sync: Date?
    }

    @State private var everyone = false
    @State private var group: Response?
    @State private var global: Response?
    @State private var failed = false
    @State private var loading = false
    @State private var expanded = false
    @AppStorage("outwrk.personalGoalBadge") private var personalGoal = ""
    @AppStorage("outwrk.sisyphusBadge") private var summit = ""

    private struct Response: Decodable {
        let medals: [Medal]
        let awards: [Award]
    }

    struct Medal: Decodable, Identifiable, Hashable {
        let metric: String
        let rank: Int
        let value: Double
        let achieved: String
        var id: String { metric }
        var board: BoardMetric? {
            (BoardMetric.records + WeightLossPeriod.allCases.map(BoardMetric.weightLoss)).first { $0.key == metric }
        }
    }

    private struct Award: Decodable {
        let game: String
        let date: String
    }

    private let games: [ChallengeGame] = [.sisyphus, .weakLink, .roundRobin, .armyNavy, .groupWeight, .calories, .cardio, .steps]
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 6), count: 3)

    var body: some View {
        if token != nil {
            Section("Record holders") {
                Picker("Leaderboard", selection: $everyone) {
                    Text("Group").tag(false)
                    Text("Everyone").tag(true)
                }.pickerStyle(.segmented)
                if let scores = everyone ? global : group {
                    LazyVGrid(columns: columns) {
                        ForEach(1...3, id: \.self) { rank in
                            let matches = scores.medals.filter { $0.rank == rank }
                            let title = ["Gold", "Silver", "Bronze"][rank - 1]
                            Button {
                                destination = .medal(title: title + (everyone ? " · Everyone" : " · Group"), records: matches)
                            } label: {
                                VStack(spacing: 6) {
                                    BadgeIcon(index: rank - 1, earned: !matches.isEmpty)
                                    Text("\(title) ×\(matches.count)").font(.caption.weight(.semibold))
                                }.frame(maxWidth: .infinity)
                            }.buttonStyle(.plain)
                        }
                    }
                } else if loading {
                    ProgressView("Checking standings")
                }
                if failed {
                    Button("Retry badges") { Task { await refresh() } }
                }
                Text("Your best result per all-time metric counts. Medals update as rankings change.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            .task(id: RefreshKey(visible: visible, sync: refreshDate)) {
                if visible { await refresh() }
            }
        }
        Section("Challenges") {
            let earned = games.filter { awardDate($0) != nil }
            let shown = expanded ? games : Array(earned.prefix(personalGoal.isEmpty ? 3 : 2))
            if shown.isEmpty && personalGoal.isEmpty {
                Text("Win a challenge or reach a goal to earn a badge.").foregroundStyle(.secondary)
            }
            LazyVGrid(columns: columns, spacing: 14) {
                ForEach(shown) { game in
                    let date = awardDate(game)
                    badge(index: 4 + (games.firstIndex(of: game) ?? 0), title: game.title,
                          date: date, detail: requirement(game))
                }
                if expanded || !personalGoal.isEmpty {
                    badge(index: 3, title: "Personal Goal", date: personalGoal.isEmpty ? nil : personalGoal,
                          detail: "Reach a personal goal. Average step goals count when the period ends.")
                }
            }
            Button(expanded ? "Show less" : "See all 9") { expanded.toggle() }
        }
    }

    private func badge(index: Int, title: String, date: String?, detail: String) -> some View {
        Button {
            destination = .challenge(title: title, index: index, date: date, detail: detail)
        } label: {
            VStack(spacing: 6) {
                BadgeIcon(index: index, earned: date != nil)
                Text(title).font(.caption.weight(.semibold)).multilineTextAlignment(.center)
            }.frame(maxWidth: .infinity)
        }.buttonStyle(.plain)
    }

    private func awardDate(_ game: ChallengeGame) -> String? {
        if game == .sisyphus && !summit.isEmpty { return summit }
        return group?.awards.first { $0.game == game.rawValue }?.date
    }

    private func requirement(_ game: ChallengeGame) -> String {
        switch game {
        case .sisyphus: "Reach the summit as the climber."
        case .weakLink: "Win a day with your partner."
        case .roundRobin: "Win a weekly matchup."
        case .armyNavy: "Finish on the winning team."
        case .groupWeight: "Contribute to a group that reaches its goal."
        case .calories: "Finish first in workout calories."
        case .cardio: "Finish first in Cardio Points, solo or with your team."
        case .steps: "Finish first in Daily Steps points."
        }
    }

    func refresh() async {
        guard let token else { return }
        loading = true
        defer { if !Task.isCancelled { loading = false } }
        failed = false
        do {
            let data = try await sendGroupRequest("badges", token: token)
            guard !Task.isCancelled else { return }
            group = try JSONDecoder().decode(Response.self, from: data)
            let all = try await sendGroupRequest("badges", token: primary ?? token,
                                                 query: [URLQueryItem(name: "scope", value: "all-users")])
            guard !Task.isCancelled else { return }
            global = try JSONDecoder().decode(Response.self, from: all)
        } catch {
            if !Task.isCancelled { failed = true }
        }
    }
}

struct OutwrkMeView<Records: View>: View {
    let visible: Bool
    let token: String?
    let records: () -> Records
    let openGroupRecords: () -> Void
    let manageGroups: () -> Void
    let activeGroupName: String
    let primaryMembership: Bool
    let unreadActivity: Int
    let activityRead: (Int) -> Void
    let sync: () async -> Void
    let syncing: Bool
    let lastSync: Date?
    let groupPublishedAt: Date?
    let healthMessage: String?
    let weightEnabled: Bool
    let shareStatus: String?
    let dieselStatus: String?
    @ObservedObject var workoutPush: OutwrkPushDelegate

    @AppStorage(BoardRecordSharing.appWideKey) private var autoAppWide = false
    @AppStorage(BoardRecordSharing.groupKey) private var autoGroup = false
    @AppStorage(BoardRecordSharing.dieselKey) private var autoDiesel = false
    @State private var badgeDestination: OutwrkBadges.Destination?
    @State private var pendingAppWide = false
    @State private var inviteCode: String?
    @State private var enteredCode = ""
    @State private var savingCode = false
    @State private var inviteError: String?

    @State private var profile: Profile?
    @State private var editingName = false
    @State private var draftName = ""
    @State private var savingName = false
    @State private var nameError: String?
    @State private var editingPhoto = false
    @State private var loading = false
    @State private var error: String?

    private struct Profile: Decodable {
        var name: String
        let group: String
        let isDiesel: Bool?
        var avatar: String?
    }

    var body: some View {
        NavigationStack {
            List {
                Section("Profile") {
                    if let profile {
                        HStack {
                            BoardAvatar(photo: profile.avatar, name: profile.name)
                            VStack(alignment: .leading) {
                                Text(profile.name).font(.headline)
                                Text(profile.group).font(.subheadline).foregroundStyle(.secondary)
                            }
                        }
                        Button("Edit display name") {
                            draftName = profile.name
                            nameError = nil
                            editingName = true
                        }
                        .disabled(savingName)
                        if let nameError { Text(nameError).font(.footnote).foregroundStyle(.secondary) }
                        Button("Edit profile photo") { editingPhoto = true }
                    } else if token == nil {
                        Button("Join a private group", action: openGroupRecords)
                    } else if loading {
                        ProgressView("Loading profile")
                    }
                    if let error {
                        Text(error).foregroundStyle(.secondary)
                        Button("Retry") { Task { await refresh() } }
                    }
                }
                OutwrkBadges(destination: $badgeDestination, token: token, primary: try? BoardCredential.primaryToken(), refreshDate: lastSync, visible: visible)
                Section {
                    Button {
                        Task { await sync() }
                    } label: {
                        Label(syncing ? "Syncing All Data…" : "Sync All Data", systemImage: "arrow.clockwise")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(syncing)
                    if let lastSync {
                        Text("Apple Health synced \(lastSync.formatted(date: .abbreviated, time: .shortened)).")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                    if let healthMessage { Text(healthMessage).font(.footnote).foregroundStyle(.secondary) }
                }
                if token != nil {
                    Section("Group Publishing") {
                        if let groupPublishedAt {
                            Text("Group records published \(groupPublishedAt.formatted(date: .abbreviated, time: .shortened)).")
                        } else {
                            Text("No group publication recorded on this iPhone yet.")
                        }
                    }
                    .font(.footnote)
                }
                Section {
                    Button(action: manageGroups) {
                        LabeledContent("Groups", value: token == nil ? "Join a Group" : activeGroupName)
                    }
                    .disabled(syncing)
                }
                NavigationLink("Personal Records", destination: records)
                if token != nil {
                    NavigationLink {
                        OutwrkActivityView(token: token, markRead: activityRead)
                    } label: {
                        HStack {
                            Label("Activity", systemImage: "bell")
                            Spacer()
                            if unreadActivity > 0 { Text(unreadActivity.formatted()).foregroundStyle(.secondary) }
                        }
                    }
                    #if !OUTWRK_ADMIN
                    if let token {
                        NavigationLink {
                            OutwrkWorkoutAlertSettings(token: token, group: activeGroupName, push: workoutPush)
                        } label: {
                            Label("Workout Alerts", systemImage: "bell.badge")
                        }
                    }
                    #endif
                    sharingSettings
                    inviteSettings
                }
            }
            .navigationTitle("Me")
            .navigationDestination(item: $badgeDestination) { $0.content }
            .alert("Edit display name", isPresented: $editingName) {
                TextField("Display name", text: $draftName)
                Button("Cancel", role: .cancel) {}
                Button("Save") { Task { await saveDisplayName() } }
                    .disabled(draftName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            } message: {
                Text("This is the name shown next to your results.")
            }
            .onChange(of: autoGroup) { _, enabled in if enabled { Task { await sync() } } }
            .onChange(of: autoDiesel) { _, enabled in if enabled { Task { await sync() } } }
            .confirmationDialog("Automatically share with all Outwrk users?", isPresented: $pendingAppWide, titleVisibility: .visible) {
                Button("Turn on automatic sharing") {
                    autoAppWide = true
                    Task { await sync() }
                }
            } message: {
                Text("Signed-in users can see your display name, eligible records, their dates, and their sources. Your profile photo and evidence stay out of the app-wide board.")
            }
            .task(id: token) {
                profile = nil
                inviteCode = nil
                enteredCode = ""
                await refresh()
                if let token, let saved = try? BoardCredential.loadInvite() {
                    do {
                        if try await checkInvite(saved, token: token), !Task.isCancelled { inviteCode = saved }
                    } catch {
                        if !Task.isCancelled { inviteError = "Couldn’t verify the saved invite code." }
                    }
                }
            }
            .refreshable { await refresh() }
            .sheet(isPresented: $editingPhoto) {
                BoardPhotoEditor(current: profile?.avatar) { photo in
                    let body = try JSONEncoder().encode(BoardPhotoPayload(photo: photo))
                    _ = try await sendGroupRequest("profile", token: token, method: "PUT", body: body)
                    profile?.avatar = photo
                }
            }
        }
    }

    private var sharingSettings: some View {
        Section("Automatically Share on Sync") {
            Toggle("Me vs Diesel", isOn: $autoDiesel)
                .disabled(!(profile?.isDiesel ?? (profile?.name.lowercased() == "diesel")) || !weightEnabled)
            Text("Shares Diesel’s seven-day pounds lost with your private group when Apple Health weight is enabled.")
                .font(.footnote).foregroundStyle(.secondary)
            if autoDiesel, let dieselStatus { Text(dieselStatus).font(.footnote) }
            Toggle("Share with " + activeGroupName, isOn: $autoGroup)
            Text("Shares eligible records and weekly and monthly calorie totals with your group.")
                .font(.footnote).foregroundStyle(.secondary)
            Toggle("All-Time Leaderboard", isOn: Binding(get: { autoAppWide }, set: { enabled in
                if enabled { pendingAppWide = true } else { autoAppWide = false }
            }))
            .disabled(!primaryMembership)
            Text(primaryMembership ? "Shares eligible all-time records with signed-in Outwrk users."
                                   : "Switch to your first group to publish on the Everyone leaderboard.")
                .font(.footnote).foregroundStyle(.secondary)
            if let shareStatus { Text(shareStatus).font(.footnote) }
        }
    }

    private var inviteSettings: some View {
        Section("Group Invite") {
            if let saved = inviteCode {
                LabeledContent("Invite code", value: saved)
                    .textSelection(.enabled)
                ShareLink("Share invite", item: "Join my private group in Outwrk. Enter invite code \(saved) in Me → Groups.")
                Button("Update saved invite code") {
                    inviteCode = nil
                }
            } else {
                SecureField("Current invite code", text: $enteredCode)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                Button("Save invite code") { Task { await saveInvite() } }
                    .disabled(savingCode || enteredCode.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                Text("Enter your group’s current code once to show it here and share it.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            if let inviteError { Text(inviteError).font(.footnote).foregroundStyle(.secondary) }
        }
    }

    private struct DisplayName: Codable { let name: String }

    private func saveDisplayName() async {
        guard let token, !savingName else { return }
        let name = draftName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard name != profile?.name else { return }
        savingName = true
        defer { savingName = false }
        do {
            let body = try JSONEncoder().encode(DisplayName(name: name))
            let data = try await sendGroupRequest("profile", token: token, method: "PUT", body: body)
            guard token == (try BoardCredential.load()) else { return }
            profile?.name = try JSONDecoder().decode(DisplayName.self, from: data).name
        } catch {
            if token == (try? BoardCredential.load()) { nameError = error.localizedDescription }
        }
    }

    private struct Invite: Codable { let code: String }
    private struct InviteCheck: Decodable { let valid: Bool }

    private func checkInvite(_ code: String, token: String) async throws -> Bool {
        let body = try JSONEncoder().encode(Invite(code: code))
        let data = try await sendGroupRequest("invite-code", token: token, method: "PUT", body: body)
        return try JSONDecoder().decode(InviteCheck.self, from: data).valid
    }

    private func saveInvite() async {
        guard let token, !savingCode else { return }
        savingCode = true
        inviteError = nil
        defer { savingCode = false }
        let code = enteredCode.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        do {
            guard try await checkInvite(code, token: token) else {
                inviteError = "That code doesn’t match your current group."
                return
            }
            guard token == (try BoardCredential.load()) else { return }
            try BoardCredential.saveInvite(code)
            inviteCode = code
            enteredCode = ""
        } catch { inviteError = error.localizedDescription }
    }

    private func refresh() async {
        error = nil
        guard let token else { return }
        loading = true
        defer { loading = false }
        do {
            let data = try await sendGroupRequest("profile", token: token)
            guard !Task.isCancelled else { return }
            profile = try JSONDecoder().decode(Profile.self, from: data)
        } catch {
            if !Task.isCancelled { self.error = error.localizedDescription }
        }
    }
}

enum OutwrkActivity {
    static let cursorKey = "lastReadOutwrkActivity"

    struct Count: Decodable { let unread: Int }

    static func unread(token: String, after: Int) async throws -> Int {
        let data = try await sendGroupRequest("activity-count", token: token,
                                            query: [URLQueryItem(name: "after", value: String(after))])
        return try JSONDecoder().decode(Count.self, from: data).unread
    }
}

private struct OutwrkActivityView: View {
    let token: String?
    let markRead: (Int) -> Void
    @State private var feed: Feed?
    @State private var error: String?

    private struct Feed: Decodable {
        let records: [RecordNotice]
        let challenges: [Reminder]
    }

    private struct RecordNotice: Decodable, Identifiable {
        let id: Int
        let name: String
        let metric: String
        let value: Double
        let achieved: String
        let source: String

        private var board: BoardMetric? {
            let key = String(metric.dropFirst(global ? "all-users:".count : 0))
            let metrics = BoardMetric.records + WeightLossPeriod.allCases.map(BoardMetric.weightLoss) + BoardMetric.currentPeriods
            return metrics.first { $0.key == key }
        }

        private var global: Bool { metric.hasPrefix("all-users:") }

        var title: String { "\(name) beat your \(board?.title ?? "leaderboard") record" }

        var result: String {
            let score = board?.display(value) ?? value.formatted()
            let date = board?.dateLabel(achieved) ?? achieved
            let scope = global ? "All-Time Leaderboard" : "Group Records"
            return "\(score) · \(date) · \(scope)"
        }

        var evidenceSource: String {
            switch source {
            case "manual-evidence": "Manual result with evidence"
        case "gps": "GPS estimate"
            case "screenshot": "Manually entered"
            case "whole-run": "Whole-run time"
            case "walk-gps": "GPS estimate from a walking workout"
            case "walk-health": "Apple Health walking workout"
            default: "Apple Health"
            }
        }
    }

    private struct Reminder: Decodable, Identifiable {
        let challenge: String
        let start: String
        let end: String
        var id: String { challenge }
    }

    var body: some View {
        List {
            if let feed {
                Section("Challenge Reminders") {
                    if feed.challenges.isEmpty { Text("No upcoming or active signups.") }
                    ForEach(feed.challenges.sorted { ($0.start, $0.challenge) < ($1.start, $1.challenge) }) { reminder in
                        if let game = ChallengeGame(rawValue: reminder.challenge) {
                            LabeledContent {
                                Text(reminderDate(reminder))
                            } label: {
                                Label(game.title, systemImage: game.symbol)
                            }
                        }
                    }
                }
                Section("Leaderboard Activity") {
                    if feed.records.isEmpty { Text("No record changes yet.") }
                    ForEach(feed.records) { record in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(record.title).font(.headline)
                            Text(record.result)
                            Text(record.evidenceSource)
                        }
                        .font(.footnote)
                    }
                }
            } else if error == nil {
                ProgressView("Loading activity")
            }
            if let error {
                Text(error)
                Button("Retry") { Task { await refresh() } }
            }
        }
        .navigationTitle("Activity")
        .task(id: token) { await refresh() }
        .refreshable { await refresh() }
    }

    private func reminderDate(_ reminder: Reminder) -> String {
        let style = Date.ISO8601FormatStyle(timeZone: leaderboardCalendar.timeZone)
            .year().month().day().dateSeparator(.dash)
        let future = Date().formatted(style) < reminder.start
        let key = future ? reminder.start : reminder.end
        var display = Date.FormatStyle().month(.abbreviated).day()
        display.timeZone = leaderboardCalendar.timeZone
        return (future ? "Starts " : "Ends ") + ((try? style.parse(key))?.formatted(display) ?? key)
    }

    private func refresh() async {
        error = nil
        guard let token else {
            error = "Join a group to see your activity."
            feed = nil
            return
        }
        do {
            let data = try await sendGroupRequest("activity", token: token)
            guard !Task.isCancelled else { return }
            let loaded = try JSONDecoder().decode(Feed.self, from: data)
            feed = loaded
            if let latest = loaded.records.map(\.id).max() { markRead(latest) }
        } catch {
            if !Task.isCancelled { self.error = error.localizedDescription }
        }
    }
}

#if !OUTWRK_ADMIN
struct OutwrkParticipationPrompt: View {
    let token: String?
    let refreshID: Date?
    let join: () -> Void
    let sharing: () -> Void

    @AppStorage("dismissedOutwrkJoinPrompt") private var dismissedJoin = false
    @AppStorage("dismissedOutwrkSharingPrompt") private var dismissedSharing = false
    @AppStorage(BoardRecordSharing.groupKey) private var autoGroup = false
    @State private var hasShared: Bool?

    private struct Participation: Decodable { let shared: Bool }
    private struct RefreshKey: Equatable {
        let token: String?
        let date: Date?
    }

    var body: some View {
        Group {
            if token == nil && !dismissedJoin {
                prompt("Join a group", detail: "Use an invite code to compare records and join challenges.",
                       actionTitle: "Enter invite code", action: join) { dismissedJoin = true }
            } else if token != nil && hasShared == false && !autoGroup && !dismissedSharing {
                prompt("Share results with your group", detail: "Sync Apple Health and choose which results to share.",
                       actionTitle: "Open sharing settings", action: sharing) { dismissedSharing = true }
            }
        }
        .task(id: RefreshKey(token: token, date: refreshID)) {
            guard let token else { hasShared = nil; return }
            do {
                let data = try await sendGroupRequest("group-participation", token: token)
                guard !Task.isCancelled else { return }
                hasShared = try JSONDecoder().decode(Participation.self, from: data).shared
            } catch {
                if !Task.isCancelled { hasShared = nil }
            }
        }
    }

    private func prompt(_ title: String, detail: String, actionTitle: String, action: @escaping () -> Void,
                        dismiss: @escaping () -> Void) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(title).font(.headline)
                Spacer()
                Button(action: dismiss) { Image(systemName: "xmark.circle") }
                    .accessibilityLabel("Dismiss reminder")
            }
            Text(detail).font(.subheadline).foregroundStyle(.secondary)
            Button(actionTitle, action: action).buttonStyle(.bordered)
        }
        .padding()
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 16))
    }
}
#endif

#if OUTWRK_ADMIN
struct OutwrkAdminInsights: View {
    let token: String?
    @State private var insightsToken: String?
    @State private var groups: [Group]?
    @State private var error: String?

    private struct Group: Decodable, Identifiable {
        let id: String
        let name: String
    }

    private struct Directory: Decodable { let groups: [Group] }

    var body: some View {
        NavigationStack {
            List {
                Section("Groups") {
                    if let groups {
                        ForEach(groups) { group in
                            NavigationLink(group.name) {
                                OutwrkGroupInsights(token: insightsToken, groupID: group.id)
                            }
                        }
                    } else if let error {
                        Text(error)
                    } else {
                        ProgressView("Loading groups")
                    }
                }
                Section("Beta Testers") {
                    Text("Outwrk creates a profile when a tester joins a group.")
                        .font(.footnote).foregroundStyle(.secondary)
                    Link("All testers in App Store Connect",
                         destination: URL(string: "https://appstoreconnect.apple.com/teams/39d8cad0-b960-4a2b-b0ee-7879808d91b2/apps/6841725010/testflight/testers")!)
                }
                Section("TestFlight") {
                    Link("Installs, sessions, crashes, and feedback",
                         destination: URL(string: "https://appstoreconnect.apple.com/apps/6841725010/testflight/ios")!)
                }
            }
            .navigationTitle("Insights")
            .task(id: token) {
                groups = nil
                await refresh()
            }
            .refreshable { await refresh() }
        }
    }

    private func refresh() async {
        error = nil
        let shared = try? BoardCredential.loadForInsights()
        let candidates = [shared, token].compactMap { $0 }
        guard !candidates.isEmpty else {
            error = "Open Outwrk on this iPhone to use your existing group membership, then pull down to refresh."
            return
        }
        for candidate in candidates {
            do {
                let data = try await sendGroupRequest("groups-insights", token: candidate)
                guard !Task.isCancelled else { return }
                groups = try JSONDecoder().decode(Directory.self, from: data).groups
                insightsToken = candidate
                error = nil
                return
            } catch {
                if !Task.isCancelled { self.error = error.localizedDescription }
            }
        }
    }
}

private struct OutwrkGroupInsights: View {
    let token: String?
    let groupID: String
    @State private var report: Report?
    @State private var error: String?

    private struct Report: Decodable {
        let group: String
        let members: [Member]
    }

    private struct Member: Decodable, Identifiable {
        let id: String
        let name: String
        let lastShared: Date?
        let signups: Int
    }

    var body: some View {
        List {
                if let report {
                    Section(report.group) {
                        LabeledContent("Group members", value: report.members.count.formatted())
                        LabeledContent("Shared a result in the last 7 days",
                                       value: report.members.count { member in
                                           member.lastShared.map { $0 >= Date().addingTimeInterval(-7 * 86_400) } ?? false
                                       }.formatted())
                        LabeledContent("Members who joined a challenge",
                                       value: report.members.count { $0.signups > 0 }.formatted())
                    }
                    Section("Member Activity") {
                        ForEach(report.members) { member in
                            VStack(alignment: .leading, spacing: 4) {
                                Text(member.name).font(.headline)
                                Text(member.lastShared.map {
                                    "Last shared " + $0.formatted(date: .abbreviated, time: .omitted)
                                } ?? "No shared results yet")
                                Text("\(member.signups) challenge signups")
                            }
                            .foregroundStyle(.primary)
                            .font(.subheadline)
                        }
                    }
                } else if token != nil, error == nil {
                    ProgressView("Loading group activity")
                }
                if let error { Text(error) }
        }
        .navigationTitle(report?.group ?? "Group Insights")
        .task { await refresh() }
        .refreshable { await refresh() }
    }

    private func refresh() async {
        error = nil
        guard let token else {
            error = "Join your private group to view its activity."
            return
        }
        do {
            let data = try await sendGroupRequest("group-insights", token: token, query: [URLQueryItem(name: "group", value: groupID)])
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .custom { value in
                let field = try value.singleValueContainer()
                let text = try field.decode(String.self)
                return try Date.ISO8601FormatStyle(includingFractionalSeconds: true).parse(text)
            }
            guard !Task.isCancelled else { return }
            report = try decoder.decode(Report.self, from: data)
        } catch {
            if !Task.isCancelled { self.error = error.localizedDescription }
        }
    }
}
#endif

private struct JoinGroup: Encodable { let name: String; let code: String }
private struct JoinedGroup: Decodable {
    let token: String
    let group: String
    let groupId: String?
    let description: String?
}
private struct BoardFailure: Decodable { let error: String }
private struct ScorePayload: Encodable {
    let scores: [BoardScore]
    let scope: String?
    let history: Bool?
}
private struct BoardScore: Encodable {
    let metric: String
    let value: Double
    let achieved: String
    let source: String
    var workoutDuration: Double? = nil
}
private struct GroupBoard: Decodable {
    let group: String
    let period: String
    let rows: [BoardRow]
    let avatar: String?
}
private struct BoardRow: Decodable, Identifiable {
    let rank: Int
    let medalRank: Int?
    let name: String
    let value: Double
    let achieved: String
    let source: String
    let evidence: String?
    let updated: String
    let mine: Int
    let avatar: String?

    var id: Int { rank }
    var sourceLabel: String {
        switch source {
        case "gps": "GPS estimate"
        case "screenshot": "Screenshot on device"
        case "whole-run": "Whole-run time"
            case "walk-gps": "GPS estimate from a walking workout"
            case "walk-health": "Apple Health walking workout"
        default: "Apple Health"
        }
    }
}

private enum BoardError: LocalizedError {
    case message(String)
    var errorDescription: String? {
        switch self { case .message(let text): text }
    }
}

struct OutwrkMembership: Codable, Identifiable {
    var id: String
    let token: String
    var group: String
    var inviteCode: String?
    var description: String?
}

enum BoardCredential {
    private static let key: [String: Any] = [
        kSecClass as String: kSecClassGenericPassword,
        kSecAttrService as String: "com.cloudrouzan.outwork.leaderboard",
        kSecAttrAccount as String: "membership",
    ]

    private static var inviteKey: [String: Any] {
        key.merging([kSecAttrAccount as String: "invite-code"]) { _, new in new }
    }

    private static var pendingGroupKey: [String: Any] {
        key.merging([kSecAttrAccount as String: "pending-group-creation"]) { _, new in new }
    }

    private static var membershipsKey: [String: Any] {
        key.merging([kSecAttrAccount as String: "memberships-v1"]) { _, new in new }
    }

    private static let insightsKey = key.merging([
        kSecAttrAccessGroup as String: "AU5DRK6LYG.com.cloudrouzan.outwrk.insights",
        kSecAttrAccount as String: "insights-membership",
    ]) { _, new in new }

    private struct Memberships: Codable {
        var entries: [OutwrkMembership]
        var activeToken: String?
        var legacyToken: String?
    }

    private struct GroupInfo: Decodable {
        let group: String
        let groupId: String
        let description: String?
    }

    private struct GroupCreation: Codable {
        let id: String
        let token: String
        let code: String
        let group: String
        let description: String
        let name: String
    }

    private static let preferenceKeys = [
        BoardRecordSharing.dieselKey, BoardRecordSharing.appWideKey, BoardRecordSharing.groupKey,
        OutwrkActivity.cursorKey, "lastGroupPublication", "sisyphusEnrolledDate", "sisyphusLastLoss",
        "sisyphusRestartHistory", "sisyphusPortrait", "outwrk.sisyphusBadge",
    ]
    private static let preferenceOwner = "groups.preferenceOwner"

    static func loadForInsights() throws -> String? { try read(insightsKey) }
    static func shareForInsights(_ token: String) throws { try write(token, for: insightsKey) }

    private static func vault() throws -> Memberships {
        if let encoded = try read(membershipsKey) {
            return try JSONDecoder().decode(Memberships.self, from: Data(encoded.utf8))
        }
        let legacy = try read(key)
        return Memberships(entries: try legacy.map {
            [OutwrkMembership(id: "legacy", token: $0, group: "My Group", inviteCode: try read(inviteKey))]
        } ?? [], activeToken: legacy, legacyToken: legacy)
    }

    private static func save(_ vault: Memberships) throws {
        let json = try JSONEncoder().encode(vault)
        try write(String(decoding: json, as: UTF8.self), for: membershipsKey)
    }

    static func load() throws -> String? {
        let saved = try vault()
        let defaults = UserDefaults.standard
        if let owner = defaults.string(forKey: preferenceOwner), owner != saved.activeToken.map(preferenceID) {
            restorePreferences(saved.activeToken)
        } else if defaults.string(forKey: preferenceOwner) == nil, let active = saved.activeToken {
            defaults.set(preferenceID(active), forKey: preferenceOwner)
        }
        return saved.activeToken
    }

    static func memberships() throws -> [OutwrkMembership] { try vault().entries }
    static func activeMembership() throws -> OutwrkMembership? {
        let stored = try vault()
        return stored.entries.first { $0.token == stored.activeToken }
    }
    static func legacyMembership() throws -> OutwrkMembership? {
        let stored = try vault()
        return stored.entries.first { $0.token == stored.legacyToken }
    }
    static func primaryToken() throws -> String? { try vault().entries.first?.token }

    static func loadInvite() throws -> String? { try activeMembership()?.inviteCode }

    static func saveInvite(_ code: String) throws {
        var stored = try vault()
        guard let index = stored.entries.firstIndex(where: { $0.token == stored.activeToken }) else { return }
        stored.entries[index].inviteCode = code
        try save(stored)
    }

    @MainActor
    static func updateGroup(for token: String) async throws {
        let data = try await sendGroupRequest("profile", token: token)
        let info = try JSONDecoder().decode(GroupInfo.self, from: data)
        var stored = try vault()
        guard let index = stored.entries.firstIndex(where: { $0.token == token }) else { return }
        guard stored.entries[index].id != info.groupId || stored.entries[index].group != info.group ||
              stored.entries[index].description != info.description else { return }
        stored.entries[index].id = info.groupId
        stored.entries[index].group = info.group
        stored.entries[index].description = info.description
        try save(stored)
    }

    @MainActor
    static func join(name: String, code: String) async throws -> OutwrkMembership {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let code = code.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let owner = try load()
        if let owner {
            try await updateGroup(for: owner)
            let body = try JSONEncoder().encode(["code": code])
            let data = try await sendGroupRequest("group-invite", token: owner, method: "PUT", body: body)
            let group = try JSONDecoder().decode(GroupInfo.self, from: data)
            if try memberships().contains(where: { $0.id == group.groupId }) {
                throw BoardError.message("You’re already a member of \(group.group). Switch to it in Me → Groups.")
            }
        }
        let body = try JSONEncoder().encode(JoinGroup(name: name, code: code))
        let data = try await sendGroupRequest("join", token: nil, method: "POST", body: body)
        let joined = try JSONDecoder().decode(JoinedGroup.self, from: data)
        var stored = try vault()
        let membership = OutwrkMembership(id: joined.groupId ?? UUID().uuidString, token: joined.token,
                                         group: joined.group, inviteCode: code, description: joined.description)
        stored.entries.append(membership)
        try changeActive(membership.token, in: &stored)
        return membership
    }

    @MainActor
    static func createGroup(group: String, description: String, name: String) async throws -> OutwrkMembership {
        let group = group.trimmingCharacters(in: .whitespacesAndNewlines)
        let description = description.trimmingCharacters(in: .whitespacesAndNewlines)
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let pending = try read(pendingGroupKey).map {
            try JSONDecoder().decode(GroupCreation.self, from: Data($0.utf8))
        }
        let draft: GroupCreation
        if let pending, pending.group == group, pending.description == description, pending.name == name {
            draft = pending
        } else {
            draft = GroupCreation(id: UUID().uuidString.lowercased(), token: try randomHex(byteCount: 32),
                                  code: try randomHex(byteCount: 16), group: group, description: description, name: name)
        }
        let body = try JSONEncoder().encode(draft)
        try write(String(decoding: body, as: UTF8.self), for: pendingGroupKey)
        let data = try await sendGroupRequest("groups", token: nil, method: "POST", body: body)
        let created = try JSONDecoder().decode(JoinedGroup.self, from: data)
        guard created.token == draft.token, created.groupId == draft.id else {
            throw BoardError.message("Couldn’t confirm the new group.")
        }
        var stored = try vault()
        let entry = OutwrkMembership(id: draft.id, token: draft.token, group: created.group,
                                    inviteCode: draft.code, description: created.description)
        if !stored.entries.contains(where: { $0.token == entry.token }) { stored.entries.append(entry) }
        try changeActive(entry.token, in: &stored)
        SecItemDelete(pendingGroupKey as CFDictionary)
        return entry
    }

    private static func randomHex(byteCount: Int) throws -> String {
        var bytes = [UInt8](repeating: 0, count: byteCount)
        guard SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes) == errSecSuccess else {
            throw BoardError.message("Couldn’t generate a private group invite.")
        }
        return bytes.map { String(format: "%02x", $0) }.joined()
    }

    @MainActor
    static func select(_ token: String) throws {
        var stored = try vault()
        guard stored.entries.contains(where: { $0.token == token }) else {
            throw BoardError.message("This membership is unavailable.")
        }
        try changeActive(token, in: &stored)
    }

    @MainActor
    static func leave(token: String) async throws -> String? {
        _ = try await sendGroupRequest("membership", token: token, method: "DELETE")
        var stored = try vault()
        stored.entries.removeAll { $0.token == token }
        let active = stored.activeToken == token ? stored.entries.first?.token : stored.activeToken
        try changeActive(active, in: &stored)
        UserDefaults.standard.removeObject(forKey: preferenceStorageKey(token))
        return active
    }

    private static func changeActive(_ token: String?, in stored: inout Memberships) throws {
        let previous = stored.activeToken
        if previous != token {
            if let previous {
                let defaults = UserDefaults.standard
                let values = preferenceKeys.reduce(into: [String: Any]()) { $0[$1] = defaults.object(forKey: $1) }
                defaults.set(values, forKey: preferenceStorageKey(previous))
                defaults.set(preferenceID(previous), forKey: preferenceOwner)
            }
            stored.activeToken = token
        }
        try save(stored)
        if previous != token { restorePreferences(token) }
        #if !OUTWRK_ADMIN
        if let token { try? shareForInsights(token) }
        else { SecItemDelete(insightsKey as CFDictionary) }
        #endif
    }

    private static func restorePreferences(_ token: String?) {
        let defaults = UserDefaults.standard
        let values = token.flatMap { defaults.dictionary(forKey: preferenceStorageKey($0)) } ?? [:]
        for key in preferenceKeys { defaults.set(values[key], forKey: key) }
        defaults.set(token.map(preferenceID), forKey: preferenceOwner)
    }

    static func preferenceID(_ token: String) -> String {
        SHA256.hash(data: Data(token.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    private static func preferenceStorageKey(_ token: String) -> String {
        "groups.preferences." + preferenceID(token)
    }

    private static func read(_ key: [String: Any]) throws -> String? {
        var result: CFTypeRef?
        let status = SecItemCopyMatching(key.merging([kSecReturnData as String: true]) { _, new in new } as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let bytes = result as? Data else { throw BoardError.message("Couldn’t read your group membership.") }
        return String(data: bytes, encoding: .utf8)
    }

    private static func write(_ value: String, for key: [String: Any]) throws {
        let values = [kSecValueData as String: Data(value.utf8)]
        let update = SecItemUpdate(key as CFDictionary, values as CFDictionary)
        if update == errSecSuccess { return }
        let entry = key.merging(values) { _, new in new }.merging([
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
        ]) { _, new in new }
        guard update == errSecItemNotFound, SecItemAdd(entry as CFDictionary, nil) == errSecSuccess else {
            throw BoardError.message("Couldn’t save your group membership.")
        }
    }


}


private struct BoardPhotoPayload: Encodable {
    let photo: String?

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(photo, forKey: .avatar)
    }

    private enum CodingKeys: String, CodingKey { case avatar }
}

private struct BoardAvatar: View {
    let photo: String?
    let name: String

    var body: some View {
        Group {
            if let photo, let data = Data(base64Encoded: photo), let image = UIImage(data: data) {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                Text(name.prefix(1).uppercased())
                    .font(.caption.bold())
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(.quaternary)
            }
        }
        .frame(width: 38, height: 38)
        .clipShape(Circle())
        .accessibilityHidden(true)
    }
}

private struct BoardPhotoEditor: View {
    let current: String?
    let save: (String?) async throws -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var selected: PhotosPickerItem?
    @State private var photo: String?
    @State private var busy = false
    @State private var error: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    BoardAvatar(photo: photo, name: "You")
                    PhotosPicker("Choose a photo", selection: $selected, matching: .images)
                        .disabled(busy)
                    if photo != nil {
                        Button("Remove photo", role: .destructive) { photo = nil }
                            .disabled(busy)
                    }
                    Text("Your profile photo is visible to members of your group.")
                }
                if let error { Text(error) }
            }
            .navigationTitle("Profile photo")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }.disabled(busy)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { Task { await submit() } }
                        .disabled(busy || photo == current)
                }
            }
            .onAppear { photo = current }
            .onChange(of: selected) { _, item in
                guard let item else { return }
                busy = true
                Task { await load(item) }
            }
        }
    }

    @MainActor
    private func load(_ item: PhotosPickerItem) async {
        defer { busy = false }
        do {
            guard let data = try await item.loadTransferable(type: Data.self),
                  let source = CGImageSourceCreateWithData(data as CFData, nil),
                  let thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                    kCGImageSourceCreateThumbnailFromImageAlways: true,
                    kCGImageSourceCreateThumbnailWithTransform: true,
                    kCGImageSourceThumbnailMaxPixelSize: 128,
                  ] as CFDictionary) else { throw BoardError.message("Couldn’t open that photo.") }
            let image = UIImage(cgImage: thumbnail)
            guard let jpeg = [0.75, 0.5, 0.3].lazy.compactMap({ image.jpegData(compressionQuality: $0) })
                .first(where: { $0.count <= 12000 }) else { throw BoardError.message("Choose a smaller photo.") }
            photo = jpeg.base64EncodedString()
            error = nil
        } catch { self.error = error.localizedDescription }
    }

    @MainActor
    private func submit() async {
        busy = true
        defer { busy = false }
        do {
            try await save(photo)
            dismiss()
        } catch { self.error = error.localizedDescription }
    }
}
