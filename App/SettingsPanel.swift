import SwiftUI

struct SettingsPanel: View {
    @ObservedObject var model: Controller
    @Binding var editing: Bool
    @State private var baseline = Config()
    @State private var values: [String] = []
    @State private var error: String?

    @State private var page = 0
    @State private var login = false
    private func reload() {
        model.reloadConfig()
        login = model.login
        baseline = model.config
        values = Config.fields.map { String(model.config[keyPath: $0.path]) }
        error = model.configError
    }

    private func save() {
        var draft = model.config
        for (index, field) in Config.fields.enumerated() {
            guard let value = Int(values[index]), field.range.contains(value) else {
                error = "\(field.label) must be in \(field.range)."
                return
            }
            draft[keyPath: field.path] = value
        }
        do {
            if login != model.login { try model.setLogin(login) }
            try model.saveConfig(draft, expected: baseline)
            editing = false
        } catch { self.error = error.localizedDescription }
    }

    @ViewBuilder private func row(_ key: String, compact: Bool = false) -> some View {
        if let i = Config.fields.firstIndex(where: { $0.key == key }) {
            let field = Config.fields[i]
            if field.range == 0...1 {
                Toggle(
                    field.label, isOn: Binding(get: { values[i] == "1" }, set: { values[i] = $0 ? "1" : "0" })
                )
            } else {
                HStack {
                    if !compact {
                        Text(field.label)
                        Spacer()
                    }
                    TextField(field.label, text: $values[i]).labelsHidden().multilineTextAlignment(.trailing)
                        .frame(width: compact ? 65 : 68)
                    if !compact {
                        Stepper(
                            field.label,
                            value: Binding(
                                get: { Int(values[i]) ?? field.range.lowerBound },
                                set: { values[i] = String($0) }), in: field.range
                        ).labelsHidden()
                    }
                }
            }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("Settings", systemImage: "gearshape").font(.headline)
                Spacer()
                Button("Reload", action: reload).controlSize(.small)
            }
            Picker("Section", selection: $page) {
                Text("Session").tag(0)
                Text("Rules").tag(1)
                Text("General").tag(2)
            }.pickerStyle(.segmented).labelsHidden()
            VStack(alignment: .leading, spacing: 7) {
                if !values.isEmpty {
                    if page == 0 {
                        row("awake_only")
                        row("distance_points")
                        row("interval_seconds")
                        row("idle_seconds")
                        row("duration_minutes")
                        Text("0 minutes runs until stopped.").font(.caption).foregroundStyle(.secondary)
                        Text("Presets in minutes").font(.subheadline)
                        HStack {
                            ForEach(1...4, id: \.self) { i in row("preset_\(i)", compact: true) }
                        }
                    } else if page == 1 {
                        row("stop_on_battery")
                        row("resume_on_unlock")
                        row("work_hours")
                        row("start_hour")
                        row("end_hour")
                        Text(
                            "Local hours (0–23). Overnight ranges are supported. Sessions stop outside this range. Equal hours allow all day."
                        )
                        .font(.caption).foregroundStyle(.secondary).fixedSize(
                            horizontal: false, vertical: true)
                    } else {
                        Toggle("Launch at login", isOn: $login)
                        row("show_time")
                        row("remember_duration")
                        row("global_shortcut")
                        row("auto_update")
                        Button("Upgrade via Homebrew", action: model.runUpdate).disabled(model.updating)
                        Text(
                            model.updateMessage.isEmpty
                                ? "Homebrew installs available upgrades while idle." : model.updateMessage
                        )
                        .font(.caption).foregroundStyle(.secondary).fixedSize(
                            horizontal: false, vertical: true)
                    }
                }
            }.toggleStyle(.switch).controlSize(.small).frame(minHeight: 215, alignment: .top)
            Divider()
            Button("Reveal config.toml") {
                do {
                    if !FileManager.default.fileExists(atPath: Config.file.path) {
                        try Config().save(expected: Config())
                    }
                    NSWorkspace.shared.activateFileViewerSelecting([Config.file])
                } catch { self.error = error.localizedDescription }
            }.buttonStyle(.link).font(.caption).help(Config.file.path)
            if let error { Text(error).foregroundStyle(.red).font(.caption) }
            HStack {
                Button("Defaults") {
                    login = false
                    values = Config.fields.map { String(Config()[keyPath: $0.path]) }
                }
                Spacer()
                Button("Cancel") { editing = false }.keyboardShortcut(.cancelAction)
                Button("Save", action: save).keyboardShortcut(.defaultAction).disabled(values.isEmpty)
            }
        }.onAppear(perform: reload)
    }
}
