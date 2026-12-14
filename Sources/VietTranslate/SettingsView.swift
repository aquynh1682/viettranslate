import AppKit
import SwiftUI
import VTCore
import VTProviders

struct SettingsView: View {
    let controller: AppController

    var body: some View {
        TabView {
            GeneralTab(controller: controller).tabItem { Label(tr("Chung", "General"), systemImage: "gearshape") }
            LanguagesTab(controller: controller).tabItem { Label(tr("Ngôn ngữ", "Languages"), systemImage: "globe") }
            EnginesTab(controller: controller).tabItem { Label(tr("Engine", "Engines"), systemImage: "server.rack") }
            ShortcutsTab(controller: controller).tabItem { Label(tr("Phím tắt", "Shortcuts"), systemImage: "keyboard") }
            AppearanceTab(controller: controller).tabItem { Label(tr("Giao diện", "Appearance"), systemImage: "paintbrush") }
            PrivacyTab(controller: controller).tabItem { Label(tr("Riêng tư", "Privacy"), systemImage: "hand.raised") }
            AboutTab().tabItem { Label(tr("Giới thiệu", "About"), systemImage: "info.circle") }
        }
        .padding(16)
        .frame(minWidth: 640, minHeight: 460)
        .id(controller.settings.locale)
    }
}

private extension AppController {
    func binding<Value>(_ keyPath: WritableKeyPath<AppSettings, Value>) -> Binding<Value> {
        Binding(get: { self.settings[keyPath: keyPath] }, set: { value in self.update { $0[keyPath: keyPath] = value } })
    }
}

private struct GeneralTab: View {
    let controller: AppController

    var body: some View {
        Form {
            if controller.settingsLoadFailed {
                Label(tr("Không đọc được cấu hình đã lưu; đang dùng mặc định. Cấu hình cũ chỉ bị ghi đè khi bạn thay đổi cài đặt.", "Saved settings could not be read; defaults are in use. The old data is only overwritten when you change a setting."), systemImage: "exclamationmark.triangle")
            }
            Toggle(tr("Mở cùng lúc đăng nhập", "Launch at login"), isOn: Binding(get: { controller.loginStatus == .enabled || controller.loginStatus == .requiresApproval }, set: { controller.setLaunchAtLogin($0) }))
            LabeledContent(tr("Trạng thái hệ thống", "System status")) {
                HStack {
                    Text(loginStatusText)
                    Button(tr("Làm mới", "Refresh")) { controller.refreshLoginStatus() }
                    if controller.loginStatus == .requiresApproval {
                        Button(tr("Mở Mục đăng nhập", "Open Login Items")) {
                            if let url = URL(string: "x-apple.systempreferences:com.apple.LoginItems-Settings.extension") { NSWorkspace.shared.open(url) }
                        }
                    }
                }
            }
            Picker(tr("Ngôn ngữ giao diện", "Interface language"), selection: controller.binding(\.locale)) {
                Text("Tiếng Việt").tag("vi")
                Text("English").tag("en")
            }
        }
        .formStyle(.grouped)
    }

    private var loginStatusText: String {
        if controller.loginError { return tr("Hệ thống từ chối thay đổi mục đăng nhập.", "The system rejected the login item change.") }
        return switch controller.loginStatus {
        case .enabled: tr("Đã bật", "Enabled")
        case .requiresApproval: tr("Cần phê duyệt trong Cài đặt hệ thống › Mục đăng nhập", "Requires approval in System Settings › Login Items")
        case .notRegistered: tr("Chưa bật", "Not enabled")
        case .notFound: tr("Không khả dụng (cần chạy từ gói .app)", "Unavailable (must run from an .app bundle)")
        }
    }
}

private struct LanguagesTab: View {
    let controller: AppController

