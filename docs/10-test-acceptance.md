# Test plan & acceptance
| Test | Given / When / Then |
|---|---|
| T01 F01 | Launch → status item visible, no Dock; quit unregisters |
| T02 F02 | Conflicting shortcut → reject, previous binding remains |
| T03 F03 | AX granted + selected text → correct capture |
| T04 F03 | AX denied → manual path, no cloud request |
| T05 F03 | Secure field → no capture or copy fallback |
| T06 F03 | Clipboard changed externally → do not overwrite new data |
| T07 F04 | Empty clipboard → no provider call |
| T08 F05 | Two requests out of order → only newest shown |
| T09 F05 | Secondary display edge → panel within visibleFrame |
| T10 F06 | 401/429/500/timeout/malformed JSON → typed error |
| T11 F07 | Restart → vi and profile persisted |
| T12 F08 | Source includes prompt injection → no tool execution |
| T13 F09 | Login requires approval → accurate OS status |
| T14 F21 | Manual text with AX denied → translates |
| T15 security | Inspect config/logs → no API key or source text |
| T16 performance | Idle 10 min → no periodic capture/network |
| T17 accessibility | Keyboard + VoiceOver → controls reachable |
| T18 Unicode | Vietnamese/emoji/code/RTL → no corrupt characters |
## Compatibility matrix
Manual test Safari, Chrome, Notes, TextEdit, Terminal, VS Code, Preview PDF, password fields. Record AX direct / copy fallback / manual only, OS version and actual result. No promise all apps support selection. Test multi-monitor, dark mode, sleep/wake, offline, proxy, locked Keychain.
## Automation
XCTest unit for coordinator, provider parsing, config migration, error mapping; URLProtocol stub for HTTP; UI tests for settings/manual; OS permissions and focus verified manually on clean account. No paid API required for CI.
## Release gate
All P1 acceptance tests pass or documented blocker with explicit scope decision; no P0/P1 security defects; signing/notarization verified on clean Mac; benchmark report attached. Tests currently unexecuted.
## Kết quả P1 (2026-12-14, macOS 27.2 arm64, Swift 6.4.2, Command Line Tools)
`swift test`: 75 test tự động pass, 1 test Keychain bỏ qua mặc định (Swift Testing, không dùng XCTest vì CLT không có). Trạng thái: **Auto** = có test tự động pass; **Logic** = logic có test với test double, hành vi OS thật chưa kiểm; **Chưa** = chưa kiểm.
| Test | Trạng thái | Bằng chứng / việc còn lại |
|---|---|---|
| T01 | Chưa (smoke) | Chạy `build/VietTranslate.app`: process sống, thoát sạch qua AppleScript quit; chưa quan sát status item/Dock bằng mắt |
| T02 | Logic | `HotkeyManagerTests`; Carbon thật chưa kiểm. Carbon không báo xung đột với mọi app khác, chỉ bắt được trùng nội bộ và phím tắt hệ thống |
| T03–T06 | Logic | `SelectionCaptureTests`; AX/Cmd+C/clipboard thật chưa kiểm trên ma trận app |
| T07 | Logic | `emptyClipboardIsAnError`; app gọi `coordinator.fail`, không submit |
| T08 | Auto | `latestWinsWhenResponsesArriveOutOfOrder`, `cancelDiscardsLateResult` |
| T09 | Logic | `PanelPlacementTests` (toạ độ âm, góc màn hình); chưa thử màn hình phụ thật |
| T10 | Auto | `mapsStatus`, `malformedBodyIsInvalidResponse`, `timeoutPropagates` cho cả hai adapter (stub transport) |
| T11 | Auto | `persistsLanguageAndProfileAcrossInstances` (UserDefaults suite tạm) |
| T12 | Auto | `sourceIsIsolatedFromSystemPromptAndNoToolsAreOffered`, `toolCallResponseWithoutTextIsInvalidResponse` |
| T13 | Chưa | `SMAppService.mainApp` cần bundle đã ký; UI hiển thị enabled/requiresApproval/notRegistered/notFound |
| T14 | Chưa | Cửa sổ dịch thủ công không đi qua capture; chưa thử tay |
| T15 | Auto (config) | `storedConfigHasNoSecretFields`; app không ghi log. Chưa soát log hệ thống |
| T16 | Chưa (smoke) | Idle 20 giây: 0.0% CPU; chưa đo 10 phút, chưa theo dõi network |
| T17 | Chưa | Có accessibility label cho nút icon; chưa thử VoiceOver |
| T18 | Auto | `unicodeSurvivesRoundTrip` (tiếng Việt, emoji ZWJ, RTL, dấu tổ hợp, code) |

Keychain: `VT_KEYCHAIN_TESTS=1 swift test --filter KeychainSecretStoreTests` pass trên login keychain (mặc định bỏ qua để không đụng Keychain).
Số đo smoke (bản release, 1 mẫu, không phải benchmark): RSS ~68–76 MB sau khi mở, cao hơn mục tiêu 20–50 MB.

### Manual checklist (chưa thực hiện)
- [ ] T01: status item hiện, không có icon Dock, Quit gỡ hotkey.
- [ ] T02: đổi phím trong Settings › Phím tắt, thử phím trùng phím hệ thống.
- [ ] T03–T06: Safari, Chrome, Notes, TextEdit, Terminal, VS Code, Preview PDF, trường mật khẩu; ghi AX trực tiếp / copy fallback / chỉ thủ công.
- [ ] Cmd+C tổng hợp khi còn giữ Option của hotkey (dùng `CGEventSource(.privateState)`).
- [ ] T09: popup ở mép màn hình phụ, Spaces, fullscreen; popup không lấy focus; Esc khi panel active; click ngoài đóng trừ khi ghim.
- [ ] T13: bật/tắt mở cùng lúc đăng nhập từ bundle đã ký.
- [ ] T14, T17: dịch thủ công khi từ chối AX; bàn phím + VoiceOver.
- [ ] Gọi thật Google Cloud và một endpoint OpenAI-compatible bằng key của người dùng; Keychain bị khóa; offline; sleep/wake.
