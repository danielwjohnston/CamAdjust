import AVFoundation
import SwiftUI

/// Runs one camera's capture session for the live preview. Session work
/// happens on its own queue because starting a camera can block for a second.
final class PreviewSession: ObservableObject {
    enum Status { case starting, running, denied, unavailable }

    @Published private(set) var status = Status.starting
    let session = AVCaptureSession()

    private let uniqueID: String
    private let queue = DispatchQueue(label: "CamAdjust.preview")
    private var wanted = false
    private var observers: [NSObjectProtocol] = []

    init(uniqueID: String) {
        self.uniqueID = uniqueID
        let center = NotificationCenter.default
        // A re-plugged camera is a new device, so the session needs a new input.
        observers.append(center.addObserver(forName: .AVCaptureDeviceWasConnected, object: nil,
                                            queue: .main) { [weak self] note in
            guard let self, let device = note.object as? AVCaptureDevice,
                  device.uniqueID.lowercased() == uniqueID.lowercased() else { return }
            self.restart()
        })
        observers.append(center.addObserver(forName: .AVCaptureSessionRuntimeError, object: session,
                                            queue: .main) { [weak self] _ in
            self?.status = .unavailable
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { self?.restart() }
        })
    }

    deinit {
        observers.forEach(NotificationCenter.default.removeObserver)
        let session = self.session
        queue.async { session.stopRunning() }
    }

    /// Called on the main thread as the preview becomes visible or hidden.
    func setActive(_ active: Bool) {
        guard active != wanted else { return }
        wanted = active
        if active { start() } else { stop() }
    }

    private func restart() {
        guard wanted else { return }
        stop()
        start()
    }

    private func start() {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            status = .starting
            queue.async { [weak self] in
                guard let self else { return }
                let running = self.run()
                DispatchQueue.main.async { if self.wanted { self.status = running ? .running : .unavailable } }
            }
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { [weak self] _ in
                DispatchQueue.main.async {
                    guard let self, self.wanted else { return }
                    self.start()
                }
            }
        default:
            status = .denied
        }
    }

    private func stop() {
        queue.async { [session] in
            session.stopRunning()
            session.inputs.forEach(session.removeInput)
        }
    }

    private func run() -> Bool {
        guard let device = captureDevice(uniqueID: uniqueID),
              let input = try? AVCaptureDeviceInput(device: device) else { return false }
        session.beginConfiguration()
        session.inputs.forEach(session.removeInput)
        let added = session.canAddInput(input)
        if added { session.addInput(input) }
        session.commitConfiguration()
        guard added else { return false }
        // The session normally picks a good format. If another app is using
        // the camera, hold the lock while starting so its format is kept.
        let format = device.activeFormat
        let locked = device.isInUseByAnotherApplication && (try? device.lockForConfiguration()) != nil
        if locked { device.activeFormat = format }
        session.startRunning()
        if locked { device.unlockForConfiguration() }
        return session.isRunning
    }
}

struct CameraPreview: View {
    @StateObject private var preview: PreviewSession
    private let unavailable: String
    private let onRunning: () -> Void

    /// `onRunning` is called each time video starts; the format may be new.
    init(uniqueID: String, unavailable: String, onRunning: @escaping () -> Void) {
        self.unavailable = unavailable
        self.onRunning = onRunning
        _preview = StateObject(wrappedValue: PreviewSession(uniqueID: uniqueID))
    }

    var body: some View {
        ZStack {
            Color.black
            PreviewLayerView(preview: preview)
            switch preview.status {
            case .running:
                EmptyView()
            case .starting:
                ProgressView().controlSize(.small)
            case .unavailable:
                Text(unavailable).foregroundStyle(.secondary).multilineTextAlignment(.center).padding()
            case .denied:
                VStack(spacing: 8) {
                    Text("Allow camera access to see the live preview.")
                    Button("Open System Settings") {
                        let pane = "x-apple.systempreferences:com.apple.preference.security?Privacy_Camera"
                        if let url = URL(string: pane) { NSWorkspace.shared.open(url) }
                    }
                }
            }
        }
        .onChange(of: preview.status) { if $0 == .running { onRunning() } }
        .environment(\.colorScheme, .dark)
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Live preview")
    }
}

private struct PreviewLayerView: NSViewRepresentable {
    let preview: PreviewSession

    func makeNSView(context: Context) -> PreviewNSView { PreviewNSView(preview: preview) }
    func updateNSView(_ view: PreviewNSView, context: Context) {}
    static func dismantleNSView(_ view: PreviewNSView, coordinator: ()) { view.deactivate() }
}

/// Hosts the video layer and runs the camera only while its window can be
/// seen: closing, hiding, minimizing or fully covering the panel stops it.
private final class PreviewNSView: NSView {
    private let preview: PreviewSession
    private let videoLayer: AVCaptureVideoPreviewLayer
    private var observers: [NSObjectProtocol] = []

    init(preview: PreviewSession) {
        self.preview = preview
        videoLayer = AVCaptureVideoPreviewLayer(session: preview.session)
        super.init(frame: .zero)
        videoLayer.videoGravity = .resizeAspect
        layer = videoLayer
        wantsLayer = true
        // The connection is replaced each time the camera starts.
        observers.append(NotificationCenter.default.addObserver(
            forName: .AVCaptureSessionDidStartRunning, object: preview.session, queue: .main) { [weak self] _ in
            self?.disableMirroring()
        })
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    deinit { observers.forEach(NotificationCenter.default.removeObserver) }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        NotificationCenter.default.removeObserver(self, name: NSWindow.didChangeOcclusionStateNotification, object: nil)
        if let window {
            NotificationCenter.default.addObserver(self, selector: #selector(visibilityChanged),
                                                   name: NSWindow.didChangeOcclusionStateNotification, object: window)
        }
        visibilityChanged()
    }

    func deactivate() { preview.setActive(false) }

    @objc private func visibilityChanged() {
        preview.setActive(window?.occlusionState.contains(.visible) == true)
    }

    private func disableMirroring() {
        guard let connection = videoLayer.connection, connection.isVideoMirroringSupported else { return }
        connection.automaticallyAdjustsVideoMirroring = false
        connection.isVideoMirrored = false
    }
}
