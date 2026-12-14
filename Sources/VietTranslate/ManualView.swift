import SwiftUI
import VTCore

struct ManualView: View {
    let controller: AppController
    private var text: String { controller.ui.manualText }

    private var isBlank: Bool { text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(tr("Văn bản cần dịch", "Text to translate")).font(.system(size: 13, weight: .semibold))
            TextEditor(text: controller.ui.bind(\.manualText))
                .font(.system(size: controller.settings.fontSize))
                .frame(minHeight: 120)
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(.separator))
                .accessibilityLabel(tr("Văn bản cần dịch", "Text to translate"))
            HStack {
                Text(destination).font(.system(size: 12)).foregroundStyle(.secondary)
                Spacer()
                Text("\(text.count)/\(TranslationLimits.defaultMaxInput)").font(.system(size: 12)).foregroundStyle(.secondary).monospacedDigit()
                Button(tr("Dịch", "Translate")) { controller.translateManual(text) }
                    .keyboardShortcut(.return, modifiers: .command)
                    .disabled(isBlank)
            }
            Divider()
            if controller.origin == .manual {
                ResultView(controller: controller).frame(maxHeight: .infinity, alignment: .top)
                HStack {
                    if case .success = controller.panelState {
                        Button(controller.copied ? tr("Đã sao chép", "Copied") : tr("Sao chép", "Copy")) { controller.copyResult() }
                    }
                    if case .error(let error, let source) = controller.panelState, source != nil, error.isTransient || error == .invalidResponse {
                        Button(tr("Thử lại", "Retry")) { controller.retry() }
                    }
                }
            } else {
                Spacer()
            }
        }
        .padding(16)
        .frame(minWidth: 420, minHeight: 360)
        .id(controller.settings.locale)
    }

    private var destination: String {
        let target = Languages.name(controller.settings.targetLanguage)
        guard let profile = controller.settings.activeProfile else { return tr("Chưa cấu hình engine", "No engine configured") }
        return tr("Gửi tới \(profile.displayName) → \(target)", "Sends to \(profile.displayName) → \(target)")
    }
}
