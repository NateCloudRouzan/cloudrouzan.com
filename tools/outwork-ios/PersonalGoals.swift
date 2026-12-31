import HealthKit
import SwiftUI

enum PersonalGoalKind: String, CaseIterable, Codable, Identifiable {
    case weight = "Weight Loss"
    case steps = "Average Daily Steps"
    case calories = "Active Workout Calories"
    case distance = "Workout Distance"
    case duration = "Workout Time"
    case runTime = "Target Run Time"
    case runRecord = "Beat a Running Record"

    var id: Self { self }
    var isTimedRun: Bool { self == .runTime || self == .runRecord }

    var defaultTarget: Double {
        switch self {
        case .weight: 5
        case .steps: 10_000
        case .calories: 3_000
        case .distance, .runTime: 10
        case .duration: 120
        case .runRecord: 0
        }
    }

    var targetLabel: String {
        switch self {
        case .weight: "Pounds to lose"
        case .steps: "Average steps per day"
        case .calories: "Active workout calories"
        case .distance: "Miles"
        case .duration: "Total workout minutes"
        case .runTime: "Target time in minutes"
        case .runRecord: "Time to beat"
        }
    }
}

enum PersonalGoalActivity: String, CaseIterable, Codable, Identifiable {
    case running = "Running", walking = "Walking", cycling = "Biking", rowing = "Rowing"
    case stairmaster = "StairMaster", elliptical = "Elliptical", swimming = "Swimming", yoga = "Yoga"
    case basketball = "Basketball", tennis = "Tennis", hiit = "HIIT"

    var id: Self { self }
    var workoutTypes: [HKWorkoutActivityType] {
        switch self {
        case .running: [.running]
        case .walking: [.walking]
        case .cycling: [.cycling]
        case .rowing: [.rowing]
        case .stairmaster: [.stairClimbing, .stairs]
        case .elliptical: [.elliptical]
        case .swimming: [.swimming]
        case .yoga: [.yoga]
        case .basketball: [.basketball]
        case .tennis: [.tennis]
        case .hiit: [.highIntensityIntervalTraining]
        }
    }

    static let distanceActivities: [Self] = [.running, .walking, .cycling, .rowing, .elliptical, .swimming]

    var distanceType: HKQuantityType? {
        switch self {
        case .running, .walking: HKQuantityType(.distanceWalkingRunning)
        case .cycling: HKQuantityType(.distanceCycling)
        case .swimming: HKQuantityType(.distanceSwimming)
        case .rowing:
            if #available(iOS 18, *) { HKQuantityType(.distanceRowing) } else { nil }
        default: nil
        }
    }
}

struct PersonalGoal: Codable, Identifiable {
    var id = UUID()
    let kind: PersonalGoalKind
    let activity: PersonalGoalActivity
    let distance: RecordCategory
    let start: Date
    let end: Date
    let target: Double

    static let filename = "personal-goals.json"

    var title: String {
        switch kind {
        case .distance, .duration: "\(activity.rawValue) · \(kind.rawValue)"
        case .runRecord: "Beat My \(distance.title) Record"
        case .runTime: "\(distance.title) Time Goal"
        default: kind.rawValue
        }
    }

    var endExclusive: Date {
        challengeCalendar.date(byAdding: .day, value: 1, to: end) ?? end
    }

    func achieved(_ value: Double?) -> Bool {
        guard let value else { return false }
        if kind == .runRecord { return value < target }
        if kind == .runTime { return value <= target }
        return value >= target
    }

    func display(_ value: Double) -> String {
        switch kind {
        case .runTime, .runRecord:
            return distance.display(RunningRecord(seconds: value, date: .distantPast, method: ""))
        default:
            let unit: String
            switch kind {
            case .weight: unit = " lb"
            case .steps: unit = " steps/day"
            case .calories: unit = " kcal"
            case .distance: unit = " mi"
            case .duration: unit = " min"
            default: unit = ""
            }
            return value.formatted(.number.precision(.fractionLength(0...1))) + unit
        }
    }

