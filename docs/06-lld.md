# Low-level design
| Component | Contract | Failure |
|---|---|---|
| HotkeyRegistrar | register/unregister binding | conflict, unavailable |
| CaptureService | capture(context) async -> CapturedText | permission, empty, secure, focus changed |
| TranslationCoordinator | submit/cancel/retry | typed domain errors |
| ProviderRegistry | resolve(profileID) | missing/disabled provider |
| PanelController | show(anchor,state)/dismiss | screen unavailable: center active screen |
| SettingsStore | load/save(versioned config) | invalid config, migration failure |
| SecretStore | read/write/delete(profileID) | keychain locked/denied |
## Domain models
CapturedText(text, sourceAppID, method); Request(id, text, source?, target, profileID, promptVersion); Result(text, detectedLanguage?, providerID); PanelState enum. Never persist sourceAppID in history by default.
## Suggested Swift layout
App/, Core/{Models,Coordinator,Protocols}, Capture/{AX,Clipboard}, Providers/{GoogleCloud,OpenAICompatible}, Persistence/{Settings,Keychain}, Features/{MenuBar,Popup,Settings,Manual}, Tests/{Unit,Integration,UI}. P2 folders added when needed.
## Lifecycle
Initialize config, register hotkeys, create status item; lazy panel and network session. On settings change validate then atomically swap profile. On quit cancel, release panel and observers. Test doubles for clock, clipboard, AX, HTTP transport.
## Edge cases
App switches during capture: abort; empty result: error; invalid Unicode response: decode error; display disconnect: reposition; wake: validate registration; no provider: open setup. Never interpret source as executable instructions.
## Triển khai P1 (SwiftPM, cập nhật 2026-12-14)
Layout thực tế: `Sources/VTCore/{Models,Protocols,Coordinator,Presentation}`, `VTProviders`, `VTPersistence`, `VTCapture`, `VietTranslate` (app). Khác layout gợi ý vì máy chỉ có Command Line Tools.
| Component | API thực tế | Ghi chú |
|---|---|---|
| TranslationCoordinator (actor) | `submit(TranslationInput) -> UUID`, `retry() -> UUID?`, `cancel()`, `beginCapture()`, `fail(TranslationError)`, `states: AsyncStream<PanelState>` | Latest-wins bằng generation token; tối đa 1 retry cho lỗi transient, tôn trọng Retry-After trong deadline 20s; `beginCapture`/`fail` xóa input cũ nên `retry` không dịch lại văn bản trước đó |
| ProviderRegistry (actor) | `resolve(profileID)`, `update(profiles:)`, `testConnection(profile:secret:target:)` | Thiếu profile → `invalidConfig`; thiếu key/Keychain lỗi → `auth` |
| HTTPTransport | `send(URLRequest) -> (Data, HTTPURLResponse)` | `URLSessionTransport` dùng session ephemeral; stub trong test |
| SettingsStore | `UserDefaultsSettingsStore`; lỗi `SettingsError.invalidConfig/migrationFailed(from:)` | Dữ liệu hỏng hoặc schema mới hơn không bị ghi đè khi load; migrate giữ bản backup `settings.backup` |
| SecretStore | `KeychainSecretStore(service:)`; lỗi `SecretStoreError.locked/denied/unexpected` | Generic password, account = profile UUID |
| CaptureService | `SelectionCaptureService` + `AccessibilityClient`, `PasteboardClient`, `FrontmostAppClient` | Không xác định được phần tử focus → không dùng copy fallback (`clipboardUnsafe`) |
| HotkeyRegistrar | `HotkeyManager` + `HotkeyBackend` (`CarbonHotkeyBackend`), `revalidate()` sau wake | Đăng ký binding mới trước rồi mới gỡ binding cũ |
| PanelController | `show(at:)`/`dismiss()`, `PanelPlacement.origin/centered/clamp` (VTCore, thuần CoreGraphics) | Không tìm thấy màn hình chứa con trỏ → căn giữa màn hình chính |
