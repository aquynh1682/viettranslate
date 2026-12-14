import Foundation

public struct TranslationRequest: Sendable, Equatable {
    public let id: UUID
    public let text: String
    public let source: String?
    public let target: String
    public let profileID: UUID
    public let promptVersion: Int

    public init(id: UUID = UUID(), text: String, source: String? = nil, target: String, profileID: UUID, promptVersion: Int = 1) {
        self.id = id
        self.text = text
        self.source = source
        self.target = target
        self.profileID = profileID
        self.promptVersion = promptVersion
    }
}

public struct TranslationResult: Sendable, Equatable {
    public let text: String
    public let detectedLanguage: String?
    public let providerID: String

    public init(text: String, detectedLanguage: String? = nil, providerID: String) {
        self.text = text
        self.detectedLanguage = detectedLanguage
        self.providerID = providerID
    }
}

public struct ProviderCapabilities: Sendable, Equatable {
    public var supportedTargets: Set<String>?
    public var autoDetect: Bool
    public var maxInput: Int
    public var streaming: Bool
    public var offline: Bool
    public var glossary: Bool

    public init(supportedTargets: Set<String>? = nil, autoDetect: Bool = true, maxInput: Int = TranslationLimits.defaultMaxInput, streaming: Bool = false, offline: Bool = false, glossary: Bool = false) {
        self.supportedTargets = supportedTargets
        self.autoDetect = autoDetect
        self.maxInput = maxInput
        self.streaming = streaming
        self.offline = offline
        self.glossary = glossary
    }
}

public enum TranslationLimits {
    public static let defaultMaxInput = 20_000
    public static let defaultTimeout: TimeInterval = 20
}

public enum TranslationError: Error, Sendable, Equatable {
    case permissionDenied
    case noSelection
    case secureInput
    case focusChanged
    case clipboardUnsafe
    case invalidConfig
    case auth
    case unsupportedPair
    case inputTooLong(limit: Int)
    case rateLimited(retryAfter: TimeInterval?)
    case timeout
    case network
    case invalidResponse
    case cancelled

    public var isTransient: Bool {
        switch self {
        case .timeout, .network, .rateLimited: true
        default: false
        }
    }
}
