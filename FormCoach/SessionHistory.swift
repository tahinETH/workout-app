import Foundation
import Observation

struct SavedSession: Codable, Identifiable {
    let id: UUID
    let date: Date
    let exerciseID: String
    let exerciseTitle: String
    let source: String
    let reps: [RepResult]
    var review: GeminiCoach.Review?
}

@Observable @MainActor
final class SessionHistory {
    static let shared = SessionHistory()
    private(set) var sessions: [SavedSession] = []
    private(set) var errorMessage: String?
    @ObservationIgnored private let fileURL: URL
    @ObservationIgnored private var loadFailed = false

    init(fileURL: URL = URL.applicationSupportDirectory
        .appendingPathComponent("FormCoach", isDirectory: true)
        .appendingPathComponent("sessions.json")) {
        self.fileURL = fileURL
        do {
            if FileManager.default.fileExists(atPath: fileURL.path) {
                sessions = try JSONDecoder().decode([SavedSession].self, from: Data(contentsOf: fileURL))
                    .sorted { $0.date > $1.date }
            }
        } catch {
            loadFailed = true
            errorMessage = "Cannot read saved sets. \(error.localizedDescription)"
        }
    }

    @discardableResult
    func save(_ session: SavedSession) -> Bool {
        guard !session.reps.isEmpty else { return true }
        var updated = sessions.filter { $0.id != session.id }
        updated.append(session)
        updated.sort { $0.date > $1.date }
        return write(updated)
    }

    @discardableResult
    func delete(ids: Set<UUID>) -> [SavedSession] {
        let removed = sessions.filter { ids.contains($0.id) }
        return write(sessions.filter { !ids.contains($0.id) }) ? removed : []
    }

    @discardableResult
    func restore(_ removed: [SavedSession]) -> Bool {
        let existing = Set(sessions.map(\.id))
        let updated = sessions + removed.filter { !existing.contains($0.id) }
        return write(updated.sorted { $0.date > $1.date })
    }

    private func write(_ updated: [SavedSession]) -> Bool {
        guard !loadFailed else { return false }
        do {
            try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            let data = try JSONEncoder().encode(updated)
            try data.write(to: fileURL, options: .atomic)
            sessions = updated
            errorMessage = nil
            return true
        } catch {
            errorMessage = "Cannot save sets. \(error.localizedDescription)"
            return false
        }
    }
}

struct SetStatistics {
    let reps: [RepResult]
    var flagged: Int { reps.filter { !$0.faults.isEmpty }.count }
    var unchecked: Int { reps.filter { $0.checks.isEmpty }.count }
    var passed: Int { reps.count - flagged - unchecked }
    var averageToPeak: Double { reps.isEmpty ? 0 : reps.map(\.descent).reduce(0, +) / Double(reps.count) }
    var averageReturn: Double { reps.isEmpty ? 0 : reps.map(\.ascent).reduce(0, +) / Double(reps.count) }
    var issues: [(name: String, count: Int, cue: String?)] {
        let grouped = Dictionary(grouping: reps.flatMap(\.faults), by: \.name)
        return grouped.map { (name: $0.key, count: $0.value.count, cue: $0.value.first?.cue) }
            .sorted { $0.count == $1.count ? $0.name < $1.name : $0.count > $1.count }
    }
}
