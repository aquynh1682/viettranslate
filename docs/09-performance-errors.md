# Performance & error handling
## Budgets (targets, not measurements)
Idle CPU near 0%, app RSS 20–50MB aspirational, popup loading p95 <=150ms after hotkey, no network idle, app bundle 5–20MB aspirational excluding models. Measure Release build on Apple Silicon and Intel if supported; report OS, hardware, sample size, RSS and footprint separately. 30 warm and 10 cold invocations; 10-minute idle; 100 repeated translations for leak check. Network latency separate from UI latency.
## Error taxonomy
| Code | UI action |
|---|---|
| permissionDenied | Explain + manual input |
| noSelection | Select text or clipboard |
| secureInput | Refuse capture |
| focusChanged | Retry selection |
| clipboardUnsafe | Manual input |
| invalidConfig/auth | Open engine settings |
| unsupportedPair/inputTooLong | Change pair or shorten text |
| rateLimited | Show wait, retry when allowed |
| timeout/network | Retry manually |
| invalidResponse | Change provider or retry |
| cancelled | Quiet close |
Never show raw response bodies or keys. No automatic fallback to a different provider. Use bounded tasks, no periodic clipboard polling. Instruments Allocations/Time Profiler and Activity Monitor for QA.
