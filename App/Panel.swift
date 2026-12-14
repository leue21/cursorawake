import SwiftUI

struct Panel: View {
    @ObservedObject var model: Controller
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var ready: Bool { model.ready }
    private var status: String {
        if model.paused { return "Paused" }
        if model.running { return "Active" }
        return ready ? "Ready" : "Setup"
    }
    private var clock: String {
        if model.minutes == 0 { return "Until stopped" }
        let seconds = model.running ? model.remaining : model.minutes * 60
        return String(format: "%d:%02d:%02d", seconds / 3600, seconds / 60 % 60, seconds % 60)
    }
    private var action: String {
        if ready { return model.running ? "Stop session" : "Start session" }
        if !model.allowed { return "Open Accessibility Settings" }
        return "Test pointer movement"
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 7) {
                Circle().fill(model.running ? Color.mint : .white.opacity(0.7)).frame(width: 7, height: 7)
                Text(status.uppercased()).font(.system(size: 11, weight: .bold)).tracking(1.5)
            }
            Text(clock).font(.system(size: model.minutes == 0 ? 25 : 31, weight: .medium, design: .rounded))
                .monospacedDigit()
            Text(model.minutes == 0 ? "No time limit" : model.running ? "Time remaining" : "Session duration")
                .foregroundStyle(.white.opacity(0.82))
        }
        .foregroundStyle(.white).padding(.horizontal, 14)
        .frame(maxWidth: .infinity, minHeight: 99, alignment: .leading)
        .background(
            ZStack {
                Horizon(
                    light: reduceMotion
                        ? Daylight(phase: model.daylight.phase, warmth: model.daylight.warmth)
                        : model.daylight
                )
                .animation(
                    reduceMotion || !model.sceneVisible || model.paused
                        ? nil : .linear(duration: 1), value: model.daylight)
                Horizon(light: Daylight(phase: 1))
                    .opacity(model.showNight ? 1 : 0)
                    .animation(
                        reduceMotion || !model.sceneVisible ? nil : .easeInOut(duration: 1.5),
                        value: model.showNight)
            }
        )
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    private var title: String {
        if model.paused { return "Session paused" }
        if model.config.awakeOnly == 1 { return "Keep awake only" }
        if !model.allowed { return "Allow pointer control" }
        if !model.verified { return "Check pointer movement" }
        if model.running { return model.nextMove.map { "Next movement in \($0)s" } ?? "Waiting for idle" }
        return "Pointer verified"
    }

    private var detail: String {
        if model.paused { return "Sleep prevention and movement are paused." }
        if !model.running && !model.message.isEmpty { return model.message }
        if model.config.awakeOnly == 1 { return "Display sleep prevention without pointer movement." }
        if !model.allowed { return "Enable CursorAwake in Accessibility, then return here." }
        if !model.verified { return "Keep the pointer still while it moves 20 points and back." }
        if model.running, let last = model.lastMove {
            return "Last move " + last.formatted(date: .omitted, time: .standard)
        }
        return "Movement pauses while you use your Mac."
    }

    var body: some View {
        Group {
            if model.editing {
                SettingsPanel(model: model, editing: $model.editing)
            } else {
                sessionView
            }
        }.padding(12).frame(width: 330).fixedSize(horizontal: false, vertical: true)
    }

    private var sessionView: some View {
        VStack(spacing: 10) {
            header
            HStack(spacing: 4) {
                ForEach(model.config.presets.indices, id: \.self) { index in
                    let n = model.config.presets[index]
                    let selected = model.minutes == n
                    let label = n == 0 ? "Until stopped" : n < 60 || n % 60 != 0 ? "\(n) min" : "\(n / 60) hr"
                    Button {
                        model.select(n)
                    } label: {
                        Text(n == 0 ? "∞" : label).lineLimit(1).minimumScaleFactor(0.7)
                            .font(.system(size: n == 0 ? 19 : 12, weight: selected ? .semibold : .regular))
                            .frame(maxWidth: .infinity, minHeight: 26)
                            .foregroundStyle(selected ? Color.white : Color.primary)
                            .background(
                                selected ? Color.indigo : Color.clear, in: RoundedRectangle(cornerRadius: 8)
                            )
                            .contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityLabel(label).help(
                        model.running && n != 0 ? "Set remaining time to " + label : label
                    ).accessibilityAddTraits(
                        selected ? .isSelected : [])
                }
            }.padding(4).background(.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 12))
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline) {
                    Image(systemName: ready ? "checkmark.circle.fill" : "circle.dashed")
                        .foregroundStyle(ready ? Color.green : .indigo)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(title).fontWeight(.medium)
                        Text(detail).font(.callout).foregroundStyle(.secondary).fixedSize(
                            horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                    if model.paused {
                        Button("Resume", action: model.resume).controlSize(.small)
                    } else if ready && !model.running && model.config.awakeOnly == 0 {
                        Button("Retest", action: model.test).controlSize(.small)
                    }
                }.frame(minHeight: 46, alignment: .top)
            }.padding(.horizontal, 5)
            if let error = model.configError {
                Text(error).font(.caption).foregroundStyle(.red)
            }
            Button {
                if ready {
                    model.toggle()
                } else if !model.allowed {
                    model.authorize()
                } else {
                    model.test()
                }
            } label: {
                Label(
                    action,
                    systemImage: ready
                        ? model.running ? "stop.fill" : "play.fill"
                        : model.allowed ? "cursorarrow" : "lock.open.fill"
                )
                .font(.system(size: 14, weight: .semibold)).frame(maxWidth: .infinity).padding(.vertical, 9)
                .foregroundStyle(.white)
                .background(model.running ? Color.red : Color.indigo, in: RoundedRectangle(cornerRadius: 12))
            }.buttonStyle(.plain).keyboardShortcut(.defaultAction)
                .disabled(model.configError != nil && ready && !model.running)
            HStack {
                Button {
                    model.editing = true
                } label: {
                    Label("Settings", systemImage: "gearshape")
                }.keyboardShortcut(",").buttonStyle(.plain).disabled(model.running)
                    .help(model.running ? "Stop the session to edit settings" : "Settings")
                Spacer()
                Button("Quit") { NSApp.terminate(nil) }.buttonStyle(.link).keyboardShortcut("q")
            }.font(.caption).foregroundStyle(.secondary)
        }
    }
}
