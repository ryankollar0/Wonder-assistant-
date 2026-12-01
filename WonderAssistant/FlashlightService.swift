import AVFoundation

enum FlashlightService {
    static var hasTorch: Bool {
        AVCaptureDevice.default(for: .video)?.hasTorch == true
    }

    static var isOn: Bool {
        AVCaptureDevice.default(for: .video)?.torchMode == .on
    }

    @discardableResult
    static func set(_ on: Bool) -> Bool {
        guard let device = AVCaptureDevice.default(for: .video), device.hasTorch else { return false }
        do {
            try device.lockForConfiguration()
            if on, device.isTorchModeSupported(.on) {
                try device.setTorchModeOn(level: AVCaptureDevice.maxAvailableTorchLevel)
            } else {
                device.torchMode = .off
            }
            device.unlockForConfiguration()
            return true
        } catch {
            return false
        }
    }
}
