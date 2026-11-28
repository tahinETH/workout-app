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

    func delete(ids: Set<UUID>) {
        _ = write(sessions.filter { !ids.contains($0.id) })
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
