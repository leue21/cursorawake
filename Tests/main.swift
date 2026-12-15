import Foundation

let schedule = Schedule(deadline: 100, nextMove: 45)
assert(schedule.action(now: 44, idle: 40, dragging: false) == .wait)
assert(schedule.action(now: 45, idle: 29, dragging: false) == .wait)
assert(schedule.action(now: 45, idle: 30, dragging: true) == .wait)
assert(schedule.action(now: 45, idle: 30, dragging: false) == .move)
assert(schedule.action(now: 100, idle: 60, dragging: false) == .stop)
for origin in [-1920, 0, 1920] {
    let bounds = CGRect(x: origin, y: 0, width: 1920, height: 1080)
    for x in [bounds.minX, bounds.midX, bounds.maxX - 1] {
        let p = CGPoint(x: x, y: 100)
        let target = destination(from: p, bounds: bounds, distance: 20)
        assert(bounds.contains(target) && abs(target.x - p.x) == 20)
    }
}

let startPoint = CGPoint.zero
let endPoint = CGPoint(x: 20, y: 0)
var samples = 0
let delayed = observeMovement(from: startPoint, to: endPoint, returning: false) {
    samples += 1
    return samples < 7 ? startPoint : endPoint
}
assert(delayed == .verified)
assert(observeMovement(from: startPoint, to: endPoint, returning: false) { startPoint } == .outward)
assert(observeMovement(from: endPoint, to: startPoint, returning: true) { endPoint } == .returning)
assert(observeMovement(from: startPoint, to: endPoint, returning: false) { nil } == .unreadable)
assert(
    observeMovement(from: startPoint, to: endPoint, returning: false) { CGPoint(x: 3, y: 4) } == .interrupted)

func testConfig() throws {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let file = dir.appendingPathComponent("config.toml")
    let defaults = try Config.load(from: file)
    assert(defaults == Config())
    assert(defaults.resume == 1)
    try defaults.save(to: file, expected: defaults)
    defer { try? FileManager.default.removeItem(at: dir) }
    try "resume_on_unlock = 0\n".write(to: file, atomically: true, encoding: .utf8)
    let manual = try Config.load(from: file)
    assert(manual.resume == 0)
    try "idle_seconds = 90 # keep\n".write(to: file, atomically: true, encoding: .utf8)
    let partial = try Config.load(from: file)
    assert(partial == Config(idle: 90))
    assert(partial.resume == 1)
    let custom = Config(distance: 7, interval: 10, idle: 60, minutes: 0)
    try custom.save(to: file, expected: partial)
    let loaded = try Config.load(from: file)
    assert(loaded == custom)
    let text = try String(contentsOf: file, encoding: .utf8)
    assert(text.contains("idle_seconds = 60 # keep"))
    do {
        try defaults.save(to: file, expected: partial)
        assertionFailure("stale edit accepted")
    } catch is Config.Invalid {}
    for bad in [
        "idle_seconds = 0", "interval_seconds = 3601", "distance_points = -1",
        "duration_minutes = x", "unknown = 1", "idle_seconds=1\nidle_seconds=2",
    ] {
        try bad.write(to: file, atomically: true, encoding: .utf8)
        do {
            _ = try Config.load(from: file)
            assertionFailure("accepted \(bad)")
        } catch is Config.Invalid {}
    }
    let timing = Schedule(deadline: 200, nextMove: 100, config: custom, lastVerified: 90)
    assert(timing.action(now: 100, idle: 10, dragging: false) == .move)
    assert(timing.action(now: 100, idle: 9, dragging: false) == .wait)
    assert(timing.action(now: 160, idle: 60, dragging: false) == .move)
}
try testConfig()

func testConfigBoundaries() throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
    defer { try? FileManager.default.removeItem(at: directory) }
    let target = directory.appendingPathComponent("source.toml")
    let file = directory.appendingPathComponent("linked.toml")
    try "# managed\r\ndistance_points = 3\r\nidle_seconds = 5\r\n".write(
        to: target, atomically: true, encoding: .utf8)
    try FileManager.default.createSymbolicLink(at: file, withDestinationURL: target)
    var current = try Config.load(from: file)
    assert(current == Config(distance: 3, idle: 5))
    for field in Config.fields {
        for value in [field.range.lowerBound, field.range.upperBound] {
            var updated = current
            updated[keyPath: field.path] = value
            try updated.save(to: file, expected: current)
            current = try Config.load(from: target)
            assert(current == updated)
        }
        for value in [field.range.lowerBound - 1, field.range.upperBound + 1] {
            var invalid = current
            invalid[keyPath: field.path] = value
            do {
                try invalid.save(to: file, expected: current)
                assertionFailure("invalid value saved")
            } catch is Config.Invalid {}
            let unchanged = try Config.load(from: target)
            assert(unchanged == current)
        }
    }
    let link = try FileManager.default.destinationOfSymbolicLink(atPath: file.path)
    assert(link == target.path)
}
try testConfigBoundaries()
testSessions()
print("PASS: scheduling, display bounds, configuration, and session lifecycle")

let daytime = Config(hours: 1, startHour: 9, endHour: 17)
assert(!daytime.withinHours(8) && daytime.withinHours(9) && !daytime.withinHours(17))
let overnight = Config(hours: 1, startHour: 22, endHour: 6)
assert(overnight.withinHours(23) && overnight.withinHours(0) && !overnight.withinHours(6))
assert(Config(hours: 1, startHour: 9, endHour: 9).withinHours(22))
assert(Config(preset1: 5, preset4: 1440).presets == [5, 30, 60, 1440, 0])
assert(Command.duration("30m") == 30 && Command.duration("2h") == 120)
assert(Command.duration("forever") == 0 && Command.duration("1440") == 1440)
for invalid in ["", "0", "0m", "-1h", "1d", "25h", "1441m", "999999999999999999999h"] {
    assert(Command.duration(invalid) == nil)
}
print("PASS: working hours, presets and duration parsing")
testPauseAndModes()
