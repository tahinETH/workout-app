import SwiftUI

struct HistoryView: View {
    private var history: SessionHistory { .shared }

    var body: some View {
        List {
            if let error = history.errorMessage { Text(error).foregroundStyle(.red) }
            if history.sessions.isEmpty {
                ContentUnavailableView("No saved sets", systemImage: "clock", description: Text("Complete a set to save its results here."))
            }
            ForEach(history.sessions) { session in
                NavigationLink {
                    List {
                        Section {
                            LabeledContent("Date", value: session.date.formatted(date: .abbreviated, time: .shortened))
                            LabeledContent("Source", value: session.source)
                        }
                        if let review = session.review {
                            Section("Coach · Gemini") { ReviewDetails(review: review) }
                        }
                        RepSections(reps: session.reps)
                    }
                    .navigationTitle(session.exerciseTitle)
                    .navigationBarTitleDisplayMode(.inline)
                } label: {
                    VStack(alignment: .leading, spacing: 5) {
                        Text(session.exerciseTitle).font(.headline)
                        Text("\(session.reps.count) reps · \(session.source)").font(.subheadline)
                        Text(session.date.formatted(date: .abbreviated, time: .shortened))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            .onDelete { offsets in
                history.delete(ids: Set(offsets.map { history.sessions[$0].id }))
            }
        }
        .navigationTitle("Saved sets")
        .toolbar { if !history.sessions.isEmpty { EditButton() } }
    }
}

struct RepSections: View {
    let reps: [RepResult]

    var body: some View {
        if !reps.isEmpty {
            Section("Set") {
                LabeledContent("Reps", value: "\(reps.count)")
                LabeledContent("Average to peak / return", value: String(format: "%.1fs / %.1fs",
                    reps.map(\.descent).reduce(0, +) / Double(reps.count),
                    reps.map(\.ascent).reduce(0, +) / Double(reps.count)))
                LabeledContent("Reps with no flags", value: "\(reps.filter { $0.faults.isEmpty }.count) of \(reps.count)")
            }
            ForEach(reps) { rep in
                Section("Rep \(rep.number) · \(String(format: "%.1fs to peak / %.1fs return", rep.descent, rep.ascent))") {
                    if rep.checks.isEmpty { Text("No checks available for this camera view.").foregroundStyle(.secondary) }
                    ForEach(rep.checks) { check in
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Image(systemName: check.ok ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                                    .foregroundStyle(check.ok ? .green : .red)
                                Text(check.name)
                                Spacer()
                                Text(check.value).monospacedDigit().foregroundStyle(.secondary)
                            }
                            if !check.ok, let cue = check.cue { Text(cue).font(.footnote).foregroundStyle(.secondary) }
                        }
                    }
                }
            }
        }
    }
}

struct ReviewDetails: View {
    let review: GeminiCoach.Review

    var body: some View {
        Text(review.summary)
        ForEach(Array(review.fixes.enumerated()), id: \.offset) { _, fix in
            VStack(alignment: .leading, spacing: 4) {
                Label(fix.issue, systemImage: "exclamationmark.triangle.fill")
                    .font(.subheadline.weight(.semibold)).foregroundStyle(.orange)
                Text(fix.how).font(.subheadline)
            }
        }
        ForEach(Array(review.wentWell.enumerated()), id: \.offset) { _, item in
            Label(item, systemImage: "checkmark.circle.fill").font(.subheadline).foregroundStyle(.green)
        }
    }
}
