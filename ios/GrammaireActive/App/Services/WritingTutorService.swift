import Foundation
import Observation
import GrammaireCore

struct WritingCorrection: Identifiable, Decodable, Sendable, Equatable {
    var id: String { "\(original)->\(corrected)" }
    let original: String
    let corrected: String
    let explanationVi: String
}

struct WritingTutorFeedback: Decodable, Sendable, Equatable {
    let score: Int
    let verdict: String
    let correctedTextFr: String
    let praiseVi: String
    let summaryVi: String
    let corrections: [WritingCorrection]

    var clampedScore: Int {
        min(100, max(0, score))
    }

    var gradeStatus: GradeStatus {
        if clampedScore >= 80 { return .correct }
        if clampedScore >= 60 { return .accentWarning }
        return .incorrect
    }
}

@MainActor
@Observable
final class WritingTutorService {
    var isGrading: Bool = false
    var errorMessage: String?

    private let fallbackModels = ["gemini-3.5-flash-lite", "gemini-3.8-flash", "gemini-3.1-flash-lite"]

    func grade(
        unit: GrammarUnit,
        exercise: Exercise,
        payload: FreeWritingPayload,
        learnerText: String,
        apiKey: String
    ) async -> WritingTutorFeedback? {
        let trimmed = learnerText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            errorMessage = "Vui lòng viết câu trả lời tiếng Pháp trước khi chấm bài."
            return nil
        }

        isGrading = true
        errorMessage = nil
        defer { isGrading = false }

        let systemInstruction = """
        You are an encouraging, precise French grammar tutor for Vietnamese learners (CEFR \(unit.cefrLevel)).
        Evaluate the student's free-writing submission for a Grammaire Active exercise:
        - Check grammar accuracy (conjugation, articles, gender/number agreement, prepositions, accents) and task completion against the rubric.
        - Provide a fair `score` from 0 to 100 (`>=80` = "excellent", `60..79` = "good", `<60` = "needs_work").
        - Provide `correctedTextFr`: a clean, natural \(unit.cefrLevel)-level corrected French version preserving the student's ideas.
        - Provide `praiseVi`: 1 concise encouraging sentence in Vietnamese noting what the student did well.
        - Provide `summaryVi`: 1–2 concise sentences in Vietnamese summarizing the overall result and key takeaway.
        - Provide `corrections`: up to 6 concrete error items (`original`, `corrected`, `explanationVi` in Vietnamese). If there are no errors, return an empty array `[]`.
        """

        let promptBlock = """
        Unit: \(unit.cefrLevel) Unité \(unit.unitNumber) — \(unit.titleFr) (\(unit.titleVi))
        Instruction (FR): \(exercise.instructionFr)
        Instruction (VI): \(exercise.instructionVi)
        Prompts:
        \(payload.promptsFr.enumerated().map { "\($0.offset + 1). \($0.element)" }.joined(separator: "\n"))

        Grading Rubric (VI): \(payload.rubricVi)
        Reference Model Answer(s):
        \(payload.referenceAnswersFr.joined(separator: "\n"))

        Student Submission:
        \(trimmed)
        """

        let schema: [String: Any] = [
            "type": "object",
            "required": ["score", "verdict", "correctedTextFr", "praiseVi", "summaryVi", "corrections"],
            "properties": [
                "score": ["type": "integer", "description": "Score from 0 to 100."],
                "verdict": ["type": "string", "enum": ["excellent", "good", "needs_work"]],
                "correctedTextFr": ["type": "string", "description": "Natural corrected French text."],
                "praiseVi": ["type": "string", "description": "Short encouraging praise in Vietnamese."],
                "summaryVi": ["type": "string", "description": "1-2 sentence Vietnamese feedback summary."],
                "corrections": [
                    "type": "array",
                    "items": [
                        "type": "object",
                        "required": ["original", "corrected", "explanationVi"],
                        "properties": [
                            "original": ["type": "string"],
                            "corrected": ["type": "string"],
                            "explanationVi": ["type": "string"]
                        ]
                    ]
                ]
            ]
        ]

        var lastError = "Không thể kết nối AI Tutor. Bạn vẫn có thể đối chiếu bài mẫu offline bên dưới."

        for model in fallbackModels {
            do {
                let result = try await performGradingRequest(
                    model: model,
                    apiKey: apiKey,
                    systemInstruction: systemInstruction,
                    input: promptBlock,
                    schema: schema
                )
                return result
            } catch let err as TutorRequestError {
                lastError = err.localizedDescription
                if err.isTransient {
                    continue
                } else {
                    break
                }
            } catch {
                lastError = error.localizedDescription
                continue
            }
        }

        errorMessage = lastError
        return nil
    }

    private func performGradingRequest(
        model: String,
        apiKey: String,
        systemInstruction: String,
        input: String,
        schema: [String: Any]
    ) async throws -> WritingTutorFeedback {
        guard let url = URL(string: "https://generativelanguage.googleapis.com/v1beta/interactions") else {
            throw TutorRequestError(message: "URL API không hợp lệ.", isTransient: false)
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 30
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(apiKey, forHTTPHeaderField: "x-goog-api-key")
        request.setValue("2026-05-20", forHTTPHeaderField: "Api-Revision")

        let body: [String: Any] = [
            "model": model,
            "system_instruction": systemInstruction,
            "input": input,
            "response_format": [
                "type": "text",
                "mime_type": "application/json",
                "schema": schema
            ],
            "store": false
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw TutorRequestError(message: "Phản hồi mạng không hợp lệ.", isTransient: true)
        }

        if http.statusCode == 429 || http.statusCode == 503 || http.statusCode == 504 {
            throw TutorRequestError(message: "Model \(model) đang bận (\(http.statusCode)).", isTransient: true)
        }
        if http.statusCode == 401 || http.statusCode == 403 {
            throw TutorRequestError(message: "Gemini API Key chưa hợp lệ (\(http.statusCode)). Kiểm tra trong Settings.", isTransient: false)
        }
        guard (200...299).contains(http.statusCode) else {
            let errBody = String(data: data, encoding: .utf8) ?? ""
            throw TutorRequestError(message: "Lỗi Gemini (\(http.statusCode)): \(errBody.prefix(140))", isTransient: false)
        }

        guard let outputText = extractOutputText(from: data),
              let jsonData = outputText.data(using: .utf8) else {
            throw TutorRequestError(message: "Không thể đọc kết quả JSON từ AI Tutor.", isTransient: true)
        }

        return try JSONDecoder().decode(WritingTutorFeedback.self, from: jsonData)
    }

    private func extractOutputText(from data: Data) -> String? {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }

        if let steps = root["steps"] as? [[String: Any]] {
            var collected: [String] = []
            for step in steps.reversed() {
                if (step["type"] as? String) == "model_output",
                   let content = step["content"] as? [[String: Any]] {
                    for part in content {
                        if (part["type"] as? String) == "text", let text = part["text"] as? String {
                            collected.append(text)
                        }
                    }
                    if !collected.isEmpty {
                        return collected.joined()
                    }
                }
            }
        }

        if let outputs = root["outputs"] as? [[String: Any]] {
            for out in outputs.reversed() {
                if let text = out["text"] as? String, !text.isEmpty {
                    return text
                }
            }
        }
        return nil
    }
}

private struct TutorRequestError: LocalizedError {
    let message: String
    let isTransient: Bool
    var errorDescription: String? { message }
}
