import Foundation
import VTCore

@MainActor
public protocol HotkeyBackend: AnyObject {
    var onHotkey: (@MainActor (UInt32) -> Void)? { get set }
    func register(_ binding: HotkeyBinding, id: UInt32) throws
    func unregister(id: UInt32)
}

@MainActor
public final class HotkeyManager: HotkeyRegistrar {
    private struct Entry {
        var id: UInt32
        var binding: HotkeyBinding
        var handler: @MainActor () -> Void
    }

    private let backend: any HotkeyBackend
    private var entries: [HotkeyAction: Entry] = [:]
    private var nextID: UInt32 = 1

    public init(backend: any HotkeyBackend) {
        self.backend = backend
        backend.onHotkey = { [weak self] id in
            self?.entries.values.first { $0.id == id }?.handler()
        }
    }

    public func binding(for action: HotkeyAction) -> HotkeyBinding? {
        entries[action]?.binding
    }

    // Đăng ký binding mới trước; chỉ gỡ binding cũ khi thành công, nên lỗi giữ nguyên binding trước đó.
    public func register(_ binding: HotkeyBinding, for action: HotkeyAction, handler: @escaping @MainActor () -> Void) throws {
        if entries.contains(where: { $0.key != action && $0.value.binding == binding }) { throw HotkeyError.conflict }
        if entries[action]?.binding == binding {
            entries[action]?.handler = handler
            return
        }
        let id = nextID
        try backend.register(binding, id: id)
        nextID += 1
        if let old = entries[action] { backend.unregister(id: old.id) }
        entries[action] = Entry(id: id, binding: binding, handler: handler)
    }

    public func unregister(_ action: HotkeyAction) {
        if let entry = entries.removeValue(forKey: action) { backend.unregister(id: entry.id) }
    }

    public func unregisterAll() {
        entries.values.forEach { backend.unregister(id: $0.id) }
        entries = [:]
    }

    // Sau khi wake: đăng ký lại toàn bộ, trả về các action không đăng ký lại được.
    @discardableResult
    public func revalidate() -> [HotkeyAction] {
        var failed: [HotkeyAction] = []
        for (action, entry) in entries {
            backend.unregister(id: entry.id)
            do { try backend.register(entry.binding, id: entry.id) } catch {
                entries[action] = nil
                failed.append(action)
            }
        }
        return failed
    }
}
