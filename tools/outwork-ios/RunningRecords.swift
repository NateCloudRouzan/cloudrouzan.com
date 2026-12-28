import AVKit
import ImageIO
import UniformTypeIdentifiers
import PhotosUI
import SwiftUI
import UIKit

enum RecordCategory: String, CaseIterable, Codable, Identifiable {
    case farthest = "Farthest Run"
    case longest = "Longest Run"
    case oneK = "1K"
    case mile = "Mile"
    case fiveK = "5K"
    case tenK = "10K"
    case halfMarathon = "Half Marathon"
    case marathon = "Marathon"

    static let metersPerMile = 1609.344
    var id: Self { self }
    var title: String { rawValue }
    var recordTitle: String { targetMeters == nil ? title : "Fastest " + title }

    var targetMeters: Double? {
        switch self {
        case .farthest, .longest: nil
        case .oneK: 1000
        case .mile: Self.metersPerMile
        case .fiveK: 5000
        case .tenK: 10000
        case .halfMarathon: 21097.5
        case .marathon: 42195
        }
    }

    func acceptsEstimatedTime(_ seconds: Double) -> Bool {
        guard let meters = targetMeters else { return true }
        // A generous ceiling for sustained speed filters vehicle travel and bad GPS fixes.
        return seconds.isFinite && seconds >= meters / 8
    }

    func ranksBefore(_ lhs: RunningRecord, _ rhs: RunningRecord) -> Bool {
        switch self {
        case .farthest: (-(lhs.meters ?? 0), lhs.date) < (-(rhs.meters ?? 0), rhs.date)
        case .longest: (-lhs.seconds, lhs.date) < (-rhs.seconds, rhs.date)
        default: (lhs.seconds, lhs.date) < (rhs.seconds, rhs.date)
        }
    }

    func display(_ record: RunningRecord) -> String {
        if self == .farthest, let meters = record.meters {
            return (meters / Self.metersPerMile).formatted(.number.precision(.fractionLength(0...2))) + " mi"
        }
        let pattern: Duration.TimeFormatStyle.Pattern = record.seconds >= 3600 ? .hourMinuteSecond : .minuteSecond
        return Duration.seconds(record.seconds.rounded()).formatted(.time(pattern: pattern))
    }
}

struct RunningRecord: Codable {
    let seconds: Double
    let date: Date
    let method: String
    var meters: Double? = nil
    var loggedAsWalk: Bool { method.hasSuffix("logged as a walk") || method == "Whole walk" || method.hasSuffix("longer walk") }
}

enum CaloriePeriod: String, CaseIterable, Codable, Identifiable {
    case hour = "Most in an hour"
    case day = "Most in a day"
    case week = "Most in a week"
    case month = "Most in a month"

    var id: Self { self }

    var title: String {
        switch self {
        case .hour: "Calories in an Hour"
        case .day: "Calories in a Day"
        case .week: "Calories in a Week"
        case .month: "Calories in a Month"
        }
    }

    var calendarComponent: Calendar.Component? {
        switch self {
        case .hour: nil
        case .day: .day
        case .week: .weekOfYear
        case .month: .month
        }
    }
}

struct CalorieRecord: Codable {
    let start: Date
    let calories: Double
}

enum CyclingMetric: String, CaseIterable, Codable, Identifiable {
    case farthest = "Farthest Ride"
    case longest = "Longest Ride"
    case calories = "Most Calories"
    case heartRate = "Highest Average Heart Rate"

    var id: Self { self }

    var boardKey: String {
        switch self {
        case .farthest: "Farthest Ride"
        case .longest: "Longest Ride"
        case .calories: "Most Calories on a Ride"
        case .heartRate: "workout-cycling-heart-rate"
        }
    }

    func display(_ value: Double) -> String {
        switch self {
        case .farthest:
            return (value / RecordCategory.metersPerMile).formatted(.number.precision(.fractionLength(0...2))) + " mi"
        case .longest:
            let pattern: Duration.TimeFormatStyle.Pattern = value >= 3600 ? .hourMinuteSecond : .minuteSecond
            return Duration.seconds(value.rounded()).formatted(.time(pattern: pattern))
        case .calories:
            return value.formatted(.number.precision(.fractionLength(0))) + " kcal"
        case .heartRate:
            return WorkoutRecordMetric.heartRate.display(value)
        }
    }

    var method: String {
        switch self {
        case .farthest: "Total distance recorded for one cycling workout."
        case .longest: "Duration recorded for one cycling workout."
        case .calories: "Active calories recorded for one cycling workout."
        case .heartRate: WorkoutRecordMetric.heartRate.method
        }
    }
}

enum WorkoutRecordActivity: String, CaseIterable, Codable, Identifiable {
    case stairmaster, elliptical, basketball, tennis, hiit, indoorRowing = "indoor-rowing", yoga

    var id: Self { self }

    var metrics: [WorkoutRecordMetric] {
        let standard: [WorkoutRecordMetric] = [.duration, .calories, .heartRate]
        switch self {
        case .stairmaster: return standard + [.floors, .floorRate]
        case .indoorRowing: return standard + [.distance, .speed]
        case .elliptical: return standard + [.distance, .stepRate]
        default: return standard
        }
    }

    var title: String {
        switch self {
        case .stairmaster: "StairMaster"
        case .elliptical: "Elliptical"
        case .basketball: "Basketball"
        case .tennis: "Tennis"
        case .hiit: "HIIT"
        case .indoorRowing: "Rowing"
        case .yoga: "Yoga"
        }
    }
}

enum WorkoutRecordMetric: String, Codable, Identifiable {
    case duration, calories, heartRate = "heart-rate"
    case floors, floorRate = "floors-per-minute", distance, speed, stepRate = "steps-per-minute"

    var minimumDuration: Double? {
        switch self {
        case .speed: 900
        case .heartRate, .stepRate: 1800
        default: nil
        }
    }

    func minimumDuration(for activity: WorkoutRecordActivity) -> Double? {
        activity == .indoorRowing && self == .heartRate ? 900 : minimumDuration
    }

    func method(for activity: WorkoutRecordActivity) -> String {
        if activity == .indoorRowing && self == .heartRate {
            return "The recorded average heart rate of a rowing workout lasting at least 15 minutes."
        }
        return method
    }

    var id: Self { self }

    var title: String {
        switch self {
        case .duration: "Longest Workout"
        case .calories: "Most Calories Burned"
        case .heartRate: "Highest Average Heart Rate"
        case .floors: "Most Floors in a Session"
        case .floorRate: "Highest Floors per Minute"
        case .distance: "Farthest Distance"
        case .speed: "Highest Average Speed"
        case .stepRate: "Highest Steps per Minute"
        }
    }

    var method: String {
        switch self {
        case .duration: "Duration recorded for one workout."
        case .calories: "Active calories recorded for one workout."
        case .heartRate: "The recorded average heart rate of a workout lasting at least 30 minutes."
        case .floors: "Flights climbed recorded during one workout."
        case .floorRate: "Recorded flights climbed divided by active workout minutes."
        case .distance: "Total distance recorded during one workout."
        case .speed: "Recorded distance divided by active time for a rowing workout lasting at least 15 minutes."
        case .stepRate: "Recorded workout steps divided by active minutes for a workout lasting at least 30 minutes."
        }
    }

    func display(_ value: Double) -> String {
        switch self {
        case .duration: CyclingMetric.longest.display(value)
        case .calories: CyclingMetric.calories.display(value)
        case .heartRate: value.formatted(.number.precision(.fractionLength(0...2))) + " bpm"
        case .floors: value.formatted(.number.precision(.fractionLength(0))) + " floors"
        case .floorRate: value.formatted(.number.precision(.fractionLength(0...2))) + " floors/min"
        case .distance: CyclingMetric.farthest.display(value)
        case .speed: (value * 3600 / RecordCategory.metersPerMile).formatted(.number.precision(.fractionLength(0...2))) + " mph"
        case .stepRate: value.formatted(.number.precision(.fractionLength(0...2))) + " steps/min"
        }
    }
}

struct WorkoutPerformanceKey: Hashable, Codable {
    let activity: WorkoutRecordActivity
    let metric: WorkoutRecordMetric

    var boardKey: String { "workout-" + activity.rawValue + "-" + metric.rawValue }
}

struct WorkoutPerformance: Codable {
    let value: Double
    let date: Date
    let duration: Double
}

struct EditableWorkout: Codable, Identifiable {
    let id: UUID
    let activity: WorkoutRecordActivity
    let date: Date
    let duration: Double
    let measuredValue: Double?
    let measuredDuration: Double?
    var measuredSpeed: WorkoutPerformance? = nil
    var activeCalories: Double? = nil

    var field: String { activity == .stairmaster ? "Floors climbed" : "Distance (meters)" }

    func record(for metric: WorkoutRecordMetric, override: Double?) -> WorkoutPerformance? {
        if metric == .speed, override == nil { return measuredSpeed }
        guard let amount = override ?? measuredValue else { return nil }
        let seconds = override == nil ? (measuredDuration ?? duration) : duration
        guard seconds > 0, seconds >= (metric.minimumDuration(for: activity) ?? 0) else { return nil }
        let value: Double
        switch metric {
        case .floors, .distance: value = amount
        case .floorRate: value = amount * 60 / seconds
        case .speed: value = amount / seconds
        default: return nil
        }
        return WorkoutPerformance(value: value, date: date, duration: seconds)
    }

    static func loadEdits() throws -> [UUID: Double] {
        try RecordStorage.load([UUID: Double].self, from: "workout-metrics.json") ?? [:]
    }

