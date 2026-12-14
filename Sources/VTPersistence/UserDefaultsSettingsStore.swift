import Foundation
import VTCore

public enum SettingsError: Error, Sendable, Equatable {
    case invalidConfig
    case migrationFailed(from: Int)
}

public final class UserDefaultsSettingsStore: SettingsStore, @unchecked Sendable {
    public static let defaultKey = "settings"

    typealias Migration = @Sendable (inout [String: Any]) throws -> Void

    private let defaults: UserDefaults
    private let key: String
    private let migrations: [Int: Migration]
    private let lock = NSLock()

    public convenience init(defaults: UserDefaults = .standard, key: String = UserDefaultsSettingsStore.defaultKey) {
        self.init(defaults: defaults, key: key, migrations: [:])
    }

    init(defaults: UserDefaults, key: String, migrations: [Int: Migration]) {
        self.defaults = defaults
        self.key = key
        self.migrations = migrations
    }

    public func load() throws -> AppSettings {
        try lock.withLock {
            guard let data = defaults.data(forKey: key) else { return AppSettings() }
            guard var object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  var version = object["schemaVersion"] as? Int,
                  version >= 1, version <= AppSettings.currentSchemaVersion else {
                throw SettingsError.invalidConfig
            }
            let migrated = version < AppSettings.currentSchemaVersion
            while version < AppSettings.currentSchemaVersion {
                guard let migrate = migrations[version], (try? migrate(&object)) != nil else {
                    throw SettingsError.migrationFailed(from: version)
                }
                version += 1
                object["schemaVersion"] = version
            }
            guard let current = try? JSONSerialization.data(withJSONObject: object),
                  let settings = try? JSONDecoder().decode(AppSettings.self, from: current) else {
                throw migrated ? SettingsError.migrationFailed(from: version) : SettingsError.invalidConfig
            }
            if migrated {
                defaults.set(data, forKey: key + ".backup")
                defaults.set(current, forKey: key)
            }
            return settings
        }
    }

    public func save(_ settings: AppSettings) throws {
        guard settings.schemaVersion == AppSettings.currentSchemaVersion,
              settings.activeProfileID == nil || settings.activeProfile != nil,
              Set(settings.profiles.map(\.id)).count == settings.profiles.count else {
            throw SettingsError.invalidConfig
        }
        let data = try JSONEncoder().encode(settings)
        lock.withLock { defaults.set(data, forKey: key) }
    }
}
