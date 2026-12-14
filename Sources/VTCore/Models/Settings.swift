import Foundation

public enum ProviderType: String, Codable, Sendable, CaseIterable {
    case googleCloud, openAICompatible
}

public enum PromptPreset: String, Codable, Sendable, CaseIterable {
    case general, developer, academic, business, custom
}

public struct ProviderProfile: Codable, Sendable, Equatable, Identifiable {
    public var id: UUID
    public var type: ProviderType
    public var displayName: String
    public var endpoint: URL?
    public var model: String?
    public var promptPreset: PromptPreset
    public var customPrompt: String?
    public var timeout: TimeInterval
    public var allowLoopbackHTTP: Bool

    public init(id: UUID = UUID(), type: ProviderType, displayName: String, endpoint: URL? = nil, model: String? = nil, promptPreset: PromptPreset = .general, customPrompt: String? = nil, timeout: TimeInterval = TranslationLimits.defaultTimeout, allowLoopbackHTTP: Bool = false) {
        self.id = id
        self.type = type
        self.displayName = displayName
        self.endpoint = endpoint
        self.model = model
        self.promptPreset = promptPreset
        self.customPrompt = customPrompt
        self.timeout = timeout
        self.allowLoopbackHTTP = allowLoopbackHTTP
    }
}

public enum HotkeyAction: String, Codable, Sendable, CaseIterable {
    case translateSelection, translateClipboard
}

public struct HotkeyBinding: Codable, Sendable, Hashable {
    public var keyCode: UInt32
    public var carbonModifiers: UInt32

    public init(keyCode: UInt32, carbonModifiers: UInt32) {
        self.keyCode = keyCode
        self.carbonModifiers = carbonModifiers
    }
}

public enum AppearanceMode: String, Codable, Sendable, CaseIterable {
    case system, light, dark
}

public struct AppSettings: Codable, Sendable, Equatable {
    public static let currentSchemaVersion = 1

    public var schemaVersion: Int
    public var locale: String
    public var sourceLanguage: String?
    public var targetLanguage: String
    public var activeProfileID: UUID?
    public var profiles: [ProviderProfile]
    public var shortcuts: [HotkeyAction: HotkeyBinding]
    public var appearance: AppearanceMode
    public var fontSize: Double
    public var loginPreference: Bool
    public var fallbackConsent: Bool

    public init(schemaVersion: Int = AppSettings.currentSchemaVersion, locale: String = "vi", sourceLanguage: String? = nil, targetLanguage: String = "vi", activeProfileID: UUID? = nil, profiles: [ProviderProfile] = [], shortcuts: [HotkeyAction: HotkeyBinding] = [:], appearance: AppearanceMode = .system, fontSize: Double = 14, loginPreference: Bool = false, fallbackConsent: Bool = false) {
        self.schemaVersion = schemaVersion
        self.locale = locale
        self.sourceLanguage = sourceLanguage
        self.targetLanguage = targetLanguage
        self.activeProfileID = activeProfileID
        self.profiles = profiles
        self.shortcuts = shortcuts
        self.appearance = appearance
        self.fontSize = fontSize
        self.loginPreference = loginPreference
        self.fallbackConsent = fallbackConsent
    }

    public var activeProfile: ProviderProfile? {
        profiles.first { $0.id == activeProfileID }
    }
}
