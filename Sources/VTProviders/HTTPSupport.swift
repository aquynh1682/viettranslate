import Foundation
import VTCore

public struct URLSessionTransport: HTTPTransport {
    private let session: URLSession

    public init(session: URLSession = URLSession(configuration: .ephemeral)) {
        self.session = session
    }

    public func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse else { throw TranslationError.invalidResponse }
            return (data, http)
        } catch let error as URLError {
            switch error.code {
            case .cancelled: throw TranslationError.cancelled
            case .timedOut: throw TranslationError.timeout
            default: throw TranslationError.network
            }
        }
    }
}

enum HTTPErrorMapper {
    static func error(for response: HTTPURLResponse, now: Date = Date()) -> TranslationError? {
        switch response.statusCode {
        case 200..<300: nil
        case 401, 403: .auth
        case 408, 504: .timeout
        case 429: .rateLimited(retryAfter: retryAfter(response, now: now))
        case 400, 404, 405, 422: .invalidConfig
        case 413: .inputTooLong(limit: TranslationLimits.defaultMaxInput)
        case 500...: .network
        default: .invalidResponse
        }
    }

    static func retryAfter(_ response: HTTPURLResponse, now: Date = Date()) -> TimeInterval? {
        guard let value = response.value(forHTTPHeaderField: "Retry-After")?.trimmingCharacters(in: .whitespaces) else { return nil }
        if let seconds = TimeInterval(value) { return max(0, seconds) }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "GMT")
        formatter.dateFormat = "EEE, dd MMM yyyy HH:mm:ss zzz"
        return formatter.date(from: value).map { max(0, $0.timeIntervalSince(now)) }
    }
}

enum EndpointValidator {
    static func isLoopback(_ url: URL) -> Bool {
        guard let host = url.host(percentEncoded: false)?.lowercased() else { return false }
        return host == "localhost" || host == "127.0.0.1" || host == "::1"
    }

    static func validate(_ url: URL?, allowLoopbackHTTP: Bool) throws -> URL {
        guard let url, let scheme = url.scheme?.lowercased(), url.host() != nil, url.user == nil, url.password == nil else {
            throw TranslationError.invalidConfig
        }
        switch scheme {
        case "https": return url
        case "http" where allowLoopbackHTTP && isLoopback(url): return url
        default: throw TranslationError.invalidConfig
        }
    }
}
