import SwiftUI
import VTCore

struct PopupView: View {
    let controller: AppController

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header
            ResultView(controller: controller)
            footer
        }
        .padding(16)
        .frame(width: 420)
        .frame(maxHeight: controller.maxPanelHeight)
        .onExitCommand { controller.closePanel() }
        .id(controller.settings.locale)
    }

    private var header: some View {
        HStack(spacing: 8) {
            Text("\(sourceName) → \(Languages.name(controller.settings.targetLanguage))")
                .font(.system(size: 13, weight: .semibold))
            Spacer()
            if let profile = controller.settings.activeProfile {
                Text(profile.displayName)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .accessibilityLabel(tr("Engine: \(profile.displayName)", "Engine: \(profile.displayName)"))
            }
            Button { controller.closePanel() } label: { Image(systemName: "xmark") }
                .buttonStyle(.borderless)
                .accessibilityLabel(tr("Đóng", "Close"))
                .help(tr("Đóng (Esc)", "Close (Esc)"))
        }
    }

    private var sourceName: String {
        if case .success(_, _, let result) = controller.panelState, let detected = result.detectedLanguage {
            return Languages.name(detected)
        }
        return controller.settings.sourceLanguage.map(Languages.name) ?? tr("Tự động", "Auto")
    }

    @ViewBuilder private var footer: some View {
        HStack(spacing: 8) {
            if case .success = controller.panelState {
                Button(controller.copied ? tr("Đã sao chép", "Copied") : tr("Sao chép", "Copy")) { controller.copyResult() }
            }
            if case .error(let error, let source) = controller.panelState, source != nil, error.isTransient || error == .invalidResponse {
                Button(tr("Thử lại", "Retry")) { controller.retry() }
            }
            Spacer()
            Toggle(isOn: Binding(get: { controller.pinned }, set: { controller.pinned = $0 })) {
                Image(systemName: controller.pinned ? "pin.fill" : "pin")
            }
            .toggleStyle(.button)
            .accessibilityLabel(tr("Ghim cửa sổ", "Pin panel"))
            .help(tr("Ghim: không đóng khi click ra ngoài", "Pin: keep open when clicking outside"))
        }
    }
}

// Dùng chung cho popup và cửa sổ dịch thủ công.
struct ResultView: View {
    let controller: AppController

    private var fontSize: CGFloat { controller.settings.fontSize }

    var body: some View {
        switch controller.panelState {
        case .idle:
            hint(tr("Chọn văn bản rồi nhấn phím tắt, hoặc dùng menu để dịch.", "Select text and press the shortcut, or use the menu to translate."))
        case .capturing:
            progress(tr("Đang lấy văn bản…", "Capturing text…"))
        case .loading(_, let source):
            VStack(alignment: .leading, spacing: 8) {
                Text(source).font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(3)
                HStack {
                    progress(tr("Đang dịch…", "Translating…"))
                    Spacer()
                    Button(tr("Hủy", "Cancel")) { controller.cancelTranslation() }
                }
            }
        case .success(_, let source, let result):
            VStack(alignment: .leading, spacing: 8) {
                DisclosureGroup(tr("Bản gốc", "Original"), isExpanded: controller.ui.bind(\.showOriginal)) {
                    scrollable(source, size: 12, color: .secondary).frame(maxHeight: 120)
                }
                .font(.system(size: 12))
                scrollable(result.text, size: fontSize, color: .primary)
                    .accessibilityLabel(tr("Bản dịch", "Translation"))
                    .accessibilityValue(result.text)
            }
        case .error(let error, _):
            ErrorView(controller: controller, error: error)
        case .cancelled:
            hint(tr("Đã hủy.", "Cancelled."))
        }
    }

    private func hint(_ text: String) -> some View {
        Text(text).font(.system(size: 13)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
    }

    private func progress(_ text: String) -> some View {
        HStack(spacing: 8) {
            ProgressView().controlSize(.small)
            Text(text).font(.system(size: 13))
        }
        .accessibilityElement(children: .combine)
    }

    private func scrollable(_ text: String, size: CGFloat, color: Color) -> some View {
        let content = Text(text)
            .font(.system(size: size))
            .foregroundStyle(color)
            .textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading)
        return ViewThatFits(in: .vertical) {
            content.fixedSize(horizontal: false, vertical: true)
            ScrollView { content }
        }
    }
}

