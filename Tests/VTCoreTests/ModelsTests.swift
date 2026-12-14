import Foundation
import Testing
@testable import VTCore

@Test func defaultSettingsTargetVietnamese() throws {
    let settings = AppSettings()
    #expect(settings.targetLanguage == "vi")
    #expect(settings.fallbackConsent == false)
    let data = try JSONEncoder().encode(settings)
    #expect(try JSONDecoder().decode(AppSettings.self, from: data) == settings)
}

@Test func transientErrors() {
    #expect(TranslationError.timeout.isTransient)
    #expect(!TranslationError.auth.isTransient)
}
