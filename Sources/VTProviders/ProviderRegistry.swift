import Foundation
import VTCore

public actor ProviderRegistry: ProviderResolving {
    public static let connectionSample = "Hello"

    private var profiles: [UUID: ProviderProfile]
    private let secrets: any SecretStore
    private let transport: any HTTPTransport

    public init(profiles: [ProviderProfile] = [], secrets: any SecretStore, transport: any HTTPTransport = URLSessionTransport()) {
        self.profiles = Dictionary(profiles.map { ($0.id, $0) }, uniquingKeysWith: { _, last in last })
        self.secrets = secrets
        self.transport = transport
    }

    public func update(profiles: [ProviderProfile]) {
        self.profiles = Dictionary(profiles.map { ($0.id, $0) }, uniquingKeysWith: { _, last in last })
    }

    public func resolve(profileID: UUID) async throws -> any TranslationProvider {
        guard let profile = profiles[profileID] else { throw TranslationError.invalidConfig }
        let secret: String?
        do { secret = try secrets.read(profileID: profileID) } catch { throw TranslationError.auth }
        return try Self.makeProvider(profile: profile, secret: secret, transport: transport)
    }

    public static func makeProvider(profile: ProviderProfile, secret: String?, transport: any HTTPTransport) throws -> any TranslationProvider {
        guard profile.timeout > 0 else { throw TranslationError.invalidConfig }
        switch profile.type {
        case .googleCloud:
            guard let secret = secret?.trimmingCharacters(in: .whitespacesAndNewlines), !secret.isEmpty else { throw TranslationError.auth }
            return GoogleCloudProvider(apiKey: secret, timeout: profile.timeout, transport: transport)
        case .openAICompatible:
            return try OpenAICompatibleProvider(profile: profile, apiKey: secret, transport: transport)
        }
    }

    // Gửi mẫu cố định vô hại `connectionSample` tới provider của profile; UI phải nêu rõ điều này.
    public func testConnection(profile: ProviderProfile, secret: String?, target: String) async throws -> TranslationResult {
        let provider = try Self.makeProvider(profile: profile, secret: secret, transport: transport)
        return try await provider.translate(TranslationRequest(text: Self.connectionSample, target: target, profileID: profile.id, promptVersion: PromptBuilder.version))
    }
}