    static func saveEdits(_ values: [UUID: Double]) throws {
        try RecordStorage.save(values, to: "workout-metrics.json")
    }
}

struct CyclingRecord: Codable {
    let value: Double
    let date: Date
    var duration: Double? = nil
}

struct CalorieSample {
    let end: Date
    let calories: Double
}

func rankedRollingHours(_ samples: [CalorieSample]) -> [CalorieRecord] {
    let sorted = samples.sorted { $0.end < $1.end }
    var first = 0
    var total = 0.0
    var bestByDay: [Date: CalorieRecord] = [:]
    let calendar = leaderboardCalendar
    for (last, sample) in sorted.enumerated() {
        let start = sample.end.addingTimeInterval(-3600)
        total += sample.calories
        while first <= last && sorted[first].end <= start {
            total -= sorted[first].calories
            first += 1
        }
        let day = calendar.startOfDay(for: start)
        if total > (bestByDay[day]?.calories ?? 0) {
            bestByDay[day] = CalorieRecord(start: start, calories: total)
        }
    }
    return bestByDay.values.sorted { (-$0.calories, $0.start) < (-$1.calories, $1.start) }
}

enum RecordStorage {
    static func load<Value: Decodable>(_ type: Value.Type, from filename: String) throws -> Value? {
        let file = URL.applicationSupportDirectory.appending(path: filename)
        do {
            return try JSONDecoder().decode(type, from: Data(contentsOf: file))
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            return nil
        }
    }

    static func save<Value: Encodable>(_ value: Value, to filename: String) throws {
        let directory = URL.applicationSupportDirectory
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var localOnly = URLResourceValues()
        localOnly.isExcludedFromBackup = true
        let file = directory.appending(path: filename)
        try JSONEncoder().encode(value).write(to: file, options: [.atomic, .completeFileProtection])
        // Preserve the existing location for manual records, while keeping the files local.
        var savedFile = file
        try savedFile.setResourceValues(localOnly)
    }
}

enum WeightLossPeriod: String, CaseIterable, Codable, Identifiable {
    case week, month, quarter

    var id: Self { self }
    var title: String { "Most lost in a " + rawValue }
    var key: String { "weight-loss-" + rawValue }

    func interval(for date: Date, in calendar: Calendar) -> DateInterval? {
        switch self {
        case .week: calendar.dateInterval(of: .weekOfYear, for: date)
        case .month: calendar.dateInterval(of: .month, for: date)
        case .quarter: calendar.dateInterval(of: .quarter, for: date)
        }
    }
}

struct WeightLossRecord: Codable {
    let pounds: Double
    let start: Date

    static func display(_ pounds: Double) -> String {
        pounds.formatted(.number.precision(.fractionLength(0...1))) + " lb"
    }
}

enum WorkoutEnvironment: String, Codable, CaseIterable, Identifiable {
    case all = "All"
    case indoor = "Indoor"
    case outdoor = "Outdoor"
    case unspecified = "Unspecified"

    var id: Self { self }

    init(indoorFlags: Set<Bool>) {
        switch indoorFlags {
        case [true]: self = .indoor
        case [false]: self = .outdoor
        default: self = .unspecified
        }
    }
}

let leaderboardCalendar: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "America/Los_Angeles")!
    calendar.firstWeekday = 2
    return calendar
}()

func recordPeriodLabel(_ date: Date, quarter: Bool = false) -> String {
    var format = Date.FormatStyle().month(.abbreviated).year()
    format.timeZone = leaderboardCalendar.timeZone
    guard quarter, let lastMonth = leaderboardCalendar.date(byAdding: .month, value: 2, to: date) else {
        return date.formatted(format)
    }
    var month = Date.FormatStyle().month(.abbreviated)
    month.timeZone = leaderboardCalendar.timeZone
    return date.formatted(month) + "–" + lastMonth.formatted(format)
}

enum PersonalRecordPeriod: String, CaseIterable, Identifiable {
    case allTime = "All Time"
    case week = "This Week"
    case month = "This Month"
    case year = "This Year"
    case pastYear = "Past 365 Days"

    var id: Self { self }

    func start(at now: Date) -> Date {
        switch self {
        case .allTime: .distantPast
        case .week: leaderboardCalendar.dateInterval(of: .weekOfYear, for: now)!.start
        case .month: leaderboardCalendar.dateInterval(of: .month, for: now)!.start
        case .year: leaderboardCalendar.dateInterval(of: .year, for: now)!.start
        case .pastYear:
            leaderboardCalendar.date(byAdding: .day, value: -364, to: leaderboardCalendar.startOfDay(for: now))!
        }
    }
}

struct WorkoutRecordSet<Metric: Hashable, Record> {
    var all: [Metric: Record] { byEnvironment[.all, default: [:]] }
    private(set) var history: [WorkoutEnvironment: [Metric: [Date: Record]]] = [:]
    var byDay: [Metric: [Date: Record]] { history[.all, default: [:]] }
    private(set) var byEnvironment: [WorkoutEnvironment: [Metric: Record]] = [:]

    mutating func consider(
        _ candidate: Record, for metric: Metric, environment: WorkoutEnvironment,
        day: Date? = nil, ranksBefore: (Record, Record) -> Bool
    ) {
        for scope in environment == .all ? [.all] : [.all, environment] {
            if let day, history[scope]?[metric]?[day].map({ ranksBefore(candidate, $0) }) ?? true {
                history[scope, default: [:]][metric, default: [:]][day] = candidate
            }
            if let existing = byEnvironment[scope]?[metric], !ranksBefore(candidate, existing) { continue }
            byEnvironment[scope, default: [:]][metric] = candidate
        }
    }
}

enum MoveRingPeriod: String, CaseIterable, Codable, Identifiable {
    case month, year

    var id: Self { self }
    var component: Calendar.Component { self == .month ? .month : .year }
    var recordTitle: String { self == .month ? "Move Rings Closed in a Month" : "Move Rings Closed in a Year" }
    var currentTitle: String { self == .month ? "Move Rings Closed This Month" : "Move Rings Closed This Year" }

    func dateLabel(_ date: Date) -> String {
        if self == .month { return recordPeriodLabel(date) }
        return leaderboardCalendar.component(.year, from: date).formatted(.number.grouping(.never))
    }
}

struct MoveRingCount: Codable {
    let start: Date
    let count: Int

    var label: String { count.formatted() + (count == 1 ? " ring" : " rings") }
}

enum StepPeriod: String, CaseIterable, Codable, Identifiable {
    case day, week, month, year

    var id: Self { self }
    var title: String { "Most Steps in a " + rawValue.capitalized }
    var component: Calendar.Component {
        switch self {
        case .day: .day
        case .week: .weekOfYear
        case .month: .month
        case .year: .year
        }
    }

    func dateLabel(_ start: Date) -> String {
        if self == .month { return recordPeriodLabel(start) }
        if self == .year { return MoveRingPeriod.year.dateLabel(start) }
        var format = Date.FormatStyle().month(.abbreviated).day().year()
        format.timeZone = leaderboardCalendar.timeZone
        return (self == .week ? "Week of " : "") + start.formatted(format)
    }

    static let method = "Daily steps from Apple Health, grouped in Pacific time. Weeks start Monday. Current periods count toward records."

    static func records(from days: [StepTotal]) -> [Self: [StepTotal]] {
        Dictionary(uniqueKeysWithValues: allCases.map { period in
            var totals: [Date: Int] = [:]
            for day in days where day.count > 0 {
                guard let start = leaderboardCalendar.dateInterval(of: period.component, for: day.start)?.start else { continue }
                totals[start, default: 0] += day.count
            }
            let records = totals.map { StepTotal(start: $0.key, count: $0.value) }
                .sorted { (-$0.count, $0.start) < (-$1.count, $1.start) }
            return (period, records)
        })
    }
}

struct StepTotal: Codable {
    let start: Date
    let count: Int
    var label: String { count.formatted() + (count == 1 ? " step" : " steps") }
}

struct CachedHealthRecords: Codable {
    var stepHistory: [StepPeriod: [StepTotal]]?
    private static let filename = "health-records.json"
    var lastHealthCheck: Date?
    var weekCaloriesStart: Date?
    var weekCalories: Double?
    var running: [RecordCategory: RunningRecord]?
    var calories: [CaloriePeriod: CalorieRecord]?
    var cycling: [CyclingMetric: CyclingRecord]?

    var editableWorkouts: [EditableWorkout]?
    var workoutHistory: [WorkoutPerformanceKey: [WorkoutPerformance]]?
    var recentWorkouts: [WorkoutPerformanceKey: [WorkoutPerformance]]?
    var cyclingHistory: [CyclingMetric: [CyclingRecord]]?
    var runningHistory: [RecordCategory: [RunningRecord]]?
    var moveRings: [MoveRingPeriod: [MoveRingCount]]?
    var calorieHistory: [CaloriePeriod: [CalorieRecord]]?
    var weightLossHistory: [WeightLossPeriod: [WeightLossRecord]]?
    var recentRunning: [WorkoutEnvironment: [RecordCategory: [RunningRecord]]]?
    var recentCycling: [WorkoutEnvironment: [CyclingMetric: [CyclingRecord]]]?
    var recentCalories: [CaloriePeriod: [CalorieRecord]]?
    var recentWeightLoss: [WeightLossPeriod: [WeightLossRecord]]?
    var weightLoss: [WeightLossPeriod: WeightLossRecord]?
    var runningByEnvironment: [WorkoutEnvironment: [RecordCategory: RunningRecord]]?
    var cyclingByEnvironment: [WorkoutEnvironment: [CyclingMetric: CyclingRecord]]?

