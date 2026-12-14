import Foundation

func testSessions() {
    var time: TimeInterval = 1
    var idle: TimeInterval = 0
    var dragging = false
    var moves: [CGFloat] = []
    var released: [UInt32] = []
    var success = true
    var system = SessionSystem(
        uptime: { time }, idleSeconds: { idle }, isDragging: { dragging },
        move: {
            moves.append($0)
            return success
        },
        preventSleep: { 42 }, releaseSleep: { released.append($0) })
    let session = Session(system: system)
    let config = Config(distance: 15, interval: 5, idle: 10)
    precondition(session.start(seconds: 60, config: config))
    session.tick()
    assert(moves.isEmpty && session.remaining == 60)
    time = 11
    idle = 10
    dragging = true
    session.tick()
    assert(moves.isEmpty)
    dragging = false
    session.tick()
    assert(moves == [15] && session.lastMove != nil)
    time = 15
    session.tick()
    assert(moves.count == 1)
    time = 16
    idle = 5
    session.tick()
    assert(moves.count == 2)
    time = 21
    idle = 2
    session.tick()
    assert(moves.count == 2)
    time = 61
    session.tick()
    session.stop()
    assert(!session.running && released == [42] && session.remaining == 0)
    success = false
    idle = 60
    precondition(session.start(seconds: .infinity, config: config))
    assert(session.remaining.isInfinite && session.lastMove == nil)
    session.tick()
    assert(!session.running && session.error != nil && released.count == 2)
    precondition(session.start(seconds: 10, config: config))
    assert(session.error == nil)
    precondition(session.start(seconds: 20, config: config))
    assert(released.count == 3)
    session.stop()
    system.preventSleep = { nil }
    let denied = Session(system: system)
    precondition(!denied.start(seconds: 10, config: config))
    assert(denied.error != nil && !denied.running && released.count == 4)
}

func testPauseAndModes() {
    var now = 0.0
    var held = 0
    var moves = 0
    let system = SessionSystem(
        uptime: { now }, idleSeconds: { 180 }, isDragging: { false },
        move: { _ in
            moves += 1
            return true
        },
        preventSleep: {
            held += 1
            return 1
        }, releaseSleep: { _ in held -= 1 })
    let session = Session(system: system)
    precondition(session.start(seconds: 60, config: Config(awakeOnly: 1)))
    session.tick()
    assert(moves == 0 && held == 1 && session.nextMoveSeconds == nil)
    session.pause()
    session.pause()
    assert(held == 0 && session.paused && session.running)
    now = 10
    session.resume()
    session.resume()
    assert(held == 1 && session.remaining == 50)
    session.pause()
    now = 61
    session.tick()
    assert(!session.running && held == 0)
    precondition(session.start(seconds: 60, config: Config(interval: 10)))
    session.tick()
    assert(moves == 1 && session.nextMoveSeconds == 10)
    let last = session.lastMove
    now += 2
    session.setRemaining(seconds: .infinity)
    assert(session.remaining.isInfinite && held == 1 && session.lastMove == last)
    session.setRemaining(seconds: 30)
    assert(session.remaining == 30 && session.nextMoveSeconds == 8 && held == 1)
    session.pause()
    session.setRemaining(seconds: 90)
    assert(session.paused && session.remaining == 90 && held == 0)
    now += 20
    session.tick()
    assert(moves == 1 && held == 0 && session.nextMoveSeconds == nil)
    session.resume()
    session.tick()
    assert(moves == 2 && held == 1)
    session.stop()
    assert(held == 0)
}
