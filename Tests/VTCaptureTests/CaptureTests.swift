import Foundation
import Testing
import VTCore
@testable import VTCapture

final class FakeEnvironment: AccessibilityClient, PasteboardClient, FrontmostAppClient, @unchecked Sendable {
    var trusted = true
    var secureInput = false
    var selection: AXSelection = .empty
    var app: FrontmostApp? = FrontmostApp(pid: 100, bundleID: "com.example.editor")
    var content: String?
    var count = 10
    var snapshotUnsafe = false
    var onCopy: (FakeEnvironment) -> Void = { _ in }
    var onSleep: (FakeEnvironment) -> Void = { _ in }
    private(set) var copies = 0
    private(set) var restores = 0
    private(set) var selectionReads = 0

    var isTrusted: Bool { trusted }
    var isSecureInputActive: Bool { secureInput }
    func focusedSelection() -> AXSelection {
        selectionReads += 1
        return selection
    }

    var changeCount: Int { count }
    func string() -> String? { content }
    func snapshot() -> PasteboardSnapshot? {
        snapshotUnsafe ? nil : PasteboardSnapshot(items: content.map { [["public.utf8-plain-text": Data($0.utf8)]] } ?? [])
    }
    func restore(_ snapshot: PasteboardSnapshot) {
        restores += 1
        content = snapshot.items.first?["public.utf8-plain-text"].map { String(decoding: $0, as: UTF8.self) }
        count += 1
    }
    func write(_ text: String) {
        content = text
        count += 1
    }

    func frontmost() -> FrontmostApp? { app }
    func sendCopy() {
        copies += 1
        onCopy(self)
    }

    var service: SelectionCaptureService {
        SelectionCaptureService(accessibility: self, pasteboard: self, apps: self, copyTimeout: 0.1, pollInterval: 0.02, sleep: { [self] _ in onSleep(self) })
    }
}

private let selection = CaptureContext(source: .selection)
private let selectionWithFallback = CaptureContext(source: .selection, allowCopyFallback: true)

@Suite struct SelectionCaptureTests {
    // T03
    @Test func accessibilitySelectionIsCaptured() async throws {
        let env = FakeEnvironment()
        env.selection = .text("Hello thế giới 👋")
        env.content = "clipboard"
        let captured = try await env.service.capture(selection)
        #expect(captured == CapturedText(text: "Hello thế giới 👋", sourceAppID: "com.example.editor", method: .accessibility))
        #expect(env.copies == 0 && env.count == 10)
    }

    // T04
    @Test func deniedPermissionFailsWithoutTouchingAXOrClipboard() async {
        let env = FakeEnvironment()
        env.trusted = false
        env.selection = .text("secret")
        await #expect(throws: TranslationError.permissionDenied) { try await env.service.capture(selectionWithFallback) }
        #expect(env.selectionReads == 0 && env.copies == 0)
    }

    // T05
    @Test func secureFieldIsRefusedWithoutCopyFallback() async {
        let env = FakeEnvironment()
        env.selection = .secure
        await #expect(throws: TranslationError.secureInput) { try await env.service.capture(selectionWithFallback) }
        #expect(env.copies == 0)

        let secureInput = FakeEnvironment()
        secureInput.secureInput = true
        secureInput.selection = .text("password")
        await #expect(throws: TranslationError.secureInput) { try await secureInput.service.capture(selectionWithFallback) }
        #expect(secureInput.selectionReads == 0 && secureInput.copies == 0)
    }

    @Test func emptySelectionWithoutConsentDoesNotCopy() async {
        let env = FakeEnvironment()
        await #expect(throws: TranslationError.noSelection) { try await env.service.capture(selection) }
        #expect(env.copies == 0)
    }

    @Test func unknownFocusNeverUsesCopyFallback() async {
        let env = FakeEnvironment()
        env.selection = .unknown
        await #expect(throws: TranslationError.clipboardUnsafe) { try await env.service.capture(selectionWithFallback) }
        await #expect(throws: TranslationError.noSelection) { try await env.service.capture(selection) }
        #expect(env.copies == 0)
    }

