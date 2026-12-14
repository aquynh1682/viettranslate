import Foundation
import Testing
import VTCore
@testable import VTPersistence

private func makeDefaults() -> (UserDefaults, String) {
    let suite = "vt.tests." + UUID().uuidString
    return (UserDefaults(suiteName: suite)!, suite)
}

@Suite struct SettingsStoreTests {
    @Test func loadsDefaultsWhenNothingStored() throws {
        let (defaults, suite) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        #expect(try UserDefaultsSettingsStore(defaults: defaults).load() == AppSettings())
    }

    // T11: sau khi khởi động lại, vi và profile vẫn được giữ.
    @Test func persistsLanguageAndProfileAcrossInstances() throws {
        let (defaults, suite) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let profile = ProviderProfile(type: .openAICompatible, displayName: "Local", endpoint: URL(string: "https://example.test/v1"), model: "m", promptPreset: .developer)
        var settings = AppSettings(activeProfileID: profile.id, profiles: [profile])
        settings.shortcuts[.translateSelection] = HotkeyBinding(keyCode: 2, carbonModifiers: 2048)
        settings.fallbackConsent = true
        try UserDefaultsSettingsStore(defaults: defaults).save(settings)

        let loaded = try UserDefaultsSettingsStore(defaults: defaults).load()
        #expect(loaded == settings)
        #expect(loaded.targetLanguage == "vi")
        #expect(loaded.activeProfile == profile)
    }

    // T15: cấu hình lưu trữ không có trường nào chứa secret.
    @Test func storedConfigHasNoSecretFields() throws {
        let (defaults, suite) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let profile = ProviderProfile(type: .googleCloud, displayName: "Google")
        try UserDefaultsSettingsStore(defaults: defaults).save(AppSettings(activeProfileID: profile.id, profiles: [profile]))
        let data = try #require(defaults.data(forKey: UserDefaultsSettingsStore.defaultKey))
        let object = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        let profiles = try #require(object["profiles"] as? [[String: Any]])
        let keys = Set(object.keys).union(profiles.flatMap(\.keys)).map { $0.lowercased() }
        #expect(!keys.contains { $0.contains("key") || $0.contains("secret") || $0.contains("token") || $0.contains("password") })
    }

    @Test func corruptDataThrowsAndIsNotOverwritten() throws {
        let (defaults, suite) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let garbage = Data("not json".utf8)
        defaults.set(garbage, forKey: UserDefaultsSettingsStore.defaultKey)
        #expect(throws: SettingsError.invalidConfig) { try UserDefaultsSettingsStore(defaults: defaults).load() }
        #expect(defaults.data(forKey: UserDefaultsSettingsStore.defaultKey) == garbage)
    }

    @Test func newerSchemaIsRejected() throws {
        let (defaults, suite) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        var object = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(AppSettings())) as? [String: Any])
        object["schemaVersion"] = AppSettings.currentSchemaVersion + 1
        defaults.set(try JSONSerialization.data(withJSONObject: object), forKey: UserDefaultsSettingsStore.defaultKey)
        #expect(throws: SettingsError.invalidConfig) { try UserDefaultsSettingsStore(defaults: defaults).load() }
    }

    @Test func saveRejectsDanglingActiveProfile() {
        let (defaults, suite) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        #expect(throws: SettingsError.invalidConfig) {
            try UserDefaultsSettingsStore(defaults: defaults).save(AppSettings(activeProfileID: UUID()))
        }
        #expect(defaults.data(forKey: UserDefaultsSettingsStore.defaultKey) == nil)
    }
}

@Suite(.enabled(if: ProcessInfo.processInfo.environment["VT_KEYCHAIN_TESTS"] == "1"))
struct KeychainSecretStoreTests {
    @Test func writeReadUpdateDelete() throws {
        let store = KeychainSecretStore(service: "vt.tests." + UUID().uuidString)
        let id = UUID()
        defer { try? store.delete(profileID: id) }
        #expect(try store.read(profileID: id) == nil)
        try store.write("first", profileID: id)
        #expect(try store.read(profileID: id) == "first")
        try store.write("khóa-🔑", profileID: id)
        #expect(try store.read(profileID: id) == "khóa-🔑")
        #expect(try store.read(profileID: UUID()) == nil)
        try store.delete(profileID: id)
        #expect(try store.read(profileID: id) == nil)
        try store.delete(profileID: id)
    }
}