    var body: some View {
        Form {
            Picker(tr("Ngôn ngữ nguồn", "Source language"), selection: controller.binding(\.sourceLanguage)) {
                Text(tr("Tự động phát hiện", "Auto-detect")).tag(String?.none)
                ForEach(Languages.codes, id: \.self) { Text(Languages.name($0)).tag(String?.some($0)) }
            }
            Picker(tr("Ngôn ngữ đích", "Target language"), selection: controller.binding(\.targetLanguage)) {
                ForEach(Languages.codes, id: \.self) { Text(Languages.name($0)).tag($0) }
            }
        }
        .formStyle(.grouped)
    }
}

private struct EnginesTab: View {
    let controller: AppController
    private var ui: UIState { controller.ui }
    private var draft: ProviderProfile? { ui.draft }

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            VStack(alignment: .leading, spacing: 8) {
                List(controller.settings.profiles, selection: Binding(get: { draft?.id }, set: { id in select(controller.settings.profiles.first { $0.id == id }) })) { profile in
                    HStack {
                        Image(systemName: profile.id == controller.settings.activeProfileID ? "checkmark.circle.fill" : "circle")
                            .accessibilityLabel(profile.id == controller.settings.activeProfileID ? tr("Đang dùng", "Active") : tr("Không dùng", "Inactive"))
                        Text(profile.displayName)
                    }
                    .tag(profile.id)
                }
                Menu(tr("Thêm engine", "Add Engine")) {
                    Button("Google Cloud Translation") { select(ProviderProfile(type: .googleCloud, displayName: "Google Cloud")) }
                    Button(tr("Tương thích OpenAI", "OpenAI-compatible")) {
                        select(ProviderProfile(type: .openAICompatible, displayName: "OpenAI-compatible", endpoint: URL(string: "https://api.openai.com/v1")))
                    }
                }
            }
            .frame(width: 200)

            if draft != nil {
                editor
            } else {
                Text(tr("Chọn hoặc thêm một engine. Văn bản chỉ được gửi tới engine đang dùng.", "Select or add an engine. Text is only sent to the active engine."))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }

    private func select(_ profile: ProviderProfile?) {
        ui.draft = profile
        ui.secret = ""
        ui.testStatus = nil
        ui.saveFailed = false
    }

    private var isExisting: Bool {
        controller.settings.profiles.contains { $0.id == draft?.id }
    }

