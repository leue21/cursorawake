import ApplicationServices
import CoreGraphics
import Foundation
import IOKit.pwr_mgt

func destination(from point: CGPoint, bounds: CGRect, distance: CGFloat) -> CGPoint {
    let dx = point.x + distance < bounds.maxX ? distance : -distance
    return CGPoint(x: point.x + dx, y: point.y)
}

struct Schedule {
    var deadline: TimeInterval
    var nextMove: TimeInterval

    var config = Config()
    var lastVerified: TimeInterval?

    enum Action { case stop, wait, move }

    func action(now: TimeInterval, idle: TimeInterval, dragging: Bool) -> Action {
        if now >= deadline { return .stop }
        guard now >= nextMove, !dragging else { return .wait }
        // Our own pointer return resets the system idle counter.
        if let lastVerified, idle >= now - lastVerified { return .move }
        return idle >= Double(config.idle) ? .move : .wait
    }
}

private func dragging() -> Bool {
    [CGMouseButton.left, .right, .center].contains {
        CGEventSource.buttonState(.combinedSessionState, button: $0)
    }
}

private func post(_ point: CGPoint) -> Bool {
    guard
        let event = CGEvent(
            mouseEventSource: nil, mouseType: .mouseMoved,
            mouseCursorPosition: point, mouseButton: .left)
    else { return false }
    event.post(tap: .cghidEventTap)
    // HID events are delivered asynchronously.
    Thread.sleep(forTimeInterval: 0.06)
    guard let actual = CGEvent(source: nil)?.location else { return false }
    return hypot(actual.x - point.x, actual.y - point.y) < 0.75
}

func hasPointerAccess() -> Bool {
    AXIsProcessTrusted() || CGPreflightPostEventAccess()
}

func verifyMovement(distance: CGFloat) -> Bool {
    // macOS enforces event posting. Verify both positions even when preflight is inconclusive.
    guard !dragging(),
        let point = CGEvent(source: nil)?.location
    else { return false }
    var display = CGDirectDisplayID()
    var count: UInt32 = 0
    guard CGGetDisplaysWithPoint(point, 1, &display, &count) == .success, count > 0 else { return false }
    let target = destination(from: point, bounds: CGDisplayBounds(display), distance: distance)
    // Don't pull the pointer back if the user took over.
    guard post(target), !dragging() else { return false }
    return post(point)
}

struct SessionSystem {
    var uptime: () -> TimeInterval = { ProcessInfo.processInfo.systemUptime }
    var idleSeconds: () -> TimeInterval = {
        return [
            CGEventType.mouseMoved, .keyDown, .scrollWheel, .leftMouseUp, .rightMouseUp,
            .otherMouseUp, .flagsChanged,
        ].map {
            CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: $0)
        }.min() ?? 0
    }
    var isDragging: () -> Bool = dragging
    var move: (CGFloat) -> Bool = verifyMovement
    var preventSleep: () -> IOPMAssertionID? = {
        var id = IOPMAssertionID()
        let result = IOPMAssertionCreateWithName(
            kIOPMAssertionTypePreventUserIdleDisplaySleep as CFString,
            IOPMAssertionLevel(kIOPMAssertionLevelOn), "CursorAwake" as CFString, &id)
        return result == kIOReturnSuccess ? id : nil
    }
    var releaseSleep: (IOPMAssertionID) -> Void = { IOPMAssertionRelease($0) }
}

final class Session {
    private let system: SessionSystem
    private var assertion: IOPMAssertionID?

    init(system: SessionSystem = SessionSystem()) { self.system = system }
    deinit { stop() }

    private var schedule: Schedule?
    private(set) var error: String?
    private(set) var lastMove: Date?
    var running: Bool { schedule != nil }
    private var now: TimeInterval { system.uptime() }
    var paused: Bool { running && assertion == nil }
    var nextMoveSeconds: Int? {
        guard let schedule, !paused, schedule.config.awakeOnly == 0, !system.isDragging() else { return nil }
        let current = now
        let idle = system.idleSeconds()
        let ownMove = schedule.lastVerified.map { idle >= current - $0 } ?? false
        return Int(
            ceil(max(0, schedule.nextMove - current, ownMove ? 0 : Double(schedule.config.idle) - idle)))
    }
    var remaining: TimeInterval { max(0, (schedule?.deadline ?? 0) - now) }

    func start(seconds: TimeInterval, config: Config) -> Bool {
        stop()
        error = nil
        lastMove = nil
        assertion = system.preventSleep()
        guard assertion != nil else {
            error = "Could not prevent display sleep."
            return false
        }
        schedule = Schedule(deadline: now + seconds, nextMove: now, config: config)
        return true
    }

    func setRemaining(seconds: TimeInterval) {
        schedule?.deadline = now + seconds
    }

    func stop() {
        if let assertion { system.releaseSleep(assertion) }
        assertion = nil
        schedule = nil
    }

    func pause() {
        guard let assertion else { return }
        system.releaseSleep(assertion)
        self.assertion = nil
    }

    func resume() {
        guard paused else { return }
        guard remaining > 0 else {
            stop()
            return
        }
        assertion = system.preventSleep()
        if assertion == nil {
            stop()
            error = "Could not resume display assertion."
        }
    }

    func tick() {
        guard let schedule else { return }
        let current = now
        if current >= schedule.deadline {
            stop()
            return
        }
        guard !paused, schedule.config.awakeOnly == 0 else { return }
        switch schedule.action(now: current, idle: system.idleSeconds(), dragging: system.isDragging()) {
        case .stop: stop()
        case .wait: break
        case .move:
            guard system.move(CGFloat(schedule.config.distance)) else {
                stop()
                error = "Movement failed. Check pointer access and retry."
                return
            }
            lastMove = Date()
            self.schedule?.lastVerified = now
            self.schedule?.nextMove = now + Double(schedule.config.interval)
        }
    }
}
