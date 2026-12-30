import AppKit
import Network
import SwiftUI
import UserNotifications
import VoiceMonkeyCore

@main
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var model: MenuModel!
    private let presentation = AppPresentation()
    private var panel: MenuPanel?
    private var statusItem: NSStatusItem?
    private var outsideClickMonitors: [Any] = []
    private var mainWindow: NSWindow?
    private var panelContentSize = NSSize(width: 306, height: 180)
    private var pathMonitor: NWPathMonitor?
    private var lastPathSatisfied: Bool?
    private var scheduleTimer: Timer?
    private var askedForNotificationPermission = false

    static func main() {
        IdentityMigration.run()
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.regular)
        app.run()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        model = MenuModel()
        AppFonts.register()
        NSApp.setActivationPolicy(.regular)
        applyAppearance(AppearanceSettings().mode)
        installMainMenu()
        updateStatusItem()
        observeWakeAndNetworkReturn()
        openMainWindow(onHome: true)
        startScheduleTimer()
        Task { await scanScheduleNotifications() }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        openMainWindow(onHome: true)
        return true
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    private func applyAppearance(_ mode: AppearanceMode) {
        switch mode {
        case .system:
            NSApp.appearance = nil
        case .light:
            NSApp.appearance = NSAppearance(named: .aqua)
        case .dark:
            NSApp.appearance = NSAppearance(named: .darkAqua)
        }
    }

    private func openMainWindow(onHome: Bool) {
        if onHome {
            presentation.section = .home
        }
        if mainWindow == nil {
            let controller = NSHostingController(rootView: AppShellView(
                model: model,
                presentation: presentation,
                onMenuBarChange: { [weak self] in
                    self?.updateStatusItem()
                },
                onAppearanceChange: { [weak self] mode in
                    self?.applyAppearance(mode)
                }
            ))
            let window = NSWindow(contentViewController: controller)
            window.styleMask = [.titled, .closable, .miniaturizable, .resizable]
            window.minSize = NSSize(width: 720, height: 480)
            window.setFrameAutosaveName("VMAlexaMainWindow")
            window.isReleasedWhenClosed = false
            window.delegate = self
            if window.frame.width < 1100 || window.frame.height < 700 {
                window.setContentSize(NSSize(width: 1180, height: 760))
                window.center()
            }
            mainWindow = window
        }
        mainWindow?.title = "VM Alexa"
        NSApp.activate()
        mainWindow?.makeKeyAndOrderFront(nil)
        requestNotificationPermissionIfNeeded()
        Task { await scanScheduleNotifications() }
    }

    private func updateStatusItem() {
        if MenuBarSettings().showMenuBar {
            if statusItem == nil {
                if panel == nil {
                    let controller = NSHostingController(rootView: menuRoot())
                    controller.sizingOptions = [.preferredContentSize, .intrinsicContentSize]
                    let panel = MenuPanel(content: controller.view)
                    panel.onCancel = { [weak self] in
                        self?.closePanel()
                    }
                    self.panel = panel
                }
                let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
                item.isVisible = true
                if let button = item.button {
                    button.image = MenuBarIcon.image
                    button.imagePosition = .imageOnly
                    button.target = self
                    button.action = #selector(togglePanel(_:))
                }
                statusItem = item
            }
        } else {
            closePanel()
            if let statusItem {
                NSStatusBar.system.removeStatusItem(statusItem)
            }
            statusItem = nil
        }
    }

    private func menuRoot() -> MenuContentView {
        MenuContentView(
            model: model,
            onOpenSettings: { [weak self] in
                self?.showSettings()
            },
            onOpenApp: { [weak self] in
                self?.closePanel()
                self?.openMainWindow(onHome: true)
            },
            onOpenSchedules: { [weak self] in
                self?.closePanel()
                self?.presentation.section = .schedules
                self?.openMainWindow(onHome: false)
            },
            onSizeChange: { [weak self] size in
                self?.applyContentSize(NSSize(width: size.width, height: size.height))
            },
            onRefreshSchedules: {}
        )
    }

    private func observeWakeAndNetworkReturn() {
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { await self?.scanScheduleNotifications() }
        }

        let monitor = NWPathMonitor()
        pathMonitor = monitor
        monitor.pathUpdateHandler = { [weak self] path in
            let satisfied = path.status == .satisfied
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    self?.handlePathUpdate(satisfied: satisfied)
                }
            }
        }
        monitor.start(queue: DispatchQueue(label: "local.vmalexa.app.path"))
    }

    private func handlePathUpdate(satisfied: Bool) {
        let becameSatisfiedAfterUnsatisfied = satisfied && lastPathSatisfied == false
        lastPathSatisfied = satisfied
        if becameSatisfiedAfterUnsatisfied {
            Task { await scanScheduleNotifications() }
        }
    }

    private func startScheduleTimer() {
        scheduleTimer?.invalidate()
        scheduleTimer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
            Task { @MainActor in
                await self?.scanScheduleNotifications()
            }
        }
    }

    private func requestNotificationPermissionIfNeeded() {
        guard !askedForNotificationPermission else { return }
        askedForNotificationPermission = true
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    private func scanScheduleNotifications() async {
        await model.refreshSchedules()
        guard model.lastScheduleLoadSucceeded else { return }
        let defaults = UserDefaults.standard
        ScheduleNotifications.seedIfNeeded(history: model.allHistoryRows, defaults: defaults)
        let stored = Set(defaults.stringArray(forKey: ScheduleNotifications.key) ?? [])
        let unseen = ScheduleNotifications.unseenRuns(from: model.allHistoryRows, alreadyNotified: stored)
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        let allowed = settings.authorizationStatus == .authorized
            || settings.authorizationStatus == .provisional
        if allowed && NotificationSettings().enabled {
            for row in unseen {
                let content = UNMutableNotificationContent()
                content.title = RoutinePreferences.displayName(
                    routineId: row.routineId,
                    storedName: row.routineName,
                    routines: model.managedRoutines
                )
                content.body = row.result
                let request = UNNotificationRequest(identifier: row.id, content: content, trigger: nil)
                try? await UNUserNotificationCenter.current().add(request)
            }
        }
        ScheduleNotifications.markNotified(unseen.map(\.id), defaults: defaults)
        ScheduleNotifications.trim(history: model.allHistoryRows, defaults: defaults)
    }

    private func installMainMenu() {
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "About VM Alexa", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        appMenu.addItem(.separator())
        let settingsItem = NSMenuItem(title: "Settings…", action: #selector(showSettingsFromMenu(_:)), keyEquivalent: ",")
        settingsItem.target = self
        appMenu.addItem(settingsItem)
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Quit VM Alexa", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        let appItem = NSMenuItem()
        appItem.submenu = appMenu

        let fileMenu = NSMenu(title: "File")
        let newSchedule = NSMenuItem(title: "New Schedule", action: #selector(newScheduleFromMenu(_:)), keyEquivalent: "n")
        newSchedule.target = self
        fileMenu.addItem(newSchedule)
        let fileItem = NSMenuItem(title: "File", action: nil, keyEquivalent: "")
        fileItem.submenu = fileMenu

        let editMenu = NSMenu(title: "Edit")
        editMenu.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        editMenu.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "Z")
        editMenu.addItem(.separator())
        editMenu.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editMenu.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editMenu.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        let editItem = NSMenuItem(title: "Edit", action: nil, keyEquivalent: "")
        editItem.submenu = editMenu

        let viewMenu = NSMenu(title: "View")
        let refresh = NSMenuItem(title: "Refresh", action: #selector(refreshFromMenu(_:)), keyEquivalent: "r")
        refresh.target = self
        viewMenu.addItem(refresh)
        viewMenu.addItem(withTitle: "Show Sidebar", action: #selector(NSSplitViewController.toggleSidebar(_:)), keyEquivalent: "s")
        let viewItem = NSMenuItem(title: "View", action: nil, keyEquivalent: "")
        viewItem.submenu = viewMenu

        let windowMenu = NSMenu(title: "Window")
        windowMenu.addItem(withTitle: "Minimize", action: #selector(NSWindow.miniaturize(_:)), keyEquivalent: "m")
        windowMenu.addItem(withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        let windowItem = NSMenuItem(title: "Window", action: nil, keyEquivalent: "")
        windowItem.submenu = windowMenu
        NSApp.windowsMenu = windowMenu

        let mainMenu = NSMenu()
        mainMenu.addItem(appItem)
        mainMenu.addItem(fileItem)
        mainMenu.addItem(editItem)
        mainMenu.addItem(viewItem)
        mainMenu.addItem(windowItem)
        NSApp.mainMenu = mainMenu
    }

    @objc private func togglePanel(_ sender: Any?) {
        guard let panel else { return }
        if panel.isVisible {
            closePanel()
            return
        }
        model.clearAcceptedStatus()
        positionPanel()
        panel.orderFrontRegardless()
        panel.makeKey()
        statusItem?.button?.isHighlighted = true
        watchForOutsideClicks()
        Task {
            await model.refreshVisibleSurfaces()
            await scanScheduleNotifications()
        }
    }

    private func applyContentSize(_ size: NSSize) {
        guard size.width > 1, size.height > 1 else { return }
        guard abs(size.width - panelContentSize.width) > 0.5 || abs(size.height - panelContentSize.height) > 0.5 else { return }
        panelContentSize = size
        guard panel?.isVisible == true else { return }
        positionPanel()
    }

    private func positionPanel() {
        guard let panel, let button = statusItem?.button, let buttonWindow = button.window else { return }
        let screen = buttonWindow.screen ?? NSScreen.main
        guard let screen else { return }
        let size = panelContentSize
        let buttonRect = buttonWindow.convertToScreen(button.convert(button.bounds, to: nil))
        var x = buttonRect.midX - size.width / 2
        let margin: CGFloat = 8
        let minX = screen.visibleFrame.minX + margin
        let maxX = screen.visibleFrame.maxX - size.width - margin
        if minX <= maxX {
            x = min(max(x, minX), maxX)
        }
        let top = screen.visibleFrame.maxY
        let y = top - size.height
        panel.setFrame(NSRect(x: x, y: y, width: size.width, height: size.height), display: true)
    }

    private func watchForOutsideClicks() {
        stopWatchingForOutsideClicks()
        let mask: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown]
        if let monitor = NSEvent.addGlobalMonitorForEvents(matching: mask, handler: { [weak self] _ in
            self?.closePanel()
        }) {
            outsideClickMonitors.append(monitor)
        }
        if let monitor = NSEvent.addLocalMonitorForEvents(matching: mask, handler: { [weak self] event in
            guard let self else { return event }
            if self.isEventInsidePanel(event) || self.isEventOnStatusItem(event) {
                return event
            }
            self.closePanel()
            return event
        }) {
            outsideClickMonitors.append(monitor)
        }
    }

    private func closePanel() {
        guard let panel, panel.isVisible else { return }
        panel.orderOut(nil)
        statusItem?.button?.isHighlighted = false
        stopWatchingForOutsideClicks()
        model.clearTransientMessages()
    }

    private func stopWatchingForOutsideClicks() {
        outsideClickMonitors.forEach(NSEvent.removeMonitor)
        outsideClickMonitors.removeAll()
    }

    private func isEventInsidePanel(_ event: NSEvent) -> Bool {
        guard let panel else { return false }
        let point: NSPoint
        if let window = event.window {
            point = window.convertPoint(toScreen: event.locationInWindow)
        } else {
            point = NSEvent.mouseLocation
        }
        return panel.frame.contains(point)
    }

    private func isEventOnStatusItem(_ event: NSEvent) -> Bool {
        event.window === statusItem?.button?.window
    }

    @objc private func showSettingsFromMenu(_ sender: Any?) {
        showSettings()
    }

    @objc private func newScheduleFromMenu(_ sender: Any?) {
        openMainWindow(onHome: false)
        presentation.openNewSchedule()
        mainWindow?.title = "VM Alexa"
    }

    @objc private func refreshFromMenu(_ sender: Any?) {
        Task { await model.refreshVisibleSurfaces() }
    }

    private func showSettings(pane: SettingsPane? = nil) {
        presentation.openSettings(pane)
        openMainWindow(onHome: false)
        closePanel()
        mainWindow?.title = "VM Alexa"
    }
}

extension AppDelegate: NSWindowDelegate {
    func windowShouldClose(_ sender: NSWindow) -> Bool {
        if sender === mainWindow {
            sender.orderOut(nil)
            model.clearTransientMessages()
            return false
        }
        return true
    }

    func windowDidBecomeMain(_ notification: Notification) {
        guard notification.object as? NSWindow === mainWindow else { return }
        mainWindow?.title = "VM Alexa"
    }
}

private final class MenuPanel: NSPanel {
    var onCancel: (() -> Void)?
    private static let cornerRadius: CGFloat = 24

    init(content: NSView) {
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: 306, height: 180),
            styleMask: [.borderless, .nonactivatingPanel, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        isFloatingPanel = true
        level = .popUpMenu
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        hidesOnDeactivate = false
        isMovable = false
        isReleasedWhenClosed = false
        animationBehavior = .none
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        isExcludedFromWindowsMenu = true
        acceptsMouseMovedEvents = true

        content.wantsLayer = true
        content.layer?.backgroundColor = NSColor.clear.cgColor

        if #available(macOS 26.0, *) {
            let glass = NSGlassEffectView()
            glass.style = .regular
            glass.cornerRadius = Self.cornerRadius
            glass.contentView = content
            contentView = glass
            clipToRoundedPanel(glass)
        } else {
            let effect = NSVisualEffectView()
            effect.material = .menu
            effect.blendingMode = .behindWindow
            effect.state = .active
            effect.wantsLayer = true
            effect.layer?.cornerRadius = Self.cornerRadius
            effect.layer?.cornerCurve = .continuous
            effect.layer?.masksToBounds = true
            content.translatesAutoresizingMaskIntoConstraints = false
            effect.addSubview(content)
            NSLayoutConstraint.activate([
                content.leadingAnchor.constraint(equalTo: effect.leadingAnchor),
                content.trailingAnchor.constraint(equalTo: effect.trailingAnchor),
                content.topAnchor.constraint(equalTo: effect.topAnchor),
                content.bottomAnchor.constraint(equalTo: effect.bottomAnchor)
            ])
            contentView = effect
            clipToRoundedPanel(effect)
        }
    }

    private func clipToRoundedPanel(_ view: NSView) {
        view.wantsLayer = true
        view.layer?.backgroundColor = NSColor.clear.cgColor
        view.layer?.cornerRadius = Self.cornerRadius
        view.layer?.cornerCurve = .continuous
        view.layer?.masksToBounds = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    override func cancelOperation(_ sender: Any?) {
        onCancel?()
    }
}

enum MenuBarIcon {
    static let image: NSImage = {
        if let url = Bundle.main.url(forResource: "MenuBarIcon", withExtension: "png"),
           let image = NSImage(contentsOf: url) {
            image.size = NSSize(width: 18, height: 18)
            image.isTemplate = true
            return image
        }
        let fallback = NSImage(systemSymbolName: "wave.3.right.circle.fill", accessibilityDescription: "VM Alexa")
            ?? NSImage(size: NSSize(width: 18, height: 18))
        fallback.size = NSSize(width: 18, height: 18)
        fallback.isTemplate = false
        return fallback
    }()
}