    @ViewBuilder private var editor: some View {
        let profile = Binding(get: { draft ?? ProviderProfile(type: .googleCloud, displayName: "") }, set: { ui.draft = $0 })
        Form {
            TextField(tr("Tên hiển thị", "Display name"), text: profile.displayName)
            if profile.wrappedValue.type == .openAICompatible {
                TextField("Base URL", text: Binding(get: { profile.wrappedValue.endpoint?.absoluteString ?? "" }, set: { profile.wrappedValue.endpoint = URL(string: $0.trimmingCharacters(in: .whitespaces)) }))
                TextField("Model", text: Binding(get: { profile.wrappedValue.model ?? "" }, set: { profile.wrappedValue.model = $0 }))
                Toggle(tr("Cho phép HTTP tới localhost", "Allow HTTP to localhost"), isOn: profile.allowLoopbackHTTP)
                Picker(tr("Kiểu prompt", "Prompt preset"), selection: profile.promptPreset) {
                    Text(tr("Chung", "General")).tag(PromptPreset.general)
                    Text(tr("Lập trình/DevOps", "Developer/DevOps")).tag(PromptPreset.developer)
                    Text(tr("Học thuật", "Academic")).tag(PromptPreset.academic)
                    Text(tr("Công việc", "Business")).tag(PromptPreset.business)
                    Text(tr("Tùy chỉnh", "Custom")).tag(PromptPreset.custom)
                }
                if profile.wrappedValue.promptPreset == .custom {
                    TextField(tr("Hướng dẫn bổ sung", "Additional guidance"), text: Binding(get: { profile.wrappedValue.customPrompt ?? "" }, set: { profile.wrappedValue.customPrompt = $0 }), axis: .vertical)
                        .lineLimit(2...4)
                }
            }
            SecureField("API key", text: ui.bind(\.secret), prompt: Text(controller.hasSecret(profile.wrappedValue.id) ? tr("Đã lưu trong Keychain — nhập để thay", "Stored in Keychain — type to replace") : tr("Chưa có", "Not set")))
            Stepper(value: profile.timeout, in: 5...120, step: 5) {
                Text(tr("Thời gian chờ: \(Int(profile.wrappedValue.timeout)) giây", "Timeout: \(Int(profile.wrappedValue.timeout)) seconds"))
            }
            Section {
                HStack {
                    Button(tr("Lưu", "Save")) { save(profile.wrappedValue) }.keyboardShortcut(.defaultAction)
                    Button(tr("Hủy", "Cancel")) { select(nil) }
                    Spacer()
                    if isExisting {
                        if profile.wrappedValue.id != controller.settings.activeProfileID {
                            Button(tr("Dùng engine này", "Use This Engine")) { controller.update { $0.activeProfileID = profile.wrappedValue.id } }
                        }
                        Button(tr("Xóa", "Delete"), role: .destructive) { ui.confirmDelete = true }
                    }
                }
                HStack {
                    Button(tr("Kiểm tra kết nối", "Test Connection")) { test(profile.wrappedValue) }.disabled(ui.testing)
                    if ui.testing { ProgressView().controlSize(.small) }
                    Text(ui.testStatus ?? tr("Sẽ gửi mẫu “\(ProviderRegistry.connectionSample)” tới engine này.", "Sends the sample “\(ProviderRegistry.connectionSample)” to this engine."))
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
                if ui.saveFailed {
                    Label(tr("Không lưu được. Kiểm tra Keychain và cấu hình.", "Could not save. Check the Keychain and configuration."), systemImage: "exclamationmark.triangle")
                }
            }
        }
        .formStyle(.grouped)
        .confirmationDialog(tr("Xóa engine và API key tương ứng khỏi Keychain?", "Delete this engine and its API key from the Keychain?"), isPresented: ui.bind(\.confirmDelete)) {
            Button(tr("Xóa", "Delete"), role: .destructive) {
                if let id = draft?.id { controller.deleteProfile(id) }
                select(nil)
            }
        }
    }

    private func save(_ profile: ProviderProfile) {
        var profile = profile
        profile.displayName = profile.displayName.trimmingCharacters(in: .whitespaces)
        guard !profile.displayName.isEmpty, controller.saveProfile(profile, secret: ui.secret) else {
            ui.saveFailed = true
            return
        }
        select(profile)
    }

    private func test(_ profile: ProviderProfile) {
        ui.testing = true
        ui.testStatus = nil
        let typed = ui.secret
        Task {
            let result = await controller.testConnection(profile, typedSecret: typed)
            ui.testing = false
            guard draft?.id == profile.id else { return }
            ui.testStatus = switch result {
            case .success(let translation): tr("Kết nối tốt: “\(translation.text)”", "Connected: “\(translation.text)”")
            case .failure(.auth): tr("Xác thực thất bại. Kiểm tra API key.", "Authentication failed. Check the API key.")
            case .failure(.invalidConfig): tr("Cấu hình không hợp lệ (URL phải là HTTPS, model không trống).", "Invalid configuration (URL must be HTTPS, model must not be empty).")
            case .failure(.timeout): tr("Hết thời gian chờ.", "Timed out.")
            case .failure(.network): tr("Lỗi mạng hoặc máy chủ.", "Network or server error.")
            case .failure(.rateLimited): tr("Bị giới hạn tần suất.", "Rate limited.")
            case .failure: tr("Engine trả về dữ liệu không hợp lệ.", "The engine returned an invalid response.")
            }
        }
    }
}

private struct ShortcutsTab: View {
    let controller: AppController

    var body: some View {
        Form {
            row(.translateSelection, tr("Dịch vùng chọn", "Translate selection"))
            row(.translateClipboard, tr("Dịch clipboard", "Translate clipboard"))
        }
        .formStyle(.grouped)
        .onDisappear { controller.stopRecording() }
    }

