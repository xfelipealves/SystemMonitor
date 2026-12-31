import AppKit

/// Owns the menu bar item and its menu, and refreshes both on a timer.
final class StatusMenuController: NSObject, NSMenuDelegate {
    private enum Config {
        static let refreshIntervals = [1, 2, 5]
        static let defaultRefreshInterval = 2
        static let refreshIntervalKey = "refreshInterval"
        static let memoryRows = 8
        static let cpuRows = 5
        static let quitGracePeriod: TimeInterval = 3
        static let storageSettingsURL = URL(string: "x-apple.systempreferences:com.apple.settings.Storage")!
    }

    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let stats = SystemStats()
    private let sampler = ProcessSampler()
    private var timer: Timer?

    private var summaryItem = NSMenuItem()
    private var pressureItem = NSMenuItem()
    private var launchAtLoginItem = NSMenuItem()
    private var memoryItems: [NSMenuItem] = []
    private var cpuItems: [NSMenuItem] = []
    private var isMenuOpen = false

    func start() {
        statusItem.menu = buildMenu()
        refresh()
        startTimer()
    }

    /// Seconds between refreshes, chosen under "Refresh Every" and saved in UserDefaults.
    private var refreshInterval: Int {
        get {
            let saved = UserDefaults.standard.integer(forKey: Config.refreshIntervalKey)
            return Config.refreshIntervals.contains(saved) ? saved : Config.defaultRefreshInterval
        }
        set { UserDefaults.standard.set(newValue, forKey: Config.refreshIntervalKey) }
    }

    private func startTimer() {
        timer?.invalidate()
        let timer = Timer(timeInterval: TimeInterval(refreshInterval), repeats: true) { [weak self] _ in self?.refresh() }
        RunLoop.main.add(timer, forMode: .common)  // .common keeps it ticking while the menu is open
        self.timer = timer
    }

    // MARK: - Building