    func progressLabel(_ value: Double?) -> String {
        guard let value else { return "Target " + display(target) }
        if achieved(value) {
            return kind == .steps && Date() < endExclusive ? "On track · " + display(value) : "Target reached"
        }
        if kind.isTimedRun {
            return display(max(1, (value - target).rounded(.up))) + " to improve"
        }
        return display(max(0, target - value)) + " to go"
    }

    func activeProgressLabel(_ value: Double?, now: Date = Date()) -> String {
        let label = progressLabel(value)
        guard start <= now, now < endExclusive, !achieved(value) else { return label }
        let today = challengeCalendar.startOfDay(for: now)
        let days = challengeCalendar.dateComponents([.day], from: today, to: endExclusive).day ?? 1
        return label + " · " + (days == 1 ? "1 day left" : "\(days) days left")
    }

    var explanation: String {
        switch kind {
        case .weight: "Change between the first and last Apple Health weigh-ins in the goal period. Two weigh-ins are required."
        case .steps: "Total Apple Health steps divided by the calendar days elapsed in this goal, including today."
        case .calories: "Active calories recorded with workouts during the goal period."
        case .distance: "Distance recorded with matching workouts during the goal period."
        case .duration: "Active time recorded with matching workouts during the goal period."
        case .runRecord: "Beat the prior best that Outwrk found when you saved this goal. The target stays fixed."
        case .runTime: "Match or beat your target time during the goal period. A qualifying split can count."
        }
    }
}

struct PersonalGoalsView: View {
    let refreshID: Date?
    let readProgress: (PersonalGoal) async throws -> Double?
    let priorRun: (RecordCategory, Date) async throws -> Double?

    @State private var goals: [PersonalGoal] = []
    @State private var progress: [UUID: Double] = [:]
    @State private var failures: Set<UUID> = []
    @State private var editing = false
    @State private var loaded = false
    @State private var refreshing = false
    @State private var error: String?
    @State private var removal: PersonalGoal?