    func ringCounts(_ period: MoveRingPeriod, current: Bool, at date: Date = Date()) -> [MoveRingCount] {
        guard let boundary = leaderboardCalendar.dateInterval(of: period.component, for: date)?.start else { return [] }
        return (moveRings?[period] ?? []).filter { current ? $0.start == boundary : $0.start < boundary }
    }

    static func load() throws -> Self {
        try RecordStorage.load(Self.self, from: filename) ?? Self()
    }

    func save() throws {
        try RecordStorage.save(self, to: Self.filename)
    }
}

private enum EvidenceRecordMetric: Codable, Equatable {
    case run(RecordCategory)
    case bike(CyclingMetric)

    var key: String {
        switch self {
        case .run(let record): record.rawValue
        case .bike(let record): record.boardKey
        }
    }

    var title: String {
        switch self {
        case .run(let record): record.recordTitle
        case .bike(let record): record.rawValue
        }
    }

    var field: String {
        switch self {
        case .run(.farthest), .bike(.farthest): "Distance (meters)"
        case .bike(.calories): "Active calories (kcal)"
        case .bike(.heartRate): "Average heart rate (bpm)"
        default: "Time (seconds)"
        }
    }

    var needsDuration: Bool { self == .bike(.heartRate) }
    var isRunning: Bool { if case .run = self { return true }; return false }

    func display(_ value: Double) -> String {
        switch self {
        case .run(let record): record.display(RunningRecord(seconds: value, date: .distantPast, method: "", meters: value))
        case .bike(let record): record.display(value)
        }
    }
}

func personalEnteredRuns(for distance: RecordCategory) throws -> [RunningRecord] {
    let legacy = try ManualRunRecord.load()[distance.title]?.record
    let entries = try RecordStorage.load([EvidenceRecordEntry].self, from: EvidenceRecordEntry.filename) ?? []
    return [legacy].compactMap { $0 } + entries.filter { $0.metric == .run(distance) }.compactMap(\.run)
}

private struct EvidenceRecordEntry: Codable, Identifiable {
    static let filename = "running-cycling-evidence-records.json"
    var id = UUID()
    let metric: EvidenceRecordMetric
    var date = Date()
    var value: Double?
    var duration: Double = 0
    var originalDate: Date?

    var run: RunningRecord? {
        guard case .run(let record) = metric, let value else { return nil }
        return RunningRecord(seconds: record == .farthest ? 0 : value, date: date,
                             method: "Manual workout result", meters: record == .farthest ? value : nil)
    }

    var ride: CyclingRecord? {
        guard case .bike = metric, let value else { return nil }
        return CyclingRecord(value: value, date: date, duration: metric.needsDuration ? duration : nil)
    }
}

struct RunningRecordsView: View {
    let cached: CachedHealthRecords
    let weightEnabled: Bool
    let syncMessage: String?
    var workoutLogOnly: WorkoutRecordActivity? = nil
    var refreshWorkoutLog: (() async -> CachedHealthRecords)? = nil
    var evidenceRunningOnly: Bool? = nil
    var scopeSelection: Binding<RecordsScope>? = nil
    var categorySelection: Binding<RecordBoardCategory>? = nil
    var workoutSelection: Binding<WorkoutBoardCategory>? = nil

    private var currentCategory: RecordBoardCategory { categorySelection?.wrappedValue ?? category }
    private var currentWorkout: WorkoutBoardCategory { workoutSelection?.wrappedValue ?? workoutCategory }
    @State private var manualStoreReady = false
    @State private var manualRecords: [String: ManualRunRecord] = [:]
    @State private var refreshingWorkouts = false
    @State private var needsReviewOnly = false
    @State private var refreshedWorkoutLog: [EditableWorkout]?
    @State private var refreshedHealthRecords: CachedHealthRecords?
    @State private var workoutEdits: [UUID: Double] = [:]
    @State private var workoutEditsReady = false
    @State private var evidenceRecords: [EvidenceRecordEntry] = []
    @State private var editingEvidenceRecord: EvidenceRecordEntry?
    @State private var evidenceRecordsReady = false
    @State private var editingWorkout: EditableWorkout?
    @State private var workoutLogLimit = 25
    @State private var editingDistance: RecordCategory?
    @State private var errorMessage: String?

    @State private var period = PersonalRecordPeriod.allTime
    @State private var category = RecordBoardCategory.workouts
    @State private var workoutCategory = WorkoutBoardCategory.running
    @State private var runningEnvironment = WorkoutEnvironment.all
    @State private var cyclingEnvironment = WorkoutEnvironment.all

    private func best(for distance: RecordCategory) -> RunningRecord? {
        let allTime = runningEnvironment == .all
            ? cached.running?[distance]
            : cached.runningByEnvironment?[runningEnvironment]?[distance]
        let eligibleAllTime = allTime.flatMap { distance.acceptsEstimatedTime($0.seconds) ? $0 : nil }
            ?? (runningEnvironment == .all
                ? cached.runningHistory?[distance]?.first { distance.acceptsEstimatedTime($0.seconds) }
                : nil)
        let recent = cached.recentRunning?[runningEnvironment]?[distance]?.filter { distance.acceptsEstimatedTime($0.seconds) }
        let health = best(in: recent, allTime: eligibleAllTime, date: \.date)
        let manual = runningEnvironment == .all || runningEnvironment == .unspecified
            ? manualRecords[distance.title]?.record : nil
        let entered = runningEnvironment == .all || runningEnvironment == .unspecified
            ? evidenceRecords.filter { $0.metric == .run(distance) }.compactMap(\.run) : []
        return ([health, manual].compactMap { $0 } + entered)
            .filter { $0.date >= period.start(at: Date()) }
            .min(by: distance.ranksBefore)
    }

    private func best<Record>(in history: [Record]?, allTime: Record?, date: KeyPath<Record, Date>) -> Record? {
        if period == .allTime { return allTime }
        let start = period.start(at: Date())
        return history?.first { $0[keyPath: date] >= start }
            ?? allTime.flatMap { $0[keyPath: date] >= start ? $0 : nil }
    }

