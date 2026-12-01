import Security
import SwiftUI

private enum BoardMetric: Hashable, Identifiable {
    case run(RecordCategory)
    case calorie(CaloriePeriod)
    case week
    case month

    static let records = RecordCategory.allCases.map(Self.run) + CaloriePeriod.allCases.map(Self.calorie)
    var id: Self { self }

    var key: String {
        switch self {
        case .run(let category): category.rawValue
        case .calorie(let period): period.rawValue
        case .week: "week-calories"
        case .month: "month-calories"
        }
    }

    func display(_ value: Double) -> String {
        switch self {
        case .run(let category):
            category.display(RunningRecord(seconds: value, date: .distantPast, method: "", meters: value))
        default:
            value.formatted(.number.precision(.fractionLength(0))) + " kcal"
        }
    }
}

struct OutworkGroupBoard: View {
    let running: () async throws -> [RecordCategory: RunningRecord]
    let calories: () async throws -> [CaloriePeriod: CalorieRecord]
    let periodCalories: (Date, Date) async throws -> (total: Double, missing: Int, count: Int)

    @State private var metric: BoardMetric = .week
    @State private var token: String?
    @State private var code = ""
    @State private var name = ""
    @State private var board: GroupBoard?
    @State private var loading = false
    @State private var submitting = false
    @State private var confirmShare = false
    @State private var confirmLeave = false
    @State private var message: String?
    @State private var requestID = UUID()

    var body: some View {
        NavigationStack {
            List {
                if token == nil {
                    Section("Join a private group") {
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
                        Picker("Standings", selection: $metric) {
                            Text("This Week").tag(BoardMetric.week)
                            Text("This Month").tag(BoardMetric.month)
                            Section("All-Time Records") {
                                ForEach(BoardMetric.records) { item in Text(item.key).tag(item) }
                            }
                        }
                        .disabled(submitting)
                        Button("Share my result") { confirmShare = true }
                            .disabled(submitting)
                    }
                    Section(board?.group ?? "Top 20") {
                        if loading { ProgressView("Loading standings") }
                        if let board {
                            if board.period != "all" { Text("Period starts \(board.period) · Pacific time") }
                            if board.rows.isEmpty { Text("No scores shared yet.") }
                            ForEach(board.rows) { row in
                                if row.rank > 20 { Text("Your rank").font(.caption).foregroundStyle(.secondary) }
                                LabeledContent("#\(row.rank) \(row.mine == 1 ? "You" : row.name)") {
                                    VStack(alignment: .trailing) {
                                        Text(metric.display(row.value)).monospacedDigit()
                                        Text(row.sourceLabel + " · " + row.achieved)
                                            .font(.caption).foregroundStyle(.secondary)
                                        Text("Updated " + row.updated.prefix(10))
                                            .font(.caption).foregroundStyle(.secondary)
                                    }
                                }
                            }
                        }
                    }
                    Button("Leave group", role: .destructive) { confirmLeave = true }
                        .disabled(submitting)
                }
                if let message { Text(message) }
            }
            .navigationTitle("Leaderboard")
            .refreshable { await refresh() }
            .task {
                token = try? BoardCredential.load()
                if token != nil { await refresh() }
            }
            .onChange(of: metric) { _, _ in
                board = nil
                Task { await refresh() }
            }
            .confirmationDialog("Share this result with your group?", isPresented: $confirmShare, titleVisibility: .visible) {
                Button("Share result") { Task { await share() } }
            } message: {
                Text("Group members can see your display name, result, date, and source.")
            }
            .confirmationDialog("Remove your membership and shared scores?", isPresented: $confirmLeave, titleVisibility: .visible) {
                Button("Leave group", role: .destructive) { Task { await leave() } }
            }
        }
    }

    @MainActor
    private func join() async {
        submitting = true
        defer { submitting = false }
        message = nil
        do {
            let payload = JoinGroup(name: name.trimmingCharacters(in: .whitespacesAndNewlines),
                                    code: code.trimmingCharacters(in: .whitespacesAndNewlines))
            let data = try await send("join", method: "POST", body: JSONEncoder().encode(payload))
            let joined = try JSONDecoder().decode(JoinedGroup.self, from: data)
            try BoardCredential.save(joined.token)
            token = joined.token
            code = ""
            await refresh()
        } catch { message = error.localizedDescription }
    }

    @MainActor
    private func refresh() async {
        guard token != nil else { return }
        let requested = metric
        let id = UUID()
        requestID = id
        loading = true
        message = nil
        defer { if requestID == id { loading = false } }
        do {
            let data = try await send("board", query: [URLQueryItem(name: "metric", value: requested.key)])
            guard requestID == id, requested == metric else { return }
            board = try JSONDecoder().decode(GroupBoard.self, from: data)
        } catch {
            if requestID == id { message = error.localizedDescription }
        }
    }

