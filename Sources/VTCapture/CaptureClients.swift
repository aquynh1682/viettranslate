import Foundation

public enum AXSelection: Sendable, Equatable {
    case text(String)
    case empty
    case secure
    case unknown
}

public protocol AccessibilityClient: Sendable {
    var isTrusted: Bool { get }
    var isSecureInputActive: Bool { get }
    func focusedSelection() -> AXSelection
}

public struct PasteboardSnapshot: Sendable, Equatable {
    public var items: [[String: Data]]

    public init(items: [[String: Data]]) {
        self.items = items
    }
}

public protocol PasteboardClient: Sendable {
    var changeCount: Int { get }
    func string() -> String?
    // nil khi không snapshot an toàn được (dữ liệu promised, quá lớn).
    func snapshot() -> PasteboardSnapshot?
    func restore(_ snapshot: PasteboardSnapshot)
}

public struct FrontmostApp: Sendable, Equatable {
    public let pid: Int32
    public let bundleID: String?

    public init(pid: Int32, bundleID: String?) {
        self.pid = pid
        self.bundleID = bundleID
    }
}

public protocol FrontmostAppClient: Sendable {
    func frontmost() -> FrontmostApp?
    func sendCopy()
}
