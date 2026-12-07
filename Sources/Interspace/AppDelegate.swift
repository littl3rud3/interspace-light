import AppKit
import ApplicationServices
import CDockSwipe
import Combine
import os
import ServiceManagement

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private static let loginItemSetUpKey = "loginItemSetUp"

    private var statusItem: NSStatusItem?
    private let controller = TransitionController()
    private var permissionTimer: Timer?

    private let settings = AppSettings.shared
    private var settingsObserver: AnyCancellable?
    private var hasAccessibility = false
    private var tapInstalled = false
    private var keyTapInstalled = false
    private var hasTrackpad = false

    private let log = Logger(subsystem: "com.cnrad.interspace", category: "state")
    private var lastStatus = ""

    func applicationDidFinishLaunching(_ notification: Notification) {
        // The notice comes before the value changes, so read it one step later.
        settingsObserver = settings.objectWillChange.sink { [weak self] _ in
            DispatchQueue.main.async {
                self?.evaluate()
            }
        }

        setUpStatusItem()

        // Open at login is on by default. This runs one time, so a later choice in the menu stays.
        if !UserDefaults.standard.bool(forKey: Self.loginItemSetUpKey) {
            UserDefaults.standard.set(true, forKey: Self.loginItemSetUpKey)
            setOpensAtLogin(true)
        }
        log.notice("opens at login: \(self.opensAtLogin)")

        SpaceShortcuts.onStep = { [weak self] step in
            self?.controller.keyboardStep(step)
        }

        MultitouchMonitor.shared.onFrame = { [weak self] frame in
            self?.controller.handle(frame)
        }
        hasTrackpad = MultitouchMonitor.shared.start()

        // The prompt appears one time. The timer below sees the result.
        let prompt = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(prompt)

        evaluate()

        let workspace = NSWorkspace.shared.notificationCenter
        workspace.addObserver(self, selector: #selector(didWake), name: NSWorkspace.didWakeNotification, object: nil)
        // The permission and the keyboard shortcuts change in System Settings. See `updatePolling`.
        for name in [NSWorkspace.didActivateApplicationNotification, NSWorkspace.didDeactivateApplicationNotification] {
            workspace.addObserver(self, selector: #selector(frontAppChanged(_:)), name: name, object: nil)
        }
        NotificationCenter.default.addObserver(
            self, selector: #selector(screensChanged),
            name: NSApplication.didChangeScreenParametersNotification, object: nil
        )
    }

    /// Turns the transition on only when every part it needs works. If not, the system swipe stays as it is.
    private func evaluate() {
        hasAccessibility = AXIsProcessTrusted()

        if hasAccessibility, !tapInstalled {
            tapInstalled = ds_tap_install()
        }
        if hasAccessibility, !keyTapInstalled {
            keyTapInstalled = SpaceShortcuts.install()
            log.notice("keyboard tap installed: \(self.keyTapInstalled)")
        }
        if !hasTrackpad {
            hasTrackpad = MultitouchMonitor.shared.start()
        }

        let active = settings.transition.isCustom && hasAccessibility && tapInstalled && hasTrackpad && Spaces.isAvailable
        let status = "active=\(active) transition=\(settings.transition.rawValue) accessibility=\(hasAccessibility) "
            + "tap=\(tapInstalled) trackpad=\(hasTrackpad) spaces=\(Spaces.isAvailable)"
        if status != lastStatus {
            lastStatus = status
            log.notice("\(status, privacy: .public)")
        }

        controller.isEnabled = active
        ds_tap_set_suppress(active)
        // The keyboard shortcuts get the same transition as the swipe. Read again each time: the user can
        // change the shortcuts in System Settings.
        SpaceShortcuts.update(enabled: active && keyTapInstalled)
        statusItem?.button?.appearsDisabled = !active
        updatePolling()
    }

    private static let systemSettingsBundleID = "com.apple.systempreferences"

    /// True when no part waits for the user or for a device, so nothing can change without a notice.
    private var isFullySetUp: Bool {
        hasAccessibility && tapInstalled && keyTapInstalled && hasTrackpad
    }

    /// `evaluate` runs every 2 s only while its result can change with no notice to the app:
    /// - a part is missing (a permission not given yet, no trackpad found, a tap not installed);
    /// - System Settings is in front, where the user gives and takes away the permission and changes
    ///   the keyboard shortcuts.
    /// At all other times the app has no timer. A change of the app's own settings, a wake, a change of
    /// the displays and the menu call `evaluate` directly.
    private func updatePolling() {
        let settingsInFront = NSWorkspace.shared.frontmostApplication?.bundleIdentifier == Self.systemSettingsBundleID
        let needed = !isFullySetUp || settingsInFront
        if needed, permissionTimer == nil {
            let timer = Timer(timeInterval: 2, repeats: true) { [weak self] _ in self?.evaluate() }
            timer.tolerance = 0.5
            RunLoop.main.add(timer, forMode: .common)
            permissionTimer = timer
        } else if !needed, permissionTimer != nil {
            permissionTimer?.invalidate()
            permissionTimer = nil
        }
    }

    @objc private func frontAppChanged(_ notification: Notification) {
        let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
        guard app?.bundleIdentifier == Self.systemSettingsBundleID else { return }
        // To the front: the timer starts. Away from the front: one last read of what the user changed.
        evaluate()
    }

    @objc private func didWake() {
        // The contact callbacks can stop after sleep.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in
            guard let self else { return }
            self.hasTrackpad = MultitouchMonitor.shared.start()
            self.evaluate()
        }
    }

    @objc private func screensChanged() {
        controller.displaysChanged()
        hasTrackpad = MultitouchMonitor.shared.start()
        evaluate()
    }

    // MARK: - Menu

    private func setUpStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = item.button {
            button.image = MenuBarIcon.image()
        }
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        // Earlier versions could hide the icon. The settings are in its menu now, so it is always there.
        item.isVisible = true
        statusItem = item
    }

    /// The user opened the app again while it runs: from Spotlight, Finder or Launchpad. The settings
    /// are in the menu of the icon, so open that.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        statusItem?.button?.performClick(nil)
        return false
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        evaluate()
        menu.removeAllItems()

        menu.addItem(.sectionHeader(title: "Transition"))
        for style in TransitionStyle.allCases {
            let item = actionItem(style.title, #selector(chooseTransition(_:)))
            item.representedObject = style.rawValue
            item.toolTip = style.detail
            item.state = settings.transition == style ? .on : .off
            menu.addItem(item)
        }

        menu.addItem(.separator())
        menu.addItem(.sectionHeader(title: "Swipe Sensitivity"))
        let sensitivity = NSMenuItem()
        sensitivity.view = SensitivitySliderView(settings: settings)
        menu.addItem(sensitivity)

        menu.addItem(.separator())

        let login = actionItem("Open at Login", #selector(toggleOpensAtLogin))
        login.state = opensAtLogin ? .on : .off
        menu.addItem(login)

        var problems: [NSMenuItem] = []
        if !hasAccessibility {
            problems.append(actionItem("Allow Accessibility Access…", #selector(openAccessibilitySettings)))
        }
        if !hasTrackpad {
            problems.append(infoItem("No trackpad found"))
        }
        if !Spaces.isAvailable {
            problems.append(infoItem("Space list is not available on this macOS version"))
        }
        if hasAccessibility, !tapInstalled {
            problems.append(infoItem("Could not start the gesture filter"))
        }
        if !problems.isEmpty {
            menu.addItem(.separator())
            problems.forEach(menu.addItem)
        }

        menu.addItem(.separator())
        let quit = NSMenuItem(title: "Quit Interspace", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        menu.addItem(quit)
    }

    private func actionItem(_ title: String, _ action: Selector) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        return item
    }

    private func infoItem(_ title: String) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.isEnabled = false
        return item
    }

    @objc private func chooseTransition(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let style = TransitionStyle(rawValue: raw) else { return }
        settings.transition = style
        evaluate()
    }

    private var opensAtLogin: Bool {
        SMAppService.mainApp.status == .enabled
    }

    private func setOpensAtLogin(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            log.error("open at login: \(error.localizedDescription, privacy: .public)")
        }
    }

    @objc private func toggleOpensAtLogin() {
        setOpensAtLogin(!opensAtLogin)
    }

    @objc private func openAccessibilitySettings() {
        open("x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")
    }

    private func open(_ string: String) {
        guard let url = URL(string: string) else { return }
        NSWorkspace.shared.open(url)
    }
}
