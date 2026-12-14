import Foundation
import Testing
@testable import VTCore

final class MockProvider: TranslationProvider, @unchecked Sendable {
    typealias Handler = @Sendable (TranslationRequest, Int) async throws -> TranslationResult

    let id = "mock"
    let capabilities: ProviderCapabilities
    private let lock = NSLock()
    private var _requests: [TranslationRequest] = []
    private let handler: Handler

    init(capabilities: ProviderCapabilities = ProviderCapabilities(), handler: @escaping Handler = { request, _ in
        TranslationResult(text: "vi:" + request.text, providerID: "mock")
    }) {
        self.capabilities = capabilities
        self.handler = handler
    }

    var requests: [TranslationRequest] { lock.withLock { _requests } }

    func translate(_ request: TranslationRequest) async throws -> TranslationResult {
        let attempt = lock.withLock {
            _requests.append(request)
            return _requests.count
        }
        return try await handler(request, attempt)
    }
}

struct MockResolver: ProviderResolving {
    var provider: MockProvider?
    func resolve(profileID: UUID) async throws -> any TranslationProvider {
        guard let provider else { throw TranslationError.invalidConfig }
        return provider
    }
}

actor Gate {
    private var waiters: [CheckedContinuation<Void, Never>] = []
    private var open = false
    func wait() async {
        if open { return }
        await withCheckedContinuation { waiters.append($0) }
    }
    func release() {
        open = true
        waiters.forEach { $0.resume() }
        waiters = []
    }
}

final class Recorder: @unchecked Sendable {
    private let lock = NSLock()
    private var _delays: [TimeInterval] = []
    var delays: [TimeInterval] { lock.withLock { _delays } }
    func record(_ delay: TimeInterval) { lock.withLock { _delays.append(delay) } }
}

private let profileID = UUID()

private func input(_ text: String) -> TranslationInput {
    TranslationInput(text: text, target: "vi", profileID: profileID)
}

private func makeCoordinator(_ provider: MockProvider?, deadline: TimeInterval = 20, recorder: Recorder = Recorder()) -> TranslationCoordinator {
    TranslationCoordinator(resolver: MockResolver(provider: provider), deadline: deadline, sleep: { recorder.record($0) })
}

private func drain(_ coordinator: TranslationCoordinator, count: Int) async -> [PanelState] {
    var collected: [PanelState] = []
    for await state in coordinator.states {
        collected.append(state)
        if collected.count == count { break }
    }
    return collected
}

