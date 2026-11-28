import Foundation
import Security

/// Post-set coaching from Gemini: per-rep measurements + a few keyframes in, structured feedback out.
enum GeminiCoach {
    static let model = "gemini-3.8-flash"

    struct Review: Codable {
        struct Fix: Codable { let issue: String; let how: String }
        let summary: String
        let wentWell: [String]
        let fixes: [Fix]
        let spoken: String
    }

    struct Keyframe { let rep: Int; let jpeg: Data }

    enum CoachError: LocalizedError {
        case noKey, http(Int, String), empty, invalidReview, unsupportedModel
        var errorDescription: String? {
            switch self {
            case .noKey: return "Add your Gemini API key in Settings."
            case .http(let code, let msg): return "Gemini error \(code): \(msg)"
            case .empty: return "Gemini returned no feedback."
            case .invalidReview: return "Gemini returned an incomplete review. Try again."
            case .unsupportedModel: return "This model does not support coaching requests."
            }
        }
    }

    static func review(exercise: Exercise, reps: [RepResult], keyframes: [Keyframe], session: URLSession = .shared) async throws -> Review {
        guard let key = Keychain.get(Keychain.geminiKey), !key.isEmpty else { throw CoachError.noKey }

        var parts: [[String: Any]] = [["text": setReport(exercise, reps)]]
        for k in keyframes {
            parts.append(["text": "Keyframe: rep \(k.rep), deepest/peak point of the movement."])
            parts.append(["inlineData": ["mimeType": "image/jpeg", "data": k.jpeg.base64EncodedString()]])
        }

        let body: [String: Any] = [
            "systemInstruction": ["parts": [["text": instructions]]],
            "contents": [["role": "user", "parts": parts]],
            "generationConfig": [
                "thinkingConfig": ["thinkingLevel": "low"],
                "responseFormat": ["text": ["mimeType": "APPLICATION_JSON", "schema": schema]],
            ],
        ]

        var req = URLRequest(url: URL(string: "https://generativelanguage.googleapis.com/v1beta/models/\(model):generateContent")!)
        req.httpMethod = "POST"
        req.timeoutInterval = 90
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue(key, forHTTPHeaderField: "x-goog-api-key")
        req.httpBody = try JSONSerialization.data(withJSONObject: body)

        let data = try await send(req, session: session)
        return try decodeReview(data)
    }

    static func checkConnection(key: String, session: URLSession = .shared) async throws {
        let key = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { throw CoachError.noKey }
        var request = URLRequest(url: URL(string: "https://generativelanguage.googleapis.com/v1beta/models/\(model)")!)
        request.timeoutInterval = 20
        request.setValue(key, forHTTPHeaderField: "x-goog-api-key")
        let data = try await send(request, session: session)
        let json = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        guard (json?["supportedGenerationMethods"] as? [String])?.contains("generateContent") == true else {
            throw CoachError.unsupportedModel
        }
    }

    private static func send(_ request: URLRequest, session: URLSession) async throws -> Data {
        let (data, response) = try await session.data(for: request)
        try Task.checkCancellation()
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 else {
            // Do not show the raw server body. It can contain request data.
            let message: String
            switch status {
            case 400, 401, 403: message = "Check your API key and its access to Gemini."
            case 404: message = "The coaching model is not available for this key."
            case 429: message = "The request limit was reached. Check your quota, then try again."
            case 500...599: message = "Gemini is unavailable. Try again later."
            default: message = "The request failed. Try again."
            }
            throw CoachError.http(status, message)
        }
        return data
    }

