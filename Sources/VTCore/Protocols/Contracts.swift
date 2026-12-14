import Foundation

public protocol TranslationProvider: Sendable {
    var id: String { get }
    var capabilities: ProviderCapabilities { get }
    func translate(_ request: TranslationRequest) async throws -> TranslationResult
}

public protocol ProviderResolving: Sendable {
    func resolve(profileID: UUID) async throws -> any TranslationProvider
}

public protocol CaptureService: Sendable {
    func capture(_ context: CaptureContext) async throws -> CapturedText
}

public protocol SettingsStore: Sendable {
    func load() throws -> AppSettings
    func save(_ settings: AppSettings) throws
}

public protocol SecretStore: Sendable {
    func read(profileID: UUID) throws -> String?
    func write(_ secret: String, profileID: UUID) throws
    func delete(profileID: UUID) throws
}

public protocol HTTPTransport: Sendable {
    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse)
}

public enum HotkeyError: Error, Sendable, Equatable {
    case conflict, unavailable
}

@MainActor
public protocol HotkeyRegistrar: AnyObject {
    func register(_ binding: HotkeyBinding, for action: HotkeyAction, handler: @escaping @MainActor () -> Void) throws
    func unregister(_ action: HotkeyAction)
    func unregisterAll()
}
