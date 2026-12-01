import SwiftUI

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

struct RunningRecord {
    let seconds: Double
    let date: Date
    let method: String
}

struct RunningRecordsView: View {
    let load: () async throws -> [RecordDistance: RunningRecord]
    @State private var records: [RecordDistance: RunningRecord] = [:]
    @State private var loading = false
    @State private var checked = false
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            List {
                Section("Your personal bests") {
                    ForEach(RecordDistance.allCases) { distance in
                        if let record = records[distance] {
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
                Section {
                    Button("Check Apple Health") { Task { await refresh() } }
                        .disabled(loading)
                    if loading { ProgressView("Checking running workouts") }
                    if let errorMessage { Text(errorMessage) }
                    Text("Results use elapsed time and stay on this iPhone.")
                }
            }
            .navigationTitle("All-Time Records")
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
