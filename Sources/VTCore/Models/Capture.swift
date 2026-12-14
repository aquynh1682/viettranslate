import Foundation

public enum CaptureMethod: String, Sendable, Equatable {
    case accessibility, copyFallback, clipboard, manual
}

public struct CapturedText: Sendable, Equatable {
    public let text: String
    public let sourceAppID: String?
    public let method: CaptureMethod

    public init(text: String, sourceAppID: String? = nil, method: CaptureMethod) {
        self.text = text
        self.sourceAppID = sourceAppID
        self.method = method
    }
}

public struct CaptureContext: Sendable, Equatable {
    public enum Source: Sendable, Equatable { case selection, clipboard }
    public let source: Source
    public let allowCopyFallback: Bool

    public init(source: Source, allowCopyFallback: Bool = false) {
        self.source = source
        self.allowCopyFallback = allowCopyFallback
    }
}

public enum PanelState: Sendable, Equatable {
    case idle
    case capturing
    case loading(requestID: UUID, source: String)
    case success(requestID: UUID, source: String, result: TranslationResult)
    case error(TranslationError, source: String?)
    case cancelled
}
