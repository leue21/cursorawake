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
