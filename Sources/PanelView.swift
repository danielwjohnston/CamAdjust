import SwiftUI
import ServiceManagement

/// Observable wrapper around Store preferences.
final class Preferences: ObservableObject {
    static let shared = Preferences()
    static let changed = Notification.Name("PreferencesChanged")

    @Published var readInterval = Store.shared.readInterval { didSet { Store.shared.readInterval = readInterval } }
    @Published var writeInterval = Store.shared.writeInterval { didSet { Store.shared.writeInterval = writeInterval } }
    @Published var showValues = Store.shared.showValues { didSet { Store.shared.showValues = showValues } }
    @Published var showPreview = Store.shared.showPreview { didSet { Store.shared.showPreview = showPreview } }
    @Published var blackAndWhiteIcon = Store.shared.blackAndWhiteIcon {
        didSet { Store.shared.blackAndWhiteIcon = blackAndWhiteIcon; notify() }
    }
    @Published var hideMenuBarIcon = Store.shared.hideMenuBarIcon {
        didSet { Store.shared.hideMenuBarIcon = hideMenuBarIcon; notify() }
    }
    @Published var launchAtLogin = SMAppService.mainApp.status == .enabled {
        didSet {
            guard launchAtLogin != (SMAppService.mainApp.status == .enabled) else { return }
            do {
                if launchAtLogin { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            } catch {
                NSLog("Launch at login change failed: \(error.localizedDescription)")
            }
        }
    }

    private func notify() { NotificationCenter.default.post(name: Self.changed, object: nil) }
}

// MARK: Panel

/// One pane: the picture and profiles on the left, every control on the
/// right. The picture stays in view while the controls scroll.
struct PanelView: View {
    @ObservedObject var manager: CameraManager
    @ObservedObject private var prefs = Preferences.shared
    @StateObject private var popovers = PopoverState()

