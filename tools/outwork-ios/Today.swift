import SwiftUI

enum OutwrkPalette {
    static let charcoal = Color(red: 18 / 255, green: 21 / 255, blue: 24 / 255)
    static let warmWhite = Color(red: 247 / 255, green: 248 / 255, blue: 243 / 255)
    static let lime = Color(red: 199 / 255, green: 248 / 255, blue: 75 / 255)
    static let ember = Color(red: 255 / 255, green: 154 / 255, blue: 77 / 255)
    static let deepGreen = Color(red: 49 / 255, green: 90 / 255, blue: 20 / 255)

    static func accent(_ scheme: ColorScheme) -> Color { scheme == .dark ? lime : deepGreen }
    static func background(_ scheme: ColorScheme) -> Color { scheme == .dark ? charcoal : warmWhite }
}

struct OutwrkTint: ViewModifier {
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        content.tint(OutwrkPalette.accent(scheme))
    }
}

enum RecordsScope: String, CaseIterable, Identifiable {
    case personal = "Personal", group = "Group", everyone = "Everyone"
    var id: Self { self }

    var description: String {
        switch self {
        case .personal: "Shows your records from Apple Health and entries you’ve added."
        case .group: "Shows records shared by members of your selected group."
        case .everyone: "Shows records from anyone on Outwrk who shared them with everyone."
        }
    }
}

struct RecordScopePicker: View {
    @Binding var selection: RecordsScope

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Picker("Record scope", selection: $selection) {
                ForEach(RecordsScope.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            Text(selection.description)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .listRowBackground(Color.clear)
    }
}

struct TodayView<Matchup: View>: View {
    let weeklyCalories: Double?
    let syncedAt: Date?
    let publishedAt: Date?
    let healthStatus: String?
    let syncing: Bool
    let token: String?
    let memberships: [OutwrkMembership]
    let selectGroup: (OutwrkMembership) -> Void
    let manageGroups: () -> Void
    let onSync: () async -> Void
    let shareRecords: (Bool) async -> String?
    @AppStorage(BoardRecordSharing.groupKey) private var autoGroup = false
    @AppStorage(BoardRecordSharing.appWideKey) private var autoEveryone = false
    @State private var confirmSharing = false
    @State private var shareEveryone = false
    @State private var sharing = false
    @State private var shareMessage: String?
    @State private var sharedGroup = false
    @State private var sharedEveryone = false

    private var needsGroup: Bool { !autoGroup && !sharedGroup }
    private var needsEveryone: Bool { token == memberships.first?.token && !autoEveryone && !sharedEveryone }
    let openGroup: () -> Void
    let readGoal: (PersonalGoal) async throws -> Double?
    let openGoals: () -> Void
    @ViewBuilder let matchup: () -> Matchup

    @Environment(\.colorScheme) private var scheme
    @State private var activeGoal: PersonalGoal?
    @State private var goalValue: Double?
    @State private var standing: Standing?
    @State private var groupName: String?
    @State private var groupUnavailable = false
    @State private var justImported = false

    private struct Standing: Decodable {
        let rank: Int
        let mine: Int
        let value: Double
    }