    var body: some View {
        List {
            if goals.isEmpty {
                ContentUnavailableView("No personal goals", systemImage: "scope",
                                       description: Text("Set a target and track it with Apple Health."))
            }
            ForEach(goals) { goal in
                NavigationLink {
                    List {
                        Section("Progress") { summary(goal) }
                        Section("How It’s Measured") { Text(goal.explanation) }
                        Section {
                            Button("Remove Goal", role: .destructive) { removal = goal }
                        }
                    }
                    .navigationTitle(goal.title)
                    .confirmationDialog("Remove this personal goal?", isPresented: Binding(
                        get: { removal?.id == goal.id }, set: { if !$0 { removal = nil } }
                    )) {
                        Button("Remove Goal", role: .destructive) { remove(goal) }
                    }
                } label: { summary(goal) }
            }
            if let error { Text(error).foregroundStyle(.secondary) }
            Section { Text("Personal goals and progress stay on this iPhone.").font(.footnote) }
        }
        .navigationTitle("Personal Goals")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Add Goal", systemImage: "plus") { editing = true }
                    .disabled(!loaded)
            }
        }
        .sheet(isPresented: $editing, onDismiss: { Task { await refresh() } }) {
            PersonalGoalEditor(priorRun: priorRun) { goal in
                let next = [goal] + goals
                try RecordStorage.save(next, to: PersonalGoal.filename)
                goals = next
            }
        }
        .task(id: refreshID) {
            if !loaded {
                do {
                    goals = try RecordStorage.load([PersonalGoal].self, from: PersonalGoal.filename) ?? []
                    loaded = true
                    error = nil
                } catch { self.error = "Saved goals couldn’t be opened." }
            }
            await refresh()
        }
        .refreshable { await refresh() }
    }

    private func summary(_ goal: PersonalGoal) -> some View {
        let current = progress[goal.id]
        let now = Date()
        let status: String
        if now < goal.start { status = "Upcoming" }
        else if failures.contains(goal.id) { status = "Couldn’t refresh Apple Health" }
        else if refreshing && current == nil { status = "Checking progress…" }
        else if goal.achieved(current) { status = goal.kind == .steps && now < goal.endExclusive ? "On track" : "Target reached" }
        else if now >= goal.endExclusive { status = current == nil ? "Ended · No qualifying data" : "Ended · Target missed" }
        else { status = current == nil ? "Waiting for qualifying data" : "In progress" }
        return VStack(alignment: .leading, spacing: 7) {
            Text(goal.title).font(.headline)
            let dateStyle = Date.FormatStyle(date: .abbreviated, time: .omitted,
                                             calendar: challengeCalendar, timeZone: challengeCalendar.timeZone)
            Text(goal.start.formatted(dateStyle) + " – " + goal.end.formatted(dateStyle))
                .font(.caption).foregroundStyle(.secondary)
            if let current {
                Text(goal.display(current) + " / " + goal.display(goal.target))
                    .monospacedDigit()
                if !goal.kind.isTimedRun {
                    ProgressView(value: min(1, max(0, current / goal.target)))
                }
            } else {
                Text("Target " + goal.display(goal.target)).monospacedDigit()
            }
            if now >= goal.start, now < goal.endExclusive, let current, !goal.achieved(current) {
                Text(goal.activeProgressLabel(current, now: now))
                    .font(.caption.weight(.semibold))
            }
            Text(status).font(.caption).foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
    }

    private func remove(_ goal: PersonalGoal) {
        let next = goals.filter { $0.id != goal.id }
        do {
            try RecordStorage.save(next, to: PersonalGoal.filename)
            goals = next
            progress[goal.id] = nil
            error = nil
        } catch { self.error = "The goal couldn’t be removed." }
    }

    private func refresh() async {
        guard loaded, !refreshing else { return }
        refreshing = true
        defer { refreshing = false }
        for goal in goals {
            guard !Task.isCancelled else { return }
            do {
                let value = try await readProgress(goal)
                if goals.contains(where: { $0.id == goal.id }) {
                    if goal.achieved(value), goal.kind != .steps || Date() >= goal.endExclusive {
                        UserDefaults.standard.set(BoardRecordSharing.boardDate(Date()), forKey: "outwrk.personalGoalBadge")
                    }
                    progress[goal.id] = value
                    failures.remove(goal.id)
                }
            } catch is CancellationError { return }
            catch { failures.insert(goal.id) }
        }
    }
}

private struct PersonalGoalEditor: View {
    let priorRun: (RecordCategory, Date) async throws -> Double?
    let onSave: (PersonalGoal) throws -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var kind = PersonalGoalKind.steps
    @State private var activity = PersonalGoalActivity.running
    @State private var distance = RecordCategory.mile
    @State private var start = challengeCalendar.startOfDay(for: Date())
    @State private var end = challengeCalendar.date(byAdding: .day, value: 29, to: challengeCalendar.startOfDay(for: Date())) ?? Date()
    @State private var input = ""
    @State private var saving = false
    @State private var error: String?
    @State private var preset: Preset?

    private enum Preset {
        case steps, miles, record
    }

