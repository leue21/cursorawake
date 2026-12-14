import CryptoKit
import Foundation

struct Command: Codable {
    enum Verb: String, Codable { case start, stop, toggle, status, duration }
    let verb: Verb
    var minutes: Int?
    var sessionID: UUID?

    static func duration(_ text: String) -> Int? {
        if text == "forever" { return 0 }
        let hours = text.hasSuffix("h")
        let number = hours || text.hasSuffix("m") ? String(text.dropLast()) : text
        guard let count = Int(number), (1...(hours ? 24 : 1440)).contains(count) else { return nil }
        return count * (hours ? 60 : 1)
    }
}

struct Status: Codable {
    var running = false
    var paused = false
    var mode = "pointer"
    var remainingSeconds: Int?
    var nextMoveSeconds: Int?
    var sessionID: UUID?
    var error: String?

    var summary: String {
        if let error { return error }
        if !running { return "Stopped" }
        return "\(paused ? "Paused" : "Active") · \(mode) · "
            + (remainingSeconds.map { "\($0)s left" } ?? "Until stopped")
    }
}

// A per-login bootstrap service. Separate test configurations use separate ports.
final class LocalControl {
    private static let name: CFString = {
        let digest = SHA256.hash(data: Data(Config.file.path.utf8)).prefix(12).map {
            String(format: "%02x", $0)
        }.joined()
        return "local.cursorawake.\(getuid()).\(digest)" as CFString
    }()
    private var port: CFMessagePort?
    var handle: ((Command) -> Status)?

    func listen() -> Bool {
        var context = CFMessagePortContext(
            version: 0, info: Unmanaged.passUnretained(self).toOpaque(),
            retain: nil, release: nil, copyDescription: nil)
        guard
            let local = CFMessagePortCreateLocal(
                nil, Self.name,
                { _, _, data, info in
                    guard let info, let data, CFDataGetLength(data) < 2048,
                        let request = try? JSONDecoder().decode(Command.self, from: data as Data)
                    else { return nil }
                    let service = Unmanaged<LocalControl>.fromOpaque(info).takeUnretainedValue()
                    guard let reply = service.handle?(request), let bytes = try? JSONEncoder().encode(reply)
                    else { return nil }
                    return Unmanaged.passRetained(bytes as CFData)
                }, &context, nil)
        else { return false }
        port = local
        CFMessagePortSetDispatchQueue(local, .main)
        return true
    }

    deinit { if let port { CFMessagePortInvalidate(port) } }

    static func send(_ request: Command) throws -> Status? {
        guard let remote = CFMessagePortCreateRemote(nil, name) else { return nil }
        var reply: Unmanaged<CFData>?
        let result = CFMessagePortSendRequest(
            remote, 1, try JSONEncoder().encode(request) as CFData,
            2, 5, CFRunLoopMode.defaultMode.rawValue, &reply)
        guard result == kCFMessagePortSuccess, let reply else {
            throw Config.Invalid(reason: "CursorAwake did not respond. Check status before retrying.")
        }
        return try JSONDecoder().decode(Status.self, from: reply.takeRetainedValue() as Data)
    }
}