@Suite struct CoordinatorTests {
    @Test func successEmitsLoadingThenResult() async {
        let provider = MockProvider()
        let coordinator = makeCoordinator(provider)
        let id = await coordinator.submit(input("hello"))
        await coordinator.settle()
        let states = await drain(coordinator, count: 2)
        #expect(states == [
            .loading(requestID: id, source: "hello"),
            .success(requestID: id, source: "hello", result: TranslationResult(text: "vi:hello", providerID: "mock")),
        ])
        #expect(provider.requests.map(\.id) == [id])
    }

    // T08: hai request trả về sai thứ tự, chỉ request mới nhất được hiển thị.
    @Test func latestWinsWhenResponsesArriveOutOfOrder() async {
        let gate = Gate()
        let provider = MockProvider { request, _ in
            if request.text == "old" { await gate.wait() }
            return TranslationResult(text: "vi:" + request.text, providerID: "mock")
        }
        let coordinator = makeCoordinator(provider)
        let oldID = await coordinator.submit(input("old"))
        while provider.requests.isEmpty { await Task.yield() }
        let newID = await coordinator.submit(input("new"))
        while provider.requests.count < 2 { await Task.yield() }
        await gate.release()
        await coordinator.settle()

        let final = await coordinator.state
        #expect(final == .success(requestID: newID, source: "new", result: TranslationResult(text: "vi:new", providerID: "mock")))
        let states = await drain(coordinator, count: 3)
        #expect(states.first == .loading(requestID: oldID, source: "old"))
        #expect(!states.contains { if case .success(let id, _, _) = $0 { id == oldID } else { false } })
    }

    @Test func cancelDiscardsLateResult() async {
        let gate = Gate()
        let provider = MockProvider { request, _ in
            await gate.wait()
            return TranslationResult(text: "late", providerID: "mock")
        }
        let coordinator = makeCoordinator(provider)
        await coordinator.submit(input("hello"))
        while provider.requests.isEmpty { await Task.yield() }
        await coordinator.cancel()
        await gate.release()
        await coordinator.settle()
        #expect(await coordinator.state == .cancelled)
    }

    @Test func retryUsesSameInputWithNewID() async {
        let provider = MockProvider { _, attempt in
            if attempt == 1 { throw TranslationError.auth }
            return TranslationResult(text: "ok", providerID: "mock")
        }
        let coordinator = makeCoordinator(provider)
        let first = await coordinator.submit(input("hello"))
        await coordinator.settle()
        #expect(await coordinator.state == .error(.auth, source: "hello"))
        let second = await coordinator.retry()
        await coordinator.settle()
        #expect(second != nil && second != first)
        #expect(provider.requests.map(\.text) == ["hello", "hello"])
        #expect(await coordinator.state == .success(requestID: second!, source: "hello", result: TranslationResult(text: "ok", providerID: "mock")))
    }

    @Test func transientErrorRetriedOnce() async {
        let recorder = Recorder()
        let provider = MockProvider { _, _ in throw TranslationError.network }
        let coordinator = makeCoordinator(provider, recorder: recorder)
        await coordinator.submit(input("hello"))
        await coordinator.settle()
        #expect(provider.requests.count == 2)
        #expect(recorder.delays.count == 1)
        #expect(await coordinator.state == .error(.network, source: "hello"))
    }

    @Test func rateLimitHonorsRetryAfterWithinDeadline() async {
        let recorder = Recorder()
        let provider = MockProvider { _, attempt in
            if attempt == 1 { throw TranslationError.rateLimited(retryAfter: 3) }
            return TranslationResult(text: "ok", providerID: "mock")
        }
        let coordinator = makeCoordinator(provider, recorder: recorder)
        await coordinator.submit(input("hello"))
        await coordinator.settle()
        #expect(recorder.delays == [3])
        #expect(provider.requests.count == 2)
    }

    @Test func rateLimitBeyondDeadlineIsNotRetried() async {
        let recorder = Recorder()
        let provider = MockProvider { _, _ in throw TranslationError.rateLimited(retryAfter: 60) }
        let coordinator = makeCoordinator(provider, recorder: recorder)
        await coordinator.submit(input("hello"))
        await coordinator.settle()
        #expect(provider.requests.count == 1)
        #expect(recorder.delays.isEmpty)
        #expect(await coordinator.state == .error(.rateLimited(retryAfter: 60), source: "hello"))
    }

    // T10: lỗi provider giữ nguyên kiểu, lỗi không transient không retry.
    @Test(arguments: [TranslationError.auth, .invalidResponse, .invalidConfig, .unsupportedPair])
    func permanentErrorsAreTypedAndNotRetried(error: TranslationError) async {
        let provider = MockProvider { _, _ in throw error }
        let coordinator = makeCoordinator(provider)
        await coordinator.submit(input("hello"))
        await coordinator.settle()
        #expect(provider.requests.count == 1)
        #expect(await coordinator.state == .error(error, source: "hello"))
    }

    @Test func untypedErrorsAreMapped() {
        #expect(TranslationCoordinator.map(URLError(.timedOut)) == .timeout)
        #expect(TranslationCoordinator.map(URLError(.notConnectedToInternet)) == .network)
        #expect(TranslationCoordinator.map(CancellationError()) == .cancelled)
        #expect(TranslationCoordinator.map(DecodingError.dataCorrupted(.init(codingPath: [], debugDescription: ""))) == .invalidResponse)
    }

    @Test func blankInputNeverReachesProvider() async {
        let provider = MockProvider()
        let coordinator = makeCoordinator(provider)
        await coordinator.submit(input("  \n"))
        await coordinator.settle()
        #expect(provider.requests.isEmpty)
        #expect(await coordinator.state == .error(.noSelection, source: nil))
    }

    @Test func inputOverProviderLimitIsRejectedWithoutTruncation() async {
        let provider = MockProvider(capabilities: ProviderCapabilities(maxInput: 5))
        let coordinator = makeCoordinator(provider)
        await coordinator.submit(input("123456"))
        await coordinator.settle()
        #expect(provider.requests.isEmpty)
        #expect(await coordinator.state == .error(.inputTooLong(limit: 5), source: "123456"))
    }

    @Test func unsupportedTargetIsRejected() async {
        let provider = MockProvider(capabilities: ProviderCapabilities(supportedTargets: ["en"]))
        let coordinator = makeCoordinator(provider)
        await coordinator.submit(input("hello"))
        await coordinator.settle()
        #expect(provider.requests.isEmpty)
        #expect(await coordinator.state == .error(.unsupportedPair, source: "hello"))
    }

    @Test func missingProviderIsInvalidConfig() async {
        let coordinator = makeCoordinator(nil)
        await coordinator.submit(input("hello"))
        await coordinator.settle()
        #expect(await coordinator.state == .error(.invalidConfig, source: "hello"))
    }

    @Test func emptyProviderResultIsInvalidResponse() async {
        let provider = MockProvider { _, _ in TranslationResult(text: " ", providerID: "mock") }
        let coordinator = makeCoordinator(provider)
        await coordinator.submit(input("hello"))
        await coordinator.settle()
        #expect(await coordinator.state == .error(.invalidResponse, source: "hello"))
    }

    @Test func captureFailureCancelsPendingAndSkipsProvider() async {
        let gate = Gate()
        let provider = MockProvider { _, _ in
            await gate.wait()
            return TranslationResult(text: "late", providerID: "mock")
        }
        let coordinator = makeCoordinator(provider)
        await coordinator.submit(input("hello"))
        while provider.requests.isEmpty { await Task.yield() }
        await coordinator.fail(.permissionDenied)
        await gate.release()
        await coordinator.settle()
        #expect(provider.requests.count == 1)
        #expect(await coordinator.state == .error(.permissionDenied, source: nil))
        #expect(await coordinator.retry() == nil)
    }
}