    var body: some View {
        Group {
            if let model = manager.selected {
                HStack(spacing: 0) {
                    VStack(spacing: 12) {
                        header(model.id, FormatLabel(source: model))
                        if prefs.showPreview {
                            preview(model.id) { model.refreshFormat() }
                        }
                        ProfilesView(model: model).id(model.id)
                            .frame(minHeight: 150, maxHeight: .infinity)
                    }
                    .padding(16)
                    .frame(minWidth: 480, maxWidth: .infinity)
                    Divider()
                    ControlsColumn(model: model).id(model.id)
                        .frame(width: 420)
                }
            } else if let phone = manager.selectedPhone {
                HStack(spacing: 0) {
                    VStack(spacing: 12) {
                        header(phone.id, FormatLabel(source: phone))
                        if prefs.showPreview {
                            preview(phone.id, unavailable: "No picture from this iPhone. Keep it near your Mac, "
                                    + "locked and still.") { phone.refreshFormat() }
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(16)
                    .frame(minWidth: 480, maxWidth: .infinity)
                    Divider()
                    PhoneColumn(phone: phone).id(phone.id)
                        .frame(width: 300)
                }
            } else {
                VStack(spacing: 8) {
                    Image(systemName: "web.camera").font(.system(size: 40)).foregroundStyle(.secondary)
                    Text("No cameras found").font(.headline)
                    Text("Connect a USB webcam or bring your iPhone near. It will appear here automatically.")
                        .foregroundStyle(.secondary)
                    preferencesButton.padding(.top, 8)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(minWidth: 901, minHeight: 540)
    }

    private func preview(_ id: String, unavailable: String = "No picture from this webcam",
                         onRunning: @escaping () -> Void) -> some View {
        CameraPreview(uniqueID: id, unavailable: unavailable, onRunning: onRunning).id(id)
            .aspectRatio(16 / 9, contentMode: .fit)
            .layoutPriority(1)
    }

    private func header(_ id: String, _ format: some View) -> some View {
        HStack(spacing: 8) {
            Picker("Webcam", selection: Binding(get: { id }, set: { manager.selectedID = $0 })) {
                ForEach(manager.cameras) { Text($0.name).tag($0.id) }
                if !manager.phones.isEmpty {
                    Divider()
                    ForEach(manager.phones) { Text($0.name).tag($0.id) }
                }
            }
            .labelsHidden()
            .frame(maxWidth: 260)
            format.font(.callout).foregroundStyle(.secondary).monospacedDigit().lineLimit(1)
            Spacer(minLength: 0)
            Toggle(isOn: $prefs.showPreview) { Image(systemName: "video") }
                .toggleStyle(.button)
                .help(prefs.showPreview ? "Hide live preview" : "Show live preview")
                .accessibilityLabel("Live preview")
            preferencesButton
        }
    }

    private var preferencesButton: some View {
        Button { popovers.showingPreferences = true } label: { Image(systemName: "gearshape") }
            .help("Preferences")
            .accessibilityLabel("Preferences")
            .popover(isPresented: $popovers.showingPreferences, arrowEdge: .bottom) {
                PreferencesView().frame(width: 440, height: 430)
            }
    }
}

protocol FormatSource: ObservableObject {
    var formatText: String { get }
}
extension CameraModel: FormatSource {}
extension PhoneCamera: FormatSource {}

/// Observes the camera itself, so the text updates once video starts.
private struct FormatLabel<Source: FormatSource>: View {
    @ObservedObject var source: Source
    var body: some View { Text(source.formatText) }
}

final class PopoverState: ObservableObject {
    @Published var showingPreferences = false
}

// MARK: Controls

/// Controls grouped by what someone is trying to fix, in display order.
/// (The order settings are written to the camera is `controlSpecs`.)
private let controlSections: [(title: String, keys: [String])] = [
    ("Picture", ["brightness", "contrast", "gamma", "sharpness"]),
    ("Color", ["whiteBalance", "whiteBalanceU", "whiteBalanceV", "saturation", "hue"]),
    ("Exposure", ["autoExposureMode", "exposure", "gain", "iris", "irisRelative", "backlight", "powerLine"]),
    ("Focus & Framing", ["focus", "zoom", "pan", "tilt"]),
]

/// Auto switches and the rows that show them. If the camera lacks every row
/// in the list, the switch gets a row of its own.
private let autoSwitches: [(key: String, rows: [String])] = [
    ("whiteBalanceAuto", ["whiteBalance"]),
    ("whiteBalanceComponentAuto", ["whiteBalanceU", "whiteBalanceV"]),
    ("hueAuto", ["hue"]),
    ("focusAuto", ["focus"]),
]

/// Names short enough for the label column; the full name is the tooltip.
private let shortTitles = [
    "whiteBalance": "White Balance",
    "backlight": "Backlight",
    "powerLine": "Anti-flicker",
    "autoExposureMode": "Mode",
    "exposure": "Time",
]

private enum RowMetrics {
    static let label: CGFloat = 96
    static let auto: CGFloat = 54
}

struct ControlsColumn: View {
    @ObservedObject var model: CameraModel
    @ObservedObject private var prefs = Preferences.shared

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    ForEach(controlSections, id: \.title) { section in
                        let rows = rows(section.keys)
                        let motor = section.keys.contains("pan") && model.camera.supportsMotorPanTilt
                        if !rows.isEmpty || motor {
                            VStack(alignment: .leading, spacing: 8) {
                                Text(section.title).font(.headline).accessibilityAddTraits(.isHeader)
                                ForEach(rows, id: \.spec.key) { state in
                                    ControlRow(model: model, state: state, auto: autoSwitch(for: state.spec.key),
                                               showValue: prefs.showValues)
                                }
                                if motor { motorPad }
                            }
                        }
                    }
                    if model.camera.supportsLED { led }
                    if model.states.isEmpty {
                        Text("This webcam has no adjustable controls.").foregroundStyle(.secondary)
                    }
                }
                .controlSize(.small)
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            Divider()
            HStack {
                Button("Reset to Default") { model.resetToDefault() }
                Spacer()
                Button { model.refresh() } label: { Label("Read from Webcam", systemImage: "arrow.clockwise") }
                    .help("Show the values the webcam has now")
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
        }
    }

    /// The section's supported controls, with an auto switch standing in for
    /// a manual control the camera doesn't have.
    private func rows(_ keys: [String]) -> [ControlState] {
        keys.compactMap { key in
            if let state = model.state(key) { return state }
            guard let auto = autoSwitches.first(where: { $0.rows.first == key }),
                  auto.rows.allSatisfy({ model.state($0) == nil }) else { return nil }
            return model.state(auto.key)
        }
    }

    /// The auto switch shown on this row: the first supported row it governs.
    private func autoSwitch(for key: String) -> ControlState? {
        guard let auto = autoSwitches.first(where: { $0.rows.contains(key) }),
              auto.rows.first(where: { model.state($0) != nil }) == key else { return nil }
        return model.state(auto.key)
    }

    private var led: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Light").font(.headline).accessibilityAddTraits(.isHeader)
            Picker("LED", selection: Binding(get: { model.ledMode }, set: { model.setLED($0) })) {
                ForEach(LEDMode.allCases, id: \.self) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
        }
    }

    private var motorPad: some View {
        HStack(spacing: 8) {
            Text("Motor").frame(width: RowMetrics.label, alignment: .leading)
            motorButton("chevron.left", "Pan left", .left)
            motorButton("chevron.right", "Pan right", .right)
            motorButton("chevron.up", "Tilt up", .up)
            motorButton("chevron.down", "Tilt down", .down)
            Button("Center") { model.camera.panTiltStep(.reset) }
        }
    }

    private func motorButton(_ symbol: String, _ name: String, _ step: PanTiltStep) -> some View {
        Button { model.camera.panTiltStep(step) } label: { Image(systemName: symbol).frame(width: 14, height: 14) }
            .help(name)
            .accessibilityLabel(name)
    }
}

/// One control on one line: name, slider, value with step arrows, and the
/// auto switch if the camera can drive it.
struct ControlRow: View {
    @ObservedObject var model: CameraModel
    let state: ControlState
    let auto: ControlState?
    let showValue: Bool

    private var key: String { state.spec.key }
    private var title: String { shortTitles[key] ?? state.spec.title }
    private var value: Int { model.values[key] ?? state.cur }
    private var automatic: Bool { model.isAutomatic(state.spec) }

    /// The camera's default, if it can be set: some cameras report one
    /// outside the range or modes they support.
    private var resetValue: Int? {
        if state.readOnly { return nil }
        switch state.spec.kind {
        case .slider: return (state.min...state.max).contains(state.def) ? state.def : nil
        case .choice: return state.choices.contains { $0.value == state.def } ? state.def : nil
        case .toggle, .relative: return nil
        }
    }

    private var resetValueTitle: String {
        state.choices.first { $0.value == state.def }?.title ?? String(state.def)
    }

    var body: some View {
        switch state.spec.kind {
        case .toggle:
            Toggle(state.spec.title, isOn: Binding(get: { value != 0 }, set: { model.set(key, $0 ? 1 : 0) }))
                .disabled(state.readOnly)
                .help(state.readOnly ? readOnlyHelp : "")
        case .choice:
            HStack(spacing: 8) {
                label
                if state.readOnly {
                    Text(state.choices.first { $0.value == value }?.title ?? String(value))
                        .foregroundStyle(.secondary)
                        .help(readOnlyHelp)
                } else {
                    picker
                }
            }
        case .relative:
            HStack(spacing: 8) {
                label
                Button { model.camera.stepRelative(key, direction: -1) } label: { Image(systemName: "minus") }
                    .accessibilityLabel("Decrease \(state.spec.title)")
                Button { model.camera.stepRelative(key, direction: 1) } label: { Image(systemName: "plus") }
                    .accessibilityLabel("Increase \(state.spec.title)")
            }
        case .slider:
            slider
        }
    }

    private let readOnlyHelp = "This webcam doesn't let apps change this setting."

    private var picker: some View {
        Picker(state.spec.title, selection: Binding(get: { value }, set: { model.set(key, $0) })) {
            ForEach(state.choices, id: \.value) { Text($0.title).tag($0.value) }
        }
        .labelsHidden()
        .fixedSize()
    }

    /// Double-clicking the name, or its context menu, resets this control.
    @ViewBuilder
    private var label: some View {
        let text = Text(title)
            .lineLimit(1)
            .frame(width: RowMetrics.label, alignment: .leading)
            .contentShape(Rectangle())
        if let resetValue {
            text.help("\(state.spec.title). Double-click to reset to \(resetValueTitle).")
                .onTapGesture(count: 2) { reset(to: resetValue) }
                .contextMenu {
                    Button("Reset to Default (\(resetValueTitle))") { reset(to: resetValue) }
                        .disabled(value == resetValue)
                }
                .accessibilityAction(named: "Reset to Default") { reset(to: resetValue) }
        } else {
            text.help(state.spec.title)
        }
    }

    private func reset(to resetValue: Int) {
        if value != resetValue { model.set(key, resetValue) }
    }

    private var slider: some View {
        HStack(spacing: 8) {
            Group {
                label
                Slider(value: Binding(get: { Double(value) }, set: { commit(Int($0.rounded())) }),
                       in: Double(state.min)...Double(max(state.max, state.min + 1)))
                    .accessibilityLabel(state.spec.title)
                HStack(spacing: 2) {
                    if showValue {
                        TextField("", value: Binding(get: { value }, set: { commit($0) }),
                                  format: .number.grouping(.never))
                            .multilineTextAlignment(.trailing)
                            .frame(width: 54)
                            .monospacedDigit()
                            .accessibilityLabel("\(state.spec.title) value")
                    }
                    Stepper(state.spec.title, onIncrement: { commit(value + state.res) },
                            onDecrement: { commit(value - state.res) })
                        .labelsHidden()
                }
            }
            .disabled(automatic || state.readOnly)
            .opacity(automatic || state.readOnly ? 0.5 : 1)
            // The column is kept on every row so the sliders line up.
            Group {
                if let auto {
                    Toggle("Auto", isOn: Binding(get: { (model.values[auto.spec.key] ?? auto.cur) != 0 },
                                                 set: { model.set(auto.spec.key, $0 ? 1 : 0) }))
                        .disabled(auto.readOnly)
                        .help(auto.readOnly ? readOnlyHelp : auto.spec.title)
                        .accessibilityLabel(auto.spec.title)
                } else {
                    Color.clear.frame(height: 1)
                }
            }
            .frame(width: RowMetrics.auto, alignment: .leading)
        }
    }

    /// Clamps to the range and snaps to the camera's step size.
    private func commit(_ raw: Int) {
        let clamped = Swift.min(Swift.max(raw, state.min), state.max)
        let snapped = state.min + ((clamped - state.min) / state.res) * state.res
        if snapped != value { model.set(key, snapped) }
    }
}

// MARK: Profiles

final class ProfilesState: ObservableObject {
    @Published var names: [String] = []
    @Published var newName = ""
    @Published var showingSave = false
    @Published var scheduling: String?
    @Published var deleting: String?
    @Published var startup: String?
    @Published var schedules: [Schedule] = []
    @Published var newTime = Date()
}

/// One row per profile. Clicking applies it; its startup and schedule
/// settings live on the row, so there is no separate place to look.
struct ProfilesView: View {
    @ObservedObject var model: CameraModel
    @StateObject private var vm = ProfilesState()

    private var allNames: [String] { [Store.cameraDefaultProfile] + vm.names }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Profiles").font(.headline).accessibilityAddTraits(.isHeader)
                Spacer()
                Button { vm.newName = ""; vm.showingSave = true } label: {
                    Label("Save as Profile…", systemImage: "plus")
                }
                .popover(isPresented: $vm.showingSave, arrowEdge: .bottom) { saveForm }
            }
            ScrollView {
                VStack(spacing: 2) { ForEach(allNames, id: \.self) { row($0) } }
                    .padding(4)
            }
            .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 8))
        }
        .onAppear(perform: reload)
        .alert("Delete “\(vm.deleting ?? "")”?",
               isPresented: Binding(get: { vm.deleting != nil }, set: { if !$0 { vm.deleting = nil } }),
               presenting: vm.deleting) { name in
            Button("Delete", role: .destructive) {
                Store.shared.deleteProfile(name, for: model.modelID)
                reload()
            }
            Button("Cancel", role: .cancel) {}
        } message: { _ in
            Text("Its daily schedules are deleted too.")
        }
    }

    private func row(_ name: String) -> some View {
        let active = model.settings(forProfile: name).map(model.matches) ?? false
        return HStack(spacing: 8) {
            Button { model.applyProfile(name) } label: {
                HStack(spacing: 8) {
                    Image(systemName: "checkmark").opacity(active ? 1 : 0).foregroundStyle(Color.accentColor)
                    Text(name).lineLimit(1)
                    Spacer(minLength: 8)
                    Text(summary(name)).font(.callout).foregroundStyle(.secondary).monospacedDigit().lineLimit(1)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Apply \(name)")
            .accessibilityAddTraits(active ? .isSelected : [])
            Menu {
                if name != Store.cameraDefaultProfile {
                    Button("Update with Current Settings") {
                        Store.shared.saveProfile(name, values: model.settingValues, for: model.modelID)
                        reload()
                    }
                    Divider()
                }
                Toggle("Apply at Start and When Connected", isOn: Binding(
                    get: { vm.startup == name },
                    set: { Store.shared.setStartupProfile($0 ? name : nil, for: model.modelID); reload() }))
                Button("Daily Schedule…") { vm.scheduling = name }
                Button("Copy Link for Shortcuts") {
                    guard let url = ProfileLink(profile: name, camera: model.name).url else { return }
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(url.absoluteString, forType: .string)
                }
                if name != Store.cameraDefaultProfile {
                    Divider()
                    Button("Delete…", role: .destructive) { vm.deleting = name }
                }
            } label: { Image(systemName: "ellipsis.circle") }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .accessibilityLabel("Options for \(name)")
                .popover(isPresented: Binding(get: { vm.scheduling == name },
                                              set: { if !$0 { vm.scheduling = nil } })) { scheduleForm(name) }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(active ? Color.accentColor.opacity(0.15) : .clear, in: RoundedRectangle(cornerRadius: 6))
    }

    private func schedules(_ name: String) -> [Schedule] {
        vm.schedules.filter { $0.modelID == model.modelID && $0.profile == name }
            .sorted { ($0.hour, $0.minute) < ($1.hour, $1.minute) }
    }

    /// For example "At start · Daily 08:00, 17:30".
    private func summary(_ name: String) -> String {
        let times = schedules(name).filter(\.enabled).map(\.timeText)
        return [vm.startup == name ? "At start" : nil,
                times.isEmpty ? nil : "Daily " + times.joined(separator: ", ")]
            .compactMap { $0 }.joined(separator: " · ")
    }

    private var saveForm: some View {
        let trimmed = vm.newName.trimmingCharacters(in: .whitespaces)
        let conflict = allNames.contains(trimmed)
        return VStack(alignment: .leading, spacing: 10) {
            Text("Save the current settings as").font(.headline)
            TextField("Profile name", text: $vm.newName).frame(width: 240)
            if conflict {
                Text("“\(trimmed)” already exists. Use another name.").font(.caption).foregroundStyle(.red)
            }
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { vm.showingSave = false }
                Button("Save") {
                    Store.shared.saveProfile(trimmed, values: model.settingValues, for: model.modelID)
                    vm.showingSave = false
                    reload()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(trimmed.isEmpty || conflict)
            }
        }
        .padding()
    }

    private func scheduleForm(_ name: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Apply “\(name)” every day at").font(.headline)
            ForEach(schedules(name)) { schedule in
                HStack {
                    Toggle(schedule.timeText, isOn: Binding(get: { schedule.enabled }, set: { on in
                        updateSchedules { list in
                            if let i = list.firstIndex(where: { $0.id == schedule.id }) { list[i].enabled = on }
                        }
                    }))
                    .monospacedDigit()
                    Spacer()
                    Button { updateSchedules { $0.removeAll { $0.id == schedule.id } } } label: {
                        Image(systemName: "trash")
                    }
                    .buttonStyle(.borderless)
                    .accessibilityLabel("Remove \(schedule.timeText)")
                }
            }
            HStack {
                DatePicker("Time", selection: $vm.newTime, displayedComponents: .hourAndMinute).labelsHidden()
                Spacer()
                Button("Add Time") { addSchedule(name) }
            }
        }
        .padding()
        .frame(width: 280)
    }

    private func reload() {
        vm.names = Store.shared.profileNames(for: model.modelID)
        vm.startup = Store.shared.startupProfile(for: model.modelID)
        vm.schedules = Store.shared.schedules
    }

    private func updateSchedules(_ change: (inout [Schedule]) -> Void) {
        var list = Store.shared.schedules
        change(&list)
        Store.shared.schedules = list
        vm.schedules = list
    }

    private func addSchedule(_ name: String) {
        let parts = Calendar.current.dateComponents([.hour, .minute], from: vm.newTime)
        let schedule = Schedule(modelID: model.modelID, cameraName: model.name, profile: name,
                                hour: parts.hour ?? 0, minute: parts.minute ?? 0)
        updateSchedules { $0.append(schedule) }
    }
}

// MARK: Preferences

struct PreferencesView: View {
    @ObservedObject private var prefs = Preferences.shared

    var body: some View {
        Form {
            Section {
                Picker("Read auto settings from webcam", selection: $prefs.readInterval) {
                    ForEach(UpdateInterval.allCases) { Text($0.title).tag($0) }
                }
                Text("While auto exposure, auto white balance or auto focus is on, keeps those sliders in step "
                     + "with what the camera is doing.")
                    .font(.caption).foregroundStyle(.secondary)
                Picker("Write every setting to webcam", selection: $prefs.writeInterval) {
                    ForEach(UpdateInterval.allCases) { Text($0.title).tag($0) }
                }
                Text("Some video apps reset the webcam. This writes your settings back at the chosen interval.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section {
                Toggle("Show values", isOn: $prefs.showValues)
                Toggle("Use black and white menu bar icon", isOn: $prefs.blackAndWhiteIcon)
                Toggle("Hide menu bar icon", isOn: $prefs.hideMenuBarIcon)
                if prefs.hideMenuBarIcon {
                    Text("Open CamAdjust again from Finder or Spotlight to show this panel.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Toggle("Launch CamAdjust at login", isOn: $prefs.launchAtLogin)
            }
        }
        .formStyle(.grouped)
    }
}