struct ErrorView: View {
    let controller: AppController
    let error: TranslationError

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(message, systemImage: "exclamationmark.triangle")
                .font(.system(size: 13))
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                switch error {
                case .permissionDenied:
                    Button(tr("Mở quyền Trợ năng", "Open Accessibility Settings")) { controller.openAccessibilitySettings() }
                    manualButton
                case .noSelection:
                    Button(tr("Dịch clipboard", "Translate Clipboard")) { controller.translate(.clipboard) }
                    manualButton
                case .secureInput, .clipboardUnsafe:
                    manualButton
                case .focusChanged:
                    Button(tr("Thử lại vùng chọn", "Retry Selection")) { controller.translate(.selection) }
                case .invalidConfig, .auth, .unsupportedPair, .invalidResponse:
                    Button(tr("Mở cài đặt", "Open Settings")) { controller.openSettings() }
                case .inputTooLong, .rateLimited, .timeout, .network, .cancelled:
                    EmptyView()
                }
            }
        }
    }

    private var manualButton: some View {
        Button(tr("Nhập thủ công", "Manual Input")) { controller.openManual() }
    }

    private var message: String {
        switch error {
        case .permissionDenied: tr("Chưa có quyền Trợ năng nên không đọc được vùng chọn. Không có dữ liệu nào được gửi đi.", "Accessibility permission is missing, so the selection cannot be read. Nothing was sent.")
        case .noSelection: tr("Không tìm thấy văn bản. Hãy chọn văn bản, sao chép vào clipboard hoặc nhập thủ công.", "No text found. Select text, copy it to the clipboard, or enter it manually.")
        case .secureInput: tr("Đây là trường bảo mật nên VietTranslate không đọc nội dung.", "This is a secure field, so VietTranslate does not read it.")
        case .focusChanged: tr("Ứng dụng đang dùng đã thay đổi trong lúc lấy văn bản. Hãy thử lại.", "The active app changed while capturing. Please try again.")
        case .clipboardUnsafe: tr("Không thể lấy văn bản an toàn qua clipboard. Hãy nhập thủ công.", "Text could not be captured safely through the clipboard. Please enter it manually.")
        case .invalidConfig: tr("Chưa có engine dịch hợp lệ. Hãy cấu hình engine trong Cài đặt.", "No valid translation engine. Configure one in Settings.")
        case .auth: tr("Engine từ chối xác thực. Hãy kiểm tra API key.", "The engine rejected the credentials. Check the API key.")
        case .unsupportedPair: tr("Engine không hỗ trợ cặp ngôn ngữ này. Hãy đổi ngôn ngữ hoặc engine.", "The engine does not support this language pair. Change the language or engine.")
        case .inputTooLong(let limit): tr("Văn bản quá dài (tối đa \(limit) ký tự). Hãy chọn đoạn ngắn hơn.", "The text is too long (maximum \(limit) characters). Select a shorter passage.")
        case .rateLimited(let retryAfter?): tr("Engine đang giới hạn tần suất. Thử lại sau \(Int(retryAfter.rounded(.up))) giây.", "The engine is rate limiting requests. Retry in \(Int(retryAfter.rounded(.up))) seconds.")
        case .rateLimited: tr("Engine đang giới hạn tần suất. Hãy thử lại sau ít phút.", "The engine is rate limiting requests. Retry in a few minutes.")
        case .timeout: tr("Engine không phản hồi kịp. Hãy thử lại.", "The engine did not respond in time. Please retry.")
        case .network: tr("Lỗi mạng hoặc máy chủ engine. Hãy thử lại.", "Network or engine server error. Please retry.")
        case .invalidResponse: tr("Engine trả về dữ liệu không hợp lệ. Hãy thử lại hoặc đổi engine.", "The engine returned an invalid response. Retry or change the engine.")
        case .cancelled: tr("Đã hủy.", "Cancelled.")
        }
    }
}