    private struct GroupSummary: Decodable {
        let group: String
        let rows: [Standing]
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    weeklyCard
                    if token != nil && (needsGroup || needsEveryone) {
                        sharingCard
                    } else if let shareMessage {
                        Label(shareMessage, systemImage: "checkmark.circle.fill")
                            .foregroundStyle(OutwrkPalette.accent(scheme))
                    }
                    if justImported {
                        Label("Workouts imported from Apple Health", systemImage: "checkmark.circle.fill")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(OutwrkPalette.accent(scheme))
                    }
                    if syncedAt == nil {
                        Text("You can start a goal or join a group at any time.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                    Button(action: openGoals) {
                        card("Personal Goals", symbol: "scope") {
                            if let goal = activeGoal {
                                Text(goal.title).font(.headline)
                                Text(goal.activeProgressLabel(goalValue)).font(.subheadline).foregroundStyle(.secondary)
                                if let goalValue, !goal.kind.isTimedRun {
                                    ProgressView(value: min(1, max(0, goalValue / goal.target)))
                                }
                            } else {
                                Text("Set a personal goal").font(.headline)
                                Text("Pick a target and track your progress.").font(.subheadline).foregroundStyle(.secondary)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                    Button(action: openGroup) {
                        card(groupName ?? "Group Standings", symbol: "person.2.fill") {
                            if let standing {
                                Text("#\(standing.rank) this week").font(.headline)
                                Text(standing.value.formatted(.number.precision(.fractionLength(0))) + " workout kcal")
                                    .font(.subheadline).foregroundStyle(.secondary)
                            } else {
                                Text(token == nil ? "Join your group" : "See your standings").font(.headline)
                                if groupUnavailable {
                                    Text("Couldn’t load the group summary.").font(.subheadline).foregroundStyle(.secondary)
                                } else if token != nil {
                                    Text("Share a result to get ranked.").font(.subheadline).foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                    .buttonStyle(.plain)
                    NavigationLink(destination: matchup) {
                        HStack(spacing: 14) {
                            Image("DieselArtwork")
                                .resizable().scaledToFit().frame(width: 56, height: 56)
                                .clipShape(.rect(cornerRadius: 12)).accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Me vs Diesel").font(.headline)
                                Text("This week’s matchup").font(.subheadline).foregroundStyle(OutwrkPalette.warmWhite.opacity(0.75))
                            }
                            Spacer(minLength: 8)
                            Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).accessibilityHidden(true)
                        }
                        .padding(16)
                        .foregroundStyle(OutwrkPalette.warmWhite)
                        .background(OutwrkPalette.charcoal, in: .rect(cornerRadius: 18))
                    }
                    .buttonStyle(.plain)
                }
                .padding()
                .frame(maxWidth: 620)
                .frame(maxWidth: .infinity)
            }
            .background(OutwrkPalette.background(scheme))
            .navigationTitle("Today")
            .onChange(of: syncedAt) {
                if !sharing {
                    sharedGroup = false
                    sharedEveryone = false
                    shareMessage = nil
                }
            }
            .onChange(of: token) {
                sharedGroup = false
                sharedEveryone = false
                shareMessage = nil
                confirmSharing = false
            }
            .confirmationDialog(shareEveryone ? "Share with everyone on Outwrk?" : "Share with \(groupName ?? "your group")?",
                                isPresented: $confirmSharing, titleVisibility: .visible) {
                Button("Share All Results") {
                    let global = shareEveryone
                    let membership = token
                    sharing = true
                    Task {
                        let result = await shareRecords(global)
                        sharing = false
                        guard token == membership else { return }
                        shareMessage = result
                        if result == nil {
                            if global { sharedEveryone = true } else { sharedGroup = true }
                            shareMessage = global ? "Shared with Everyone." : "Shared with " + (groupName ?? "your group") + "."
                        }
                    }
                }
            } message: {
                Text("This shares your name and eligible records once, including weight loss if enabled. Your automatic sharing settings stay the same.")
            }
            .onChange(of: weeklyCalories) { before, after in
                if before == nil, after != nil { justImported = true }
            }
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    GroupSwitcher(memberships: memberships, activeToken: token, select: selectGroup, manage: manageGroups)
                        .disabled(syncing)
                }
            }
            .task(id: RefreshKey(token: token, date: syncedAt, publication: publishedAt)) { await refresh() }
            .refreshable {
                await onSync()
                await refresh()
            }
        }
    }

    private var weeklyCard: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text("OUTWRK").font(.system(.caption, design: .monospaced, weight: .heavy))
                .tracking(3).foregroundStyle(OutwrkPalette.lime)
                .accessibilityHidden(true)
            Text("Active workout calories this week").font(.headline)
            if let weeklyCalories {
                Text(weeklyCalories.formatted(.number.precision(.fractionLength(0))) + " kcal")
                    .font(.system(.largeTitle, design: .rounded, weight: .heavy)).monospacedDigit()
            } else {
                Text(syncing ? "Syncing Apple Health…" : syncedAt == nil ? "Your weekly progress" : "No workout calories logged")
                    .font(.title2.weight(.bold))
            }
            if let syncedAt {
                Text("Apple Health synced " + syncedAt.formatted(date: .omitted, time: .shortened))
                    .font(.caption).foregroundStyle(OutwrkPalette.warmWhite.opacity(0.75))
            }
            if let healthStatus, healthStatus != "Health data synced." {
                Text(healthStatus).font(.caption).foregroundStyle(OutwrkPalette.warmWhite.opacity(0.75))
            }
            Button {
                Task { await onSync() }
            } label: {
                Label(syncing ? "Syncing…" : syncedAt == nil ? "Connect Apple Health" : "Sync Apple Health",
                      systemImage: "arrow.clockwise")
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 12).padding(.vertical, 9)
                    .foregroundStyle(OutwrkPalette.charcoal)
                    .background(OutwrkPalette.lime, in: .capsule)
            }
            .buttonStyle(.plain)
            .disabled(syncing)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(20)
        .foregroundStyle(OutwrkPalette.warmWhite)
        .background(OutwrkPalette.charcoal, in: .rect(cornerRadius: 22))
    }

