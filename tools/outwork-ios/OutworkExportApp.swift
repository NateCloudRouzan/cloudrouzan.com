import HealthKit
import SwiftUI
import UniformTypeIdentifiers

@main
struct OutworkExportApp: App {
    @StateObject private var exporter = WorkoutExporter()

    var body: some Scene {
        WindowGroup {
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
            .task { exporter.observe() }
        }
    }
}

private struct Day: Encodable {
    let workoutTypes: [UInt]
    let duration: Double
    let activeCalories: Double?
    let averageHeartRate: Double?

    enum CodingKeys: String, CodingKey { case duration, activeCalories, averageHeartRate, workoutTypes }

    func encode(to encoder: Encoder) throws {
        var fields = encoder.container(keyedBy: CodingKeys.self)
        try fields.encode(workoutTypes, forKey: .workoutTypes)
        try fields.encode(duration, forKey: .duration)
        try fields.encode(activeCalories, forKey: .activeCalories)
        try fields.encode(averageHeartRate, forKey: .averageHeartRate)
    }
}

private struct EverestExport: Encodable {
    struct Session: Encodable {
        let id: String
        let start: Date
        let end: Date
        let flights: Double?
    }

    let sessions: [Session]
}

@MainActor
private final class WorkoutExporter: ObservableObject {
    @Published var status = "Choose a private folder in iCloud Drive."
    @Published var busy = false
    @Published var choosingFolder = false
    private let store = HKHealthStore()
    private let workoutType = HKObjectType.workoutType()
    private let heart = HKQuantityType(.heartRate)
    private let energy = HKQuantityType(.activeEnergyBurned)
    private let flights = HKQuantityType(.flightsClimbed)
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
              UserDefaults.standard.data(forKey: folderKey) != nil else { return }
        let query = HKObserverQuery(sampleType: workoutType, predicate: nil) { [weak self] _, completion, error in
            Task { @MainActor in
                defer { completion() }
                if error == nil { await self?.refresh() }
            }
        }
        observer = query
        store.execute(query)
    }

    private func refresh() async {
        guard !busy else { exportAgain = true; return }
        busy = true
        defer { busy = false }
        repeat {
            exportAgain = false
            do {
                let (days, everest) = try await summaries()
                guard !days.isEmpty else {
                    status = "No workouts were visible to the app. Check Apple Health permissions."
                    return
                }
                try write(days, as: "outwork-workouts.json")
                try write(everest, as: "everest-sessions.json")
                status = "Exported \(days.count) workout days."
            } catch { status = error.localizedDescription }
        } while exportAgain
    }

    private func summaries() async throws -> ([String: Day], EverestExport) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Los_Angeles")!
        let start = calendar.date(from: DateComponents(year: 2026, month: 8, day: 10))!
        let predicate = HKQuery.predicateForSamples(withStart: start, end: Date(), options: .strictStartDate)
        let descriptor = HKSampleQueryDescriptor(predicates: [.workout(predicate)], sortDescriptors: [])
        let workouts = try await descriptor.result(for: store)
        let bpm = HKUnit.count().unitDivided(by: .minute())
        let format = DateFormatter()
        format.calendar = calendar
        format.locale = Locale(identifier: "en_US_POSIX")
        format.timeZone = calendar.timeZone
        format.dateFormat = "yyyy-MM-dd"

        // Group near-identical records across sources while preserving separate classes or intervals.
        var sessions: [[HKWorkout]] = []
        for workout in workouts.filter({ $0.duration > 0 }).sorted(by: { $0.startDate < $1.startDate }) {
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

        let byDay = Dictionary(grouping: sessions) { format.string(from: $0[0].startDate) }
        let days = byDay.mapValues { groups in
            var seconds = 0.0
            var calories = 0.0
            var completeCalories = true
            var weightedHeartRate = 0.0
            var measuredSeconds = 0.0
            for group in groups {
                let ordered = group.sorted { $0.duration > $1.duration }
                let duration = ordered[0].duration
                seconds += duration
                if let kcal = ordered.lazy.compactMap({
                    ($0.statistics(for: self.energy)?.sumQuantity() ?? $0.totalEnergyBurned)?.doubleValue(for: .kilocalorie())
                }).first {
                    calories += kcal
                } else {
                    completeCalories = false
                }
                if let average = ordered.lazy.compactMap({
                    $0.statistics(for: self.heart)?.averageQuantity()?.doubleValue(for: bpm)
                }).first {
                    weightedHeartRate += average * duration
                    measuredSeconds += duration
                }
            }
            let types = Set(groups.map { $0[0].workoutActivityType.rawValue }).sorted()
            return Day(workoutTypes: types, duration: seconds / 60, activeCalories: completeCalories ? calories : nil,
                       averageHeartRate: measuredSeconds > 0 ? weightedHeartRate / measuredSeconds : nil)
        }
        let stairSessions = sessions.compactMap { group -> EverestExport.Session? in
            let type = group[0].workoutActivityType
            guard type == .stairClimbing || type == .stairs else { return nil }
            let ordered = group.sorted {
                if $0.startDate != $1.startDate { return $0.startDate < $1.startDate }
                return $0.uuid.uuidString < $1.uuid.uuidString
            }
            let workout = ordered[0]
            guard workout.endDate > workout.startDate else { return nil }
            let count = ordered.lazy.compactMap {
                $0.statistics(for: self.flights)?.sumQuantity()?.doubleValue(for: .count())
            }.first { $0.isFinite && $0 > 0 }
            return EverestExport.Session(id: workout.uuid.uuidString, start: workout.startDate,
                                         end: workout.endDate, flights: count)
        }
        return (days, EverestExport(sessions: stairSessions))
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
}

private enum ExportError: LocalizedError {
    case folder
    var errorDescription: String? { "Choose an accessible folder in iCloud Drive." }
}
