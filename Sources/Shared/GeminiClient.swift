import Foundation

public enum GeminiClientError: LocalizedError, Equatable {
    case missingAPIKey
    case emptyAudio
    case invalidURL
    case httpError(statusCode: Int, message: String)
    case emptyResponse
    case networkError(String)

    public var errorDescription: String? {
        switch self {
        case .missingAPIKey:
            return "Gemini API 키가 설정되지 않았습니다. 앱의 설정 탭에서 API 키를 입력해 주세요."
        case .emptyAudio:
            return "녹음된 음성이 너무 짧거나 비어 있습니다."
        case .invalidURL:
            return "Gemini 모델 ID 또는 요청 URL이 올바르지 않습니다."
        case .httpError(let statusCode, let message):
            return "Gemini API 오류 (\(statusCode)): \(message)"
        case .emptyResponse:
            return "인식된 음성이 없거나 응답이 비어 있습니다."
        case .networkError(let message):
            return "네트워크 오류: \(message)"
        }
    }
}

public final class GeminiClient {
    private let session: URLSession

    public init(session: URLSession? = nil) {
        if let session {
            self.session = session
        } else {
            let config = URLSessionConfiguration.default
            config.timeoutIntervalForRequest = 45
            config.timeoutIntervalForResource = 60
            config.waitsForConnectivity = true
            self.session = URLSession(configuration: config)
        }
    }

    public func processAudio(
        audioData: Data,
        mimeType: String = "audio/mp4",
        apiKey: String,
        modelID: String,
        prompt: PromptBuilder.BuiltPrompt
    ) async throws -> String {
        let trimmedKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedKey.isEmpty else {
            throw GeminiClientError.missingAPIKey
        }
        guard !audioData.isEmpty else {
            throw GeminiClientError.emptyAudio
        }

        let requestBody = GenerateContentRequest(
            systemInstruction: .init(parts: [.text(prompt.systemInstruction)]),
            contents: [
                .init(
                    role: "user",
                    parts: [
                        .inlineData(.init(mimeType: mimeType, data: audioData.base64EncodedString())),
                        .text(prompt.userPrompt)
                    ]
                )
            ],
            generationConfig: .init(temperature: prompt.temperature)
        )

        let rawText = try await sendGenerateContent(
            requestBody: requestBody,
            apiKey: trimmedKey,
            modelID: modelID
        )

        let cleaned = sanitizeOutput(rawText)
        guard !cleaned.isEmpty else {
            throw GeminiClientError.emptyResponse
        }
        return cleaned
    }

    public func testConnection(apiKey: String, modelID: String) async throws -> String {
        let trimmedKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedKey.isEmpty else {
            throw GeminiClientError.missingAPIKey
        }

        let requestBody = GenerateContentRequest(
            systemInstruction: nil,
            contents: [
                .init(role: "user", parts: [.text("Reply with exactly: OK")])
            ],
            generationConfig: .init(temperature: 0.0)
        )

        return try await sendGenerateContent(
            requestBody: requestBody,
            apiKey: trimmedKey,
            modelID: modelID
        )
    }

    // MARK: - Internal Networking

    private func sendGenerateContent(
        requestBody: GenerateContentRequest,
        apiKey: String,
        modelID: String
    ) async throws -> String {
        let cleanModel = modelID
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "models/", with: "")

        guard !cleanModel.isEmpty,
              let encodedModel = cleanModel.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed),
              let url = URL(string: "https://generativelanguage.googleapis.com/v1beta/models/\(encodedModel):generateContent") else {
            throw GeminiClientError.invalidURL
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(apiKey, forHTTPHeaderField: "x-goog-api-key")
        request.httpBody = try JSONEncoder().encode(requestBody)

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            throw GeminiClientError.networkError(error.localizedDescription)
        }

        guard let httpResponse = response as? HTTPURLResponse else {
            throw GeminiClientError.networkError("유효하지 않은 HTTP 응답입니다.")
        }

        guard (200...299).contains(httpResponse.statusCode) else {
            if let apiError = try? JSONDecoder().decode(GeminiErrorEnvelope.self, from: data) {
                throw GeminiClientError.httpError(
                    statusCode: httpResponse.statusCode,
                    message: apiError.error.message
                )
            }
            let fallback = String(data: data, encoding: .utf8) ?? "알 수 없는 오류"
            throw GeminiClientError.httpError(statusCode: httpResponse.statusCode, message: fallback)
        }

        let decoded = try JSONDecoder().decode(GenerateContentResponse.self, from: data)
        let text = decoded.candidates?
            .first?
            .content?
            .parts?
            .compactMap(\.text)
            .joined() ?? ""

        return text
    }

    internal func sanitizeOutput(_ text: String) -> String {
        var result = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if result.hasPrefix("```") && result.hasSuffix("```") {
            let lines = result.components(separatedBy: .newlines)
            if lines.count >= 3 {
                result = lines.dropFirst().dropLast().joined(separator: "\n")
                    .trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }
        return result
    }
}

// MARK: - Gemini REST DTOs

internal struct GenerateContentRequest: Encodable {
    let systemInstruction: ContentPayload?
    let contents: [ContentPayload]
    let generationConfig: GenerationConfigPayload?

    struct ContentPayload: Encodable {
        let role: String?
        let parts: [PartPayload]

        init(role: String? = nil, parts: [PartPayload]) {
            self.role = role
            self.parts = parts
        }
    }

    struct PartPayload: Encodable {
        let text: String?
        let inlineData: InlineDataPayload?

        static func text(_ value: String) -> PartPayload {
            PartPayload(text: value, inlineData: nil)
        }

        static func inlineData(_ data: InlineDataPayload) -> PartPayload {
            PartPayload(text: nil, inlineData: data)
        }
    }

    struct InlineDataPayload: Encodable {
        let mimeType: String
        let data: String
    }

    struct GenerationConfigPayload: Encodable {
        let temperature: Double
    }
}

internal struct GenerateContentResponse: Decodable {
    let candidates: [Candidate]?

    struct Candidate: Decodable {
        let content: Content?
    }

    struct Content: Decodable {
        let parts: [Part]?
    }

    struct Part: Decodable {
        let text: String?
    }
}

internal struct GeminiErrorEnvelope: Decodable {
    let error: APIErrorDetail

    struct APIErrorDetail: Decodable {
        let code: Int?
        let message: String
    }
}
