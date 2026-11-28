// Extra readers: fans (SMC), disk throughput, battery details, network connection.
import Foundation
import IOKit
import IOKit.ps
import CoreWLAN

// MARK: - SMC (fan speeds)

/// Mirror of the kernel's SMCKeyData_t (80 bytes). `padding` makes Swift's layout match C's.
struct SMCKeyData {
    struct Vers { var major: UInt8 = 0, minor: UInt8 = 0, build: UInt8 = 0, reserved: UInt8 = 0; var release: UInt16 = 0 }
    struct PLimit { var version: UInt16 = 0, length: UInt16 = 0; var cpu: UInt32 = 0, gpu: UInt32 = 0, mem: UInt32 = 0 }
    struct KeyInfo { var dataSize: UInt32 = 0, dataType: UInt32 = 0; var dataAttributes: UInt8 = 0 }
    var key: UInt32 = 0
    var vers = Vers()
    var pLimit = PLimit()
    var keyInfo = KeyInfo()
    var padding: UInt16 = 0
    var result: UInt8 = 0
    var status: UInt8 = 0
    var data8: UInt8 = 0
    var data32: UInt32 = 0
    var bytes: (UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8,
                UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8)
        = (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0)
}

final class SMC {
    private var conn: io_connect_t = 0

    init?() {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSMC"))
        guard service != 0 else { return nil }
        defer { IOObjectRelease(service) }
        guard IOServiceOpen(service, mach_task_self_, 0, &conn) == KERN_SUCCESS else { return nil }
    }

    deinit { IOServiceClose(conn) }

    private func call(_ input: inout SMCKeyData) -> SMCKeyData? {
        var output = SMCKeyData()
        var outSize = MemoryLayout<SMCKeyData>.stride
        let kr = IOConnectCallStructMethod(conn, 2, &input, MemoryLayout<SMCKeyData>.stride, &output, &outSize)
        return kr == KERN_SUCCESS && output.result == 0 ? output : nil
    }

    func read(_ key: String) -> (type: String, bytes: [UInt8])? {
        var input = SMCKeyData()
        input.key = key.utf8.reduce(UInt32(0)) { $0 << 8 | UInt32($1) }
        input.data8 = 9                                   // read key info
        guard let info = call(&input) else { return nil }
        input.keyInfo.dataSize = info.keyInfo.dataSize
        input.data8 = 5                                   // read bytes
        guard let out = call(&input) else { return nil }
        let bytes = withUnsafeBytes(of: out.bytes) { Array($0.prefix(Int(info.keyInfo.dataSize))) }
        let t = info.keyInfo.dataType
        let type = String(decoding: [UInt8(t >> 24 & 0xFF), UInt8(t >> 16 & 0xFF), UInt8(t >> 8 & 0xFF), UInt8(t & 0xFF)], as: UTF8.self)
        return (type, bytes)
    }

    func number(_ key: String) -> Double? {
        guard let v = read(key) else { return nil }
        switch v.type {
        case "ui8 ": return v.bytes.first.map(Double.init)
        case "flt ": return v.bytes.count == 4 ? Double(v.bytes.withUnsafeBytes { $0.loadUnaligned(as: Float32.self) }) : nil
        case "fpe2": return v.bytes.count == 2 ? Double(UInt16(v.bytes[0]) << 8 | UInt16(v.bytes[1])) / 4 : nil
        default: return nil
        }
    }

    /// Current speed of each fan in rpm; empty on fanless Macs.
    func fanSpeeds() -> [Double] {
        let count = Int(number("FNum") ?? 0)
        return (0..<min(count, 8)).compactMap { number("F\($0)Ac") }
    }
}

// MARK: - Disk throughput

/// Read/write speed summed over all block storage drivers.
final class DiskIOReader {
    private var prev: (read: UInt64, write: UInt64, time: TimeInterval)?

