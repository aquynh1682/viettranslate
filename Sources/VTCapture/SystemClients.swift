import AppKit
import ApplicationServices
import Carbon.HIToolbox
import Foundation

public struct SystemAccessibilityClient: AccessibilityClient {
    public init() {}

    public var isTrusted: Bool { AXIsProcessTrusted() }

    public var isSecureInputActive: Bool { IsSecureEventInputEnabled() }

    @discardableResult
    public func requestTrust() -> Bool {
        AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
    }

    public func focusedSelection() -> AXSelection {
        let system = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(system, 1)
        var focused: CFTypeRef?
        guard AXUIElementCopyAttributeValue(system, kAXFocusedUIElementAttribute as CFString, &focused) == .success,
              let focused, CFGetTypeID(focused) == AXUIElementGetTypeID() else { return .unknown }
        let element = focused as! AXUIElement
        if string(element, kAXSubroleAttribute) == kAXSecureTextFieldSubrole { return .secure }
        guard let text = string(element, kAXSelectedTextAttribute), !text.isEmpty else { return .empty }
        return .text(text)
    }

    private func string(_ element: AXUIElement, _ attribute: String) -> String? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success else { return nil }
        return value as? String
    }
}

public struct SystemPasteboardClient: PasteboardClient {
    static let maxSnapshotBytes = 16 * 1024 * 1024

    public init() {}

    public var changeCount: Int { NSPasteboard.general.changeCount }

    public func string() -> String? { NSPasteboard.general.string(forType: .string) }

    public func snapshot() -> PasteboardSnapshot? {
        var total = 0
        var items: [[String: Data]] = []
        for item in NSPasteboard.general.pasteboardItems ?? [] {
            var entry: [String: Data] = [:]
            for type in item.types {
                guard let data = item.data(forType: type) else { return nil }
                total += data.count
                guard total <= Self.maxSnapshotBytes else { return nil }
                entry[type.rawValue] = data
            }
            items.append(entry)
        }
        return PasteboardSnapshot(items: items)
    }

    public func restore(_ snapshot: PasteboardSnapshot) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        let items = snapshot.items.map { entry in
            let item = NSPasteboardItem()
            for (type, data) in entry { item.setData(data, forType: NSPasteboard.PasteboardType(type)) }
            return item
        }
        if !items.isEmpty { pasteboard.writeObjects(items) }
    }
}

public struct SystemFrontmostAppClient: FrontmostAppClient {
    public init() {}

    public func frontmost() -> FrontmostApp? {
        NSWorkspace.shared.frontmostApplication.map { FrontmostApp(pid: $0.processIdentifier, bundleID: $0.bundleIdentifier) }
    }

    public func sendCopy() {
        let source = CGEventSource(stateID: .privateState)
        for keyDown in [true, false] {
            let event = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(kVK_ANSI_C), keyDown: keyDown)
            event?.flags = .maskCommand
            event?.post(tap: .cgAnnotatedSessionEventTap)
        }
    }
}
