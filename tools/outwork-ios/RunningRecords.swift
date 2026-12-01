import ImageIO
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
}

enum CaloriePeriod: String, CaseIterable, Codable, Identifiable {
    case hour = "Most in an hour"
    case day = "Most in a day"
    case week = "Most in a week"
    case month = "Most in a month"

    var id: Self { self }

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

struct CalorieSample {
    let end: Date
    let calories: Double
}

func rollingHourRecord(_ samples: [CalorieSample]) -> CalorieRecord? {
    let sorted = samples.sorted { $0.end < $1.end }
    var first = 0
    var total = 0.0
    var best: CalorieRecord?
    for (last, sample) in sorted.enumerated() {
        let start = sample.end.addingTimeInterval(-3600)
        total += sample.calories
        while first <= last && sorted[first].end <= start {
            total -= sorted[first].calories
            first += 1
        }
        if total > (best?.calories ?? 0) {
            best = CalorieRecord(start: start, calories: total)
        }
    }
    return best
}

private enum RecordStorage {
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

private struct CachedHealthRecords: Codable {
    private static let filename = "health-records.json"
    var running: [RecordCategory: RunningRecord]?
    var calories: [CaloriePeriod: CalorieRecord]?

    static func load() throws -> Self {
        try RecordStorage.load(Self.self, from: filename) ?? Self()
    }

    func save() throws {
        try RecordStorage.save(self, to: Self.filename)
    }
}

struct RunningRecordsView: View {
    let load: () async throws -> [RecordCategory: RunningRecord]
    let loadCalories: () async throws -> [CaloriePeriod: CalorieRecord]
    @State private var calorieRecords: [CaloriePeriod: CalorieRecord] = [:]
    @State private var loadingCalories = false
    @State private var checkedCalories = false
    @State private var calorieError: String?
    @State private var manualStoreReady = false
    @State private var nikeRecords: [String: NikeRecord] = [:]
    @State private var editingDistance: RecordCategory?
    @State private var records: [RecordCategory: RunningRecord] = [:]
    @State private var loading = false
    @State private var checked = false
    @State private var errorMessage: String?

    private func best(for distance: RecordCategory) -> RunningRecord? {
        [records[distance], nikeRecords[distance.title]?.record].compactMap { $0 }
            .min(by: distance.ranksBefore)
    }

    var body: some View {
        NavigationStack {
            List {
                Section("Your personal bests") {
                    ForEach(RecordCategory.allCases) { distance in
                        if let record = best(for: distance) {
                            LabeledContent(distance.title) {
                                VStack(alignment: .trailing) {
                                    Text(distance.display(record))
                                        .monospacedDigit()
                                    Text(record.date.formatted(date: .abbreviated, time: .omitted))
                                    Text(record.method)
                                }
                            }
                        } else {
                            LabeledContent(distance.title, value: checked ? "No qualifying run" : "—")
                        }
                    }
                }
                Section("Active calorie records") {
                    ForEach(CaloriePeriod.allCases) { period in
                        if let record = calorieRecords[period] {
                            LabeledContent(period.rawValue) {
                                VStack(alignment: .trailing) {
                                    Text(record.calories.formatted(.number.precision(.fractionLength(0))) + " kcal")
                                        .monospacedDigit()
                                    Text(calorieDate(record.start, period: period)).foregroundStyle(.secondary)
                                }
                            }
                        } else {
                            LabeledContent(period.rawValue, value: checkedCalories ? "No data" : "—")
                        }
                    }
                    Button("Check calorie records") { Task { await refreshCalories() } }
                        .disabled(loadingCalories)
                    if loadingCalories { ProgressView("Checking workout calories") }
                    if let calorieError { Text(calorieError) }
                    Text("Pacific time. Weeks start Monday. Hour records use timestamped samples. Calendar totals use recorded workout calories.")
                }
                Section("Nike Run Club records") {
                    ForEach(RecordCategory.allCases) { distance in
                        Button {
                            editingDistance = distance
                        } label: {
                            LabeledContent(distance.title, value: nikeRecords[distance.title].map {
                                distance.display($0.record)
                            } ?? "Add result")
                        }
                        .disabled(!manualStoreReady)
                    }
                }
                Section {
                    Button("Check Apple Health") { Task { await refresh() } }
                        .disabled(loading)
                    if loading { ProgressView("Checking running workouts") }
                    if let errorMessage { Text(errorMessage) }
                    Text("Results use elapsed time and stay on this iPhone.")
                }
            }
            .navigationTitle("All-Time Records")
            .sheet(item: $editingDistance) { distance in
                NikeRecordEditor(distance: distance, record: nikeRecords[distance.title]) { record in
                    var next = try NikeRecord.load()
                    next[distance.title] = record
                    try NikeRecord.save(next)
                    nikeRecords = next
                }
            }
            .onAppear(perform: restoreRecords)
        }
    }