    @MainActor
    private func share() async {
        guard !submitting else { return }
        let selected = metric
        submitting = true
        defer { submitting = false }
        message = nil
        do {
            let score = try await score(for: selected)
            _ = try await send("scores", method: "PUT", body: JSONEncoder().encode(ScorePayload(scores: [score])))
            await refresh()
        } catch { message = error.localizedDescription }
    }

    @MainActor
    private func leave() async {
        submitting = true
        defer { submitting = false }
        do {
            _ = try await send("membership", method: "DELETE")
            try BoardCredential.remove()
            token = nil
            requestID = UUID()
            board = nil
            loading = false
            message = nil
        } catch { message = error.localizedDescription }
    }

    @MainActor
    private func score(for metric: BoardMetric) async throws -> BoardScore {
        switch metric {
        case .run(let category):
            let nike = try NikeRecord.load()[category.title]?.record
            let health: RunningRecord?
            do { health = try await running()[category] }
            catch {
                if nike == nil { throw error }
                health = nil
            }
            let candidates = [(nike, "screenshot"), (health, health?.method.hasPrefix("GPS") == true ? "gps" :
                (health?.method.hasPrefix("Full time") == true ? "whole-run" : "health"))]
            guard let result = candidates.compactMap({ item in item.0.map { ($0, item.1) } })
                .min(by: { category.ranksBefore($0.0, $1.0) }) else { throw BoardError.message("No qualifying result yet.") }
            return BoardScore(metric: metric.key, value: category == .farthest ? result.0.meters ?? 0 : result.0.seconds,
                              achieved: boardDate(result.0.date), source: result.1)
        case .calorie(let period):
            guard let record = try await calories()[period] else { throw BoardError.message("No calorie result yet.") }
            return BoardScore(metric: metric.key, value: record.calories, achieved: boardDate(record.start), source: "health")
        case .week, .month:
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = TimeZone(identifier: "America/Los_Angeles")!
            calendar.firstWeekday = 2
            let now = Date()
            guard let interval = calendar.dateInterval(of: metric == .week ? .weekOfYear : .month, for: now) else {
                throw BoardError.message("Couldn’t determine the current period.")
            }
            let score = try await periodCalories(interval.start, now)
            guard score.total > 0 else { throw BoardError.message("No active workout calories this period.") }
            return BoardScore(metric: metric.key, value: score.total, achieved: boardDate(interval.start), source: "health")
        }
    }

    private func boardDate(_ date: Date) -> String {
        let format = DateFormatter()
        format.locale = Locale(identifier: "en_US_POSIX")
        format.calendar = Calendar(identifier: .gregorian)
        format.timeZone = TimeZone(identifier: "America/Los_Angeles")
        format.dateFormat = "yyyy-MM-dd"
        return format.string(from: date)
    }

    private func send(_ path: String, method: String = "GET", query: [URLQueryItem] = [], body: Data? = nil) async throws -> Data {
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
}

private struct JoinGroup: Encodable { let name: String; let code: String }
private struct JoinedGroup: Decodable { let token: String }
private struct BoardFailure: Decodable { let error: String }
private struct ScorePayload: Encodable { let scores: [BoardScore] }
private struct BoardScore: Encodable {
    let metric: String
    let value: Double
    let achieved: String
    let source: String
}
private struct GroupBoard: Decodable {
    let group: String
    let period: String
    let rows: [BoardRow]
}
private struct BoardRow: Decodable, Identifiable {
    let rank: Int
    let name: String
    let value: Double
    let achieved: String
    let source: String
    let updated: String
    let mine: Int

    var id: Int { rank }
    var sourceLabel: String {
        switch source {
        case "gps": "GPS estimate"
        case "screenshot": "Screenshot on device"
        case "whole-run": "Whole-run time"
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

private enum BoardCredential {
    private static let key: [String: Any] = [
        kSecClass as String: kSecClassGenericPassword,
        kSecAttrService as String: "com.cloudrouzan.outwork.leaderboard",
        kSecAttrAccount as String: "membership",
    ]

    static func load() throws -> String? {
        var result: CFTypeRef?
        let status = SecItemCopyMatching(key.merging([kSecReturnData as String: true]) { _, new in new } as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let bytes = result as? Data else { throw BoardError.message("Couldn’t read your group membership.") }
        return String(data: bytes, encoding: .utf8)
    }

    static func save(_ token: String) throws {
        let values = [kSecValueData as String: Data(token.utf8)]
        let update = SecItemUpdate(key as CFDictionary, values as CFDictionary)
        if update == errSecSuccess { return }
        let entry = key.merging(values) { _, new in new }.merging([
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
        ]) { _, new in new }
        guard update == errSecItemNotFound, SecItemAdd(entry as CFDictionary, nil) == errSecSuccess else {
            throw BoardError.message("Couldn’t save your group membership.")
        }
    }

    static func remove() throws {
        let status = SecItemDelete(key as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw BoardError.message("Couldn’t clear your local membership.")
        }
    }
}