    var body: some View {
        List {
            if let workoutLogOnly {
                workoutLog(for: workoutLogOnly)
                if let errorMessage { Text(errorMessage).foregroundStyle(.secondary) }
            } else if let evidenceRunningOnly {
                evidenceEntries(running: evidenceRunningOnly)
                if let errorMessage { Text(errorMessage).foregroundStyle(.secondary) }
            } else {
                if let scopeSelection { RecordScopePicker(selection: scopeSelection) }
                personalRecords
            }
        }
        .navigationTitle(workoutLogOnly.map { $0.title + " Workout Log" } ??
                         evidenceRunningOnly.map { $0 ? "Running Evidence" : "Biking Evidence" } ??
                         (scopeSelection == nil ? nil : "Records") ??
                         (period == .allTime ? "Personal All-Time Records" : "Personal Records"))
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $editingDistance) { distance in
            ManualRunRecordEditor(distance: distance, record: manualRecords[distance.title]) { record in
                var next = try ManualRunRecord.load()
                next[distance.title] = record
                try ManualRunRecord.save(next)
                manualRecords = next
            }
        }
        .sheet(item: $editingWorkout) { workout in
            WorkoutMetricEditor(target: .workout(workout), currentValue: workoutEdits[workout.id]) { value, _, _ in
                var next = try EditableWorkout.loadEdits()
                next[workout.id] = value
                try EditableWorkout.saveEdits(next)
                workoutEdits = next
            }
        }
        .sheet(item: $editingEvidenceRecord) { entry in
            WorkoutMetricEditor(target: .record(entry), currentValue: entry.value) { value, date, duration in
                var next = try RecordStorage.load([EvidenceRecordEntry].self, from: EvidenceRecordEntry.filename) ?? []
                next.removeAll { $0.id == entry.id }
                if let value {
                    var edited = entry
                    edited.value = value
                    edited.date = date
                    edited.duration = duration
                    next.append(edited)
                }
                try RecordStorage.save(next, to: EvidenceRecordEntry.filename)
                evidenceRecords = next
            }
        }
        .onChange(of: currentWorkout) { _, _ in workoutLogLimit = 25 }
        .onAppear(perform: restoreRecords)

    }

    @ViewBuilder
    private var personalRecords: some View {
        Picker("Record period", selection: $period) {
            ForEach(PersonalRecordPeriod.allCases) { Text($0.rawValue).tag($0) }
        }
        Section { RecordCategoryBar(options: RecordBoardCategory.allCases, selection: categorySelection ?? $category) }
        switch currentCategory {
        case .workouts:
            Section {
                RecordCategoryBar(options: WorkoutBoardCategory.allCases, selection: workoutSelection ?? $workoutCategory)
            }
            switch currentWorkout {
            case .running:
                Section("Running") {
                    environmentPicker("Running environment", selection: $runningEnvironment)
                    ForEach(RecordCategory.allCases.filter { best(for: $0) != nil }) { distance in
                        let record = best(for: distance)
                        let manual = manualRecords[distance.title]
                        let result = record.map(distance.display)
                        NavigationLink {
                            detail(
                                title: distance.recordTitle, date: record?.date, result: result,
                                source: record.map {
                                    if $0.loggedAsWalk { return "Apple Health walking workout" }
                                    if $0.method == "Manual workout result" { return "Manual entry" }
                                    return $0.method.hasSuffix(" · entered manually") ? (manual?.sourceName ?? "Manual entry") : "Apple Health"
                                },
                                method: record?.method
                            ) {
                                if let record {
                                Section {
                                    Button("Add or Edit Evidence") {
                                        let value = distance == .farthest ? record.meters : record.seconds
                                        editEvidence(.run(distance), value: value, date: record.date)
                                    }
                                    .disabled(!evidenceRecordsReady)
                                }
                            }
                            Section("Manual entry & evidence") {
                                    if let manual, let image = UIImage(data: manual.evidence) {
                                        LabeledContent("Saved result", value: distance.display(manual.record))
                                        LabeledContent("Source", value: manual.sourceName)
                                        Image(uiImage: image)
                                            .resizable().scaledToFit()
                                            .accessibilityLabel("Screenshot for the manually entered result")
                                    }
                                    Button(manual == nil ? "Add manual result" : "Edit manual result") {
                                        editingDistance = distance
                                    }
                                    .disabled(!manualStoreReady)
                                }
                            }
                        } label: {
                            recordLine(distance.recordTitle, date: record?.date, result: result)
                        }
                    }
                    Menu("Add or edit a manual result") {
                        ForEach(RecordCategory.allCases) { distance in
                            Button(distance.recordTitle) { editingDistance = distance }
                        }
                    }
                    .disabled(!manualStoreReady)
                }
                evidenceEntries(running: true)
            case .biking:
                Section("Biking") {
                    environmentPicker("Biking environment", selection: $cyclingEnvironment)
                    ForEach(CyclingMetric.allCases) { metric in
                        let allTime = cyclingEnvironment == .all
                            ? cached.cycling?[metric]
                            : cached.cyclingByEnvironment?[cyclingEnvironment]?[metric]
                        let health = best(in: cached.recentCycling?[cyclingEnvironment]?[metric], allTime: allTime, date: \.date)
                        let entered = cyclingEnvironment == .all || cyclingEnvironment == .unspecified
                            ? evidenceRecords.filter { $0.metric == .bike(metric) }.compactMap(\.ride) : []
                        let manual = entered.filter { $0.date >= period.start(at: Date()) }
                            .min { (-$0.value, $0.date) < (-$1.value, $1.date) }
                        let useManual = manual.map { ($0.value, -$0.date.timeIntervalSince1970) >
                            (health?.value ?? 0, -(health?.date ?? .distantFuture).timeIntervalSince1970) } ?? false
                        if let record = useManual ? manual : health {
                            let result = metric.display(record.value)
                            NavigationLink {
                                detail(title: metric.rawValue, date: record.date, result: result,
                                       source: useManual ? "Manual entry" : "Apple Health", method: metric.method) {
                                    Button("Add or Edit Evidence") {
                                        editEvidence(.bike(metric), value: record.value, date: record.date, duration: record.duration ?? 0)
                                    }
                                    .disabled(!evidenceRecordsReady)
                                    if let duration = record.duration {
                                        LabeledContent("Workout duration", value: CyclingMetric.longest.display(duration))
                                    }
                                }
                            } label: {
                                recordLine(metric.rawValue, date: record.date, result: result)
                            }
                        } else if metric == .heartRate {
                            LabeledContent(metric.rawValue, value: "No record")
                        }
                    }
                }
                evidenceEntries(running: false)
            case .activity(let activity):
                if activity == .stairmaster || activity == .indoorRowing {
                    Section {
                        NavigationLink {
                            RunningRecordsView(cached: cached, weightEnabled: weightEnabled, syncMessage: syncMessage,
                                               workoutLogOnly: activity, refreshWorkoutLog: refreshWorkoutLog)
                        } label: {
                            Label("My Workout Log", systemImage: "list.bullet.clipboard")
                        }
                    }
                }
                Section(activity.title) {
                    ForEach(activity.metrics) { metric in
                        let key = WorkoutPerformanceKey(activity: activity, metric: metric)
                        if let (record, manual) = workoutBest(key) {
                            let result = metric.display(record.value)
                            NavigationLink {
                                detail(title: activity.title + " · " + metric.title, date: record.date,
                                       result: result, source: manual ? "Manually entered workout metric" : "Apple Health",
                                       method: manual ? "Calculated using the value you entered for this workout." : metric.method(for: activity)) {
                                    if metric.minimumDuration(for: activity) != nil {
                                        LabeledContent("Workout duration", value: WorkoutRecordMetric.duration.display(record.duration))
                                    }
                                }
                            } label: {
                                recordLine(metric.title, date: record.date, result: result)
                            }
                        } else {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(metric.title)
                                Text(workoutEmptyMessage(metric, activity: activity))
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                if activity == .stairmaster || activity == .indoorRowing {
                    workoutLog(for: activity)
                } else if refreshWorkoutLog != nil,
                          !activity.metrics.contains(where: { workoutBest(WorkoutPerformanceKey(activity: activity, metric: $0)) != nil }) {
                    Button(refreshingWorkouts ? "Syncing Apple Health…" : "Sync Apple Health", systemImage: "arrow.clockwise") {
                        Task { await refreshRecords() }
                    }
                    .disabled(refreshingWorkouts)
                }
            }
        case .calories:
            Section("Calories Burned") {
                ForEach(CaloriePeriod.allCases) { period in
                    if let record = best(in: cached.recentCalories?[period], allTime: cached.calories?[period], date: \.start) {
                        let result = record.calories.formatted(.number.precision(.fractionLength(0))) + " kcal"
                        NavigationLink {
                            detail(title: period.title, date: record.start, result: result, source: "Apple Health",
                                   method: calorieMethod(period),
                                   dateLabel: period == .month ? recordPeriodLabel(record.start) : nil) {
                                if period == .hour {
                                    Section("Window start · Pacific time") {
                                        Text(pacificTime(record.start))
                                    }
                                }
                            }
                        } label: {
                            recordLine(period.title, date: record.start, result: result, pacific: true,
                                       dateLabel: period == .month ? recordPeriodLabel(record.start) : nil)
                        }
                    }
                }
            }
            Section("Move Rings") {
                ForEach(MoveRingPeriod.allCases) { ringPeriod in
                    if let current = cached.ringCounts(ringPeriod, current: true).first {
                        LabeledContent(ringPeriod.currentTitle, value: current.label)
                    }
                    if let record = cached.ringCounts(ringPeriod, current: false)
                        .first(where: { $0.count > 0 && $0.start >= period.start(at: Date()) }) {
                        recordLine(ringPeriod.recordTitle, date: record.start, result: record.label,
                                   dateLabel: ringPeriod.dateLabel(record.start))
                    }
                }
                if cached.moveRings?.isEmpty != false {
                    Text("Use Sync All Data and allow Apple Health Activity access to load your Move rings.")
                        .foregroundStyle(.secondary)
                }
            }
        case .steps:
            Section("Steps") {
                let cutoff = period.start(at: Date())
                ForEach(StepPeriod.allCases) { metric in
                    if let record = cached.stepHistory?[metric]?.first(where: { $0.start >= cutoff }) {
                        NavigationLink {
                            detail(title: metric.title, date: record.start, result: record.label, source: "Apple Health",
                                   method: StepPeriod.method, dateLabel: metric.dateLabel(record.start)) { EmptyView() }
                        } label: {
                            recordLine(metric.title, date: record.start, result: record.label,
                                       dateLabel: metric.dateLabel(record.start))
                        }
                    }
                }
                if cached.stepHistory?.values.contains(where: { !$0.isEmpty }) != true {
                    Text("Use Sync All Data in Me and allow Apple Health step access.")
                        .foregroundStyle(.secondary)
                } else if cached.stepHistory?.values.contains(where: { $0.contains { $0.start >= cutoff } }) != true {
                    Text("No step records in this period.").foregroundStyle(.secondary)
                }
            }
        case .weight:
            if !weightEnabled {
                Text("Turn on Apple Health weight in Me vs Diesel to see weight records.")
            }
            if weightEnabled {
                Section("Weight Lost") {
                    ForEach(WeightLossPeriod.allCases.filter {
                        best(in: cached.recentWeightLoss?[$0], allTime: cached.weightLoss?[$0], date: \.start) != nil
                    }) { period in
                        let record = best(in: cached.recentWeightLoss?[period], allTime: cached.weightLoss?[period], date: \.start)
                        let result = record.map { WeightLossRecord.display($0.pounds) }
                        let dateLabel = period == .week ? nil : record.map { recordPeriodLabel($0.start, quarter: period == .quarter) }
                        NavigationLink {
                            detail(title: period.title, date: record?.start, result: result, source: "Apple Health",
                                   method: "First and last weigh-ins within a calendar period in Pacific time. Weeks start Monday.",
                                   dateLabel: dateLabel)
                            { EmptyView() }
                        } label: {
                            recordLine(period.title, date: record?.start, result: result, pacific: true, dateLabel: dateLabel)
                        }
                    }
                }
            }
        }
        Section {
            if let errorMessage { Text(errorMessage) }
            if let syncMessage { Text(syncMessage) }
            if period != .allTime {
                Text("Record dates use Pacific time. Weekly, monthly, and quarterly results are dated by the start of the period.")
            }
            Text("Use Sync All Data in Me to update these records.")
            Text("Results use elapsed time and stay on this iPhone.")
        }
    }

    private func workoutEmptyMessage(_ metric: WorkoutRecordMetric, activity: WorkoutRecordActivity) -> String {
        if let duration = metric.minimumDuration(for: activity) {
            return "A recorded value from a workout of at least \(Int(duration / 60)) minutes is required."
        }
        if metric == .distance, activity == .indoorRowing { return "Add distance in My Workout Log or sync recorded distance from Apple Health." }
        if metric == .floors || metric == .floorRate { return "Add floors in My Workout Log or sync recorded floors from Apple Health." }
        return "Sync Apple Health to check for qualifying workouts."
    }

    private func workoutBest(_ key: WorkoutPerformanceKey) -> (WorkoutPerformance, Bool)? {
        let cached = refreshedHealthRecords ?? self.cached
        let editable = (key.activity == .stairmaster && [.floors, .floorRate].contains(key.metric)) ||
            (key.activity == .indoorRowing && [.distance, .speed].contains(key.metric))
        let start = period.start(at: Date())
        guard editable, !workoutEdits.isEmpty,
              let log = cached.editableWorkouts?.filter({ $0.activity == key.activity && $0.date >= start }),
              log.contains(where: { workoutEdits[$0.id] != nil }) else {
            return best(in: cached.recentWorkouts?[key],
                    allTime: cached.workoutHistory?[key]?.first, date: \.date).map { ($0, false) }
        }
        let logged = log.compactMap { workout -> (WorkoutPerformance, Bool)? in
            let override = workoutEdits[workout.id]
            return workout.record(for: key.metric, override: override).map { ($0, override != nil) }
        }
        return logged.min { (-$0.0.value, $0.0.date) < (-$1.0.value, $1.0.date) }
    }

    private func workoutLog(for activity: WorkoutRecordActivity) -> some View {
        let entries = (refreshedWorkoutLog ?? cached.editableWorkouts ?? []).filter { $0.activity == activity }
        let shown = needsReviewOnly ? entries.filter { workoutEdits[$0.id] == nil && $0.measuredValue == nil } : entries
        let metric: WorkoutRecordMetric = activity == .stairmaster ? .floors : .distance
        let missing = activity == .stairmaster ? "Add floors" : "Add distance"
        return Section("Workout Log") {
            if !entries.isEmpty {
                Toggle("Needs review only", isOn: $needsReviewOnly)
                    .onChange(of: needsReviewOnly) { _, _ in workoutLogLimit = 25 }
            }
            if shown.isEmpty {
                Text(entries.isEmpty ? "No \(activity.title.lowercased()) workouts in this log yet." : "Every workout has a value.")
                    .foregroundStyle(.secondary)
            }
            ForEach(shown.prefix(workoutLogLimit)) { workout in
                let edited = workoutEdits[workout.id]
                let value = edited ?? workout.measuredValue
                Button {
                    editingWorkout = workout
                } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(workout.date.formatted(date: .abbreviated, time: .shortened)).foregroundStyle(.primary)
                        Text([WorkoutRecordMetric.duration.display(workout.duration),
                              workout.activeCalories.map(WorkoutRecordMetric.calories.display)]
                            .compactMap { $0 }.joined(separator: " · "))
                            .font(.subheadline).foregroundStyle(.secondary)
                        Label(value.map(metric.display) ?? missing,
                              systemImage: value == nil ? "exclamationmark.circle" : "pencil")
                            .font(.caption)
                    }
                }
                .buttonStyle(.plain)
                .disabled(!workoutEditsReady)
            }
            if shown.count > workoutLogLimit {
                Button("Show older workouts") { workoutLogLimit += 25 }
            }
            if refreshWorkoutLog != nil {
                Button(refreshingWorkouts ? "Syncing Apple Health…" : "Sync Apple Health", systemImage: "arrow.clockwise") {
                    Task { await refreshRecords() }
                }
                .disabled(refreshingWorkouts)
            }
        }
    }

    private func refreshRecords() async {
        guard !refreshingWorkouts, let refreshWorkoutLog else { return }
        refreshingWorkouts = true
        defer { refreshingWorkouts = false }
        let refreshed = await refreshWorkoutLog()
        refreshedWorkoutLog = refreshed.editableWorkouts
        refreshedHealthRecords = refreshed
    }

    private func editEvidence(_ metric: EvidenceRecordMetric, value: Double?, date: Date, duration: Double = 0) {
        editingEvidenceRecord = evidenceRecords.first {
            $0.metric == metric && ($0.originalDate == date || ($0.date == date && $0.value == value))
        } ?? EvidenceRecordEntry(metric: metric, date: date, value: value, duration: duration, originalDate: date)
    }

    private func evidenceEntries(running: Bool) -> some View {
        Section("My Evidence Entries") {
            Menu("Add New Result") {
                if running {
                    ForEach(RecordCategory.allCases) { kind in
                        Button(kind.recordTitle) { editingEvidenceRecord = EvidenceRecordEntry(metric: .run(kind)) }
                    }
                } else {
                    ForEach(CyclingMetric.allCases) { kind in
                        Button(kind.rawValue) { editingEvidenceRecord = EvidenceRecordEntry(metric: .bike(kind)) }
                    }
                }
            }
            .disabled(!evidenceRecordsReady)
            ForEach(evidenceRecords.filter { $0.metric.isRunning == running }.sorted { $0.date > $1.date }) { entry in
                Button {
                    editingEvidenceRecord = entry
                } label: {
                    LabeledContent(entry.metric.title,
                                   value: entry.value.map(entry.metric.display) ?? "Add result")
                }
                .disabled(!evidenceRecordsReady)
            }
        }
    }

    private func restoreRecords() {
        do {
            evidenceRecords = try RecordStorage.load([EvidenceRecordEntry].self, from: EvidenceRecordEntry.filename) ?? []
            evidenceRecordsReady = true
        } catch { errorMessage = "Saved running and biking entries could not be opened." }
        do {
            workoutEdits = try EditableWorkout.loadEdits()
            workoutEditsReady = true
        } catch {
            workoutEditsReady = false
            errorMessage = "Saved workout edits could not be opened."
        }
        do {
            manualRecords = try ManualRunRecord.load()
            manualStoreReady = true
        } catch {
            manualStoreReady = false
            errorMessage = "Saved manual records could not be opened."
        }
    }

    private func environmentPicker(_ title: String, selection: Binding<WorkoutEnvironment>) -> some View {
        Picker(title, selection: selection) {
            ForEach(WorkoutEnvironment.allCases) { environment in
                Text(environment.rawValue).tag(environment)
            }
        }
        .pickerStyle(.segmented)
    }

    private func recordLine(_ title: String, date: Date?, result: String?, pacific: Bool = false, dateLabel: String? = nil) -> some View {
        let formatted = dateLabel ?? date.map { recordDate($0, pacific: pacific) } ?? "—"
        return HStack(spacing: 8) {
            Text(title).lineLimit(2).frame(maxWidth: .infinity, alignment: .leading)
            Text(formatted).lineLimit(1).foregroundStyle(.secondary).layoutPriority(1)
            Text(result ?? "—")
                .monospacedDigit()
                .lineLimit(1)
                .layoutPriority(1)
                .frame(minWidth: 56, alignment: .trailing)
        }
        .minimumScaleFactor(0.7)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title), \(formatted), \(result ?? "No result")")
    }

    private func recordDate(_ date: Date, pacific: Bool = false) -> String {
        var format = Date.FormatStyle().month(.abbreviated).day().year(.twoDigits)
        if pacific { format.timeZone = TimeZone(identifier: "America/Los_Angeles")! }
        return date.formatted(format)
    }

    private func detail<Additional: View>(
        title: String, date: Date?, result: String?, source: String?, method: String?, dateLabel: String? = nil,
        @ViewBuilder additional: () -> Additional
    ) -> some View {
        List {
            Section("Result") {
                LabeledContent("Personal best", value: result ?? "No result")
                if let dateLabel { LabeledContent("Period", value: dateLabel) }
                else if let date { LabeledContent("Date", value: recordDate(date, pacific: CaloriePeriod.allCases.contains { $0.title == title })) }
            }
            if let source {
                if result != nil {
                Section { Label("Saved on this iPhone", systemImage: "iphone") }
            }
            Section("Source") {
                    Text(source)
                    if let method, !method.hasSuffix(" · entered manually") { Text(method).foregroundStyle(.secondary) }
                }
            }
            additional()
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
    }

    private func pacificTime(_ date: Date) -> String {
        var format = Date.FormatStyle().hour().minute().timeZone()
        format.timeZone = TimeZone(identifier: "America/Los_Angeles")!
        return date.formatted(format)
    }

    private func calorieMethod(_ period: CaloriePeriod) -> String {
        period == .hour
            ? "Active workout calories from timestamped samples in a rolling 60-minute window."
            : "Recorded active workout calories for the calendar period in Pacific time. Weeks start Monday."
    }

}

