import AppKit
import SwiftUI

let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
let file = directory.appendingPathComponent("config.toml")
setenv("CURSORAWAKE_CONFIG", file.path, 1)
precondition(Config.file.path == file.path)
try Config(minutes: 17).save(expected: Config())
defer { try? FileManager.default.removeItem(at: directory) }

let app = NSApplication.shared
_ = app.setActivationPolicy(.prohibited)
let model = Controller()
model.allowed = false
assert(!model.ready)
model.verified = true
assert(model.ready, "A verified round trip should work when preflight reports no access")
model.verified = false
model.allowed = true
assert(!model.ready, "Permission alone cannot verify movement")
model.reloadConfig()
let host = NSHostingController(
    rootView: Panel(model: model).background(Color(nsColor: .windowBackgroundColor)))
let window = NSWindow(contentViewController: host)
window.isReleasedWhenClosed = false
window.alphaValue = 0
window.orderFrontRegardless()
func settle() {
    RunLoop.main.run(until: Date().addingTimeInterval(0.12))
    window.display()
}
func key(_ text: String, code: UInt16, modifiers: NSEvent.ModifierFlags = []) {
    let event = NSEvent.keyEvent(
        with: .keyDown, location: .zero, modifierFlags: modifiers, timestamp: 0,
        windowNumber: window.windowNumber, context: nil, characters: text, charactersIgnoringModifiers: text,
        isARepeat: false, keyCode: code)!
    precondition(window.performKeyEquivalent(with: event), "Shortcut not handled: \(code)")
    settle()
}

func openSettings() {
    key(",", code: 43, modifiers: .command)
    precondition(host.view.fittingSize.height != sessionSize.height)
}

settle()
let sessionSize = host.view.fittingSize
assert(sessionSize.width == 330 && model.minutes == 17)
openSettings()
key("\u{1b}", code: 53)
assert(host.view.fittingSize == sessionSize)
openSettings()
let external = Config(distance: 8, minutes: 33)
try external.save(expected: model.config)
key("\r", code: 36)
let saved = try Config.load()
assert(saved == external && model.config.minutes == 17)
key("\u{1b}", code: 53)
openSettings()
assert(model.minutes == 33)
model.minutes = 15
key("\r", code: 36)
assert(model.minutes == 33 && host.view.fittingSize == sessionSize)
try "idle_seconds = -1".write(to: file, atomically: true, encoding: .utf8)
model.reloadConfig()
assert(model.configError != nil && model.config == external)
try "duration_minutes = 0".write(to: file, atomically: true, encoding: .utf8)
model.reloadConfig()
assert(model.configError == nil && model.minutes == 0)
print("PASS: SwiftUI settings, cancel, conflicting edit, save, and reload recovery")
settle()
assert(host.view.fittingSize == sessionSize, "Until stopped should fit the existing popover")

func testDaylight() {
    assert(Daylight.timed(remaining: 3600, duration: 3600).phase == 0)
    assert(Daylight.timed(remaining: 1800, duration: 3600).phase == 0.5)
    assert(Daylight.timed(remaining: 300, duration: 3600).warmth == 0)
    assert(Daylight.timed(remaining: 150, duration: 3600).warmth == 0.5)
    assert(Daylight.timed(remaining: 30, duration: 60).warmth == 0)
    assert(Daylight.timed(remaining: -1, duration: 3600).phase == 1)
    model.minutes = 0
    assert(model.showNight, "Unlimited mode starts at night while idle")
    model.minutes = 15
    assert(!model.showNight, "An unstarted timed session shows sunrise")
    model.minutes = 0
    model.running = true
    model.updateDaylight(seconds: .infinity)
    assert(model.daylight.phase == 0.5 && !model.showNight)
    model.running = false
    model.finished = true
    assert(model.showNight, "Stopping unlimited mode restores night")
    model.minutes = 15
    assert(model.showNight)
    model.finished = false
    model.running = true
    model.minutes = 60
    model.updateDaylight(seconds: 1800)
    let frozen = model.daylight
    model.paused = true
    model.updateDaylight(seconds: 1200)
    assert(model.daylight == frozen)
    model.paused = false
    model.updateDaylight(seconds: 1200)
    assert(model.daylight.phase > frozen.phase)
    model.running = false
    print("PASS: day cycle, sunset, unlimited daylight and pause")
}
testDaylight()

if CommandLine.arguments.contains("--screenshots") {
    func capture(_ name: String) throws {
        settle()
        let size = host.view.fittingSize
        window.setContentSize(size)
        settle()
        let view = host.view
        let image = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
        view.cacheDisplay(in: view.bounds, to: image)
        try image.representation(using: .png, properties: [:])!.write(
            to: URL(fileURLWithPath: "docs/\(name).png"))
    }
    window.appearance = NSAppearance(named: .darkAqua)
    model.verified = true
    model.minutes = 60
    model.running = true
    model.remaining = 2549
    model.updateDaylight(seconds: 2549)
    model.nextMove = 28
    RunLoop.main.run(until: Date().addingTimeInterval(1.6))
    try capture("active")
    for (name, seconds) in [("sunrise", 3600), ("noon", 1800), ("sunset", 300)] {
        model.remaining = seconds
        model.updateDaylight(seconds: Double(seconds))
        try capture(name)
    }
    model.running = false
    model.finished = true
    model.message = "Session finished."
    try capture("night")
    model.message = ""
    model.finished = false
    model.minutes = 0
    RunLoop.main.run(until: Date().addingTimeInterval(1.6))
    window.appearance = NSAppearance(named: .aqua)
    try capture("ready")
    try Config().save(expected: Config(minutes: 0))
    key(",", code: 43, modifiers: .command)
    try capture("settings")
}

let glyphs = MenuGlyph.allCases.map { $0.image() }
assert(glyphs.allSatisfy { $0.isTemplate && $0.size == NSSize(width: 20, height: 18) })
let rendered = glyphs.compactMap { $0.tiffRepresentation }
assert(Set(rendered).count == glyphs.count, "Each menu bar state needs a distinct symbol")
