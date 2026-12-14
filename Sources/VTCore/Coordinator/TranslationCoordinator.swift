import Foundation

public struct TranslationInput: Sendable, Equatable {
    public let text: String
    public let source: String?
    public let target: String
    public let profileID: UUID

    public init(text: String, source: String? = nil, target: String, profileID: UUID) {
        self.text = text
        self.source = source
        self.target = target
        self.profileID = profileID
    }
}

public actor TranslationCoordinator {
    public typealias Sleep = @Sendable (TimeInterval) async throws -> Void

    public nonisolated let states: AsyncStream<PanelState>
    public private(set) var state: PanelState = .idle

    private let continuation: AsyncStream<PanelState>.Continuation
    private let resolver: any ProviderResolving
    private let deadline: TimeInterval
    private let retryDelay: TimeInterval
    private let sleep: Sleep
    private let now: @Sendable () -> Date
    private var generation = 0
    private var tasks: [Int: Task<Void, Never>] = [:]
    private var lastInput: TranslationInput?

    public init(
        resolver: any ProviderResolving,
        deadline: TimeInterval = TranslationLimits.defaultTimeout,
        retryDelay: TimeInterval = 0.5,
        sleep: @escaping Sleep = { try await Task.sleep(nanoseconds: UInt64(max(0, $0) * 1_000_000_000)) },
        now: @escaping @Sendable () -> Date = { Date() }
    ) {
        (states, continuation) = AsyncStream.makeStream(of: PanelState.self, bufferingPolicy: .unbounded)
        self.resolver = resolver
        self.deadline = deadline
        self.retryDelay = retryDelay
        self.sleep = sleep
        self.now = now
    }

    deinit { continuation.finish() }

    @discardableResult
    public func submit(_ input: TranslationInput) -> UUID {
        let gen = supersede()
        lastInput = input
        let request = TranslationRequest(text: input.text, source: input.source, target: input.target, profileID: input.profileID)
        guard !input.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            emit(.error(.noSelection, source: nil))
            return request.id
        }
        emit(.loading(requestID: request.id, source: input.text))
        tasks[gen] = Task { await self.run(request, generation: gen) }
        return request.id
    }

    @discardableResult
    public func retry() -> UUID? {
        lastInput.map { submit($0) }
    }

    public func cancel() {
        let wasPending = isPending
        supersede()
        if wasPending { emit(.cancelled) }
    }

    public func beginCapture() {
        supersede()
        lastInput = nil
        emit(.capturing)
    }

    public func fail(_ error: TranslationError) {
        supersede()
        lastInput = nil
        emit(error == .cancelled ? .cancelled : .error(error, source: nil))
    }

    func settle() async {
        while let task = tasks.values.first { await task.value }
    }

    private var isPending: Bool {
        switch state {
        case .loading, .capturing: true
        default: false
        }
    }

    @discardableResult
    private func supersede() -> Int {
        tasks[generation]?.cancel()
        generation += 1
        return generation
    }

    private func emit(_ newState: PanelState) {
        state = newState
        continuation.yield(newState)
    }

    private func run(_ request: TranslationRequest, generation gen: Int) async {
        let outcome: PanelState
        do {
            outcome = .success(requestID: request.id, source: request.text, result: try await perform(request))
        } catch {
            let mapped = Self.map(error)
            outcome = mapped == .cancelled ? .cancelled : .error(mapped, source: request.text)
        }
        tasks[gen] = nil
        guard gen == generation else { return }
        emit(outcome)
    }

    private func perform(_ request: TranslationRequest) async throws -> TranslationResult {
        let start = now()
        let provider = try await resolver.resolve(profileID: request.profileID)
        let capabilities = provider.capabilities
        guard request.text.count <= capabilities.maxInput else {
            throw TranslationError.inputTooLong(limit: capabilities.maxInput)
        }
        if let targets = capabilities.supportedTargets, !targets.contains(request.target) {
            throw TranslationError.unsupportedPair
        }
        if request.source == nil, !capabilities.autoDetect {
            throw TranslationError.unsupportedPair
        }
        var retried = false
        while true {
            try Task.checkCancellation()
            do {
                let result = try await provider.translate(request)
                try Task.checkCancellation()
                guard !result.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                    throw TranslationError.invalidResponse
                }
                return result
            } catch let error as TranslationError where error.isTransient && !retried {
                retried = true
                var delay = retryDelay
                if case .rateLimited(let retryAfter?) = error { delay = retryAfter }
                guard now().timeIntervalSince(start) + delay < deadline else { throw error }
                try await sleep(delay)
            }
        }
    }

    static func map(_ error: any Error) -> TranslationError {
        switch error {
        case let error as TranslationError: error
        case is CancellationError: .cancelled
        case let error as URLError:
            switch error.code {
            case .cancelled: .cancelled
            case .timedOut: .timeout
            default: .network
            }
        default: .invalidResponse
        }
    }
}