struct ManualRunRecord: Codable {
    let record: RunningRecord
    let evidence: Data

    var sourceName: String {
        let suffix = " · entered manually"
        return record.method.hasSuffix(suffix) ? String(record.method.dropLast(suffix.count)) : "Manual entry"
    }

    private static let filename = "nike-running-records.json"

    static func load() throws -> [String: Self] {
        try RecordStorage.load([String: Self].self, from: filename) ?? [:]
    }

    static func save(_ records: [String: Self]) throws {
        try RecordStorage.save(records, to: filename)
    }
}

private struct ManualRunRecordEditor: View {
    let distance: RecordCategory
    let record: ManualRunRecord?
    let save: (ManualRunRecord?) throws -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var sourceName = ""
    @State private var time = ""
    @State private var miles = ""
    @State private var date = Date()
    @State private var photo: PhotosPickerItem?
    @State private var evidence: Data?
    @State private var loadingPhoto = false
    @State private var errorMessage: String?

    private var distanceInMeters: Double? {
        guard let value = try? Double(miles, format: .number), value.isFinite,
              value > 0, value <= 1000 else { return nil }
        return value * RecordCategory.metersPerMile
    }

    private var entry: RunningRecord? {
        let source = sourceName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !source.isEmpty, source.count <= 80 else { return nil }
        let method = source + " · entered manually"
        if distance == .farthest {
            guard let distanceInMeters else { return nil }
            return RunningRecord(seconds: 0, date: date, method: method, meters: distanceInMeters)
        }
        guard let seconds else { return nil }
        return RunningRecord(seconds: seconds, date: date, method: method)
    }