    private func restoreRecords() {
        do {
            nikeRecords = try NikeRecord.load()
            manualStoreReady = true
        } catch {
            manualStoreReady = false
            errorMessage = "Saved Nike records could not be opened. Existing entries were preserved."
        }
        do {
            let cached = try CachedHealthRecords.load()
            if let running = cached.running {
                records = running
                checked = true
            }
            if let calories = cached.calories {
                calorieRecords = calories
                checkedCalories = true
            }
        } catch {
            errorMessage = "Saved Apple Health results could not be opened."
        }
    }

    private func calorieDate(_ date: Date, period: CaloriePeriod) -> String {
        let format = DateFormatter()
        format.timeZone = TimeZone(identifier: "America/Los_Angeles")
        switch period {
        case .hour:
            format.dateStyle = .medium
            format.timeStyle = .short
        case .month:
            format.setLocalizedDateFormatFromTemplate("MMMM yyyy")
        default:
            format.dateStyle = .medium
        }
        let text = format.string(from: date)
        return period == .week || period == .hour ? "Starts " + text : text
    }

    @MainActor
    private func refreshCalories() async {
        loadingCalories = true
        calorieError = nil
        defer { loadingCalories = false }
        do {
            let latest = try await loadCalories()
            var cached = try CachedHealthRecords.load()
            if latest.isEmpty, let previous = cached.calories, !previous.isEmpty {
                calorieError = "No calorie records were visible in Apple Health. Showing your saved results."
                return
            }
            cached.calories = latest
            try cached.save()
            calorieRecords = latest
            checkedCalories = true
        } catch {
            calorieError = error.localizedDescription
        }
    }

    @MainActor
    private func refresh() async {
        loading = true
        errorMessage = nil
        defer { loading = false }
        do {
            let latest = try await load()
            var cached = try CachedHealthRecords.load()
            if latest.isEmpty, let previous = cached.running, !previous.isEmpty {
                errorMessage = "No running records were visible in Apple Health. Showing your saved results."
                return
            }
            cached.running = latest
            try cached.save()
            records = latest
            checked = true
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

struct NikeRecord: Codable {
    let record: RunningRecord
    let evidence: Data

    private static let filename = "nike-running-records.json"

    static func load() throws -> [String: Self] {
        try RecordStorage.load([String: Self].self, from: filename) ?? [:]
    }

    static func save(_ records: [String: Self]) throws {
        try RecordStorage.save(records, to: filename)
    }
}

private struct NikeRecordEditor: View {
    let distance: RecordCategory
    let record: NikeRecord?
    let save: (NikeRecord?) throws -> Void

    @Environment(\.dismiss) private var dismiss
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
        let method = "Nike Run Club · entered manually"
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
                            .accessibilityLabel("Nike Run Club record evidence")
                    }
                    Text("Attach a screenshot showing the result and date.")
                }
                if let errorMessage { Text(errorMessage) }
                if record != nil {
                    Button("Remove record", role: .destructive) { persist(nil) }
                }
            }
            .navigationTitle("Nike Run Club · \(distance.title)")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        guard let entry, let evidence else { return }
                        persist(NikeRecord(record: entry, evidence: evidence))
                    }
                    .disabled(entry == nil || evidence == nil || loadingPhoto)
                }
            }
            .onAppear {
                guard let record else { return }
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

    private func persist(_ entry: NikeRecord?) {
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