    @Test func focusChangeDuringCaptureAborts() async {
        let env = FakeEnvironment()
        env.selection = .text("Hello")
        var calls = 0
        let service = SelectionCaptureService(accessibility: env, pasteboard: env, apps: SwitchingApps { calls += 1; return calls }, sleep: { _ in })
        await #expect(throws: TranslationError.focusChanged) { try await service.capture(selection) }
    }

    @Test func copyFallbackReadsTextAndRestoresClipboard() async throws {
        let env = FakeEnvironment()
        env.content = "original"
        env.onCopy = { $0.write("copied text") }
        let captured = try await env.service.capture(selectionWithFallback)
        #expect(captured == CapturedText(text: "copied text", sourceAppID: "com.example.editor", method: .copyFallback))
        #expect(env.copies == 1 && env.restores == 1)
        #expect(env.content == "original")
    }

    // T06
    @Test func externalClipboardChangeIsNotOverwritten() async {
        let env = FakeEnvironment()
        env.content = "original"
        env.onCopy = { $0.write("copied text") }
        var reads = 0
        let racing = RacingPasteboard(base: env) {
            reads += 1
            if reads == 4 { env.write("user copied something else") }
        }
        let service = SelectionCaptureService(accessibility: env, pasteboard: racing, apps: env, sleep: { _ in })
        await #expect(throws: TranslationError.clipboardUnsafe) { try await service.capture(selectionWithFallback) }
        #expect(env.restores == 0)
        #expect(env.content == "user copied something else")
    }

    @Test func copyTimeoutLeavesClipboardUntouched() async {
        let env = FakeEnvironment()
        env.content = "original"
        await #expect(throws: TranslationError.noSelection) { try await env.service.capture(selectionWithFallback) }
        #expect(env.copies == 1 && env.restores == 0 && env.count == 10)
    }

    @Test func unsafeSnapshotSkipsCopy() async {
        let env = FakeEnvironment()
        env.snapshotUnsafe = true
        await #expect(throws: TranslationError.clipboardUnsafe) { try await env.service.capture(selectionWithFallback) }
        #expect(env.copies == 0)
    }

    @Test func focusChangeAfterCopyDoesNotRestore() async {
        let env = FakeEnvironment()
        env.content = "original"
        env.onCopy = {
            $0.write("copied")
            $0.app = FrontmostApp(pid: 200, bundleID: "other")
        }
        await #expect(throws: TranslationError.focusChanged) { try await env.service.capture(selectionWithFallback) }
        #expect(env.restores == 0)
    }

    // T07
    @Test func emptyClipboardIsAnError() async {
        let env = FakeEnvironment()
        for content in [nil, "", "  \n"] as [String?] {
            env.content = content
            await #expect(throws: TranslationError.noSelection) { try await env.service.capture(CaptureContext(source: .clipboard)) }
        }
    }

    @Test func clipboardCommandReadsTextWithoutAccessibility() async throws {
        let env = FakeEnvironment()
        env.trusted = false
        env.content = "from clipboard"
        let captured = try await env.service.capture(CaptureContext(source: .clipboard))
        #expect(captured == CapturedText(text: "from clipboard", method: .clipboard))
        #expect(env.count == 10 && env.selectionReads == 0)
    }
}

struct SwitchingApps: FrontmostAppClient, @unchecked Sendable {
    let next: () -> Int
    func frontmost() -> FrontmostApp? { FrontmostApp(pid: Int32(next()), bundleID: nil) }
    func sendCopy() {}
}

struct RacingPasteboard: PasteboardClient, @unchecked Sendable {
    let base: FakeEnvironment
    let onChangeCountRead: () -> Void
    var changeCount: Int {
        onChangeCountRead()
        return base.changeCount
    }
    func string() -> String? { base.string() }
    func snapshot() -> PasteboardSnapshot? { base.snapshot() }
    func restore(_ snapshot: PasteboardSnapshot) { base.restore(snapshot) }
}

