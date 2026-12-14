import Foundation
import VTCore

public struct OpenAICompatibleProvider: TranslationProvider {
    public let id = "openAICompatible"
    public let capabilities = ProviderCapabilities()

    private let url: URL
    private let model: String
    private let apiKey: String?
    private let preset: PromptPreset
    private let customPrompt: String?
    private let timeout: TimeInterval
    private let transport: any HTTPTransport

    public init(profile: ProviderProfile, apiKey: String?, transport: any HTTPTransport) throws {
        let base = try EndpointValidator.validate(profile.endpoint, allowLoopbackHTTP: profile.allowLoopbackHTTP)
        guard let model = profile.model?.trimmingCharacters(in: .whitespaces), !model.isEmpty else {
            throw TranslationError.invalidConfig
        }
        let key = apiKey?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.apiKey = key?.isEmpty == false ? key : nil
        guard self.apiKey != nil || EndpointValidator.isLoopback(base) else { throw TranslationError.auth }
        self.url = Self.chatCompletionsURL(base: base)
        self.model = model
        self.preset = profile.promptPreset
        self.customPrompt = profile.customPrompt
        self.timeout = profile.timeout
        self.transport = transport
    }

    static func chatCompletionsURL(base: URL) -> URL {
        let path = base.path().trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        return path.hasSuffix("chat/completions") ? base : base.appending(path: "chat/completions")
    }

    private struct Message: Codable {
        let role: String
        let content: String?
    }

    private struct Body: Encodable {
        let model: String
        let messages: [Message]
        let stream = false
    }

    private struct Response: Decodable {
        struct Choice: Decodable { let message: Message }
        let choices: [Choice]
    }

    public func translate(_ request: TranslationRequest) async throws -> TranslationResult {
        var urlRequest = URLRequest(url: url, timeoutInterval: timeout)
        urlRequest.httpMethod = "POST"
        urlRequest.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
        if let apiKey { urlRequest.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization") }
        let system = PromptBuilder.systemPrompt(preset: preset, customPrompt: customPrompt, source: request.source, target: request.target)
        urlRequest.httpBody = try JSONEncoder().encode(Body(model: model, messages: [
            Message(role: "system", content: system),
            Message(role: "user", content: request.text),
        ]))

        let (data, response) = try await transport.send(urlRequest)
        if let error = HTTPErrorMapper.error(for: response) { throw error }
        guard let decoded = try? JSONDecoder().decode(Response.self, from: data),
              let text = decoded.choices.first?.message.content,
              !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw TranslationError.invalidResponse
        }
        return TranslationResult(text: text, detectedLanguage: request.source, providerID: id)
    }
}
