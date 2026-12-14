import AppKit
import Observation
import SwiftUI
import VTCapture
import VTCore
import VTPersistence
import VTProviders

enum CommandOrigin {
    case popup, manual
}

@MainActor @Observable
final class AppController: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private(set) var settings = AppSettings()
    private(set) var panelState: PanelState = .idle
    private(set) var origin: CommandOrigin = .popup
    private(set) var settingsLoadFailed = false
    private(set) var hotkeyErrors: [HotkeyAction: HotkeyError] = [:]
    private(set) var loginStatus: LoginItemStatus = .notRegistered
    private(set) var loginError = false
    private(set) var copied = false
    var pinned = false
    var maxPanelHeight: CGFloat = 480
    @ObservationIgnored let ui = UIState()

    @ObservationIgnored private let store: any SettingsStore = UserDefaultsSettingsStore()
    @ObservationIgnored let secrets: any SecretStore = KeychainSecretStore(service: Bundle.main.bundleIdentifier ?? Defaults.bundleID)
    @ObservationIgnored private let accessibility = SystemAccessibilityClient()
    @ObservationIgnored private let hotkeys = HotkeyManager(backend: CarbonHotkeyBackend())
    @ObservationIgnored private var registry: ProviderRegistry!
    @ObservationIgnored private var coordinator: TranslationCoordinator!
    @ObservationIgnored private var capture: SelectionCaptureService!
    @ObservationIgnored private var statusItem: NSStatusItem?
    @ObservationIgnored private var panel: PanelController!
    @ObservationIgnored private var settingsWindow: NSWindow?
    @ObservationIgnored private var manualWindow: NSWindow?
    @ObservationIgnored private var commandTask: Task<Void, Never>?
    @ObservationIgnored private var stateTask: Task<Void, Never>?
    @ObservationIgnored private var commandToken = 0

    // MARK: Lifecycle

    func applicationDidFinishLaunching(_ notification: Notification) {
        do { settings = try store.load() } catch { settingsLoadFailed = true }
        L10n.locale = settings.locale
        applyAppearance()

        registry = ProviderRegistry(profiles: settings.profiles, secrets: secrets)
        coordinator = TranslationCoordinator(resolver: registry)
        capture = SelectionCaptureService(accessibility: accessibility, pasteboard: SystemPasteboardClient(), apps: SystemFrontmostAppClient())
        panel = PanelController(controller: self)

        let states = coordinator.states
        stateTask = Task { [weak self] in
            for await state in states {
                self?.copied = false
                self?.panelState = state
            }
        }

        registerHotkeys()
        installStatusItem()
        loginStatus = LoginItem.status
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(didWake), name: NSWorkspace.didWakeNotification, object: nil)
    }

    func applicationWillTerminate(_ notification: Notification) {
        hotkeys.unregisterAll()
        commandTask?.cancel()
        stateTask?.cancel()
        panel.dismiss()
        NSWorkspace.shared.notificationCenter.removeObserver(self)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    @objc private func didWake() {
        for action in hotkeys.revalidate() { hotkeyErrors[action] = .unavailable }
    }

    // MARK: Menu bar

    private func installStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.image = NSImage(systemSymbolName: "character.bubble", accessibilityDescription: "VietTranslate")
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        statusItem = item
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        func add(_ title: String, _ action: Selector, binding: HotkeyBinding? = nil) {
            let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
            item.target = self
            if let binding { item.title = "\(title)   \(KeyDisplay.string(binding))" }
            menu.addItem(item)
        }
        add(tr("Dịch vùng chọn", "Translate Selection"), #selector(menuTranslateSelection), binding: hotkeys.binding(for: .translateSelection))
        add(tr("Dịch clipboard", "Translate Clipboard"), #selector(menuTranslateClipboard), binding: hotkeys.binding(for: .translateClipboard))
        add(tr("Dịch thủ công…", "Manual Translation…"), #selector(openManual))
        menu.addItem(.separator())
        add(tr("Cài đặt…", "Settings…"), #selector(openSettings))
        add(tr("Thoát VietTranslate", "Quit VietTranslate"), #selector(quit))
    }

    @objc private func menuTranslateSelection() { translate(.selection) }
    @objc private func menuTranslateClipboard() { translate(.clipboard) }
    @objc private func quit() { NSApp.terminate(nil) }

    // MARK: Translation commands

    func translate(_ source: CaptureContext.Source) {
        origin = .popup
        pinned = false
        let profile = settings.activeProfile
        let context = CaptureContext(source: source, allowCopyFallback: settings.fallbackConsent)
        runCommand { [self] isCurrent in
            guard let profile else {
                await coordinator.fail(.invalidConfig)
                return
            }
            await coordinator.beginCapture()
            do {
                let captured = try await capture.capture(context)
                guard isCurrent() else { return }
                await coordinator.submit(input(captured.text, profile: profile))
            } catch {
                guard isCurrent() else { return }
                await coordinator.fail(error as? TranslationError ?? .noSelection)
            }
        }
        panel.show(at: NSEvent.mouseLocation)
    }

    func translateManual(_ text: String) {
        origin = .manual
        panel.dismiss()
        let profile = settings.activeProfile
        runCommand { [self] _ in
            guard let profile else {
                await coordinator.fail(.invalidConfig)
                return
            }
            await coordinator.submit(input(text, profile: profile))
        }
    }

    func retry() {
        runCommand { [self] _ in await coordinator.retry() }
    }

    func cancelTranslation() {
        runCommand { [self] _ in await coordinator.cancel() }
    }

    func closePanel() {
        panel.dismiss()
        pinned = false
        if origin == .popup { cancelTranslation() }
    }

    func copyResult() {
        guard case .success(_, _, let result) = panelState else { return }
        NSPasteboard.general.clearContents()
        copied = NSPasteboard.general.setString(result.text, forType: .string)
    }

    private func input(_ text: String, profile: ProviderProfile) -> TranslationInput {
        TranslationInput(text: text, source: settings.sourceLanguage, target: settings.targetLanguage, profileID: profile.id)
    }

    private func runCommand(_ body: @escaping @MainActor (_ isCurrent: @MainActor () -> Bool) async -> Void) {
        commandTask?.cancel()
        commandToken += 1
        let token = commandToken
        commandTask = Task { [weak self] in
            await body { self?.commandToken == token }
        }
    }

    // MARK: Windows

    @objc func openManual() {
        if manualWindow == nil {
            manualWindow = makeWindow(title: tr("Dịch thủ công", "Manual Translation"), size: NSSize(width: 520, height: 460), content: ManualView(controller: self))
        }
        show(manualWindow)
    }

    @objc func openSettings() {
        if settingsWindow == nil {
            settingsWindow = makeWindow(title: tr("Cài đặt VietTranslate", "VietTranslate Settings"), size: NSSize(width: 680, height: 520), content: SettingsView(controller: self))
        }
        loginStatus = LoginItem.status
        show(settingsWindow)
    }

    func openAccessibilitySettings() {
        accessibility.requestTrust()
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    private func makeWindow(title: String, size: NSSize, content: some View) -> NSWindow {
        let window = NSWindow(contentViewController: NSHostingController(rootView: content))
        window.title = title
        window.styleMask = [.titled, .closable, .miniaturizable, .resizable]
        window.setContentSize(size)
        window.isReleasedWhenClosed = false
        window.center()
        return window
    }

    private func show(_ window: NSWindow?) {
        panel.dismiss()
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }

    // MARK: Settings

    @discardableResult
    func update(_ change: (inout AppSettings) -> Void) -> Bool {
        var new = settings
        change(&new)
        guard new != settings else { return true }
        do { try store.save(new) } catch { return false }
        let localeChanged = new.locale != settings.locale
        settings = new
        settingsLoadFailed = false
        L10n.locale = new.locale
        applyAppearance()
        let profiles = new.profiles
        Task { await registry.update(profiles: profiles) }
        if localeChanged {
            settingsWindow?.title = tr("Cài đặt VietTranslate", "VietTranslate Settings")
            manualWindow?.title = tr("Dịch thủ công", "Manual Translation")
        }
        return true
    }

    func saveProfile(_ profile: ProviderProfile, secret: String?) -> Bool {
        if let secret, !secret.isEmpty {
            do { try secrets.write(secret, profileID: profile.id) } catch { return false }
        }
        return update { settings in
            if let index = settings.profiles.firstIndex(where: { $0.id == profile.id }) {
                settings.profiles[index] = profile
            } else {
                settings.profiles.append(profile)
            }
            if settings.activeProfileID == nil { settings.activeProfileID = profile.id }
        }
    }

    func deleteProfile(_ id: UUID) {
        let removed = update { settings in
            settings.profiles.removeAll { $0.id == id }
            if settings.activeProfileID == id { settings.activeProfileID = settings.profiles.first?.id }
        }
        if removed { try? secrets.delete(profileID: id) }
    }

    func hasSecret(_ id: UUID) -> Bool {
        (try? secrets.read(profileID: id))?.isEmpty == false
    }

    func testConnection(_ profile: ProviderProfile, typedSecret: String) async -> Result<TranslationResult, TranslationError> {
        let stored = try? secrets.read(profileID: profile.id)
        let secret = typedSecret.isEmpty ? stored : typedSecret
        do {
            return .success(try await registry.testConnection(profile: profile, secret: secret, target: settings.targetLanguage))
        } catch {
            return .failure(error as? TranslationError ?? .invalidResponse)
        }
    }

    func clearLocalData() {
        for profile in settings.profiles { try? secrets.delete(profileID: profile.id) }
        update { $0 = AppSettings() }
        registerHotkeys()
    }

    private func applyAppearance() {
        NSApp.appearance = switch settings.appearance {
        case .system: nil
        case .light: NSAppearance(named: .aqua)
        case .dark: NSAppearance(named: .darkAqua)
        }
    }

    // MARK: Hotkeys

    func binding(for action: HotkeyAction) -> HotkeyBinding? {
        hotkeys.binding(for: action)
    }

    private func handler(for action: HotkeyAction) -> @MainActor () -> Void {
        { [weak self] in
            switch action {
            case .translateSelection: self?.translate(.selection)
            case .translateClipboard: self?.translate(.clipboard)
            }
        }
    }

    private func registerHotkeys() {
        hotkeyErrors = [:]
        for action in HotkeyAction.allCases {
            guard let binding = settings.shortcuts[action] ?? Defaults.shortcuts[action] else { continue }
            do { try hotkeys.register(binding, for: action, handler: handler(for: action)) } catch {
                hotkeyErrors[action] = error as? HotkeyError ?? .unavailable
            }
        }
    }

    // Lỗi đăng ký giữ nguyên binding cũ (F02).
    func rebind(_ action: HotkeyAction, to binding: HotkeyBinding) {
        do {
            try hotkeys.register(binding, for: action, handler: handler(for: action))
            hotkeyErrors[action] = nil
            update { $0.shortcuts[action] = binding }
        } catch {
            hotkeyErrors[action] = error as? HotkeyError ?? .unavailable
        }
    }

    func toggleRecording(_ action: HotkeyAction) {
        let wasRecording = ui.recording == action
        stopRecording()
        guard !wasRecording else { return }
        ui.recording = action
        ui.recorderMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            MainActor.assumeIsolated {
                let modifiers = KeyDisplay.carbonModifiers(event.modifierFlags)
                if event.keyCode == 53, modifiers == 0 {
                    self?.stopRecording()
                } else if modifiers != 0 {
                    self?.stopRecording()
                    self?.rebind(action, to: HotkeyBinding(keyCode: UInt32(event.keyCode), carbonModifiers: modifiers))
                }
            }
            return nil
        }
    }

    func stopRecording() {
        if let monitor = ui.recorderMonitor { NSEvent.removeMonitor(monitor) }
        ui.recorderMonitor = nil
        ui.recording = nil
    }

    func resetShortcut(_ action: HotkeyAction) {
        if let binding = Defaults.shortcuts[action] { rebind(action, to: binding) }
    }

    // MARK: Login item

    func setLaunchAtLogin(_ enabled: Bool) {
        do {
            try LoginItem.setEnabled(enabled)
            loginError = false
        } catch {
            loginError = true
        }
        loginStatus = LoginItem.status
        update { $0.loginPreference = enabled }
    }

    func refreshLoginStatus() {
        loginStatus = LoginItem.status
    }
}