    private var value: Double? {
        guard let parsed = try? Double(input, format: .number), parsed.isFinite, parsed > 0 else { return nil }
        if kind == .steps && parsed.rounded() != parsed { return nil }
        if kind == .runTime && parsed > 10080 { return nil }
        return parsed
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Quick Start") {
                    Button("Average 10K Steps", systemImage: "figure.walk") { apply(.steps) }
                    Button("Run 10 Miles This Month", systemImage: "figure.run") { apply(.miles) }
                    Button("Beat My 5K", systemImage: "stopwatch") { apply(.record) }
                }
                Section("Goal") {
                    Picker("Type", selection: $kind) {
                        ForEach(PersonalGoalKind.allCases) { Text($0.rawValue).tag($0) }
                    }
                    if kind == .distance || kind == .duration {
                        Picker("Activity", selection: $activity) {
                            ForEach(kind == .distance ? PersonalGoalActivity.distanceActivities : PersonalGoalActivity.allCases) {
                                Text($0.rawValue).tag($0)
                            }
                        }
                    }
                    if kind.isTimedRun {
                        Picker("Distance", selection: $distance) {
                            ForEach(RecordCategory.allCases.filter { $0.targetMeters != nil }) {
                                Text($0.title).tag($0)
                            }
                        }
                    }
                    if kind == .runRecord {
                        Text("Outwrk saves the best time it finds before your start date. For a future start date, it uses your current best.")
                            .font(.footnote).foregroundStyle(.secondary)
                    } else {
                        TextField(kind.targetLabel, text: $input).keyboardType(.decimalPad)
                    }
                }
                Section("Goal Period") {
                    DatePicker("Start", selection: $start, displayedComponents: .date)
                    DatePicker("End", selection: $end, in: start..., displayedComponents: .date)
                }
                if let error { Text(error).foregroundStyle(.red) }
                if saving { ProgressView("Saving goal…") }
            }
            .environment(\.calendar, challengeCalendar)
            .environment(\.timeZone, challengeCalendar.timeZone)
            .navigationTitle("New Personal Goal")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }.disabled(saving)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { Task { await save() } }
                        .disabled(saving || (kind != .runRecord && value == nil))
                }
            }
            .onAppear { resetTarget() }
            .onChange(of: kind) { _, _ in
                if preset != nil { preset = nil } else { resetTarget() }
            }
            .onChange(of: start) { _, date in if end < date { end = date } }
            .interactiveDismissDisabled(saving)
        }
    }

    private func apply(_ choice: Preset) {
        let now = challengeCalendar.startOfDay(for: Date())
        let newKind: PersonalGoalKind
        switch choice {
        case .steps:
            newKind = .steps
            start = now
            end = challengeCalendar.date(byAdding: .day, value: 29, to: now) ?? now
        case .miles:
            newKind = .distance
            activity = .running
            if let month = challengeCalendar.dateInterval(of: .month, for: now) {
                start = month.start
                end = challengeCalendar.date(byAdding: .day, value: -1, to: month.end) ?? now
            }
        case .record:
            newKind = .runRecord
            distance = .fiveK
            start = now
            let deadline = challengeCalendar.date(byAdding: .month, value: 3, to: now) ?? now
            end = challengeCalendar.date(byAdding: .day, value: -1, to: deadline) ?? now
        }
        preset = newKind == kind ? nil : choice
        kind = newKind
        resetTarget()
    }

    private func resetTarget() {
        input = kind.defaultTarget.formatted(.number.grouping(.never))
        if kind == .distance, !PersonalGoalActivity.distanceActivities.contains(activity) { activity = .running }
        error = nil
    }

    private func save() async {
        saving = true
        defer { saving = false }
        let firstDay = challengeCalendar.startOfDay(for: start)
        let lastDay = challengeCalendar.startOfDay(for: end)
        guard lastDay >= firstDay else { return }
        do {
            let target: Double
            if kind == .runRecord {
                guard let record = try await priorRun(distance, min(firstDay, Date())) else {
                    error = "No earlier record for this distance. Choose Target Run Time or a different distance."
                    return
                }
                target = record
            } else {
                guard let value else { return }
                target = kind == .runTime ? value * 60 : value
                guard target.isFinite else { return }
            }
            try onSave(PersonalGoal(kind: kind, activity: activity, distance: distance,
                                    start: firstDay, end: lastDay, target: target))
            dismiss()
        } catch { self.error = "The goal couldn’t be saved. \(error.localizedDescription)" }
    }
}
