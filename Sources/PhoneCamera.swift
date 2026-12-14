import AVFoundation
import SwiftUI

/// An iPhone (or its Desk View) used as a webcam through Continuity Camera.
/// macOS gives apps no picture controls for these, only video effects.
final class PhoneCamera: ObservableObject, Identifiable {
    let id: String
    let name: String
    let supportsCenterStage: Bool
    let supportsEffects: Bool
    @Published private(set) var formatText = ""

    private init(_ device: AVCaptureDevice) {
        id = device.uniqueID
        // The menu cuts long names at the end, where macOS says "Desk View".
        name = (device.deviceType == .deskViewCamera ? "Desk View · " : "") + device.localizedName
        supportsCenterStage = device.formats.contains { $0.isCenterStageSupported }
        supportsEffects = device.formats.contains { $0.isPortraitEffectSupported || $0.isStudioLightSupported }
        refreshFormat()
    }

    func refreshFormat() { formatText = captureFormatText(uniqueID: id) }

    static func discover() -> [PhoneCamera] {
        captureDevices().filter { $0.isContinuityCamera || $0.deviceType == .deskViewCamera }.map(PhoneCamera.init)
    }
}

/// The system-wide video effects, which can also change in the menu bar.
final class VideoEffects: NSObject, ObservableObject {
    @Published private(set) var centerStage = AVCaptureDevice.isCenterStageEnabled
    @Published private(set) var portrait = AVCaptureDevice.isPortraitEffectEnabled
    @Published private(set) var studioLight = AVCaptureDevice.isStudioLightEnabled

    private static let keyPaths = ["centerStageEnabled", "portraitEffectEnabled", "studioLightEnabled"]
    private let device = AVCaptureDevice.self as AnyObject

    override init() {
        super.init()
        // Shares control of Center Stage with the menu bar's video menu.
        AVCaptureDevice.centerStageControlMode = .cooperative
        for path in Self.keyPaths { device.addObserver(self, forKeyPath: path, options: [], context: nil) }
    }

    deinit {
        for path in Self.keyPaths { device.removeObserver(self, forKeyPath: path) }
    }

    func setCenterStage(_ on: Bool) {
        AVCaptureDevice.isCenterStageEnabled = on
        read()
    }

    override func observeValue(forKeyPath keyPath: String?, of object: Any?, change: [NSKeyValueChangeKey: Any]?,
                               context: UnsafeMutableRawPointer?) {
        DispatchQueue.main.async { [weak self] in self?.read() }
    }

    private func read() {
        centerStage = AVCaptureDevice.isCenterStageEnabled
        portrait = AVCaptureDevice.isPortraitEffectEnabled
        studioLight = AVCaptureDevice.isStudioLightEnabled
    }
}

/// The right-hand column for an iPhone.
struct PhoneColumn: View {
    @ObservedObject var phone: PhoneCamera
    @ObservedObject private var prefs = Preferences.shared
    @StateObject private var effects = VideoEffects()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if phone.supportsCenterStage {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Framing").font(.headline).accessibilityAddTraits(.isHeader)
                        Toggle("Center Stage", isOn: Binding(get: { effects.centerStage },
                                                             set: { effects.setCenterStage($0) }))
                        note("Keeps you in the picture as you move.")
                    }
                }
                if phone.supportsEffects {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Effects").font(.headline).accessibilityAddTraits(.isHeader)
                        status("Portrait", effects.portrait)
                        status("Studio Light", effects.studioLight)
                        Button("Video Effects…") { AVCaptureDevice.showSystemUserInterface(.videoEffects) }
                            .disabled(!prefs.showPreview)
                        note(prefs.showPreview
                             ? "macOS turns these on and off in its own panel."
                             : "Show the live preview to change these. macOS needs the camera to be on.")
                    }
                }
                note("macOS doesn't let apps change an iPhone camera's brightness, color, exposure or focus. "
                     + "Profiles and schedules are for USB webcams.")
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func status(_ name: String, _ on: Bool) -> some View {
        HStack {
            Text(name).frame(width: 96, alignment: .leading)
            Text(on ? "On" : "Off").foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }

    private func note(_ text: String) -> some View {
        Text(text).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
    }
}
