import AppKit
import Foundation

let usage = """
    Usage: cursorawake [minutes | start [30m|2h|forever] | duration 30m|2h|forever | stop | toggle | status [--json]]
           cursorawake config edit | --init | --config | --help
    Bare durations run in the foreground. Ctrl+C stops that session.
    """
func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(1)
}

func launch() throws {
    let folder = URL(fileURLWithPath: CommandLine.arguments[0]).resolvingSymlinksInPath()
        .deletingLastPathComponent()
    let candidates = [
        folder.appendingPathComponent("CursorAwake.app"),
        URL(fileURLWithPath: "/Applications/CursorAwake.app"),
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(
            "Applications/CursorAwake.app"),
    ]
    guard let url = candidates.first(where: { Bundle(url: $0)?.bundleIdentifier == "local.cursorawake.app" })
    else {
        fail("Install CursorAwake.app in Applications or beside this executable.")
    }
    let open = Process()
    open.executableURL = URL(fileURLWithPath: "/usr/bin/open")
    open.arguments = [
        "-g", "-n", "--env", "CURSORAWAKE_CONFIG=\(Config.file.path)", url.path, "--args", "--background",
    ]
    try open.run()
    open.waitUntilExit()
    guard open.terminationStatus == 0 else { fail("Could not launch CursorAwake.") }
}

func control(_ command: Command) throws -> Status {
    if let result = try LocalControl.send(command) { return result }
    if command.verb == .duration { fail("No active session.") }
    if command.verb == .status || command.verb == .stop { return Status() }
    try launch()
    for _ in 0..<50 {
        Thread.sleep(forTimeInterval: 0.1)
        if let result = try LocalControl.send(command) { return result }
    }
    fail("No response. Restart CursorAwake and use the same config path for both processes.")
}

func run(_ args: [String]) throws {
    if args == ["--help"] {
        print(usage)
        return
    }
    if args == ["config", "edit"] || args == ["--init"] || args == ["--config"] {
        if args != ["--config"] && !FileManager.default.fileExists(atPath: Config.file.path) {
            try Config().save(expected: Config())
        }
        if args == ["config", "edit"] {
            let editor = ProcessInfo.processInfo.environment["EDITOR"] ?? "nvim"
            let task = Process()
            task.executableURL = URL(fileURLWithPath: "/usr/bin/env")
            task.arguments = editor.split(separator: " ").map(String.init) + [Config.file.path]
            task.standardInput = FileHandle.standardInput
            try task.run()
            task.waitUntilExit()
            if task.terminationStatus != 0 { exit(task.terminationStatus) }
        }
        let config = try Config.load()
        print(Config.file.path)
        for field in Config.fields { print("\(field.key) = \(config[keyPath: field.path])") }
        return
    }
    let json = args == ["status", "--json"]
    let foreground = args.isEmpty || (args.count == 1 && Command.duration(args[0]) != nil)
    let command: Command
    if foreground {
        command = Command(verb: .start, minutes: args.first.flatMap(Command.duration))
    } else if args.count == 2, let verb = Command.Verb(rawValue: args[0]),
        verb == .start || verb == .duration, let duration = Command.duration(args[1])
    {
        command = Command(verb: verb, minutes: duration)
    } else if json || args.count == 1, let verb = Command.Verb(rawValue: args[0]), verb != .duration {
        command = Command(verb: verb)
    } else {
        fail(usage)
    }
    let result = try control(command)
    if json {
        print(String(decoding: try JSONEncoder().encode(result), as: UTF8.self))
        return
    }
    if let error = result.error { fail(error) }
    print(result.summary)
    guard foreground, let id = result.sessionID else { return }
    let signals = [SIGINT, SIGTERM].map { value -> DispatchSourceSignal in
        signal(value, SIG_IGN)
        let source = DispatchSource.makeSignalSource(signal: value, queue: .main)
        source.setEventHandler {
            do {
                _ = try LocalControl.send(Command(verb: .stop, sessionID: id))
                exit(0)
            } catch { fail(error.localizedDescription) }
        }
        source.resume()
        return source
    }
    try withExtendedLifetime(signals) {
        while true {
            RunLoop.main.run(until: Date().addingTimeInterval(1))
            guard let state = try LocalControl.send(Command(verb: .status)) else { break }
            if let error = state.error { fail(error) }
            if state.sessionID != id { break }
        }
    }
}
do { try run(Array(CommandLine.arguments.dropFirst())) } catch { fail(error.localizedDescription) }
