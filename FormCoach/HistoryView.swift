import SwiftUI

private func repCountText(_ count: Int) -> String { "\(count) \(count == 1 ? "rep" : "reps")" }

struct HistoryView: View {
    var repeatExercise: ((Exercise) -> Void)?
    @State private var search = ""
    @State private var removed: [SavedSession] = []
    private var history: SessionHistory { .shared }
    private var matches: [SavedSession] {
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
        return history.sessions.filter { query.isEmpty || $0.exerciseTitle.localizedCaseInsensitiveContains(query) }
    }
    private var days: [Date] { Array(Set(matches.map { Calendar.current.startOfDay(for: $0.date) })).sorted(by: >) }

    var body: some View {
        List {
            if let error = history.errorMessage { Text(error).foregroundStyle(.orange) }
            ForEach(days, id: \.self) { day in
                let sets = matches.filter { Calendar.current.isDate($0.date, inSameDayAs: day) }
                Section(dayTitle(day)) {
                    ForEach(sets) { session in
                        NavigationLink {
                            SavedSessionView(session: session, repeatExercise: repeatExercise)
                        } label: { SavedSessionRow(session: session) }
                    }
                    .onDelete { offsets in
                        removed = history.delete(ids: Set(offsets.map { sets[$0].id }))
                    }
                }
            }
        }
        .overlay {
            if history.sessions.isEmpty, history.errorMessage == nil {
                ContentUnavailableView("No saved sets", systemImage: "clock", description: Text("Complete a set to save its results here."))
            } else if matches.isEmpty, history.errorMessage == nil {
                ContentUnavailableView.search(text: search)
            }
        }
        .navigationTitle("Saved sets")
        .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always), prompt: "Find a saved exercise")
        .toolbar { if !history.sessions.isEmpty { EditButton() } }
        .safeAreaInset(edge: .bottom) {
            if !removed.isEmpty {
                HStack {
                    Text(removed.count == 1 ? "Set deleted" : "\(removed.count) sets deleted")
                    Spacer()
                    Button("Undo") { if history.restore(removed) { removed = [] } }
                        .fontWeight(.semibold)
                }
                .padding().background(.bar)
            }
        }
    }

    private func dayTitle(_ date: Date) -> String {
        if Calendar.current.isDateInToday(date) { return "Today" }
        if Calendar.current.isDateInYesterday(date) { return "Yesterday" }
        return date.formatted(date: .abbreviated, time: .omitted)
    }
}

struct SavedSessionRow: View {
    let session: SavedSession

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(session.exerciseTitle).font(.headline)
            let statistics = SetStatistics(reps: session.reps)
            Text("\(repCountText(session.reps.count)) · \(statistics.flagged) flagged")
                .font(.subheadline)
            Text("\(session.date.formatted(date: .abbreviated, time: .shortened)) · \(session.source)")
                .font(.caption).foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
    }
}

struct SavedSessionView: View {
    let session: SavedSession
    var repeatExercise: ((Exercise) -> Void)?

    var body: some View {
        List {
            RepSections(reps: session.reps)
            if let review = session.review {
                Section("Coach · Gemini") { ReviewDetails(review: review) }
            }
            Section("Session") {
                LabeledContent("Date", value: session.date.formatted(date: .abbreviated, time: .shortened))
                LabeledContent("Source", value: session.source)
                if let repeatExercise, let exercise = Exercise.all.first(where: { $0.id == session.exerciseID }) {
                    Button { repeatExercise(exercise) } label: {
                        Label("Start another set", systemImage: "camera.fill")
                    }
                }
            }
        }
        .navigationTitle(session.exerciseTitle)
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct RepSections: View {
    let reps: [RepResult]
    @State private var expanded: Set<Int> = []
    private var statistics: SetStatistics { SetStatistics(reps: reps) }

    var body: some View {
        if !reps.isEmpty {
            Section {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("\(reps.count)").font(.system(.largeTitle, design: .rounded).bold()).monospacedDigit()
                    Text(reps.count == 1 ? "rep" : "reps").foregroundStyle(.secondary)
                    Spacer()
                }
                LabeledContent("Flagged reps", value: "\(statistics.flagged)")
                LabeledContent("Checks passed", value: repCountText(statistics.passed))
                if statistics.unchecked > 0 { LabeledContent("Not assessed", value: repCountText(statistics.unchecked)) }
                LabeledContent("Average to peak", value: String(format: "%.1f s", statistics.averageToPeak))
                LabeledContent("Average return", value: String(format: "%.1f s", statistics.averageReturn))
            }
            if !statistics.issues.isEmpty {
                Section("Flags to review") {
                    ForEach(statistics.issues.prefix(3), id: \.name) { issue in
                        VStack(alignment: .leading, spacing: 8) {
                            Label("\(issue.name) · \(repCountText(issue.count))", systemImage: "exclamationmark.circle")
                                .font(.subheadline.weight(.semibold)).foregroundStyle(.orange)
                            if let cue = issue.cue { Text(cue).font(.subheadline) }
                        }
                        .padding(.vertical, 4)
                    }
                }
            }
            Section("Rep details") {
                ForEach(reps) { rep in
                    DisclosureGroup(isExpanded: Binding(get: { expanded.contains(rep.number) }, set: {
                        if $0 { expanded.insert(rep.number) } else { expanded.remove(rep.number) }
                    })) {
                        LabeledContent("To peak", value: String(format: "%.1f s", rep.descent))
                        LabeledContent("Return", value: String(format: "%.1f s", rep.ascent))
                        LabeledContent("Camera", value: rep.view.rawValue)
                        if rep.checks.isEmpty { Text("No checks available for this camera view.").foregroundStyle(.secondary) }
                        ForEach(rep.checks) { check in
                            VStack(alignment: .leading, spacing: 8) {
                                Label(check.name, systemImage: check.ok ? "checkmark.circle" : "exclamationmark.circle")
                                    .foregroundStyle(check.ok ? AppTheme.accent : Color.orange)
                                Text(check.value).textSelection(.enabled).font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
                                if !check.ok, let cue = check.cue { Text(cue).font(.footnote) }
                            }
                            .padding(.vertical, 4)
                        }
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Rep \(rep.number)").fontWeight(.medium)
                            Text(rep.checks.isEmpty ? "Not assessed" : (rep.faults.isEmpty ? "Checks passed" : "\(rep.faults.count) \(rep.faults.count == 1 ? "flag" : "flags")"))
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .accessibilityIdentifier("rep.\(rep.number)")
                }
            }
        }
    }
}

struct ReviewDetails: View {
    let review: GeminiCoach.Review

    var body: some View {
        Text(review.summary).textSelection(.enabled)
        ForEach(Array(review.fixes.enumerated()), id: \.offset) { _, fix in
            VStack(alignment: .leading, spacing: 4) {
                Label(fix.issue, systemImage: "exclamationmark.triangle.fill")
                    .font(.subheadline.weight(.semibold)).foregroundStyle(.orange)
                Text(fix.how).font(.subheadline).textSelection(.enabled)
            }
        }
        ForEach(Array(review.wentWell.enumerated()), id: \.offset) { _, item in
            Label(item, systemImage: "checkmark.circle.fill").font(.subheadline).foregroundStyle(AppTheme.accent)
        }
    }
}