    private func totals() -> (read: UInt64, write: UInt64) {
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOBlockStorageDriver"), &iterator) == KERN_SUCCESS else {
            return (0, 0)
        }
        defer { IOObjectRelease(iterator) }
        var read: UInt64 = 0, write: UInt64 = 0
        while true {
            let service = IOIteratorNext(iterator)
            if service == 0 { break }
            defer { IOObjectRelease(service) }
            guard let stats = IORegistryEntryCreateCFProperty(service, "Statistics" as CFString, kCFAllocatorDefault, 0)?
                    .takeRetainedValue() as? [String: Any] else { continue }
            read += (stats["Bytes (Read)"] as? NSNumber)?.uint64Value ?? 0
            write += (stats["Bytes (Write)"] as? NSNumber)?.uint64Value ?? 0
        }
        return (read, write)
    }

    func sample() -> (read: Double, write: Double) {
        let now = ProcessInfo.processInfo.systemUptime
        let t = totals()
        defer { prev = (t.read, t.write, now) }
        guard let p = prev, now > p.time, t.read >= p.read, t.write >= p.write else { return (0, 0) }
        let dt = now - p.time
        return (Double(t.read - p.read) / dt, Double(t.write - p.write) / dt)
    }
}

// MARK: - Battery details

struct BatteryDetail {
    var watts: Double?          // + charging, − discharging
    var minutes: Int?           // to empty, or to full while charging
    var tempC: Double?
    var cycles: Int?
    var adapterWatts: Int?
}

func readBatteryDetail() -> BatteryDetail? {
    let entry = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"))
    guard entry != 0 else { return nil }
    defer { IOObjectRelease(entry) }
    var props: Unmanaged<CFMutableDictionary>?
    guard IORegistryEntryCreateCFProperties(entry, &props, kCFAllocatorDefault, 0) == KERN_SUCCESS,
          let d = props?.takeRetainedValue() as? [String: Any] else { return nil }
    func int(_ key: String) -> Int? { (d[key] as? NSNumber)?.intValue }

    var b = BatteryDetail()
    if let mv = int("Voltage"), let ma = (d["Amperage"] as? NSNumber)?.int64Value {
        let w = Double(mv) * Double(ma) / 1_000_000
        if abs(w) >= 0.1 { b.watts = w }
    }
    if let m = int("TimeRemaining"), m > 0, m < 6000 {
        b.minutes = m
    } else {
        let seconds = IOPSGetTimeRemainingEstimate()      // −1 unknown, −2 on AC power
        if seconds > 0 { b.minutes = Int(seconds / 60) }
    }
    if let t = int("Temperature"), t > 0 { b.tempC = Double(t) / 100 }
    b.cycles = int("CycleCount")
    if let w = ((d["AdapterDetails"] as? [String: Any])?["Watts"] as? NSNumber)?.intValue, w > 0 { b.adapterWatts = w }
    return b
}

// MARK: - Network connection

struct ConnInfo {
    var interface = ""
    var isWiFi = false
    var ip = ""
    var ssid = ""
    var rssi: Int?
    var rate: Double?           // Mbps
}

/// The active en* interface with an IPv4 address, plus Wi-Fi details when it is the Wi-Fi interface.
/// (macOS only reveals the network name to apps with Location permission, so `ssid` is often empty.)
func readConnection() -> ConnInfo {
    var info = ConnInfo()
    var list: UnsafeMutablePointer<ifaddrs>?
    if getifaddrs(&list) == 0 {
        defer { freeifaddrs(list) }
        var cursor = list
        while let a = cursor {
            cursor = a.pointee.ifa_next
            let flags = Int32(a.pointee.ifa_flags)
            guard let sa = a.pointee.ifa_addr, sa.pointee.sa_family == UInt8(AF_INET),
                  flags & IFF_UP != 0, flags & IFF_LOOPBACK == 0 else { continue }
            let name = String(cString: a.pointee.ifa_name)
            guard name.hasPrefix("en") else { continue }
            var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            if getnameinfo(sa, socklen_t(sa.pointee.sa_len), &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST) == 0 {
                info.interface = name
                info.ip = String(decoding: host.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self)
                break
            }
        }
    }
    if !info.interface.isEmpty, let wifi = CWWiFiClient.shared().interface(), wifi.interfaceName == info.interface {
        info.isWiFi = true
        info.ssid = wifi.ssid() ?? ""
        let rssi = wifi.rssiValue()
        info.rssi = rssi != 0 ? rssi : nil
        let rate = wifi.transmitRate()
        info.rate = rate > 0 ? rate : nil
    }
    return info
}
