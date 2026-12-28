import AVFoundation
import SwiftUI

struct CameraPreview: NSViewRepresentable {
    final class V: NSView {
        let preview = AVCaptureVideoPreviewLayer(session: CameraService.shared.session)
        override init(frame: NSRect) {
            super.init(frame: frame)
            wantsLayer = true
            preview.videoGravity = .resizeAspectFill
            layer?.addSublayer(preview)
        }
        required init?(coder: NSCoder) { fatalError() }
        override func layout() {
            super.layout()
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            preview.frame = bounds
            CATransaction.commit()
            if let c = preview.connection, c.isVideoMirroringSupported {
                c.automaticallyAdjustsVideoMirroring = false
                c.isVideoMirrored = true
            }
        }
    }
    func makeNSView(context: Context) -> V { V() }
    func updateNSView(_ v: V, context: Context) { v.needsLayout = true }
}

struct MirrorTab: View {
    @ObservedObject private var camera = CameraService.shared
    var body: some View {
        Group {
            if camera.running {
                CameraPreview().clipShape(RoundedRectangle(cornerRadius: 16)).aspectRatio(
                    16 / 9, contentMode: .fit
                )
                .overlay(alignment: .bottomTrailing) {
                    PillButton(title: "Off", icon: "video.slash.fill") { camera.stop() }.padding(8)
                }
            } else if camera.denied {
                EmptyState(icon: "video.slash.fill", title: "Camera access is off", button: "Open Settings") {
                    NSWorkspace.shared.open(
                        URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Camera")!
                    )
                }
            } else {
                EmptyState(
                    icon: "web.camera", title: "Mirror",
                    detail: "The camera turns off when the notch closes.", button: "Turn on camera"
                ) { camera.start() }
            }
        }.onDisappear { camera.stop() }
    }
}