    private var seconds: Double? {
        let fields = time.trimmingCharacters(in: .whitespacesAndNewlines).split(separator: ":", omittingEmptySubsequences: false)
        guard (2...3).contains(fields.count) else { return nil }
        let values = fields.compactMap { Int($0) }
        guard values.count == fields.count, values.allSatisfy({ (0...1439).contains($0) }),
              values.last! < 60, values.count == 2 || (values[0] < 24 && values[1] < 60) else { return nil }
        let total = values.reduce(0) { $0 * 60 + $1 }
        return (1..<86400).contains(total) ? Double(total) : nil
    }

    var body: some View {
        NavigationStack {
            Form {
                TextField("Source (app, race, or device)", text: $sourceName)
                if distance == .farthest {
                    TextField("Distance (miles)", text: $miles)
                        .keyboardType(.decimalPad)
                } else {
                    TextField("Time (M:SS or H:MM:SS)", text: $time)
                        .keyboardType(.numbersAndPunctuation)
                }
                DatePicker("Date set", selection: $date, in: ...Date(), displayedComponents: .date)
                Section("Evidence") {
                    PhotosPicker(selection: $photo, matching: .images) {
                        Label(evidence == nil ? "Attach screenshot" : "Replace screenshot", systemImage: "photo")
                    }
                    .disabled(loadingPhoto)
                    if loadingPhoto { ProgressView("Loading screenshot") }
                    if let evidence, let image = UIImage(data: evidence) {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFit()
                            .frame(maxHeight: 340)
                            .accessibilityLabel("Manual result evidence")
                    }
                    Text("Attach a screenshot showing the result and date.")
                }
                if let errorMessage { Text(errorMessage) }
                if record != nil {
                    Button("Remove record", role: .destructive) { persist(nil) }
                }
            }
            .navigationTitle("Manual result · \(distance.recordTitle)")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        guard let entry, let evidence else { return }
                        persist(ManualRunRecord(record: entry, evidence: evidence))
                    }
                    .disabled(entry == nil || evidence == nil || loadingPhoto)
                }
            }
            .onAppear {
                guard let record else { return }
                sourceName = record.sourceName
                date = record.record.date
                evidence = record.evidence
                if let meters = record.record.meters {
                    miles = (meters / RecordCategory.metersPerMile).formatted(.number.precision(.fractionLength(0...6)))
                }
                let total = Int(record.record.seconds)
                time = String(format: "%d:%02d", total / 60, total % 60)
            }
            .onChange(of: photo) { _, item in
                guard let item else { return }
                loadingPhoto = true
                Task { await loadEvidence(item) }
            }
        }
    }

    private func persist(_ entry: ManualRunRecord?) {
        do {
            try save(entry)
            dismiss()
        } catch {
            errorMessage = "Couldn’t save the change on this iPhone."
        }
    }

    @MainActor
    private func loadEvidence(_ item: PhotosPickerItem) async {
        defer { loadingPhoto = false }
        errorMessage = nil
        do {
            if let data = try await item.loadTransferable(type: Data.self),
               let source = CGImageSourceCreateWithData(data as CFData, nil),
               let thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                    kCGImageSourceCreateThumbnailFromImageAlways: true,
                    kCGImageSourceCreateThumbnailWithTransform: true,
                    kCGImageSourceThumbnailMaxPixelSize: 1600
               ] as CFDictionary),
               let jpeg = UIImage(cgImage: thumbnail).jpegData(compressionQuality: 0.85) {
                evidence = jpeg
                return
            }
        } catch {}
        errorMessage = "Couldn’t open that photo. Choose a screenshot to continue."
    }
}

struct TimedDistance {
    let start: Double
    let end: Double
    let meters: Double
}

struct RunningTrace {
    private struct Point {
        let meters: Double
        let seconds: Double
    }

    private let paths: [[Point]]

    init(_ samples: [TimedDistance], workoutLength: Double) {
        var paths: [[Point]] = []
        var points: [Point] = []
        for sample in samples.sorted(by: { $0.start < $1.start }) {
            guard sample.start >= 0, sample.end <= workoutLength,
                  sample.end > sample.start, sample.end - sample.start <= 60, sample.meters.isFinite,
                  sample.meters > 0, sample.meters / (sample.end - sample.start) <= 13 else {
                if points.count > 1 { paths.append(points) }
                points.removeAll()
                continue
            }
            if let last = points.last {
                let gap = sample.start - last.seconds
                if gap < 0 || gap > 15 {
                    if points.count > 1 { paths.append(points) }
                    points.removeAll()
                }
            }
            let distance = points.last?.meters ?? 0
            if points.last?.seconds != sample.start {
                points.append(Point(meters: distance, seconds: sample.start))
            }
            points.append(Point(meters: distance + sample.meters, seconds: sample.end))
        }
        if points.count > 1 { paths.append(points) }
        self.paths = paths
    }

    func fastest(_ meters: Double) -> Double? {
        paths.compactMap { path -> Double? in
            guard let last = path.last, last.meters >= meters else { return nil }
            var best = Double.infinity
            for point in path {
                if point.meters + meters <= last.meters {
                    let start = time(at: point.meters, in: path, latest: true)
                    let end = time(at: point.meters + meters, in: path, latest: false)
                    best = min(best, end - start)
                }
                if point.meters >= meters {
                    let start = time(at: point.meters - meters, in: path, latest: true)
                    let end = time(at: point.meters, in: path, latest: false)
                    best = min(best, end - start)
                }
            }
            return best.isFinite && best > 0 ? best : nil
        }.min()
    }

    private func time(at distance: Double, in path: [Point], latest: Bool) -> Double {
        var lower = 0
        var upper = path.count
        while lower < upper {
            let mid = (lower + upper) / 2
            let meters = path[mid].meters
            if meters < distance || (latest && meters == distance) { lower = mid + 1 }
            else { upper = mid }
        }
        if lower > 0, path[lower - 1].meters == distance { return path[lower - 1].seconds }
        let after = path[lower]
        if after.meters == distance { return after.seconds }
        let before = path[lower - 1]
        let fraction = (distance - before.meters) / (after.meters - before.meters)
        return before.seconds + fraction * (after.seconds - before.seconds)
    }
}


struct WorkoutEvidence: Codable {
    static let limit = 4 * 1024 * 1024
    let type: String
    let data: Data

    static func pick(_ item: PhotosPickerItem) async throws -> Self {
        if item.supportedContentTypes.contains(where: { $0.conforms(to: .movie) }) {
            guard let clip = try await item.loadTransferable(type: EvidenceClip.self) else { throw CocoaError(.fileReadCorruptFile) }
            return clip.evidence
        }
        guard let data = try await item.loadTransferable(type: Data.self) else { throw CocoaError(.fileReadCorruptFile) }
        return try photo(from: data)
    }

    static func photo(from data: Data) throws -> Self {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: 1600,
              ] as CFDictionary),
              let jpeg = UIImage(cgImage: image).jpegData(compressionQuality: 0.8), jpeg.count <= limit else {
            throw CocoaError(.fileReadCorruptFile)
        }
        return Self(type: "image/jpeg", data: jpeg)
    }
}

private struct EvidenceClip: Transferable {
    let evidence: WorkoutEvidence

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(importedContentType: .movie) { file in
            Self(evidence: try video(at: file.file))
        }
    }

    static func video(at url: URL) throws -> WorkoutEvidence {
        guard let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize,
              size > 0, size <= WorkoutEvidence.limit else { throw CocoaError(.fileReadTooLarge) }
        let data = try Data(contentsOf: url)
        guard data.count >= 12, data[4..<8].elementsEqual("ftyp".utf8) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        let type = data[8..<12].elementsEqual("qt  ".utf8) ? "video/quicktime" : "video/mp4"
        return WorkoutEvidence(type: type, data: data)
    }
}

struct WorkoutEvidencePreview: View {
    let evidence: WorkoutEvidence
    @State private var player: AVPlayer?
    @State private var temporaryFile: URL?
    @State private var unavailable = false

    var body: some View {
        Group {
            if evidence.type == "image/jpeg" {
                if let image = UIImage(data: evidence.data) {
                    Image(uiImage: image).resizable().scaledToFit().accessibilityLabel("Workout evidence photo")
                } else {
                    Text("Photo unavailable")
                }
            } else if let player {
                VideoPlayer(player: player).frame(minHeight: 220)
            } else if unavailable {
                Text("Video unavailable")
            } else {
                ProgressView()
            }
        }
        .task {
            guard evidence.type != "image/jpeg", temporaryFile == nil else { return }
            let ext = evidence.type == "video/quicktime" ? "mov" : "mp4"
            let file = URL.temporaryDirectory.appending(path: UUID().uuidString + "." + ext)
            do {
                try evidence.data.write(to: file, options: [.atomic, .completeFileProtection])
                temporaryFile = file
                player = AVPlayer(url: file)
            } catch { unavailable = true }
        }
        .onDisappear {
            player?.pause()
            player = nil
            if let temporaryFile { try? FileManager.default.removeItem(at: temporaryFile) }
            temporaryFile = nil
        }
    }
}

private struct SharedWorkoutEvidence: Decodable {
    let type: String
    let data: Data
    let secondPhoto: Data?
}

struct SharedWorkoutEvidenceView: View {
    let id: String
    let token: String?
    @State private var evidence: SharedWorkoutEvidence?
    @State private var error: String?

