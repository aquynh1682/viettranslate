import AppKit
import SwiftUI
import VTCore

final class PopupPanel: NSPanel {
    var onCancel: (() -> Void)?

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
    override func cancelOperation(_ sender: Any?) { onCancel?() }
}

@MainActor
final class PanelController: NSObject, NSWindowDelegate {
    private unowned let controller: AppController
    private var panel: PopupPanel?
    private var outsideClickMonitor: Any?
    private var topLeft: CGPoint?

    init(controller: AppController) {
        self.controller = controller
    }

    func show(at anchor: CGPoint) {
        let panel = panel ?? makePanel()
        self.panel = panel
        let screen = NSScreen.screens.first { NSMouseInRect(anchor, $0.frame, false) }
        let visible = (screen ?? NSScreen.main ?? NSScreen.screens.first)?.visibleFrame ?? .zero
        controller.maxPanelHeight = max(200, visible.height * 0.6)
        let size = panel.frame.size
        let origin = screen == nil
            ? PanelPlacement.centered(size: size, visibleFrame: visible)
            : PanelPlacement.origin(size: size, anchor: anchor, visibleFrame: visible)
        topLeft = CGPoint(x: origin.x, y: origin.y + size.height)
        panel.setFrameOrigin(origin)
        panel.orderFrontRegardless()
        installOutsideClickMonitor()
    }

    func dismiss() {
        panel?.orderOut(nil)
        if let outsideClickMonitor { NSEvent.removeMonitor(outsideClickMonitor) }
        outsideClickMonitor = nil
    }

    private func makePanel() -> PopupPanel {
        let host = NSHostingController(rootView: PopupView(controller: controller))
        host.sizingOptions = [.preferredContentSize]
        let panel = PopupPanel(contentViewController: host)
        panel.styleMask = [.nonactivatingPanel, .titled, .fullSizeContentView]
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        [.closeButton, .miniaturizeButton, .zoomButton].forEach { panel.standardWindowButton($0)?.isHidden = true }
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.hidesOnDeactivate = false
        panel.becomesKeyOnlyIfNeeded = false
        panel.isMovableByWindowBackground = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.isReleasedWhenClosed = false
        panel.animationBehavior = .none
        panel.setAccessibilityLabel("VietTranslate")
        panel.onCancel = { [weak self] in self?.controller.closePanel() }
        panel.delegate = self
        return panel
    }

    // Nội dung đổi kích thước: giữ góc trên-trái và kẹp lại trong visibleFrame.
    func windowDidResize(_ notification: Notification) {
        guard let panel, let topLeft, let visible = (panel.screen ?? NSScreen.main)?.visibleFrame else { return }
        let size = panel.frame.size
        let origin = PanelPlacement.clamp(CGPoint(x: topLeft.x, y: topLeft.y - size.height), size: size, visibleFrame: visible)
        if origin != panel.frame.origin { panel.setFrameOrigin(origin) }
    }

    func windowDidMove(_ notification: Notification) {
        guard let panel else { return }
        topLeft = CGPoint(x: panel.frame.minX, y: panel.frame.maxY)
    }

    func windowDidChangeScreen(_ notification: Notification) {
        windowDidResize(notification)
    }

    // Chỉ theo dõi click khi panel đang hiện; gỡ ngay khi đóng.
    private func installOutsideClickMonitor() {
        guard outsideClickMonitor == nil else { return }
        outsideClickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, !self.controller.pinned else { return }
                self.controller.closePanel()
            }
        }
    }
}
