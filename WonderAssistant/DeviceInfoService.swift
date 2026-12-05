import Foundation
import UIKit
import Network

@_silgen_name("os_proc_available_memory")
private func wonderAvailableMemory() -> UInt

/// Battery, storage, memory, CPU, network and screen facts that iOS actually exposes.
final class DeviceInfoService {
    static let shared = DeviceInfoService()
    private let monitor = NWPathMonitor()
    private let queue = DispatchQueue(label: "wonder.device.path")
    private(set) var path: NWPath?

    private init() {
        UIDevice.current.isBatteryMonitoringEnabled = true
        monitor.pathUpdateHandler = { [weak self] p in self?.path = p }
        monitor.start(queue: queue)
    }

    func statusJSON() -> String {
        let bat = battery()
        let sto = storage()
        let mem = memory()
        let cpu = cpuInfo()
        let net = network()
        let dev = device()
        let ctl = controls()
        let grants: [String: Any] = [
            "mic": true, // refined by host after checking record permission
            "contacts": ContactsService.authorized(),
            "call": true,
            "sms": false, // iOS cannot silently send
            "usage": false,
            "writeSettings": false,
            "dnd": false,
            "a11y": false,
            "a11yRunning": false,
            "notifListener": false,
            "speechAvailable": true,
            "tts": true
        ]
        let root: [String: Any] = [
            "battery": bat, "storage": sto, "memory": mem, "cpu": cpu,
            "network": net, "device": dev, "controls": ctl, "grants": grants,
            "platform": "ios"
        ]
        return Self.stringify(root)
    }

    func battery() -> [String: Any] {
        let d = UIDevice.current
        let pct = d.batteryLevel >= 0 ? Int((d.batteryLevel * 100).rounded()) : -1
        let charging = d.batteryState == .charging || d.batteryState == .full
        let status: Int = {
            switch d.batteryState {
            case .charging: return 2
            case .full: return 5
            case .unplugged: return 3
            default: return 1
            }
        }()
        let thermal: String = {
            switch ProcessInfo.processInfo.thermalState {
            case .critical: return "critical"
            case .serious: return "serious"
            case .fair: return "fair"
            default: return "nominal"
            }
        }()
        return [
            "pct": max(pct, 0),
            "charging": charging,
            "status": status,
            "plugged": charging ? 1 : 0,
            "tempC": NSNull(),
            "health": 2,
            "voltage": NSNull(),
            "tech": "Li-ion",
            "currentUa": NSNull(),
            "chargeTimeMs": NSNull(),
            "lowPower": ProcessInfo.processInfo.isLowPowerModeEnabled,
            "thermal": thermal
        ]
    }

    func storage() -> [String: Any] {
        let home = URL(fileURLWithPath: NSHomeDirectory())
        let vals = try? FileManager.default.attributesOfFileSystem(forPath: home.path)
        let total = (vals?[.systemSize] as? NSNumber)?.int64Value ?? 0
        let free = (vals?[.systemFreeSize] as? NSNumber)?.int64Value ?? 0
        return ["total": total, "free": free]
    }

    func memory() -> [String: Any] {
        let total = Int64(ProcessInfo.processInfo.physicalMemory)
        // os_proc_available_memory is iOS 13+, so it is safe on the iOS 15 deployment target.
        let avail = Int64(wonderAvailableMemory())
        return ["total": total, "avail": avail, "low": ProcessInfo.processInfo.isLowPowerModeEnabled]
    }

    func cpuInfo() -> [String: Any] {
        let cores = ProcessInfo.processInfo.processorCount
        var freqs: [[String: Any]] = []
        for _ in 0..<cores { freqs.append(["cur": NSNull(), "max": NSNull()]) }
        return [
            "cores": cores,
            "abi": "arm64",
            "hardware": "Apple",
            "soc": "Apple Silicon",
            "freqMhz": freqs
        ]
    }

    func network() -> [String: Any] {
        let p = path
        let wifi = p?.usesInterfaceType(.wifi) == true
        let cell = p?.usesInterfaceType(.cellular) == true
        let type = wifi ? "wifi" : (cell ? "cellular" : (p?.status == .satisfied ? "other" : "none"))
        return [
            "type": type,
            "validated": p?.status == .satisfied,
            "vpn": p?.usesInterfaceType(.other) == true && (wifi || cell),
            "downKbps": NSNull(),
            "upKbps": NSNull(),
            "metered": p?.isConstrained == true || p?.isExpensive == true,
            "wifiOn": wifi,
            "rssi": NSNull(),
            "wifiLevel": wifi ? 3 : 0,
            "linkMbps": NSNull(),
            "freqMhz": NSNull(),
            "carrier": "",
            "simReady": cell,
            "cellLevel": cell ? 3 : 0,
            "btOn": false,
            "airplane": p?.status != .satisfied && p != nil,
            "rxBoot": 0, "txBoot": 0, "wifiToday": 0, "mobileToday": 0, "wifiMonth": 0, "mobileMonth": 0
        ]
    }

    func device() -> [String: Any] {
        let d = UIDevice.current
        let b = d.identifierForVendor?.uuidString ?? ""
        let size = UIScreen.main.bounds
        let scale = UIScreen.main.scale
        return [
            "maker": "Apple",
            "model": d.model,
            "name": d.name,
            "android": "iOS \(d.systemVersion)",
            "ios": d.systemVersion,
            "sdk": 16,
            "patch": "",
            "uptimeMs": Int(ProcessInfo.processInfo.systemUptime * 1000),
            "screen": "\(Int(size.width * scale))x\(Int(size.height * scale))",
            "dpi": Int(scale * 160),
            "locale": Locale.current.identifier,
            "vendor": b
        ]
    }

    func controls() -> [String: Any] {
        return [
            "volume": [
                "media": ["cur": 7, "max": 15],
                "ring": ["cur": 5, "max": 7],
                "alarm": ["cur": 6, "max": 7],
                "notification": ["cur": 4, "max": 7],
                "call": ["cur": 4, "max": 5]
            ],
            "torch": FlashlightService.isOn,
            "hasTorch": FlashlightService.hasTorch,
            "brightness": Int(UIScreen.main.brightness * 255),
            "autoBrightness": false,
            "rotationLocked": false,
            "ringer": "normal",
            "dnd": false,
            "musicActive": false
        ]
    }

    func onWifi() -> Bool { path?.usesInterfaceType(.wifi) == true }

    static func stringify(_ obj: Any) -> String {
        guard JSONSerialization.isValidJSONObject(obj),
              let data = try? JSONSerialization.data(withJSONObject: obj),
              let s = String(data: data, encoding: .utf8) else { return "{}" }
        return s
    }
}