    static func decodeReview(_ data: Data) throws -> Review {
        let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        // Join the non-thought text parts of the first candidate.
        let content = ((json?["candidates"] as? [[String: Any]])?.first?["content"] as? [String: Any])
        let text = ((content?["parts"] as? [[String: Any]]) ?? [])
            .filter { ($0["thought"] as? Bool) != true }
            .compactMap { $0["text"] as? String }
            .joined()
        guard let jsonData = text.data(using: .utf8), !text.isEmpty else { throw CoachError.empty }
        guard let result = try? JSONDecoder().decode(Review.self, from: jsonData),
              !result.summary.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !result.spoken.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              result.fixes.count <= 3,
              result.wentWell.count <= 3,
              result.fixes.allSatisfy({ !$0.issue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !$0.how.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) else {
            throw CoachError.invalidReview
        }
        return result
    }

    private static let instructions = """
    You are an experienced strength and bodybuilding coach reviewing one set filmed on a phone.
    You get per-rep measurements from on-device 2D pose tracking plus a few keyframe photos at the deepest/peak point of some reps.
    The measurements come from a single camera. Their accuracy has not been validated. Checks marked "front"/"side" only apply to that camera angle.
    Use the photos to confirm or overrule the numbers, and to spot things keypoints can't see (rounded back, grip, bar position, foot position).
    Base each finding on the supplied evidence. If there are no photos, use only the measured checks. Do not infer spinal shape or grip from joint angles alone. Do not treat absent checks as passed checks.
    Use short sentences and direct instructions in ASD-STE100 style.
    Be specific and practical. Prioritise safety issues, then the issue that showed up on the most reps. No more than 3 fixes.
    If form was good, say so plainly instead of inventing problems. Use "you". No markdown.
    """

    private static let schema: [String: Any] = [
        "type": "object",
        "properties": [
            "summary": ["type": "string", "description": "2–3 sentences on how the set went overall."],
            "wentWell": ["type": "array", "items": ["type": "string"], "description": "1–3 short things done well."],
            "fixes": [
                "type": "array",
                "description": "Up to 3 fixes, most important first. Empty if form was good.",
                "items": [
                    "type": "object",
                    "properties": [
                        "issue": ["type": "string", "description": "What went wrong and on which reps."],
                        "how": ["type": "string", "description": "One concrete cue or drill to fix it."],
                    ],
                    "required": ["issue", "how"],
                ],
            ],
            "spoken": ["type": "string", "description": "One or two short sentences to read aloud through headphones between sets."],
        ],
        "required": ["summary", "wentWell", "fixes", "spoken"],
    ]

    private static func setReport(_ ex: Exercise, _ reps: [RepResult]) -> String {
        var lines = ["Exercise: \(ex.title)", "Reps detected: \(reps.count)", ""]
        for r in reps {
            lines.append("Rep \(r.number) [\(r.view.rawValue)] to peak \(String(format: "%.1f", r.descent))s, return \(String(format: "%.1f", r.ascent))s")
            for c in r.checks {
                lines.append("  \(c.ok ? "OK " : "FAIL") \(c.name): \(c.value)")
            }
        }
        return lines.joined(separator: "\n")
    }
}

// MARK: - Keychain (API key lives only on this phone)

enum Keychain {
    static let geminiKey = "gemini-api-key"

    static func get(_ account: String) -> String? {
        var out: AnyObject?
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrAccount as String: account,
                                kSecReturnData as String: true, kSecMatchLimit as String: kSecMatchLimitOne]
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let d = out as? Data else { return nil }
        return String(data: d, encoding: .utf8)
    }

    struct StorageError: LocalizedError {
        let status: OSStatus
        var errorDescription: String? { "Cannot save the API key (Keychain \(status)). Try again." }
    }

    static func set(_ account: String, _ value: String?) throws {
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrAccount as String: account]
        guard let value, !value.isEmpty else {
            let status = SecItemDelete(query as CFDictionary)
            guard status == errSecSuccess || status == errSecItemNotFound else { throw StorageError(status: status) }
            return
        }
        let attributes: [String: Any] = [kSecValueData as String: Data(value.utf8),
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly]
        let status = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        if status == errSecItemNotFound {
            let addStatus = SecItemAdd(query.merging(attributes) { _, new in new } as CFDictionary, nil)
            guard addStatus == errSecSuccess else { throw StorageError(status: addStatus) }
        } else if status != errSecSuccess { throw StorageError(status: status) }
    }
}