    var body: some View {
        Group {
            if let evidence {
                if let second = evidence.secondPhoto {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 16) {
                            Text("Photo 1").font(.headline)
                            WorkoutEvidencePreview(evidence: WorkoutEvidence(type: evidence.type, data: evidence.data))
                            Text("Photo 2").font(.headline)
                            WorkoutEvidencePreview(evidence: WorkoutEvidence(type: "image/jpeg", data: second))
                        }
                        .padding()
                    }
                } else {
                    WorkoutEvidencePreview(evidence: WorkoutEvidence(type: evidence.type, data: evidence.data))
                }
            } else if let error {
                Text(error).foregroundStyle(.secondary)
            } else {
                ProgressView("Loading evidence…")
            }
        }
        .navigationTitle("Workout Evidence")
        .task {
            do {
                let data = try await sendGroupRequest("workout-evidence/" + id, token: token)
                evidence = try JSONDecoder().decode(SharedWorkoutEvidence.self, from: data)
            } catch { self.error = error.localizedDescription }
        }
    }
}

private struct LocalWorkoutAttachment: Codable {
    let id: UUID
    var evidence: WorkoutEvidence
    var secondPhoto: Data?
    var shared = false
    var hasUnpublishedChanges: Bool?
    var groupPublications: [String: EvidencePublication]?

    struct EvidencePublication: Codable {
        let id: UUID
        var pending: Bool
    }

    mutating func markPublicationsPending() {
        groupPublications = groupPublications?.mapValues {
            EvidencePublication(id: $0.id, pending: true)
        }
    }

    mutating func migrateLegacyPublication(_ original: OutwrkMembership?) {
        guard shared else { return }
        if let original {
            let key = BoardCredential.preferenceID(original.token)
            groupPublications = (groupPublications ?? [:]).merging([
                key: EvidencePublication(id: id, pending: hasUnpublishedChanges ?? false)
            ]) { saved, _ in saved }
        }
        shared = false
        hasUnpublishedChanges = nil
    }

}

private struct WorkoutEvidenceSubmission: Encodable {
    let activity: String
    let achieved: String
    let amount: Double
    let duration: Double
    let type: String
    let data: Data
    let secondPhoto: Data?
}

private enum WorkoutEvidenceTarget {
    case workout(EditableWorkout)
    case record(EvidenceRecordEntry)

    var workout: EditableWorkout? { if case .workout(let workout) = self { return workout }; return nil }
    var record: EvidenceRecordEntry? { if case .record(let record) = self { return record }; return nil }
    var filename: String {
        let id: UUID
        switch self {
        case .workout(let workout): id = workout.id
        case .record(let record): id = record.id
        }
        return "workout-evidence-" + id.uuidString + ".json"
    }

    var title: String {
        switch self {
        case .workout(let workout): workout.activity.title
        case .record(let record): record.metric.title
        }
    }

    var field: String {
        switch self {
        case .workout(let workout): workout.field
        case .record(let record): record.metric.field
        }
    }

    var key: String {
        switch self {
        case .workout(let workout): workout.activity.rawValue
        case .record(let record): record.metric.key
        }
    }
}

private enum EvidenceSelection: Hashable {
    case photos, secondPhoto, video

    var limit: Int { self == .photos ? 2 : 1 }
    func attachment(from media: [WorkoutEvidence], replacing existing: LocalWorkoutAttachment?) throws -> LocalWorkoutAttachment {
        guard let first = media.first, media.count <= limit,
              media.allSatisfy({ ($0.type == "image/jpeg") == (self != .video) }) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        var entry = existing ?? LocalWorkoutAttachment(id: UUID(), evidence: first)
        if self == .secondPhoto {
            guard existing?.evidence.type == "image/jpeg" else { throw CocoaError(.fileReadCorruptFile) }
            entry.secondPhoto = first.data
        } else {
            entry.evidence = first
            if self == .video { entry.secondPhoto = nil }
            else if media.count == 2 { entry.secondPhoto = media[1].data }
        }
        guard entry.evidence.data.count + (entry.secondPhoto?.count ?? 0) <= WorkoutEvidence.limit else {
            throw CocoaError(.fileReadTooLarge)
        }
        return entry
    }

    var title: String {
        switch self {
        case .photos: "Choose Photos"
        case .secondPhoto: "Choose Second Photo"
        case .video: "Choose Video"
        }
    }
}

private struct EvidenceLibrary: View {
    let selection: EvidenceSelection
    let onChoose: ([PhotosPickerItem]) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var items: [PhotosPickerItem] = []

    var body: some View {
        PhotosPicker(selection: $items, maxSelectionCount: selection.limit, selectionBehavior: .ordered,
                     matching: selection == .video ? .videos : .images, preferredItemEncoding: .current) {
            Text(selection.title)
        }
        .photosPickerStyle(.inline)
        .photosPickerDisabledCapabilities(.selectionActions)
        .navigationTitle(selection.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Attach") {
                    onChoose(items)
                    dismiss()
                }
                .disabled(items.isEmpty)
            }
        }
    }
}

private struct WorkoutMetricEditor: View {
    let target: WorkoutEvidenceTarget
    let currentValue: Double?
    let onSave: (Double?, Date, Double) throws -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var input = ""
    @State private var recordDate = Date()
    @State private var durationInput = ""
    @State private var error: String?
    @State private var attachment: LocalWorkoutAttachment?
    @State private var library: EvidenceSelection?
    @State private var fileSelection = EvidenceSelection.photos
    @State private var choosingFile = false
    @State private var importTask: Task<Void, Never>?
    @State private var working = false
    @State private var confirmShare = false
    @State private var message: String?
    @State private var sharingGroup: OutwrkMembership?
    @State private var availableGroups: [OutwrkMembership] = []
    @AppStorage("lastGroupPublication") private var lastGroupPublication: Double = 0
    @State private var attachmentReady = false

    private var groupKey: String? { sharingGroup.map { BoardCredential.preferenceID($0.token) } }
    private var groupLabel: String { sharingGroup?.group ?? "Group" }
    private var currentPublication: LocalWorkoutAttachment.EvidencePublication? {
        groupKey.flatMap { attachment?.groupPublications?[$0] }
    }
    private var sharedGroupNames: [String] {
        availableGroups.filter { attachment?.groupPublications?[BoardCredential.preferenceID($0.token)] != nil }.map(\.group)
    }

    private var date: Date { target.workout?.date ?? recordDate }

    private var duration: Double? {
        if let workout = target.workout { return workout.duration }
        guard target.record?.metric.needsDuration == true else { return 0 }
        guard let minutes = try? Double(durationInput, format: .number), minutes.isFinite,
              minutes >= 30, minutes <= 10080 else { return nil }
        return minutes * 60
    }

