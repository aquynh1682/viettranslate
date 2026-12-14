import AppKit
import Observation
import SwiftUI
import Carbon.HIToolbox
import ServiceManagement
import VTCore

@MainActor
enum L10n {
    static var locale = "vi"
}

@MainActor
func tr(_ vi: String, _ en: String) -> String {
    L10n.locale == "en" ? en : vi
}

enum Languages {
    static let codes = ["vi", "en", "ja", "ko", "zh-CN", "zh-TW", "fr", "de", "es", "ru", "th", "id"]

    @MainActor
    static func name(_ code: String) -> String {
        Locale(identifier: L10n.locale).localizedString(forIdentifier: code)?.localizedCapitalized ?? code
    }
}

enum Defaults {
    static let bundleID = "com.viettranslate.app"
    static let shortcuts: [HotkeyAction: HotkeyBinding] = [
        .translateSelection: HotkeyBinding(keyCode: UInt32(kVK_ANSI_D), carbonModifiers: UInt32(optionKey)),
        .translateClipboard: HotkeyBinding(keyCode: UInt32(kVK_ANSI_D), carbonModifiers: UInt32(optionKey | shiftKey)),
    ]
}

enum KeyDisplay {
    private static let special: [Int: String] = [
        kVK_Space: "Space", kVK_Return: "↩", kVK_Tab: "⇥", kVK_Delete: "⌫", kVK_Escape: "⎋",
        kVK_LeftArrow: "←", kVK_RightArrow: "→", kVK_UpArrow: "↑", kVK_DownArrow: "↓",
        kVK_F1: "F1", kVK_F2: "F2", kVK_F3: "F3", kVK_F4: "F4", kVK_F5: "F5", kVK_F6: "F6",
        kVK_F7: "F7", kVK_F8: "F8", kVK_F9: "F9", kVK_F10: "F10", kVK_F11: "F11", kVK_F12: "F12",
    ]

    static func string(_ binding: HotkeyBinding) -> String {
        var result = ""
        if binding.carbonModifiers & UInt32(controlKey) != 0 { result += "⌃" }
        if binding.carbonModifiers & UInt32(optionKey) != 0 { result += "⌥" }
        if binding.carbonModifiers & UInt32(shiftKey) != 0 { result += "⇧" }
        if binding.carbonModifiers & UInt32(cmdKey) != 0 { result += "⌘" }
        return result + keyName(binding.keyCode)
    }

    static func carbonModifiers(_ flags: NSEvent.ModifierFlags) -> UInt32 {
        var result = 0
        if flags.contains(.control) { result |= controlKey }
        if flags.contains(.option) { result |= optionKey }
        if flags.contains(.shift) { result |= shiftKey }
        if flags.contains(.command) { result |= cmdKey }
        return UInt32(result)
    }

    static func keyName(_ keyCode: UInt32) -> String {
        if let name = special[Int(keyCode)] { return name }
        guard let source = TISCopyCurrentASCIICapableKeyboardLayoutInputSource()?.takeRetainedValue(),
              let pointer = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) else { return "#\(keyCode)" }
        let data = Unmanaged<CFData>.fromOpaque(pointer).takeUnretainedValue() as Data
        var deadKeys: UInt32 = 0
        var length = 0
        var chars = [UniChar](repeating: 0, count: 4)
        let status = data.withUnsafeBytes { bytes in
            UCKeyTranslate(bytes.bindMemory(to: UCKeyboardLayout.self).baseAddress, UInt16(keyCode), UInt16(kUCKeyActionDisplay), 0, UInt32(LMGetKbdType()), OptionBits(kUCKeyTranslateNoDeadKeysBit), &deadKeys, chars.count, &length, &chars)
        }
        guard status == noErr, length > 0 else { return "#\(keyCode)" }
        return String(utf16CodeUnits: chars, count: length).uppercased()
    }
}

enum LoginItemStatus: Equatable {
    case enabled, requiresApproval, notRegistered, notFound
}

@MainActor
enum LoginItem {
    static var status: LoginItemStatus {
        switch SMAppService.mainApp.status {
        case .enabled: .enabled
        case .requiresApproval: .requiresApproval
        case .notRegistered: .notRegistered
        case .notFound: .notFound
        @unknown default: .notFound
        }
    }

    static func setEnabled(_ enabled: Bool) throws {
        if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
    }
}

// CLT không có plugin SwiftUIMacros nên không dùng được @State; trạng thái UI cục bộ nằm ở đây.
@MainActor @Observable
final class UIState {
    var showOriginal = false
    var manualText = ""
    var draft: ProviderProfile?
    var secret = ""
    var testStatus: String?
    var testing = false
    var confirmDelete = false
    var saveFailed = false
    var confirmClear = false
    var recording: HotkeyAction?
    @ObservationIgnored var recorderMonitor: Any?

    func bind<Value>(_ keyPath: ReferenceWritableKeyPath<UIState, Value>) -> Binding<Value> {
        Binding(get: { self[keyPath: keyPath] }, set: { self[keyPath: keyPath] = $0 })
    }
}
