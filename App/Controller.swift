import AppKit
import ServiceManagement
import SwiftUI

final class Controller: NSObject, NSApplicationDelegate, NSPopoverDelegate, ObservableObject {
    private let session = Session()
    private let control = LocalControl()
    private let shortcut = Shortcut()
    private var item: NSStatusItem!
    private let popover = NSPopover()
    private var glyph: MenuGlyph?
    private var sessionID: UUID?
    private var priorDuration: Int?
    private var locked = false
    private var lastUpdateCheck = Date.distantPast
    @Published var allowed = hasPointerAccess()
    @Published var verified = false
    @Published var message = ""
    @Published var config = Config()
    @Published var configError: String?
    @Published var minutes = Config().minutes
    @Published private var scene = Daylight(phase: 0)
    var daylight: Daylight {
        guard minutes == 0 else { return scene }
        var light = Daylight.midday
        light.drift = scene.drift
        return light
    }
    var showNight: Bool { !running && (finished || minutes == 0) }
    @Published var finished = false
    @Published var sceneVisible = false
    @Published var running = false
    @Published var paused = false
    @Published var remaining = 0
    @Published var nextMove: Int?
    @Published var lastMove: Date?
    @Published var updating = false
    @Published var updateMessage = ""
    @Published var editing = false
    @Published var login = SMAppService.mainApp.status == .enabled
    var ready: Bool { config.awakeOnly == 1 || verified }
    var mode: String { config.awakeOnly == 1 ? "awake" : "pointer" }
    private var status: Status {
        Status(
            running: running, paused: paused, mode: mode,
            remainingSeconds: running && minutes != 0 ? remaining : nil,
            nextMoveSeconds: nextMove, sessionID: sessionID, error: configError ?? session.error)
    }

    func reloadConfig() {
        guard !running else { return }
        do {
            let updated = try Config.load()
            if updated.minutes != config.minutes || updated.remember != config.remember {
                minutes = updated.minutes
            }
            apply(updated)
        } catch { configError = error.localizedDescription }
    }

    private func apply(_ updated: Config) {
        config = updated
        configError = nil
        if item != nil && !shortcut.configure(enabled: updated.shortcut == 1) {
            message = "Shortcut unavailable. Check for a conflict."
        }
    }

    func saveConfig(_ updated: Config, expected: Config) throws {
        guard !running else { throw Config.Invalid(reason: "Stop the session before saving.") }
        try updated.save(expected: expected)
        apply(updated)
        minutes = updated.minutes
        UserDefaults.standard.removeObject(forKey: "lastDuration")
    }

    func setLogin(_ enabled: Bool) throws {
        if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        login = SMAppService.mainApp.status == .enabled
        if enabled && !login {
            throw Config.Invalid(reason: "Approve CursorAwake under Login Items in System Settings.")
        }
    }

    private func changeDuration(_ value: Int) {
        minutes = value
        let seconds = value * 60
        session.setRemaining(seconds: value == 0 ? .infinity : Double(seconds))
        remaining = seconds
        updateDaylight(seconds: Double(seconds))
        renderItem()
    }

