import Carbon.HIToolbox
import Foundation
import VTCore

@MainActor
public final class CarbonHotkeyBackend: HotkeyBackend {
    private static let signature: OSType = 0x5654_484B // 'VTHK'

    public var onHotkey: (@MainActor (UInt32) -> Void)?
    private var refs: [UInt32: EventHotKeyRef] = [:]
    private var handlerRef: EventHandlerRef?

    public init() {}

    public func register(_ binding: HotkeyBinding, id: UInt32) throws {
        guard binding.carbonModifiers & UInt32(cmdKey | optionKey | controlKey) != 0 else { throw HotkeyError.unavailable }
        guard !Self.isReservedBySystem(binding) else { throw HotkeyError.conflict }
        try installHandlerIfNeeded()
        var ref: EventHotKeyRef?
        let status = RegisterEventHotKey(binding.keyCode, binding.carbonModifiers, EventHotKeyID(signature: Self.signature, id: id), GetEventDispatcherTarget(), 0, &ref)
        guard status == noErr, let ref else {
            throw status == OSStatus(eventHotKeyExistsErr) ? HotkeyError.conflict : HotkeyError.unavailable
        }
        refs[id] = ref
    }

    public func unregister(id: UInt32) {
        if let ref = refs.removeValue(forKey: id) { UnregisterEventHotKey(ref) }
    }

    private func installHandlerIfNeeded() throws {
        guard handlerRef == nil else { return }
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let status = InstallEventHandler(GetEventDispatcherTarget(), { _, event, userData in
            var hotkeyID = EventHotKeyID()
            let status = GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil, MemoryLayout<EventHotKeyID>.size, nil, &hotkeyID)
            guard status == noErr, let userData else { return OSStatus(eventNotHandledErr) }
            let id = hotkeyID.id
            MainActor.assumeIsolated {
                Unmanaged<CarbonHotkeyBackend>.fromOpaque(userData).takeUnretainedValue().onHotkey?(id)
            }
            return noErr
        }, 1, &spec, Unmanaged.passUnretained(self).toOpaque(), &handlerRef)
        guard status == noErr else { throw HotkeyError.unavailable }
    }

    private static func isReservedBySystem(_ binding: HotkeyBinding) -> Bool {
        var unmanaged: Unmanaged<CFArray>?
        guard CopySymbolicHotKeys(&unmanaged) == noErr, let hotkeys = unmanaged?.takeRetainedValue() as? [[String: Any]] else { return false }
        return hotkeys.contains { entry in
            entry[kHISymbolicHotKeyEnabled as String] as? Bool == true
                && (entry[kHISymbolicHotKeyCode as String] as? NSNumber)?.uint32Value == binding.keyCode
                && (entry[kHISymbolicHotKeyModifiers as String] as? NSNumber)?.uint32Value == binding.carbonModifiers
        }
    }

    deinit {
        MainActor.assumeIsolated {
            refs.values.forEach { UnregisterEventHotKey($0) }
            if let handlerRef { RemoveEventHandler(handlerRef) }
        }
    }
}
