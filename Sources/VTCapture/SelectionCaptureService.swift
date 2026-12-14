import Foundation
import VTCore

public struct SelectionCaptureService: CaptureService {
    public typealias Sleep = @Sendable (TimeInterval) async throws -> Void

    private let accessibility: any AccessibilityClient
    private let pasteboard: any PasteboardClient
    private let apps: any FrontmostAppClient
    private let copyTimeout: TimeInterval
    private let pollInterval: TimeInterval
    private let sleep: Sleep

    public init(
        accessibility: any AccessibilityClient,
        pasteboard: any PasteboardClient,
        apps: any FrontmostAppClient,
        copyTimeout: TimeInterval = 0.5,
        pollInterval: TimeInterval = 0.02,
        sleep: @escaping Sleep = { try await Task.sleep(nanoseconds: UInt64(max(0, $0) * 1_000_000_000)) }
    ) {
        self.accessibility = accessibility
        self.pasteboard = pasteboard
        self.apps = apps
        self.copyTimeout = copyTimeout
        self.pollInterval = pollInterval
        self.sleep = sleep
    }

    public func capture(_ context: CaptureContext) async throws -> CapturedText {
        switch context.source {
        case .clipboard: try captureClipboard()
        case .selection: try await captureSelection(allowCopyFallback: context.allowCopyFallback)
        }
    }

    private func captureClipboard() throws -> CapturedText {
        guard let text = pasteboard.string(), !Self.isBlank(text) else { throw TranslationError.noSelection }
        return CapturedText(text: text, method: .clipboard)
    }

    private func captureSelection(allowCopyFallback: Bool) async throws -> CapturedText {
        guard accessibility.isTrusted else { throw TranslationError.permissionDenied }
        guard !accessibility.isSecureInputActive else { throw TranslationError.secureInput }
        guard let app = apps.frontmost() else { throw TranslationError.focusChanged }
        switch accessibility.focusedSelection() {
        case .secure:
            throw TranslationError.secureInput
        case .text(let text) where !Self.isBlank(text):
            guard apps.frontmost()?.pid == app.pid else { throw TranslationError.focusChanged }
            return CapturedText(text: text, sourceAppID: app.bundleID, method: .accessibility)
        case .unknown:
            throw allowCopyFallback ? TranslationError.clipboardUnsafe : TranslationError.noSelection
        case .text, .empty:
            guard allowCopyFallback else { throw TranslationError.noSelection }
            return try await copyFallback(app)
        }
    }

    private func copyFallback(_ app: FrontmostApp) async throws -> CapturedText {
        guard let snapshot = pasteboard.snapshot() else { throw TranslationError.clipboardUnsafe }
        let before = pasteboard.changeCount
        guard apps.frontmost()?.pid == app.pid, !accessibility.isSecureInputActive else { throw TranslationError.focusChanged }
        apps.sendCopy()

        var waited: TimeInterval = 0
        while pasteboard.changeCount == before {
            guard waited < copyTimeout else { throw TranslationError.noSelection }
            try await sleep(pollInterval)
            waited += pollInterval
        }
        try await sleep(pollInterval)

        let afterCopy = pasteboard.changeCount
        let text = pasteboard.string()
        guard apps.frontmost()?.pid == app.pid else { throw TranslationError.focusChanged }
        guard pasteboard.changeCount == afterCopy else { throw TranslationError.clipboardUnsafe }
        pasteboard.restore(snapshot)
        guard let text, !Self.isBlank(text) else { throw TranslationError.noSelection }
        return CapturedText(text: text, sourceAppID: app.bundleID, method: .copyFallback)
    }

    private static func isBlank(_ text: String) -> Bool {
        text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}