    private func card<Content: View>(_ title: String, symbol: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack {
                Label(title, systemImage: symbol)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(OutwrkPalette.accent(scheme))
                Spacer(minLength: 8)
                Image(systemName: "chevron.right").font(.footnote.weight(.semibold))
                    .foregroundStyle(.secondary).accessibilityHidden(true)
            }
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: .rect(cornerRadius: 18))
    }

    private struct RefreshKey: Hashable {
        let token: String?
        let date: Date?
        let publication: Date?
    }

    private var sharingCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("See where you rank").font(.headline)
            Text(needsGroup && needsEveryone ? "Share your records with your group or compete with everyone on Outwrk."
                 : needsGroup ? "Share your records with your group." : "Compare your records with everyone on Outwrk.")
                .font(.subheadline).foregroundStyle(.secondary)
            HStack {
                if needsGroup {
                    Button("Share with Group") { shareEveryone = false; confirmSharing = true }
                        .buttonStyle(.borderedProminent)
                }
                if needsEveryone {
                    Button("Share with Everyone") { shareEveryone = true; confirmSharing = true }
                        .buttonStyle(.bordered)
                }
            }
            .font(.subheadline.weight(.semibold))
            .disabled(sharing || syncing)
            if sharing { ProgressView("Sharing records…") }
            if let shareMessage { Text(shareMessage).font(.footnote) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(OutwrkPalette.accent(scheme).opacity(0.12), in: .rect(cornerRadius: 18))
    }

    private func refresh() async {
        let now = Date()
        let goals = (try? RecordStorage.load([PersonalGoal].self, from: PersonalGoal.filename)) ?? []
        let candidate = goals.filter { $0.start <= now && now < $0.endExclusive }.min { $0.end < $1.end }
        let value: Double?
        if let candidate { value = try? await readGoal(candidate) } else { value = nil }
        guard !Task.isCancelled else { return }
        activeGoal = candidate
        goalValue = value
        guard let token else {
            groupName = nil
            standing = nil
            groupUnavailable = false
            return
        }
        do {
            let data = try await sendGroupRequest("board", token: token,
                                                  query: [URLQueryItem(name: "metric", value: "week-calories")])
            let summary = try JSONDecoder().decode(GroupSummary.self, from: data)
            guard !Task.isCancelled else { return }
            groupName = summary.group
            standing = summary.rows.first { $0.mine == 1 }
            groupUnavailable = false
        } catch {
            if !Task.isCancelled { groupUnavailable = true }
        }
    }
}

struct GroupSwitcher: View {
    let memberships: [OutwrkMembership]
    let activeToken: String?
    let select: (OutwrkMembership) -> Void
    let manage: () -> Void

    var body: some View {
        Menu {
            ForEach(memberships) { group in
                Button {
                    select(group)
                } label: {
                    if group.token == activeToken {
                        Label(group.group, systemImage: "checkmark")
                    } else {
                        Text(group.group)
                    }
                }
            }
            Button("Manage Groups", systemImage: "person.2") { manage() }
        } label: {
            Label(memberships.first { $0.token == activeToken }?.group ?? "Groups", systemImage: "person.2.fill")
        }
        .accessibilityHint("Switch the group shown in Today, Records, and Challenges")
    }
}

struct OutwrkGroupsView: View {
    let activeToken: String?
    let onChange: (String?) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var memberships = (try? BoardCredential.memberships()) ?? []
    @State private var name = ""
    @State private var code = ""
    @State private var working = false
    @State private var error: String?
    @State private var leaving: OutwrkMembership?
    @State private var creating = false
    @State private var groupName = ""
    @State private var groupDescription = ""
    @State private var creatorName = ""
    @State private var createdGroup: OutwrkMembership?

