# Quy tắc triển khai
- Đọc ADR, SRS và acceptance trước khi code. Mỗi PR gắn ticket và requirement ID.
- Swift + AppKit/SwiftUI; không Electron, không backend bắt buộc. Không thêm dependency nếu chưa có ADR.
- Không polling clipboard, không tự gửi text sang provider khác, không log text/key.
- UI MainActor, I/O async, cancellation và request ID bắt buộc. Mock provider trong test.
- Không tự mở rộng scope. Nếu API chưa xác minh, tạo spike thay vì giả lập thành công.
- Mỗi PR: unit test, build, manual checklist nếu chạm OS API; ghi kết quả thực tế, không bịa benchmark.
- Không copy mã FluentRead khi chưa đánh giá GPL. Không commit secrets.
- Cập nhật docs và ADR nếu đổi contract; không sửa tiêu chí nghiệm thu để hợp thức hóa lỗi.

# Môi trường & lệnh kiểm tra
- Máy chỉ có Command Line Tools (không có Xcode): dùng SwiftPM. `swift build`, `swift test`.
- XCTest không có trong CLT; test viết bằng Swift Testing (`import Testing`). UI test/`xcodebuild` cần cài Xcode.
- CLT đôi khi không resolve plugin TestingMacros ("plugin for module 'TestingMacros' not found"): Package.swift đã thêm `-plugin-path` cho test target; target test mới phải dùng `swiftSettings: testSettings`.
- CLT không có plugin SwiftUIMacros: không dùng `@State`/`#Preview`; trạng thái UI cục bộ đặt trong `UIState` (@Observable) và `Binding(get:set:)`.
- Chạy app: `Scripts/make-app.sh` tạo `build/VietTranslate.app` (ký ad-hoc). Test Keychain thật: `VT_KEYCHAIN_TESTS=1 swift test --filter KeychainSecretStoreTests`.
- Chuỗi UI dùng `tr(vi, en)` trong code vì CLT không biên dịch String Catalog.
- Contract dùng chung nằm ở `Sources/VTCore` (Models, Protocols); đổi contract phải cập nhật docs/06-lld.md.

# Team agent (`.devin/agents/`, nạp khi mở session mới)
| Profile | Model | Vai trò | Phạm vi ghi |
|---|---|---|---|
| vt-coder | sonnet | Viết/sửa code Swift, test | Module được giao trong task |
| vt-doc-reader | claude-haiku-5-5-medium | Đọc spec, checklist nghiệm thu | Read-only |
| vt-researcher | gemini | Tìm/xác minh tài liệu API bên ngoài | Read-only + web |
| vt-designer | gpt | Icon/asset dạng SVG + script | `Assets/` |

# Phân module theo ticket (mỗi coder một module, không sửa chéo)
| Ticket | Module | Nội dung |
|---|---|---|
| VT-011 | Sources/VTCore/Coordinator, Tests/VTCoreTests | TranslationCoordinator (latest-wins, cancel, retry), mock provider |
| VT-012 | Sources/VTPersistence, Tests/VTPersistenceTests | UserDefaults settings có version, Keychain SecretStore |
| VT-015/016 | Sources/VTProviders, Tests/VTProvidersTests | Google Cloud, OpenAI-compatible, prompt, ProviderRegistry, error mapping |
| VT-013 | Sources/VTCapture | AX selection, clipboard, copy fallback, Carbon hotkey |
| VT-010/014/017 | Sources/VietTranslate | App shell, menu bar, popup NSPanel, manual input, settings, login item |