    /// Builds the whole menu with the current language. Called again when the language changes.
    private func buildMenu() -> NSMenu {
        let menu = NSMenu()
        menu.delegate = self

        summaryItem = NSMenuItem()
        summaryItem.image = symbol("chart.bar")
        menu.addItem(summaryItem)

        pressureItem = NSMenuItem()
        pressureItem.image = symbol("memorychip")
        menu.addItem(pressureItem)

        let storageItem = NSMenuItem(title: L10n.storageSettings, action: #selector(openStorageSettings), keyEquivalent: "")
        storageItem.target = self
        storageItem.image = symbol("internaldrive")
        menu.addItem(storageItem)

        menu.addItem(.separator())
        menu.addItem(.sectionHeader(title: L10n.topMemoryHeader))
        memoryItems = (0..<Config.memoryRows).map { _ in makeProcessItem() }
        memoryItems.forEach(menu.addItem)

        menu.addItem(.separator())
        menu.addItem(.sectionHeader(title: L10n.topCPUHeader))
        cpuItems = (0..<Config.cpuRows).map { _ in makeProcessItem() }
        cpuItems.forEach(menu.addItem)

        menu.addItem(.separator())
        launchAtLoginItem = NSMenuItem(title: L10n.launchAtLogin, action: #selector(toggleLaunchAtLogin), keyEquivalent: "")
        launchAtLoginItem.target = self
        launchAtLoginItem.image = symbol("power.circle")
        menu.addItem(launchAtLoginItem)
        menu.addItem(buildRefreshItem())
        menu.addItem(buildLanguageItem())

        let quitItem = NSMenuItem(title: L10n.quit, action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        quitItem.image = symbol("power")
        menu.addItem(quitItem)
        return menu
    }

    private func buildLanguageItem() -> NSMenuItem {
        let submenu = NSMenu()
        for language in Language.allCases {
            let option = NSMenuItem(title: language.displayName, action: #selector(selectLanguage(_:)), keyEquivalent: "")
            option.target = self
            option.representedObject = language
            option.state = language == L10n.language ? .on : .off
            submenu.addItem(option)
        }

        let item = NSMenuItem(title: L10n.languageMenu, action: nil, keyEquivalent: "")
        item.image = symbol("globe")
        item.submenu = submenu
        return item
    }

    private func buildRefreshItem() -> NSMenuItem {
        let submenu = NSMenu()
        for seconds in Config.refreshIntervals {
            let option = NSMenuItem(title: L10n.seconds(seconds), action: #selector(selectRefreshInterval(_:)), keyEquivalent: "")
            option.target = self
            option.tag = seconds
            option.state = seconds == refreshInterval ? .on : .off
            submenu.addItem(option)
        }

        let item = NSMenuItem(title: L10n.refreshMenu, action: nil, keyEquivalent: "")
        item.image = symbol("clock.arrow.circlepath")
        item.submenu = submenu
        return item
    }

    private func makeProcessItem() -> NSMenuItem {
        let item = NSMenuItem()
        item.target = self
        item.isHidden = true
        return item
    }

    private func symbol(_ name: String) -> NSImage? {
        NSImage(systemSymbolName: name, accessibilityDescription: nil)
    }

    // MARK: - Refreshing

    func menuWillOpen(_ menu: NSMenu) {
        isMenuOpen = true
        refreshMenu()
    }

    func menuDidClose(_ menu: NSMenu) {
        isMenuOpen = false
    }

    private func refresh() {
        let cpu = stats.cpuUsage()
        let memory = stats.memoryUsage()
        let disk = stats.diskUsage()
        let pressure = stats.memoryPressure()

        statusItem.button?.attributedTitle = Formatting.statusTitle([
            StatusMetric(symbol: "cpu", percent: cpu),
            StatusMetric(symbol: "memorychip", percent: memory.percent, color: Formatting.alertColor(for: pressure)),
            StatusMetric(symbol: "internaldrive", percent: disk.percent),
        ])
        statusItem.button?.toolTip = L10n.statusTooltip(cpu: Formatting.cpu(cpu),
                                                        memory: Formatting.cpu(memory.percent),
                                                        disk: Formatting.cpu(disk.percent))
        summaryItem.title = L10n.summary(memoryUsed: Formatting.memory(memory.usedBytes),
                                         memoryTotal: Formatting.memory(memory.totalBytes),
                                         diskUsed: Formatting.disk(disk.usedBytes),
                                         diskTotal: Formatting.disk(disk.totalBytes))
        pressureItem.title = L10n.pressureSummary(pressure, swapUsed: Formatting.memory(stats.swapUsage().usedBytes))

        sampler.sample()
        if isMenuOpen { refreshMenu() }
    }

    /// Updates items in place instead of rebuilding them, so the open menu never flickers.
    private func refreshMenu() {
        fill(memoryItems, with: sampler.topByMemory(limit: Config.memoryRows)) { Formatting.memory(Int64($0.memoryBytes)) }
        fill(cpuItems, with: sampler.topByCPU(limit: Config.cpuRows)) { Formatting.cpu($0.cpuPercent) }
        launchAtLoginItem.state = LaunchAtLogin.isEnabled ? .on : .off
    }

    private func fill(_ items: [NSMenuItem], with groups: [ProcessGroup], value: (ProcessGroup) -> String) {
        for (item, group) in zip(items, groups) {
            item.isHidden = false
            item.image = group.icon
            item.attributedTitle = Formatting.processTitle(name: group.displayName, value: value(group))
            item.representedObject = group
            item.action = group.canQuit ? #selector(quitProcessGroup(_:)) : nil
            let quitHint = group.canQuit ? L10n.quitTooltip(processCount: group.pids.count) : L10n.protectedTooltip
            item.toolTip = group.launchedBy.isEmpty ? quitHint : L10n.launchedBy(group.launchedBy.sorted()) + "\n" + quitHint
        }
        items.dropFirst(groups.count).forEach { $0.isHidden = true }
    }

    // MARK: - Actions

    @objc private func quitProcessGroup(_ sender: NSMenuItem) {
        guard let group = sender.representedObject as? ProcessGroup else { return }

        let failures: Int
        switch Alerts.askHowToQuit(group) {
        case .quit:
            failures = ProcessTerminator.quit(group)
            if failures == 0 && !group.isApp { warnIfStillRunning(group) }  // an app may be asking to save
        case .forceQuit: failures = ProcessTerminator.forceQuit(group)
        case .cancel: return
        }
        if failures > 0 {
            Alerts.show(L10n.quitFailed(count: failures, name: group.name))
        }
    }

    /// Command-line programs may ignore a normal quit without any error, so look again a moment later.
    private func warnIfStillRunning(_ group: ProcessGroup) {
        Timer.scheduledTimer(withTimeInterval: Config.quitGracePeriod, repeats: false) { _ in
            let count = ProcessTerminator.stillRunning(group)
            if count > 0 { Alerts.show(L10n.stillRunning(count: count, name: group.name)) }
        }
    }

    @objc private func toggleLaunchAtLogin() {
        do {
            if try LaunchAtLogin.toggle() == .needsApproval {
                Alerts.show(L10n.launchAtLoginApproval)
                LaunchAtLogin.openSystemSettings()
            }
        } catch {
            Alerts.show(L10n.launchAtLoginFailed(error.localizedDescription))
        }
        launchAtLoginItem.state = LaunchAtLogin.isEnabled ? .on : .off
    }

    @objc private func openStorageSettings() {
        NSWorkspace.shared.open(Config.storageSettingsURL)
    }

    @objc private func selectRefreshInterval(_ sender: NSMenuItem) {
        refreshInterval = sender.tag
        sender.menu?.items.forEach { $0.state = $0.tag == sender.tag ? .on : .off }
        startTimer()
    }

    @objc private func selectLanguage(_ sender: NSMenuItem) {
        guard let language = sender.representedObject as? Language else { return }
        L10n.language = language
        statusItem.menu = buildMenu()
        refresh()
    }
}
