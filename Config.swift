import Foundation

struct Config: Equatable {
    static let file: URL = {
        if let path = ProcessInfo.processInfo.environment["CURSORAWAKE_CONFIG"], !path.isEmpty {
            return URL(fileURLWithPath: path).standardizedFileURL
        }
        return FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".config/cursorawake/config.toml")
    }()
    var distance = 2
    var interval = 45
    var idle = 30
    var minutes = 60

    var awakeOnly = 0
    var showTime = 0
    var remember = 1
    var shortcut = 0
    var battery = 0
    var resume = 1
    var hours = 0
    var updates = 0
    var startHour = 9
    var endHour = 17
    var preset1 = 15
    var preset2 = 30
    var preset3 = 60
    var preset4 = 120

    var presets: [Int] { [preset1, preset2, preset3, preset4, 0] }
    func withinHours(_ hour: Int) -> Bool {
        if hours == 0 || startHour == endHour { return true }
        if startHour < endHour { return hour >= startHour && hour < endHour }
        return hour >= startHour || hour < endHour
    }

    static let fields:
        [(key: String, label: String, path: WritableKeyPath<Config, Int>, range: ClosedRange<Int>)] = [
            ("distance_points", "Distance (pt)", \.distance, 1...100),
            ("interval_seconds", "Interval (sec)", \.interval, 1...3600),
            ("idle_seconds", "Idle delay (sec)", \.idle, 1...3600),
            ("duration_minutes", "Duration (min)", \.minutes, 0...1440),
            ("awake_only", "Keep awake only", \.awakeOnly, 0...1),
            ("show_time", "Time in menu bar", \.showTime, 0...1),
            ("remember_duration", "Remember duration", \.remember, 0...1),
            ("global_shortcut", "⌃⌥⌘A shortcut", \.shortcut, 0...1),
            ("stop_on_battery", "Stop on battery", \.battery, 0...1),
            ("resume_on_unlock", "Resume after unlock", \.resume, 0...1),
            ("work_hours", "Limit to working hours", \.hours, 0...1),
            ("auto_update", "Auto-update via Homebrew", \.updates, 0...1),
            ("start_hour", "From hour", \.startHour, 0...23),
            ("end_hour", "Until hour", \.endHour, 0...23),
            ("preset_1", "Preset 1", \.preset1, 1...1440),
            ("preset_2", "Preset 2", \.preset2, 1...1440),
            ("preset_3", "Preset 3", \.preset3, 1...1440),
            ("preset_4", "Preset 4", \.preset4, 1...1440),
        ]

    struct Invalid: LocalizedError {
        let reason: String
        var errorDescription: String? { reason }
    }

    // Flat integer settings only. Preserve comments when editing from the popover.
    private static func decode(_ text: String, replacing: Config? = nil) throws -> (Config, String) {
        var config = Config()
        var seen = Set<String>()
        var lines = text.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n")
        for i in lines.indices {
            let line = lines[i]
            let comment = line.firstIndex(of: "#") ?? line.endIndex
            let body = line[..<comment].trimmingCharacters(in: .whitespacesAndNewlines)
            if body.isEmpty { continue }
            let parts = body.components(separatedBy: "=").map { $0.trimmingCharacters(in: .whitespaces) }
            guard parts.count == 2, let field = fields.first(where: { $0.key == parts[0] }),
                seen.insert(field.key).inserted
            else {
                throw Invalid(reason: "Unknown, duplicate or malformed setting on line \(i + 1).")
            }
            guard let number = Int(parts[1]), field.range.contains(number) else {
                throw Invalid(reason: "\(field.key) must be in \(field.range).")
            }
            config[keyPath: field.path] = number
            if let replacing {
                let suffix = comment == line.endIndex ? "" : " " + line[comment...]
                lines[i] = "\(field.key) = \(replacing[keyPath: field.path])" + suffix
            }
        }
        if let replacing {
            while lines.last == "" { lines.removeLast() }
            for field in fields where !seen.contains(field.key) {
                lines.append("\(field.key) = \(replacing[keyPath: field.path])")
            }
        }
        return (config, lines.joined(separator: "\n") + "\n")
    }

    static func load(from url: URL = file) throws -> Config {
        do {
            return try decode(String(contentsOf: url, encoding: .utf8)).0
        } catch CocoaError.fileReadNoSuchFile {
            return Config()
        }
    }

    func save(to url: URL = file, expected: Config) throws {
        for field in Self.fields where !field.range.contains(self[keyPath: field.path]) {
            throw Invalid(reason: "\(field.key) must be in \(field.range).")
        }
        let text: String
        do {
            text = try String(contentsOf: url, encoding: .utf8)
        } catch CocoaError.fileReadNoSuchFile {
            text = "# CursorAwake — duration_minutes = 0 runs until stopped.\n"
        }
        let (current, output) = try Self.decode(text, replacing: self)
        guard current == expected else {
            throw Invalid(reason: "File changed. Reload before saving.")
        }
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        // Preserve a symlink managed by stow when atomically replacing the file.
        let destination = url.resolvingSymlinksInPath()
        try output.write(to: destination, atomically: true, encoding: .utf8)
    }
}