    private var canCreate: Bool {
        let group = groupName.trimmingCharacters(in: .whitespacesAndNewlines)
        let name = creatorName.trimmingCharacters(in: .whitespacesAndNewlines)
        return !group.isEmpty && group.utf16.count <= 50 && !name.isEmpty && name.utf16.count <= 32 &&
            groupDescription.trimmingCharacters(in: .whitespacesAndNewlines).utf16.count <= 240
    }

    var body: some View {
        NavigationStack {
            List {
                if !memberships.isEmpty {
                    Section("My Groups") {
                        ForEach(memberships) { group in
                            HStack {
                                Button {
                                    do {
                                        try BoardCredential.select(group.token)
                                        onChange(group.token)
                                    } catch { self.error = error.localizedDescription }
                                } label: {
                                    HStack(alignment: .firstTextBaseline) {
                                        VStack(alignment: .leading, spacing: 4) {
                                            Text(group.group)
                                            if let description = group.description, !description.isEmpty {
                                                Text(description).font(.subheadline).foregroundStyle(.secondary)
                                            }
                                        }
                                        Spacer()
                                        if group.token == activeToken {
                                            Label("Active", systemImage: "checkmark.circle.fill")
                                                .font(.caption).foregroundStyle(.secondary)
                                        }
                                    }
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                Menu("Options for " + group.group, systemImage: "ellipsis.circle") {
                                    Button("Leave " + group.group, role: .destructive) { leaving = group }
                                }
                                .labelsHidden()
                            }
                        }
                    }
                }
                if let createdGroup, let invite = createdGroup.inviteCode {
                    Section("Invite to " + createdGroup.group) {
                        LabeledContent("Invite Code", value: invite)
                            .font(.footnote.monospaced()).textSelection(.enabled)
                        ShareLink("Share Invite", item: "Join \(createdGroup.group) in Outwrk. Enter \(invite) in Me → Groups.")
                    }
                }
                Section {
                    DisclosureGroup("Create a Group", isExpanded: $creating) {
                        TextField("Group name", text: $groupName)
                        TextField("Description (optional)", text: $groupDescription, axis: .vertical)
                            .lineLimit(2...4)
                        TextField("Your display name", text: $creatorName).textContentType(.nickname)
                        Button("Create Group") { Task { await createGroup() } }
                            .disabled(!canCreate)
                    }
                }
                Section("Join a Group") {
                    TextField("Display name in this group", text: $name)
                        .textContentType(.nickname)
                        .autocorrectionDisabled()
                    SecureField("Invite code", text: $code)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Button("Join With Invite Code") { Task { await join() } }
                        .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
                                  code.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                if working { ProgressView() }
                if let error { Text(error).foregroundStyle(.secondary) }
            }
            .disabled(working)
            .navigationTitle("Groups")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }.disabled(working)
                }
            }
            .interactiveDismissDisabled(working)
            .confirmationDialog(leaving.map { "Leave " + $0.group + "?" } ?? "Leave Group?",
                                isPresented: Binding(get: { leaving != nil }, set: { if !$0 { leaving = nil } }),
                                titleVisibility: .visible, presenting: leaving) { group in
                Button("Leave " + group.group, role: .destructive) {
                    Task { await leave(group) }
                }
            } message: { group in
                Text("Your membership and shared results for \\(group.group) will be removed.")
            }
        }
    }

    private func join() async {
        guard !working else { return }
        working = true
        defer { working = false }
        do {
            let membership = try await BoardCredential.join(name: name, code: code)
            name = ""
            code = ""
            error = nil
            refresh(membership.token)
        } catch { self.error = error.localizedDescription }
    }

    private func createGroup() async {
        guard !working, canCreate else { return }
        working = true
        defer { working = false }
        do {
            let group = try await BoardCredential.createGroup(group: groupName, description: groupDescription, name: creatorName)
            createdGroup = group
            groupName = ""
            groupDescription = ""
            creating = false
            error = nil
            refresh(group.token)
        } catch { self.error = error.localizedDescription }
    }

    private func leave(_ group: OutwrkMembership) async {
        guard !working else { return }
        working = true
        defer { working = false }
        do {
            let token = try await BoardCredential.leave(token: group.token)
            if createdGroup?.id == group.id { createdGroup = nil }
            error = nil
            refresh(token)
        } catch { self.error = error.localizedDescription }
    }

    private func refresh(_ token: String?) {
        memberships = (try? BoardCredential.memberships()) ?? []
        onChange(token)
    }
}