@MainActor
final class FakeHotkeyBackend: HotkeyBackend {
    var onHotkey: (@MainActor (UInt32) -> Void)?
    var taken: Set<HotkeyBinding> = []
    private(set) var registered: [UInt32: HotkeyBinding] = [:]

    func register(_ binding: HotkeyBinding, id: UInt32) throws {
        guard !taken.contains(binding) else { throw HotkeyError.conflict }
        registered[id] = binding
    }
    func unregister(id: UInt32) { registered[id] = nil }
    func press(_ binding: HotkeyBinding) {
        registered.filter { $0.value == binding }.keys.forEach { onHotkey?($0) }
    }
}

@MainActor @Suite struct HotkeyManagerTests {
    let optionD = HotkeyBinding(keyCode: 2, carbonModifiers: 2048)
    let optionShiftD = HotkeyBinding(keyCode: 2, carbonModifiers: 2560)
    let commandSpace = HotkeyBinding(keyCode: 49, carbonModifiers: 256)

    @Test func registeredHotkeyInvokesHandler() throws {
        let backend = FakeHotkeyBackend()
        let manager = HotkeyManager(backend: backend)
        var fired: [HotkeyAction] = []
        try manager.register(optionD, for: .translateSelection) { fired.append(.translateSelection) }
        try manager.register(optionShiftD, for: .translateClipboard) { fired.append(.translateClipboard) }
        backend.press(optionShiftD)
        backend.press(optionD)
        #expect(fired == [.translateClipboard, .translateSelection])
    }

    // T02
    @Test func conflictingShortcutIsRejectedAndPreviousBindingRemains() throws {
        let backend = FakeHotkeyBackend()
        backend.taken = [commandSpace]
        let manager = HotkeyManager(backend: backend)
        var fired = 0
        try manager.register(optionD, for: .translateSelection) { fired += 1 }
        #expect(throws: HotkeyError.conflict) { try manager.register(commandSpace, for: .translateSelection) { fired += 100 } }
        #expect(manager.binding(for: .translateSelection) == optionD)
        #expect(Array(backend.registered.values) == [optionD])
        backend.press(optionD)
        #expect(fired == 1)
    }

    @Test func bindingUsedByAnotherActionIsConflict() throws {
        let backend = FakeHotkeyBackend()
        let manager = HotkeyManager(backend: backend)
        try manager.register(optionD, for: .translateSelection) {}
        #expect(throws: HotkeyError.conflict) { try manager.register(optionD, for: .translateClipboard) {} }
        #expect(manager.binding(for: .translateClipboard) == nil)
    }

    @Test func rebindingReplacesOldBinding() throws {
        let backend = FakeHotkeyBackend()
        let manager = HotkeyManager(backend: backend)
        var fired = 0
        try manager.register(optionD, for: .translateSelection) { fired += 1 }
        try manager.register(optionShiftD, for: .translateSelection) { fired += 10 }
        backend.press(optionD)
        backend.press(optionShiftD)
        #expect(fired == 10)
        #expect(Array(backend.registered.values) == [optionShiftD])
    }

    @Test func unregisterAllReleasesEverything() throws {
        let backend = FakeHotkeyBackend()
        let manager = HotkeyManager(backend: backend)
        try manager.register(optionD, for: .translateSelection) {}
        try manager.register(optionShiftD, for: .translateClipboard) {}
        manager.unregisterAll()
        #expect(backend.registered.isEmpty)
        #expect(manager.binding(for: .translateSelection) == nil)
    }

    @Test func revalidateReportsLostBindings() throws {
        let backend = FakeHotkeyBackend()
        let manager = HotkeyManager(backend: backend)
        try manager.register(optionD, for: .translateSelection) {}
        #expect(manager.revalidate().isEmpty)
        backend.taken = [optionD]
        #expect(manager.revalidate() == [.translateSelection])
        #expect(manager.binding(for: .translateSelection) == nil)
    }
}