    private func row(_ action: HotkeyAction, _ title: String) -> some View {
        LabeledContent(title) {
            VStack(alignment: .trailing, spacing: 4) {
                HStack {
                    Button(controller.ui.recording == action ? tr("Nhấn tổ hợp phím…", "Press shortcut…") : controller.binding(for: action).map(KeyDisplay.string) ?? tr("Chưa đặt", "Not set")) {
                        controller.toggleRecording(action)
                    }
                    .frame(minWidth: 140)
                    .accessibilityLabel(tr("Ghi phím tắt: \(title)", "Record shortcut: \(title)"))
                    Button(tr("Mặc định", "Reset")) { controller.resetShortcut(action) }
                }
                if let error = controller.hotkeyErrors[action] {
                    Label(error == .conflict
                        ? tr("Phím tắt đã được dùng; giữ nguyên phím cũ.", "Shortcut is already in use; the previous one is kept.")
                        : tr("Không đăng ký được phím tắt này.", "This shortcut could not be registered."), systemImage: "exclamationmark.triangle")
                        .font(.system(size: 12))
                }
            }
        }
    }
}

private struct AppearanceTab: View {
    let controller: AppController

    var body: some View {
        Form {
            Picker(tr("Giao diện", "Appearance"), selection: controller.binding(\.appearance)) {
                Text(tr("Theo hệ thống", "System")).tag(AppearanceMode.system)
                Text(tr("Sáng", "Light")).tag(AppearanceMode.light)
                Text(tr("Tối", "Dark")).tag(AppearanceMode.dark)
            }
            Stepper(value: controller.binding(\.fontSize), in: 11...24, step: 1) {
                Text(tr("Cỡ chữ bản dịch: \(Int(controller.settings.fontSize)) pt", "Translation font size: \(Int(controller.settings.fontSize)) pt"))
            }
        }
        .formStyle(.grouped)
    }
}

private struct PrivacyTab: View {
    let controller: AppController

    var body: some View {
        Form {
            Section {
                Toggle(tr("Cho phép dự phòng bằng Cmd+C khi không đọc được vùng chọn", "Allow Cmd+C fallback when the selection cannot be read"), isOn: controller.binding(\.fallbackConsent))
                Text(tr("Khi bật, VietTranslate gửi Cmd+C tới ứng dụng đang dùng, đọc clipboard rồi khôi phục nội dung cũ nếu không có thay đổi khác. Không đảm bảo khôi phục được mọi loại dữ liệu clipboard.", "When enabled, VietTranslate sends Cmd+C to the active app, reads the clipboard and restores the previous contents if nothing else changed. Restoring every clipboard data type is not guaranteed."))
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }
            Section {
                Text(tr("Văn bản chỉ được gửi tới engine bạn chọn khi bạn ra lệnh dịch. Không có lịch sử, không telemetry. API key lưu trong Keychain.", "Text is only sent to the engine you chose when you invoke a translation. No history, no telemetry. API keys are stored in the Keychain."))
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                Button(tr("Xóa dữ liệu cục bộ…", "Clear Local Data…"), role: .destructive) { controller.ui.confirmClear = true }
            }
        }
        .formStyle(.grouped)
        .confirmationDialog(tr("Xóa toàn bộ cài đặt và API key trong Keychain? Dữ liệu phía nhà cung cấp không bị ảnh hưởng.", "Delete all settings and API keys in the Keychain? Provider-side data is not affected."), isPresented: controller.ui.bind(\.confirmClear)) {
            Button(tr("Xóa", "Delete"), role: .destructive) { controller.clearLocalData() }
        }
    }
}

private struct AboutTab: View {
    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: "character.bubble").font(.system(size: 40)).accessibilityHidden(true)
            Text("VietTranslate").font(.system(size: 16, weight: .semibold))
            Text(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? tr("Bản phát triển", "Development build"))
                .foregroundStyle(.secondary)
            Text(tr("Ứng dụng dịch native cho macOS. Dùng API key của riêng bạn, không tài khoản.", "Native translation app for macOS. Bring your own API key, no account."))
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
