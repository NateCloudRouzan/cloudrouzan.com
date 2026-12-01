import ImageIO
import PhotosUI
import SwiftUI
import UIKit

enum RecordDistance: Double, CaseIterable, Identifiable {
    case mile = 1609.344
    case fiveK = 5000
    case tenK = 10000

    var id: Self { self }
    var title: String {
        switch self {
        case .mile: "Mile"
        case .fiveK: "5K"
        case .tenK: "10K"
        }
    }
}

struct RunningRecord: Codable {
    let seconds: Double
    let date: Date
    let method: String
}

struct RunningRecordsView: View {
    let load: () async throws -> [RecordDistance: RunningRecord]
    @State private var nikeRecords: [String: NikeRecord] = [:]
    @State private var editingDistance: RecordDistance?
    @State private var records: [RecordDistance: RunningRecord] = [:]
    @State private var loading = false
    @State private var checked = false
    @State private var errorMessage: String?

    private func best(for distance: RecordDistance) -> RunningRecord? {
        [records[distance], nikeRecords[distance.title]?.record].compactMap { $0 }
            .min { ($0.seconds, $0.date) < ($1.seconds, $1.date) }
    }

    var body: some View {
        NavigationStack {
            List {
                Section("Your personal bests") {
                    ForEach(RecordDistance.allCases) { distance in
                        if let record = best(for: distance) {
                            LabeledContent(distance.title) {
                                VStack(alignment: .trailing) {
                                    Text(Duration.seconds(record.seconds.rounded()).formatted(.time(pattern: .minuteSecond)))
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
                Section("Nike Run Club records") {
                    ForEach(RecordDistance.allCases) { distance in
                        Button {
                            editingDistance = distance
                        } label: {
                            LabeledContent(distance.title, value: nikeRecords[distance.title].map {
                                Duration.seconds($0.record.seconds).formatted(.time(pattern: .minuteSecond))
                            } ?? "Add time")
                        }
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
                    var next = nikeRecords
                    next[distance.title] = record
                    try NikeRecord.save(next)
                    nikeRecords = next
                }
            }
            .onAppear {
                do { nikeRecords = try NikeRecord.load() }
                catch { errorMessage = "Saved Nike records could not be opened." }
            }
        }
    }

    @MainActor
    private func refresh() async {
        loading = true
        errorMessage = nil
        defer { loading = false }
        do {
            records = try await load()
            checked = true
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

private struct NikeRecord: Codable {
    let record: RunningRecord
    let evidence: Data

    private static var file: URL {
        URL.applicationSupportDirectory.appending(path: "nike-running-records.json")
    }

    static func load() throws -> [String: Self] {
        do {
            return try JSONDecoder().decode([String: Self].self, from: Data(contentsOf: file))
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            return [:]
        }
    }

    static func save(_ records: [String: Self]) throws {
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(records).write(to: file, options: [.atomic, .completeFileProtection])
    }
}

private struct NikeRecordEditor: View {
    let distance: RecordDistance
    let record: NikeRecord?
    let save: (NikeRecord?) throws -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var time = ""
    @State private var date = Date()
    @State private var photo: PhotosPickerItem?
    @State private var evidence: Data?
    @State private var loadingPhoto = false
    @State private var errorMessage: String?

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
                TextField("Time (M:SS or H:MM:SS)", text: $time)
                    .keyboardType(.numbersAndPunctuation)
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
                    Text("A screenshot showing the time and date is required.")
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
                        guard let seconds, let evidence else { return }
                        let best = RunningRecord(seconds: seconds, date: date, method: "Nike Run Club · entered manually")
                        persist(NikeRecord(record: best, evidence: evidence))
                    }
                    .disabled(seconds == nil || evidence == nil || loadingPhoto)
                }
            }
            .onAppear {
                guard let record else { return }
                date = record.record.date
                evidence = record.evidence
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
