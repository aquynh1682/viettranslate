import Foundation
import VTCore

// Cloud Translation - Basic (v2): POST /language/translate/v2, API key gửi qua header.
public struct GoogleCloudProvider: TranslationProvider {
    public static let endpoint = URL(string: "https://translation.googleapis.com/language/translate/v2")!
    static let maxRequestBytes = 100_000

    public let id = "googleCloud"
    public let capabilities = ProviderCapabilities()

    private let apiKey: String
    private let timeout: TimeInterval
    private let transport: any HTTPTransport

    public init(apiKey: String, timeout: TimeInterval = TranslationLimits.defaultTimeout, transport: any HTTPTransport) {
        self.apiKey = apiKey
        self.timeout = timeout
        self.transport = transport
    }

    private struct Body: Encodable {
        let q: [String]
        let target: String
        let source: String?
        let format = "text"
    }

    private struct Response: Decodable {
        struct Payload: Decodable { let translations: [Translation] }
        struct Translation: Decodable {
            let translatedText: String
            let detectedSourceLanguage: String?
        }
        let data: Payload
    }

    private struct ErrorResponse: Decodable {
        struct Detail: Decodable { let reason: String? }
        struct Payload: Decodable {
            let status: String?
            let errors: [Detail]?
            let details: [Detail]?
        }
        let error: Payload

        var reasons: [String] {
            ([error.status] + (error.errors ?? []).map(\.reason) + (error.details ?? []).map(\.reason)).compactMap { $0?.lowercased() }
        }
    }

    public func translate(_ request: TranslationRequest) async throws -> TranslationResult {
        guard !apiKey.isEmpty else { throw TranslationError.auth }
        var urlRequest = URLRequest(url: Self.endpoint, timeoutInterval: timeout)
        urlRequest.httpMethod = "POST"
        urlRequest.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
        urlRequest.setValue(apiKey, forHTTPHeaderField: "X-goog-api-key")
        let body = try JSONEncoder().encode(Body(q: [request.text], target: request.target, source: request.source))
        guard body.count <= Self.maxRequestBytes else { throw TranslationError.inputTooLong(limit: capabilities.maxInput) }
        urlRequest.httpBody = body

        let (data, response) = try await transport.send(urlRequest)
        if let error = Self.mapError(response, data: data) { throw error }
        guard let decoded = try? JSONDecoder().decode(Response.self, from: data),
              let translation = decoded.data.translations.first, !translation.translatedText.isEmpty else {
            throw TranslationError.invalidResponse
        }
        return TranslationResult(text: translation.translatedText, detectedLanguage: translation.detectedSourceLanguage ?? request.source, providerID: id)
    }

    static func mapError(_ response: HTTPURLResponse, data: Data) -> TranslationError? {
        guard let error = HTTPErrorMapper.error(for: response) else { return nil }
        let reasons = (try? JSONDecoder().decode(ErrorResponse.self, from: data))?.reasons ?? []
        switch response.statusCode {
        case 403 where reasons.contains { $0.contains("limitexceeded") || $0 == "resource_exhausted" }:
            return .rateLimited(retryAfter: HTTPErrorMapper.retryAfter(response))
        case 400 where reasons.contains { $0 == "api_key_invalid" || $0 == "keyinvalid" }:
            return .auth
        default:
            return error
        }
    }
}