    func select(_ value: Int) {
        if running {
            priorDuration = nil
            changeDuration(value)
        } else {
            minutes = value
        }
        if config.remember == 1 { UserDefaults.standard.set(value, forKey: "lastDuration") }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        control.handle = { [weak self] request in self?.handle(request) ?? Status(error: "Unavailable") }
        guard control.listen() else {
            NSApp.terminate(nil)
            return
        }
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.target = self
        item.button?.action = #selector(togglePanel)
        item.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
        shortcut.action = { [weak self] in self?.toggle() }
        reloadConfig()
        if config.remember == 1, let last = UserDefaults.standard.object(forKey: "lastDuration") as? Int,
            (0...1440).contains(last)
        {
            minutes = last
        }
        verified = allowed && UserDefaults.standard.bool(forKey: "verified")
        locked = screenLocked()
        let notifications = DistributedNotificationCenter.default()
        notifications.addObserver(
            self, selector: #selector(lockChanged(_:)), name: Notification.Name("com.apple.screenIsLocked"),
            object: nil)
        notifications.addObserver(
            self, selector: #selector(lockChanged(_:)), name: Notification.Name("com.apple.screenIsUnlocked"),
            object: nil)
        popover.delegate = self
        popover.behavior = .transient
        let host = NSHostingController(rootView: Panel(model: self))
        host.sizingOptions = [.preferredContentSize]
        popover.contentViewController = host
        popover.contentSize = host.view.fittingSize
        refresh()
        if !CommandLine.arguments.contains("--background") && !login {
            NSApp.activate(ignoringOtherApps: true)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { self.show() }
        }
        Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in self?.refresh() }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        DispatchQueue.main.async { self.show() }
        return true
    }

    @objc private func lockChanged(_ note: Notification) {
        locked = note.name.rawValue == "com.apple.screenIsLocked"
        if locked { session.pause() } else if config.resume == 1 { session.resume() }
        refresh()
    }

    @objc private func togglePanel() {
        guard let button = item.button else { return }
        if NSApp.currentEvent?.type == .rightMouseUp {
            popover.performClose(nil)
            let menu = NSMenu()
            func add(_ title: String, _ action: Selector) {
                menu.addItem(withTitle: title, action: action, keyEquivalent: "").target = self
            }
            add("Show CursorAwake", #selector(show))
            if paused { add("Resume", #selector(resume)) }
            if running {
                add("Stop session", #selector(toggle))
            } else {
                reloadConfig()
            }
            menu.addItem(.separator())
            for value in config.presets {
                let prefix = running ? "Set remaining time to" : "Start for"
                let unlimited = running ? "Remove time limit" : "Start until stopped"
                add(value == 0 ? unlimited : "\(prefix) \(value) min", #selector(quick(_:)))
                menu.items.last?.tag = value
            }
            menu.addItem(.separator())
            menu.addItem(
                withTitle: "Quit CursorAwake", action: #selector(NSApplication.terminate(_:)),
                keyEquivalent: "q")
            menu.popUp(positioning: nil, at: NSPoint(x: 0, y: button.bounds.maxY), in: button)
        } else if popover.isShown {
            popover.performClose(nil)
        } else {
            show()
        }
    }

    @objc private func quick(_ sender: NSMenuItem) {
        select(sender.tag)
        if !running { toggle() }
    }

    @objc private func show() {
        guard let button = item.button, !popover.isShown else { return }
        NSApp.activate(ignoringOtherApps: true)
        refreshAccess()
        reloadConfig()
        login = SMAppService.mainApp.status == .enabled
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        popover.contentViewController?.view.window?.makeKey()
    }

    func authorize() {
        refreshAccess()
        guard !allowed else { return }
        let granted = CGRequestPostEventAccess()
        refreshAccess()
        if !granted && !allowed {
            NSWorkspace.shared.open(
                URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
        }
    }

    func test() {
        let result = verifyMovement(distance: 20, preview: true)
        refreshAccess()
        verified = result == .verified
        UserDefaults.standard.set(allowed && verified, forKey: "verified")
        if result == .outward && !allowed {
            message = "macOS reports no access to post mouse events. Request pointer access and retry."
        } else {
            message = result.rawValue
        }
    }

    @objc func toggle() {
        let result = handle(Command(verb: .toggle))
        if let error = result.error {
            message = ready ? error : ""
            show()
        }
    }

    @objc func resume() {
        if !locked && !screenLocked() && paused {
            session.resume()
            refresh()
        }
    }

    private func handle(_ request: Command) -> Status {
        if request.verb == .status {
            if !running { reloadConfig() }
            return status
        }
        if request.verb == .duration {
            guard running else { return Status(error: "No active session.") }
            guard let value = request.minutes, (0...1440).contains(value) else {
                return Status(error: "Invalid duration.")
            }
            if priorDuration == nil { priorDuration = minutes }
            changeDuration(value)
            return status
        }
        if request.verb == .stop || (request.verb == .toggle && running) {
            if request.sessionID == nil || request.sessionID == sessionID {
                if running { finish("Stopped.") }
            }
            return status
        }
        guard !running else {
            var reply = status
            reply.error = "A session is already running."
            return reply
        }
        reloadConfig()
        refreshAccess()
        if let error = configError ?? restriction() { return Status(error: error) }
        if updating { return Status(error: "Homebrew upgrade in progress.") }
        guard !locked && !screenLocked() else { return Status(error: "Unlock the screen first.") }
        guard ready else { return Status(error: "Run Test pointer movement in the CursorAwake menu.") }
        let duration = request.minutes ?? minutes
        guard (0...1440).contains(duration) else { return Status(error: "Invalid duration.") }
        guard session.start(seconds: duration == 0 ? .infinity : Double(duration * 60), config: config) else {
            return status
        }
        priorDuration = request.minutes == nil ? nil : minutes
        editing = false
        minutes = duration
        sessionID = UUID()
        finished = false
        running = true
        message = ""
        refresh()
        return status
    }

    func popoverDidShow(_ notification: Notification) { sceneVisible = true }
    func popoverWillClose(_ notification: Notification) { sceneVisible = false }

    func updateDaylight(seconds: Double) {
        guard running, !paused else { return }
        var next =
            minutes == 0
            ? Daylight.midday : Daylight.timed(remaining: seconds, duration: Double(minutes * 60))
        next.drift = daylight.drift + (sceneVisible ? 1 : 0)
        scene = next
    }

    private func restriction() -> String? {
        if !config.withinHours(Calendar.current.component(.hour, from: Date())) {
            return "Outside working hours."
        }
        if config.battery == 1 && onBattery() { return "Stopped on battery power." }
        return nil
    }

    private func finish(_ reason: String) {
        session.stop()
        sessionID = nil
        finished = true
        running = false
        paused = false
        nextMove = nil
        if let priorDuration { minutes = priorDuration }
        priorDuration = nil
        message = reason
        reloadConfig()
        renderItem()
    }

    private func refreshAccess() {
        let current = hasPointerAccess()
        guard current != allowed else { return }
        allowed = current
        if allowed {
            if !running && !verified { message = "" }
        } else {
            verified = false
            UserDefaults.standard.removeObject(forKey: "verified")
            if running && config.awakeOnly == 0 { finish("Pointer access revoked.") }
        }
    }

    private func refresh() {
        refreshAccess()
        if running {
            if let reason = restriction() {
                finish(reason)
                return
            }
            if locked || screenLocked() {
                session.pause()
            } else if session.paused && config.resume == 1 {
                session.resume()
            }
            session.tick()
            if !session.running {
                if session.error != nil && config.awakeOnly == 0 {
                    verified = false
                    UserDefaults.standard.removeObject(forKey: "verified")
                }
                finish(session.error ?? "Session finished.")
                return
            }
            paused = session.paused
            updateDaylight(seconds: session.remaining)
            remaining = session.remaining.isFinite ? Int(ceil(session.remaining)) : 0
            nextMove = session.nextMoveSeconds
            lastMove = session.lastMove
        } else if config.updates == 1 && Date().timeIntervalSince(lastUpdateCheck) >= 86400 {
            runUpdate()
        }
        renderItem()
    }

    private func renderItem() {
        let symbol: MenuGlyph = configError != nil ? .error : paused ? .paused : running ? .active : .idle
        if glyph != symbol {
            item.button?.image = symbol.image()
            glyph = symbol
        }
        item.button?.title =
            config.showTime == 1 && running
            ? (minutes == 0 ? " ∞" : String(format: " %d:%02d", remaining / 60, remaining % 60)) : ""
        item.button?.toolTip = "CursorAwake · " + status.summary
    }

    func runUpdate() {
        lastUpdateCheck = Date()
        guard !running, !updating else { return }
        guard Bundle.main.bundlePath == "/Applications/CursorAwake.app",
            FileManager.default.fileExists(atPath: "/opt/homebrew/Caskroom/cursorawake")
        else {
            updateMessage = "Updates require the Homebrew cask in Applications."
            return
        }
        updating = true
        updateMessage = "Checking Homebrew…"
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/opt/homebrew/bin/brew")
        task.arguments = ["upgrade", "--cask", "leue21/tap/cursorawake"]
        task.terminationHandler = { [weak self] result in
            DispatchQueue.main.async {
                self?.updating = false
                self?.updateMessage =
                    result.terminationStatus == 0
                    ? "Up to date or upgraded. Reopen after an upgrade." : "Homebrew upgrade failed."
            }
        }
        do { try task.run() } catch {
            updating = false
            updateMessage = error.localizedDescription
        }
    }
}
