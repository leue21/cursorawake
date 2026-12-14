import AppKit
import Carbon
import IOKit.ps
import ServiceManagement

func onBattery() -> Bool {
    guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue() else { return false }
    return IOPSGetProvidingPowerSourceType(info)?.takeUnretainedValue() as String? == "Battery Power"
}

func screenLocked() -> Bool {
    let state = CGSessionCopyCurrentDictionary() as? [String: Any]
    return state?["CGSSessionScreenIsLocked"] as? Bool == true
        || state?["kCGSSessionOnConsoleKey"] as? Bool == false
}

final class Shortcut {
    private var key: EventHotKeyRef?
    private var handler: EventHandlerRef?
    var action: (() -> Void)?
    func configure(enabled: Bool) -> Bool {
        if !enabled {
            if let key { UnregisterEventHotKey(key) }
            key = nil
            return true
        }
        if key != nil { return true }
        if handler == nil {
            var event = EventTypeSpec(
                eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
            guard
                InstallEventHandler(
                    GetApplicationEventTarget(),
                    { _, _, context in
                        if let context {
                            Unmanaged<Shortcut>.fromOpaque(context).takeUnretainedValue().action?()
                        }
                        return noErr
                    }, 1, &event, Unmanaged.passUnretained(self).toOpaque(), &handler) == noErr
            else { return false }
        }
        return RegisterEventHotKey(
            UInt32(kVK_ANSI_A), UInt32(cmdKey | optionKey | controlKey),
            EventHotKeyID(signature: 0x4357_414B, id: 1), GetApplicationEventTarget(), 0, &key) == noErr
    }
    deinit {
        if let key { UnregisterEventHotKey(key) }
        if let handler { RemoveEventHandler(handler) }
    }
}

enum MenuGlyph: Equatable {
    case idle, active, paused, error
    func image() -> NSImage {
        let image = NSImage(size: NSSize(width: 20, height: 18), flipped: false) { _ in
            NSColor.black.set()
            let path = NSBezierPath()
            for (x, y) in [(2, 17), (16, 9), (10, 8), (14, 2), (11, 1), (7, 7), (3, 3), (2, 17)] {
                let p = NSPoint(x: x, y: y)
                if path.isEmpty { path.move(to: p) } else { path.line(to: p) }
            }
            path.lineWidth = 1.4
            path.lineJoinStyle = .round
            if self == .idle { path.stroke() } else { path.fill() }
            if self == .active {
                for i in 0...2 {
                    let angle = Double(i) * .pi / 4
                    let ray = NSBezierPath()
                    ray.move(to: NSPoint(x: 12 + cos(angle) * 4, y: 11 + sin(angle) * 4))
                    ray.line(to: NSPoint(x: 12 + cos(angle) * 7, y: 11 + sin(angle) * 7))
                    ray.lineWidth = 1.5
                    ray.stroke()
                }
            }
            if self == .paused || self == .error {
                NSRect(x: 14, y: 12, width: 2, height: 6).fill()
                if self == .paused {
                    NSRect(x: 18, y: 12, width: 2, height: 6).fill()
                } else {
                    NSRect(x: 14, y: 9, width: 2, height: 2).fill()
                }
            }
            return true
        }
        image.isTemplate = true
        return image
    }
}
