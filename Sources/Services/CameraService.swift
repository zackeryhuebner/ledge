import AVFoundation
import SwiftUI

final class CameraService: ObservableObject {
    static let shared = CameraService()
    @Published private(set) var running = false
    @Published private(set) var denied = false
    let session = AVCaptureSession()
    private let queue = DispatchQueue(label: "freedot.camera")
    private var wanted = false

    func start() {
        wanted = true
        AVCaptureDevice.requestAccess(for: .video) { ok in
            DispatchQueue.main.async { self.denied = !ok }
            guard ok else { return }
            self.queue.async {
                guard self.wanted else { return }
                if self.session.inputs.isEmpty {
                    guard let device = AVCaptureDevice.default(for: .video),
                        let input = try? AVCaptureDeviceInput(device: device), self.session.canAddInput(input)
                    else { return }
                    self.session.addInput(input)
                }
                DispatchQueue.main.sync { self.running = true }
                self.session.startRunning()
            }
        }
    }
    func stop() {
        guard wanted else { return }
        wanted = false
        queue.async {
            self.session.stopRunning()
            DispatchQueue.main.async {
                self.running = false
                StatusService.shared.updateCamera()
            }
        }
    }
}