    private var amount: Double? {
        guard let value = try? Double(input, format: .number), value.isFinite, value >= 0.01, value <= 1_700_000,
              target.workout?.activity != .stairmaster || value.rounded() == value else { return nil }
        return value
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    if let workout = target.workout {
                        LabeledContent("Workout", value: workout.date.formatted(date: .abbreviated, time: .shortened))
                        LabeledContent("Duration", value: WorkoutRecordMetric.duration.display(workout.duration))
                        if let measured = workout.measuredValue {
                            LabeledContent("Apple Health", value: measured.formatted() + (workout.activity == .stairmaster ? " floors" : " m"))
                        }
                    } else {
                        DatePicker("Result Date", selection: $recordDate, in: ...Date(), displayedComponents: .date)
                        if target.record?.metric.needsDuration == true {
                            TextField("Workout minutes (30 minimum)", text: $durationInput).keyboardType(.decimalPad)
                        }
                    }
                    TextField(target.field, text: $input)
                        .keyboardType(target.workout?.activity == .stairmaster ? .numberPad : .decimalPad)
                        .accessibilityLabel(target.field)
                } header: {
                    Text(target.field)
                } footer: {
                    Text("Your entry updates your personal records.")
                }
                Section("Evidence") {
                    if let attachment {
                        Label(currentPublication?.pending == true ? "Changes ready for " + groupLabel
                              : sharedGroupNames.isEmpty ? "Private on this iPhone" : "Shared with " + sharedGroupNames.joined(separator: ", "),
                              systemImage: sharedGroupNames.isEmpty ? "lock" : "person.2.fill")
                            .font(.subheadline.weight(.semibold))
                        ViewThatFits(in: .horizontal) {
                            HStack(spacing: 12) { attachmentPreviews(attachment) }
                            VStack(alignment: .leading, spacing: 12) { attachmentPreviews(attachment) }
                        }
                        if attachment.evidence.type == "image/jpeg" {
                            if attachment.secondPhoto != nil {
                                Button("Remove Second Photo", role: .destructive) { removeSecondPhoto() }
                                    .disabled(working)
                            }
                            evidenceButtons(.secondPhoto, title: attachment.secondPhoto == nil ? "Add Second Photo" : "Replace Second Photo")
                        }
                        if currentPublication != nil {
                            Button("Stop Sharing with " + groupLabel, role: .destructive) { Task { await updateSharing(false) } }
                                .disabled(working)
                        }
                        if sharedGroupNames.isEmpty {
                            Button("Remove Attachment", role: .destructive) { removeAttachment() }
                                .disabled(working)
                        }
                        if sharingGroup != nil {
                            Button(currentPublication == nil ? "Share with " + groupLabel : "Update in " + groupLabel) { confirmShare = true }
                                .disabled(working || amount == nil || duration == nil)
                        }
                    }
                    if sharedGroupNames.isEmpty {
                        Group {
                            evidenceButtons(.photos, title: attachment == nil ? "Attach Photos" : "Replace Photos")
                            if attachment?.secondPhoto == nil {
                                evidenceButtons(.video, title: attachment == nil ? "Attach Video" : "Replace with Video")
                            }
                        }
                        .disabled(working || !attachmentReady || (target.record != nil && (amount == nil || duration == nil)))
                        Text("Up to two photos or one short video, 4 MB total.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                    if importTask != nil {
                        ProgressView("Loading attachment…")
                        Button("Cancel Import") { importTask?.cancel(); importTask = nil; working = false }
                    } else if working { ProgressView() }
                    if let message { Text(message).foregroundStyle(.secondary) }
                }
                if currentValue != nil, target.workout != nil {
                    Button("Remove manual value", role: .destructive) { save(nil) }
                }
                if target.record != nil, attachment == nil, currentValue != nil {
                    Button("Delete Saved Result", role: .destructive) { save(nil) }
                }
                if let error { Text(error).foregroundStyle(.red) }
            }
            .navigationTitle(target.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { importTask?.cancel(); dismiss() }.disabled(working && importTask == nil)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { if let amount { save(amount) } }
                        .disabled(amount == nil || duration == nil || working)
                }
            }
            .task {
                input = (currentValue ?? target.workout?.measuredValue)?.formatted(.number.grouping(.never)) ?? ""
                if let record = target.record {
                    recordDate = record.date
                    durationInput = record.duration > 0 ? (record.duration / 60).formatted(.number.grouping(.never)) : ""
                }
                do {
                    sharingGroup = try BoardCredential.activeMembership()
                    availableGroups = try BoardCredential.memberships()
                    var saved = try RecordStorage.load(LocalWorkoutAttachment.self, from: target.filename)
                    if saved?.shared == true, var legacy = saved {
                        legacy.migrateLegacyPublication(try BoardCredential.legacyMembership())
                        try RecordStorage.save(legacy, to: target.filename)
                        saved = legacy
                    }
                    attachment = saved
                    attachmentReady = true
                } catch { self.error = "Saved evidence could not be opened." }
            }
            .navigationDestination(item: $library) { selection in
                EvidenceLibrary(selection: selection) { items in
                    importEvidence(selection) {
                        var media: [WorkoutEvidence] = []
                        for item in items {
                            try Task.checkCancellation()
                            media.append(try await WorkoutEvidence.pick(item))
                        }
                        return media
                    }
                }
            }
            .fileImporter(isPresented: $choosingFile, allowedContentTypes: [fileSelection == .video ? .movie : .image],
                          allowsMultipleSelection: fileSelection == .photos) { result in
                guard case .success(let urls) = result else {
                    self.error = "Couldn’t open the selected files. Please try again."
                    return
                }
                let selection = fileSelection
                guard urls.count <= selection.limit else {
                    self.error = "Select up to two photos."
                    return
                }
                importEvidence(selection) {
                    try await Task.detached(priority: .userInitiated) {
                        try urls.map { url in
                            let access = url.startAccessingSecurityScopedResource()
                            defer { if access { url.stopAccessingSecurityScopedResource() } }
                            if selection == .video { return try EvidenceClip.video(at: url) }
                            return try WorkoutEvidence.photo(from: Data(contentsOf: url, options: .mappedIfSafe))
                        }
                    }.value
                }
            }
            .confirmationDialog("Share this result and attachment with " + groupLabel + "?", isPresented: $confirmShare, titleVisibility: .visible) {
                Button("Share with " + groupLabel) { Task { await updateSharing(true) } }
            } message: {
                Text("Members of \(groupLabel) can view the attachment and your entered result.")
            }
            .interactiveDismissDisabled(working)
        }
    }

    @ViewBuilder
    private func attachmentPreviews(_ attachment: LocalWorkoutAttachment) -> some View {
        attachmentPreview(attachment.evidence, label: attachment.evidence.type == "image/jpeg" ? "Photo 1" : "Video")
        if let second = attachment.secondPhoto {
            attachmentPreview(WorkoutEvidence(type: "image/jpeg", data: second), label: "Photo 2")
        }
    }

    private func attachmentPreview(_ evidence: WorkoutEvidence, label: String) -> some View {
        NavigationLink {
            WorkoutEvidencePreview(evidence: evidence).navigationTitle(label)
        } label: {
            VStack(spacing: 5) {
                Group {
                    if evidence.type == "image/jpeg", let image = UIImage(data: evidence.data) {
                        Image(uiImage: image).resizable().scaledToFill()
                    } else {
                        Image(systemName: "play.circle.fill").font(.title)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
                .frame(width: 72, height: 72)
                .background(.quaternary, in: .rect(cornerRadius: 10))
                .clipShape(.rect(cornerRadius: 10))
                .accessibilityHidden(true)
                Text(label).font(.caption)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("View " + label.lowercased())
    }

    @ViewBuilder
    private func evidenceButtons(_ selection: EvidenceSelection, title: String) -> some View {
        Button {
            library = selection
        } label: {
            Label(title, systemImage: selection == .video ? "video" : "photo")
        }
        .disabled(working)
        Button {
            fileSelection = selection
            choosingFile = true
        } label: {
            Label(selection == .video ? "Video from Files" : selection == .secondPhoto ? "Second Photo from Files" : "Photos from Files",
                  systemImage: "folder")
        }
        .disabled(working)
    }

    private func importEvidence(_ selection: EvidenceSelection, load: @escaping () async throws -> [WorkoutEvidence]) {
        guard !working else { return }
        working = true
        error = nil
        importTask = Task {
            do {
                let media = try await load()
                try Task.checkCancellation()
                try saveEvidence(media, selection: selection)
            } catch {
                if !Task.isCancelled {
                    self.error = (error as? CocoaError)?.code == .fileReadTooLarge
                        ? "Attachments must fit within 4 MB total."
                        : "Couldn’t load the attachment. Try choosing it from Files."
                }
            }
            if !Task.isCancelled { working = false; importTask = nil }
        }
    }

    private func saveEvidence(_ media: [WorkoutEvidence], selection: EvidenceSelection) throws {
        let entry = try selection.attachment(from: media, replacing: attachment)
        if selection == .secondPhoto {
            try saveSecondPhotoChange(entry)
            return
        }
        if target.record != nil, let amount, let duration { try onSave(amount, date, duration) }
        try RecordStorage.save(entry, to: target.filename)
        attachment = entry
        error = nil
    }

    private func removeSecondPhoto() {
        guard var entry = attachment else { return }
        entry.secondPhoto = nil
        do { try saveSecondPhotoChange(entry) }
        catch { self.error = "The second photo could not be removed." }
    }

    private func saveSecondPhotoChange(_ entry: LocalWorkoutAttachment) throws {
        var entry = entry
        entry.markPublicationsPending()
        try RecordStorage.save(entry, to: target.filename)
        attachment = entry
        error = nil
        message = currentPublication == nil ? nil : "Tap Update in " + groupLabel + " to publish this change."
    }

    private func removeAttachment() {
        do {
            try FileManager.default.removeItem(at: URL.applicationSupportDirectory.appending(path: target.filename))
            attachment = nil
            message = nil
            error = nil
        } catch { self.error = "The attachment could not be removed." }
    }

    private func updateSharing(_ share: Bool) async {
        guard var entry = attachment else { return }
        working = true
        defer { working = false }
        do {
            guard let group = sharingGroup, let groupKey, group.token == (try BoardCredential.load()) else {
                error = "Reopen this entry with the group you want to share it with."
                return
            }
            let publication = entry.groupPublications?[groupKey] ??
                LocalWorkoutAttachment.EvidencePublication(id: UUID(), pending: true)
            let path = "workout-evidence/" + publication.id.uuidString.lowercased()
            if share, let amount, let duration {
                try onSave(amount, date, duration)
                if amount != currentValue || (target.record.map { $0.date != date || $0.duration != duration } ?? false) {
                    entry.markPublicationsPending()
                }
                let result = WorkoutEvidenceSubmission(activity: target.key,
                    achieved: BoardRecordSharing.boardDate(date), amount: amount, duration: duration,
                    type: entry.evidence.type, data: entry.evidence.data, secondPhoto: entry.secondPhoto)
                let encoder = JSONEncoder()
                encoder.outputFormatting = .withoutEscapingSlashes
                let body = try encoder.encode(result)
                if entry.groupPublications == nil { entry.groupPublications = [:] }
                entry.groupPublications?[groupKey] = .init(id: publication.id, pending: true)
                try RecordStorage.save(entry, to: target.filename)
                attachment = entry
                _ = try await sendGroupRequest(path, token: group.token, method: "PUT", body: body)
                entry.groupPublications?[groupKey]?.pending = false
                try RecordStorage.save(entry, to: target.filename)
                attachment = entry
                if group.token == (try BoardCredential.load()) { lastGroupPublication = Date().timeIntervalSince1970 }
                message = "Shared with " + group.group + "."
            } else if !share, entry.groupPublications?[groupKey] != nil {
                _ = try await sendGroupRequest(path, token: group.token, method: "DELETE")
                entry.groupPublications?[groupKey] = nil
                try RecordStorage.save(entry, to: target.filename)
                attachment = entry
                message = "Removed from " + group.group + "."
            }
            error = nil
        } catch { self.error = error.localizedDescription }
    }

    private func save(_ value: Double?) {
        do {
            try onSave(value, date, duration ?? 0)
            if var entry = attachment,
               value != currentValue || (target.record.map { $0.date != date || $0.duration != (duration ?? 0) } ?? false) {
                entry.markPublicationsPending()
                try RecordStorage.save(entry, to: target.filename)
            }
            dismiss()
        } catch {
            self.error = "The workout edit could not be saved."
        }
    }
}
