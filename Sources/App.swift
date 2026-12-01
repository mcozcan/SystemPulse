import SwiftUI
import Charts
import Darwin
import IOKit
import IOKit.ps
import ServiceManagement

// MARK: - Localization

/// Looks up `key` (English source text) in Localizable.strings for the user's language.
func L(_ key: String) -> String { langBundle.localizedString(forKey: key, value: key, table: nil) }

/// Languages the app ships with, shown by their own names.
let appLanguages: [(code: String, name: String)] = [
    ("en", "English"), ("tr", "Türkçe"), ("de", "Deutsch"), ("es", "Español"), ("fr", "Français"),
]
private var langBundle = bundle(for: UserDefaults.standard.string(forKey: "app.language") ?? "")
private var langLocale = locale(for: UserDefaults.standard.string(forKey: "app.language") ?? "")

private func bundle(for code: String) -> Bundle {
    guard !code.isEmpty, let path = Bundle.main.path(forResource: code, ofType: "lproj"), let b = Bundle(path: path) else { return .main }
    return b
}
private func locale(for code: String) -> Locale { code.isEmpty ? .current : Locale(identifier: code) }

/// Switches the app's language at once; an empty code follows the system language.
func setLanguage(_ code: String) {
    langBundle = bundle(for: code)
    langLocale = locale(for: code)
}
func L(_ key: String, _ args: CVarArg...) -> String { String(format: L(key), arguments: args) }

/// Locale-aware uppercase (Turkish: i → İ).
func upper(_ s: String) -> String { s.uppercased(with: langLocale) }

// MARK: - Formatting

/// `decimal: true` disk boyutları içindir (Finder gibi 1000 tabanlı); bellek 1024 tabanlı kalır.
func fmtBytes(_ bytes: Double, decimal: Bool = false) -> String {
    let units = ["B", "KB", "MB", "GB", "TB"]
    let base: Double = decimal ? 1000 : 1024
    var v = max(0, bytes)
    var i = 0
    while v >= base && i < units.count - 1 { v /= base; i += 1 }
    let num = i == 0 ? String(format: "%.0f", v) : String(format: v >= 100 ? "%.0f" : "%.1f", v)
    return "\(num) \(units[i])"
}

func fmtRate(_ bytesPerSec: Double) -> String { fmtBytes(bytesPerSec) + "/s" }

/// Network rate that never exceeds three digits ("9.9 KB/s", "999 KB/s", "1.2 MB/s"), so its width stays put.
func fmtRateCompact(_ bytesPerSec: Double) -> String {
    let units = ["KB", "MB", "GB"]
    var v = max(0, bytesPerSec) / 1024
    var i = 0
    while v >= 999.5 && i < units.count - 1 { v /= 1024; i += 1 }
    return String(format: v >= 9.95 ? "%.0f" : "%.1f", v) + " \(units[i])/s"
}

func fmtPct(_ fraction: Double) -> String { "\(Int((fraction * 100).rounded()))%" }

func fmtUptime(_ t: TimeInterval) -> String {
    let s = Int(t)
    let d = s / 86400, h = (s % 86400) / 3600, m = (s % 3600) / 60
    return d > 0 ? L("%ldd %ldh %ldm", d, h, m) : L("%ldh %ldm", h, m)
}

/// Temperature in the user's unit (°F where the US system is in use, °C elsewhere).
func fmtTemp(_ celsius: Double) -> String {
    Locale.current.measurementSystem == .us ? "\(Int((celsius * 9 / 5 + 32).rounded()))°F"
                                            : "\(Int(celsius.rounded()))°C"
}

func sysctlString(_ name: String) -> String {
    var size = 0
    guard sysctlbyname(name, nil, &size, nil, 0) == 0, size > 0 else { return "" }
    var buf = [UInt8](repeating: 0, count: size)
    guard sysctlbyname(name, &buf, &size, nil, 0) == 0 else { return "" }
    return String(decoding: buf.prefix { $0 != 0 }, as: UTF8.self)
}

func sysctlInt(_ name: String) -> Int {
    var v: Int64 = 0
    var size = MemoryLayout<Int64>.size
    return sysctlbyname(name, &v, &size, nil, 0) == 0 ? Int(v) : 0
}

// MARK: - Okuyucular

/// Çekirdek başına CPU kullanımı (iki örnek arasındaki tick farkından).
final class CPUReader {
    private var prev: [[UInt32]] = []

    func sample() -> [Double] {
        var numCPUs: natural_t = 0
        var info: processor_info_array_t?
        var infoCount: mach_msg_type_number_t = 0
        guard host_processor_info(mach_host_self(), PROCESSOR_CPU_LOAD_INFO, &numCPUs, &info, &infoCount) == KERN_SUCCESS,
              let info else { return [] }
        defer {
            vm_deallocate(mach_task_self_, vm_address_t(UInt(bitPattern: info)),
                          vm_size_t(Int(infoCount) * MemoryLayout<integer_t>.stride))
        }

        let states = Int(CPU_STATE_MAX)
        var ticks: [[UInt32]] = []
        for cpu in 0..<Int(numCPUs) {
            ticks.append((0..<states).map { UInt32(bitPattern: info[cpu * states + $0]) })
        }
        let old = prev
        prev = ticks
        guard old.count == ticks.count else { return Array(repeating: 0, count: ticks.count) }

        return zip(ticks, old).map { cur, before in
            let delta = (0..<states).map { Double(cur[$0] &- before[$0]) }
            let total = delta.reduce(0, +)
            return total > 0 ? (total - delta[Int(CPU_STATE_IDLE)]) / total : 0
        }
    }
}

struct MemInfo {
    var total: Double = 1
    var app: Double = 0
    var wired: Double = 0
    var compressed: Double = 0
    var cached: Double = 0
    var swapUsed: Double = 0
    var swapTotal: Double = 0
    var pressure: Int = 1

    var used: Double { app + wired + compressed }
    var free: Double { max(0, total - used - cached) }
    var fraction: Double { min(1, used / total) }
}

func readMemory() -> MemInfo {
    var m = MemInfo()
    m.total = Double(ProcessInfo.processInfo.physicalMemory)

    var stats = vm_statistics64()
    var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64_data_t>.stride / MemoryLayout<integer_t>.stride)
    let kr = withUnsafeMutablePointer(to: &stats) {
        $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
            host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count)
        }
    }
    if kr == KERN_SUCCESS {
        var pageSize: vm_size_t = 0
        host_page_size(mach_host_self(), &pageSize)
        let page = Double(pageSize)
        // Etkinlik Monitörü ile aynı hesap: Kullanılan = Uygulama + Kablolu + Sıkıştırılmış
        m.app = Double(stats.internal_page_count) * page - Double(stats.purgeable_count) * page
        m.wired = Double(stats.wire_count) * page
        m.compressed = Double(stats.compressor_page_count) * page
        m.cached = Double(stats.external_page_count) * page + Double(stats.purgeable_count) * page
    }

    var swap = xsw_usage()
    var swapSize = MemoryLayout<xsw_usage>.size
    if sysctlbyname("vm.swapusage", &swap, &swapSize, nil, 0) == 0 {
        m.swapUsed = Double(swap.xsu_used)
        m.swapTotal = Double(swap.xsu_total)
    }

    var level: Int32 = 1
    var levelSize = MemoryLayout<Int32>.size
    if sysctlbyname("kern.memorystatus_vm_pressure_level", &level, &levelSize, nil, 0) == 0 {
        m.pressure = Int(level)
    }
    return m
}

/// GPU kullanımı (IOAccelerator performans istatistiklerinden). Yoksa nil.
func readGPU() -> Double? {
    var iterator: io_iterator_t = 0
    guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOAccelerator"), &iterator) == KERN_SUCCESS else {
        return nil
    }
    defer { IOObjectRelease(iterator) }

    var best: Double?
    while true {
        let service = IOIteratorNext(iterator)
        if service == 0 { break }
        defer { IOObjectRelease(service) }
        var props: Unmanaged<CFMutableDictionary>?
        guard IORegistryEntryCreateCFProperties(service, &props, kCFAllocatorDefault, 0) == KERN_SUCCESS,
              let dict = props?.takeRetainedValue() as? [String: Any],
              let perf = dict["PerformanceStatistics"] as? [String: Any] else { continue }
        if let util = (perf["Device Utilization %"] as? NSNumber)?.doubleValue {
            best = max(best ?? 0, util / 100)
        }
    }
    return best
}

/// Fiziksel ağ arayüzlerinin (en*) toplam bayt sayaçlarından hız hesaplar.
final class NetReader {
    private var prev: (rx: UInt64, tx: UInt64, time: TimeInterval)?

    private func totals() -> (rx: UInt64, tx: UInt64) {
        var mib: [Int32] = [CTL_NET, PF_ROUTE, 0, 0, NET_RT_IFLIST2, 0]
        var len = 0
        guard sysctl(&mib, 6, nil, &len, nil, 0) == 0, len > 0 else { return (0, 0) }
        var buf = [UInt8](repeating: 0, count: len)
        guard sysctl(&mib, 6, &buf, &len, nil, 0) == 0 else { return (0, 0) }

        var rx: UInt64 = 0, tx: UInt64 = 0
        buf.withUnsafeBytes { raw in
            var offset = 0
            while offset + MemoryLayout<if_msghdr>.size <= len {
                let hdr = raw.loadUnaligned(fromByteOffset: offset, as: if_msghdr.self)
                let msgLen = Int(hdr.ifm_msglen)
                if msgLen <= 0 { break }
                if Int32(hdr.ifm_type) == RTM_IFINFO2, offset + MemoryLayout<if_msghdr2>.size <= len {
                    let h2 = raw.loadUnaligned(fromByteOffset: offset, as: if_msghdr2.self)
                    var nameBuf = [CChar](repeating: 0, count: Int(IF_NAMESIZE))
                    if if_indextoname(UInt32(h2.ifm_index), &nameBuf) != nil {
                        let name = String(decoding: nameBuf.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self)
                        if name.hasPrefix("en") {
                            rx += h2.ifm_data.ifi_ibytes
                            tx += h2.ifm_data.ifi_obytes
                        }
                    }
                }
                offset += msgLen
            }
        }
        return (rx, tx)
    }

    func sample() -> (down: Double, up: Double, totalRx: Double, totalTx: Double) {
        let now = ProcessInfo.processInfo.systemUptime
        let t = totals()
        defer { prev = (t.rx, t.tx, now) }
        guard let p = prev, now > p.time, t.rx >= p.rx, t.tx >= p.tx else {
            return (0, 0, Double(t.rx), Double(t.tx))
        }
        let dt = now - p.time
        return (Double(t.rx - p.rx) / dt, Double(t.tx - p.tx) / dt, Double(t.rx), Double(t.tx))
    }
}

// Temperature sensors. macOS has no public API for these; the HID event system exposes them on
// Apple Silicon. On Macs without such sensors (Intel) every value stays nil and the UI falls back
// to the thermal state text.
@_silgen_name("IOHIDEventSystemClientCreate") private func hidCreate(_ allocator: CFAllocator?) -> Unmanaged<AnyObject>?
@_silgen_name("IOHIDEventSystemClientSetMatching") private func hidSetMatching(_ client: AnyObject, _ match: CFDictionary) -> Int32
@_silgen_name("IOHIDEventSystemClientCopyServices") private func hidServices(_ client: AnyObject) -> Unmanaged<CFArray>?
@_silgen_name("IOHIDServiceClientCopyProperty") private func hidProperty(_ service: AnyObject, _ key: CFString) -> Unmanaged<CFTypeRef>?
@_silgen_name("IOHIDServiceClientCopyEvent") private func hidEvent(_ service: AnyObject, _ type: Int64, _ options: Int32, _ timestamp: Int64) -> Unmanaged<AnyObject>?
@_silgen_name("IOHIDEventGetFloatValue") private func hidFloat(_ event: AnyObject, _ field: Int32) -> Double

struct Temps {
    var cpu: Double?       // hottest CPU die sensor, °C
    var gpu: Double?
    var ssd: Double?
    var battery: Double?
}

final class TempReader {
    private enum Kind { case cpu, gpu, ssd, battery }
    private var client: AnyObject?
    private var sensors: [(kind: Kind, service: AnyObject)] = []

    init() {
        guard let c = hidCreate(kCFAllocatorDefault)?.takeRetainedValue() else { return }
        client = c
        _ = hidSetMatching(c, ["PrimaryUsagePage": 0xff00, "PrimaryUsage": 5] as CFDictionary)   // temperature sensors
        for service in (hidServices(c)?.takeRetainedValue() as? [AnyObject]) ?? [] {
            guard let name = hidProperty(service, "Product" as CFString)?.takeRetainedValue() as? String else { continue }
            let kind: Kind
            if name.contains("tdie") || name.contains("pACC") || name.contains("eACC") { kind = .cpu }
            else if name.hasPrefix("GPU") { kind = .gpu }
            else if name.hasPrefix("NAND") { kind = .ssd }
            else if name.contains("battery") { kind = .battery }
            else { continue }
            sensors.append((kind, service))
        }
    }

    func read() -> Temps {
        var best: [Kind: Double] = [:]
        for s in sensors {
            guard let event = hidEvent(s.service, 15, 0, 0)?.takeRetainedValue() else { continue }   // 15 = temperature event
            let t = hidFloat(event, 15 << 16)
            if t > 0 && t < 130 { best[s.kind] = max(best[s.kind] ?? 0, t) }
        }
        return Temps(cpu: best[.cpu], gpu: best[.gpu], ssd: best[.ssd], battery: best[.battery])
    }
}

struct BatteryInfo {
    var percent: Int
    var charging: Bool
    var onAC: Bool
}

func readBattery() -> BatteryInfo? {
    guard let blob = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
          let list = IOPSCopyPowerSourcesList(blob)?.takeRetainedValue() as? [CFTypeRef] else { return nil }
    for source in list {
        guard let desc = IOPSGetPowerSourceDescription(blob, source)?.takeUnretainedValue() as? [String: Any],
              let current = desc["Current Capacity"] as? Int,
              let maxCap = desc["Max Capacity"] as? Int, maxCap > 0 else { continue }
        return BatteryInfo(percent: Int((Double(current) / Double(maxCap) * 100).rounded()),
                           charging: desc["Is Charging"] as? Bool ?? false,
                           onAC: (desc["Power Source State"] as? String) == "AC Power")
    }
    return nil
}

struct DiskInfo {
    var total: Double = 1
    var free: Double = 0
    var used: Double { max(0, total - free) }
    var fraction: Double { min(1, used / total) }
}

func readDisk() -> DiskInfo {
    let url = URL(fileURLWithPath: "/")
    guard let v = try? url.resourceValues(forKeys: [.volumeTotalCapacityKey, .volumeAvailableCapacityForImportantUsageKey]),
          let total = v.volumeTotalCapacity, let free = v.volumeAvailableCapacityForImportantUsage else { return DiskInfo() }
    return DiskInfo(total: Double(total), free: Double(free))
}

struct ProcInfo: Identifiable {
    let id: Int32
    let name: String
    let cpu: Double   // tek çekirdeğin yüzdesi (100'ü geçebilir)
    let mem: Double   // bayt
}

func readProcesses() -> [ProcInfo] {
    let p = Process()
    p.executableURL = URL(fileURLWithPath: "/bin/ps")
    p.arguments = ["-Aceo", "pid=,pcpu=,rss=,comm="]
    p.environment = ["LC_ALL": "C"]   // ondalık ayırıcı nokta olsun
    let pipe = Pipe()
    p.standardOutput = pipe
    p.standardError = FileHandle.nullDevice
    guard (try? p.run()) != nil else { return [] }
    let data = pipe.fileHandleForReading.readDataToEndOfFile()
    p.waitUntilExit()

    var out: [ProcInfo] = []
    for line in String(decoding: data, as: UTF8.self).split(separator: "\n") {
        let parts = line.split(separator: " ", maxSplits: 3, omittingEmptySubsequences: true)
        guard parts.count == 4, let pid = Int32(parts[0]),
              let cpu = Double(parts[1].replacingOccurrences(of: ",", with: ".")),
              let rssKB = Double(parts[2]) else { continue }
        out.append(ProcInfo(id: pid, name: String(parts[3]), cpu: cpu, mem: rssKB * 1024))
    }
    return out
}

// MARK: - Donanım bilgisi (bir kez okunur)

struct SpecItem: Identifiable {
    let id = UUID()
    let icon: String
    let label: String
    let value: String
}

/// Apple Silicon'da performans/verimlilik kümelerinin en yüksek saat hızı (GHz).
/// `pmgr` düğümündeki frekans–voltaj tablolarından okunur; tablo yoksa nil.
func readClusterMaxGHz() -> (p: Double?, e: Double?) {
    let entry = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceNameMatching("pmgr"))
    guard entry != 0 else { return (nil, nil) }
    defer { IOObjectRelease(entry) }

    func maxGHz(_ key: String) -> Double? {
        guard let data = IORegistryEntryCreateCFProperty(entry, key as CFString, kCFAllocatorDefault, 0)?
                .takeRetainedValue() as? Data, data.count >= 8 else { return nil }
        var best: UInt32 = 0
        data.withUnsafeBytes { raw in
            for off in stride(from: 0, through: data.count - 8, by: 8) {   // (frekans, voltaj) çiftleri
                best = max(best, raw.loadUnaligned(fromByteOffset: off, as: UInt32.self))
            }
        }
        guard best > 0 else { return nil }
        let hz = best < 100_000_000 ? Double(best) * 1000 : Double(best)   // bazı çiplerde kHz
        return hz / 1e9
    }
    return (maxGHz("voltage-states5-sram"), maxGHz("voltage-states1-sram"))
}

func readHardwareSpecs(chip: String, cores: Int, perf: Int, eff: Int,
                       ghz: (p: Double?, e: Double?)) -> (specs: [SpecItem], machine: String) {
    var sp: [String: Any] = [:]
    let proc = Process()
    proc.executableURL = URL(fileURLWithPath: "/usr/sbin/system_profiler")
    proc.arguments = ["SPHardwareDataType", "SPMemoryDataType", "SPDisplaysDataType",
                      "SPStorageDataType", "SPPowerDataType", "-json"]
    let pipe = Pipe()
    proc.standardOutput = pipe
    proc.standardError = FileHandle.nullDevice
    if (try? proc.run()) != nil {
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        proc.waitUntilExit()
        sp = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
    }

    func items(_ key: String) -> [[String: Any]] { sp[key] as? [[String: Any]] ?? [] }
    func str(_ d: [String: Any]?, _ k: String) -> String { d?[k] as? String ?? "" }
    func join(_ parts: [String], _ sep: String = "  ·  ") -> String {
        parts.filter { !$0.isEmpty }.joined(separator: sep)
    }
    func dims(_ text: String) -> String {   // "…2560x1600…" -> "2560 × 1600"
        guard let r = text.range(of: #"\d+\s*x\s*\d+"#, options: .regularExpression) else { return "" }
        return text[r].split(separator: "x").map { $0.trimmingCharacters(in: .whitespaces) }.joined(separator: " × ")
    }

    var specs: [SpecItem] = []

    let hw = items("SPHardwareDataType").first
    let machine = str(hw, "machine_name")
    let modelID = str(hw, "machine_model")
    specs.append(SpecItem(icon: "laptopcomputer", label: L("Model"),
                          value: machine.isEmpty ? sysctlString("hw.model")
                                                 : (modelID.isEmpty ? machine : "\(machine) (\(modelID))")))

    specs.append(SpecItem(icon: "cpu", label: L("Processor"), value: join([chip, L("%ld cores", cores)])))

    var clock: [String] = []
    if let g = ghz.p { clock.append("\(perf > 0 ? "\(perf)P × " : "")\(String(format: "%.2f", g)) GHz") }
    if let g = ghz.e { clock.append("\(eff > 0 ? "\(eff)E × " : "")\(String(format: "%.2f", g)) GHz") }
    if !clock.isEmpty {
        specs.append(SpecItem(icon: "speedometer", label: L("Max clock speed"), value: join(clock)))
    }

    let gpus = items("SPDisplaysDataType")
    if let gpu = gpus.first {
        let gcores = str(gpu, "sppci_cores")
        let metal = str(gpu, "spdisplays_mtlgpufamilysupport").replacingOccurrences(of: "spdisplays_metal", with: "Metal ")
        specs.append(SpecItem(icon: "cube.transparent", label: L("Graphics"),
                              value: join([str(gpu, "sppci_model"), gcores.isEmpty ? "" : L("%@ cores", gcores), metal])))
    }

    let mem = items("SPMemoryDataType").first
    let memSize = str(mem, "SPMemoryDataType").isEmpty ? str(hw, "physical_memory") : str(mem, "SPMemoryDataType")
    specs.append(SpecItem(icon: "memorychip", label: L("Memory"),
                          value: join([join([memSize, str(mem, "dimm_type")], " "), str(mem, "dimm_manufacturer")])))

    for gpu in gpus {
        for d in gpu["spdisplays_ndrvs"] as? [[String: Any]] ?? [] {
            let builtin = str(d, "spdisplays_connection_type") == "spdisplays_internal"
            let type = str(d, "spdisplays_display_type")
            let typeText = type.lowercased().contains("retina") ? (type.contains("LCD") ? "Retina LCD" : "Retina") : ""
            var inch = ""
            if let id = UInt32(str(d, "_spdisplays_displayID")) {
                let mm = CGDisplayScreenSize(id)
                if mm.width > 0 { inch = String(format: "%.1f″", (mm.width * mm.width + mm.height * mm.height).squareRoot() / 25.4) }
            }
            var native = dims(str(d, "spdisplays_pixelresolution"))
            if native.isEmpty { native = dims(str(d, "_spdisplays_pixels")) }
            specs.append(SpecItem(icon: "display", label: builtin ? L("Display") : str(d, "_name"),
                                  value: join([join([inch, typeText], " "), native])))

            let shown = str(d, "_spdisplays_resolution")   // "1440 x 900 @ 60.00Hz"
            if !shown.isEmpty {
                let hzText = shown.split(separator: "@").dropFirst().first
                    .flatMap { Double($0.replacingOccurrences(of: "Hz", with: "").trimmingCharacters(in: .whitespaces)) }
                    .map { "\(Int($0.rounded())) Hz" } ?? ""
                specs.append(SpecItem(icon: "rectangle.dashed", label: L("Effective resolution"),
                                      value: join([dims(shown), hzText])))
            }
        }
    }

    if let vol = items("SPStorageDataType").first(where: { str($0, "mount_point") == "/" }) {
        let drive = vol["physical_drive"] as? [String: Any]
        let size = (vol["size_in_bytes"] as? NSNumber).map { fmtBytes($0.doubleValue, decimal: true) } ?? ""
        specs.append(SpecItem(icon: "internaldrive", label: L("Storage"),
                              value: join([join([size, str(drive, "medium_type").uppercased()], " "), str(drive, "device_name")])))
    }

    if let health = items("SPPowerDataType").compactMap({ $0["sppower_battery_health_info"] as? [String: Any] }).first {
        let cap = str(health, "sppower_battery_health_maximum_capacity").filter(\.isNumber)
        let cycles = (health["sppower_battery_cycle_count"] as? NSNumber).map { L("%ld cycles", $0.intValue) } ?? ""
        specs.append(SpecItem(icon: "battery.100", label: L("Battery"), value: join([cap.isEmpty ? "" : L("Health %@%%", cap), cycles])))
    }

    return (specs, machine)
}

// MARK: - Model

/// Menü çubuğu etiketi: yalnızca metin değiştiğinde yayınlanır, böylece durum öğesi gereksiz yere yeniden çizilmez.
@MainActor
final class MenuBarState: ObservableObject {
    @Published var image: NSImage?
    var signature = ""
}

struct MenuBarItem: Identifiable {
    let id: String
    let icon: String
    let text: String
    /// Widest strings this item can show; the slot is sized to them so the strip never shifts.
    var widest: [String] = []
    /// The metric's own color ("Colorful" mode).
    var color: Color = .white
    /// 0…1 severity for "By load" mode; nil = no meaningful level.
    var level: Double? = nil
}

enum MenuBarColorMode: Int {
    case mono = 0, colorful, byLoad
}

/// Mid-tone colors that stay readable on both light and dark menu bars.
enum MenuBarPalette {
    static let cpu = Color(hex: 0x3B9EFF)
    static let mem = Color(hex: 0x2FBF71)
    static let gpu = Color(hex: 0xA970FF)
    static let disk = Color(hex: 0xFF9F0A)
    static let down = Color(hex: 0x1FB8CD)
    static let up = Color(hex: 0xFF5FA2)
    static let battery = Color(hex: 0x34C759)
    static let thermal = Color(hex: 0xFF6B4A)
    static let ok = Color(hex: 0x34C759)
    static let warn = Color(hex: 0xFF9F0A)
    static let danger = Color(hex: 0xFF453A)

    static func color(for item: MenuBarItem, mode: MenuBarColorMode) -> Color {
        switch mode {
        case .mono: return .black            // drawn as a template image; the system tints it
        case .colorful: return item.color
        case .byLoad:
            guard let level = item.level else { return item.color }
            return level > 0.85 ? danger : (level > 0.6 ? warn : ok)
        }
    }
}

/// Which metrics appear in the menu bar. Persisted in UserDefaults.
@MainActor
final class MenuBarSettings: ObservableObject {
    static let shared = MenuBarSettings()
    private static let defaults: [String: Any] = [
        "mb.cpu": true, "mb.mem": true, "mb.memAmount": false, "mb.gpu": false, "mb.disk": false,
        "mb.net": false, "mb.battery": false, "mb.thermal": false, "mb.fan": false, "mb.color": 0,
        "alert.on": false, "alert.cpu": true, "alert.cpuLimit": 90.0, "alert.temp": true, "alert.tempLimit": 90.0,
        "alert.mem": true, "alert.disk": true, "alert.diskLimit": 10.0,
        "update.auto": true,
    ]

    @Published var cpu: Bool { didSet { save("mb.cpu", cpu) } }
    @Published var mem: Bool { didSet { save("mb.mem", mem) } }
    /// true: used amount ("11.2 GB"), false: percent
    @Published var memAmount: Bool { didSet { save("mb.memAmount", memAmount) } }
    @Published var gpu: Bool { didSet { save("mb.gpu", gpu) } }
    @Published var disk: Bool { didSet { save("mb.disk", disk) } }
    @Published var net: Bool { didSet { save("mb.net", net) } }
    @Published var battery: Bool { didSet { save("mb.battery", battery) } }
    @Published var thermal: Bool { didSet { save("mb.thermal", thermal) } }
    @Published var colorMode: Int { didSet { save("mb.color", colorMode) } }
    var color: MenuBarColorMode { MenuBarColorMode(rawValue: colorMode) ?? .mono }
    @Published var fan: Bool { didSet { save("mb.fan", fan) } }

    // Alerts
    @Published var alertsEnabled: Bool {
        didSet {
            save("alert.on", alertsEnabled)
            if alertsEnabled { Alerts.shared.requestPermission() }
        }
    }
    @Published var alertCPU: Bool { didSet { save("alert.cpu", alertCPU) } }
    @Published var cpuLimit: Double { didSet { save("alert.cpuLimit", cpuLimit) } }      // percent
    @Published var alertTemp: Bool { didSet { save("alert.temp", alertTemp) } }
    @Published var tempLimit: Double { didSet { save("alert.tempLimit", tempLimit) } }   // °C
    @Published var alertMem: Bool { didSet { save("alert.mem", alertMem) } }
    @Published var alertDisk: Bool { didSet { save("alert.disk", alertDisk) } }
    @Published var diskLimit: Double { didSet { save("alert.diskLimit", diskLimit) } }   // free percent

    /// "" = follow the system language, otherwise a code from `appLanguages`.
    @Published var language: String {
        didSet {
            UserDefaults.standard.set(language, forKey: "app.language")
            setLanguage(language)
            Monitor.shared.reloadHardware()     // its labels are built once, so rebuild them in the new language
            Monitor.shared.menuBar.signature = ""
            Monitor.shared.updateMenuBar()
        }
    }

    /// Check GitHub at every launch and install a newer release by itself.
    @Published var autoUpdate: Bool { didSet { UserDefaults.standard.set(autoUpdate, forKey: "update.auto") } }

    // Open at login (the system keeps this state, not UserDefaults)
    @Published var launchAtLogin: Bool { didSet { applyLaunchAtLogin() } }
    @Published var loginError = ""
    private var revertingLogin = false

    private func applyLaunchAtLogin() {
        guard !revertingLogin else { return }
        do {
            if launchAtLogin { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            loginError = ""
        } catch {
            loginError = L("Could not change this. Move SystemPulse to the Applications folder and try again.")
            revertingLogin = true
            launchAtLogin = SMAppService.mainApp.status == .enabled
            revertingLogin = false
        }
    }

    private init() {
        let d = UserDefaults.standard
        d.register(defaults: Self.defaults)
        cpu = d.bool(forKey: "mb.cpu"); mem = d.bool(forKey: "mb.mem"); memAmount = d.bool(forKey: "mb.memAmount")
        gpu = d.bool(forKey: "mb.gpu"); disk = d.bool(forKey: "mb.disk"); net = d.bool(forKey: "mb.net")
        battery = d.bool(forKey: "mb.battery"); thermal = d.bool(forKey: "mb.thermal")
        colorMode = d.integer(forKey: "mb.color")
        fan = d.bool(forKey: "mb.fan")
        alertsEnabled = d.bool(forKey: "alert.on")
        alertCPU = d.bool(forKey: "alert.cpu"); cpuLimit = d.double(forKey: "alert.cpuLimit")
        alertTemp = d.bool(forKey: "alert.temp"); tempLimit = d.double(forKey: "alert.tempLimit")
        alertMem = d.bool(forKey: "alert.mem")
        alertDisk = d.bool(forKey: "alert.disk"); diskLimit = d.double(forKey: "alert.diskLimit")
        autoUpdate = d.bool(forKey: "update.auto")
        launchAtLogin = SMAppService.mainApp.status == .enabled
        language = d.string(forKey: "app.language") ?? ""
    }

    private func save(_ key: String, _ value: Any) {
        UserDefaults.standard.set(value, forKey: key)
        Monitor.shared.updateMenuBar()
    }
}

func batterySymbol(_ b: BatteryInfo) -> String {
    if b.charging { return "battery.100.bolt" }
    switch b.percent {
    case ..<13: return "battery.0"
    case ..<38: return "battery.25"
    case ..<63: return "battery.50"
    case ..<88: return "battery.75"
    default: return "battery.100"
    }
}

@MainActor
final class Monitor: ObservableObject {
    static let shared = Monitor()
    static let historyLen = 60
    let menuBar = MenuBarState()

    @Published var cpu: Double = 0
    @Published var cores: [Double] = []
    @Published var cpuHistory = [Double]()

    @Published var mem = MemInfo()
    @Published var memHistory = [Double]()

    @Published var gpu: Double?
    @Published var disk = DiskInfo()
    @Published var battery: BatteryInfo?

    @Published var netDown: Double = 0
    @Published var netUp: Double = 0
    @Published var netTotalRx: Double = 0
    @Published var netTotalTx: Double = 0
    @Published var downHistory = [Double]()
    @Published var upHistory = [Double]()

    @Published var uptime: TimeInterval = 0
    @Published var load: [Double] = [0, 0, 0]
    @Published var thermal: ProcessInfo.ThermalState = .nominal
    @Published var temps = Temps()
    @Published var fans: [Double] = []
    @Published var diskRead: Double = 0
    @Published var diskWrite: Double = 0
    @Published var readHistory = [Double]()
    @Published var writeHistory = [Double]()
    @Published var batteryDetail: BatteryDetail?
    @Published var conn = ConnInfo()
    @Published var runningApps: [RunningApp] = []
    @Published var topCPU: [ProcInfo] = []
    @Published var topMem: [ProcInfo] = []
    @Published var sortByMemory = false
    @Published var specs: [SpecItem] = []
    @Published var machineName = ""
    let clusterGHz = readClusterMaxGHz()

    let chip = sysctlString("machdep.cpu.brand_string")
    let model = sysctlString("hw.model")
    let coreCount = ProcessInfo.processInfo.processorCount
    let perfCores = sysctlInt("hw.perflevel0.logicalcpu")
    let effCores = sysctlInt("hw.perflevel1.logicalcpu")
    let osVersion: String = {
        let v = ProcessInfo.processInfo.operatingSystemVersion
        return "macOS \(v.majorVersion).\(v.minorVersion)" + (v.patchVersion > 0 ? ".\(v.patchVersion)" : "")
    }()

    private let cpuReader = CPUReader()
    private let netReader = NetReader()
    private let tempReader = TempReader()
    private let diskIOReader = DiskIOReader()
    private let smc = SMC()
    private lazy var hasFans = (smc?.number("FNum") ?? 0) > 0
    private var slowBusy = false
    private var timer: Timer?
    private var tickCount = 0
    private var psBusy = false

    init() {
        tick()
        loadHardware()
        let t = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    func reloadHardware() { loadHardware() }

    private func loadHardware() {
        let chip = chip, cores = coreCount, perf = perfCores, eff = effCores, ghz = clusterGHz
        DispatchQueue.global(qos: .utility).async { [weak self] in
            let result = readHardwareSpecs(chip: chip, cores: cores, perf: perf, eff: eff, ghz: ghz)
            DispatchQueue.main.async {
                self?.specs = result.specs
                self?.machineName = result.machine
            }
        }
    }

    private func push(_ history: inout [Double], _ value: Double) {
        history.append(value)
        if history.count > Self.historyLen { history.removeFirst(history.count - Self.historyLen) }
    }

    private func tick() {
        let c = cpuReader.sample()
        cores = c
        cpu = c.isEmpty ? 0 : c.reduce(0, +) / Double(c.count)
        push(&cpuHistory, cpu * 100)

        mem = readMemory()
        push(&memHistory, mem.fraction * 100)

        gpu = readGPU()

        let n = netReader.sample()
        netDown = n.down; netUp = n.up
        netTotalRx = n.totalRx; netTotalTx = n.totalTx
        push(&downHistory, n.down)
        push(&upHistory, n.up)

        uptime = ProcessInfo.processInfo.systemUptime
        var avg = [Double](repeating: 0, count: 3)
        if getloadavg(&avg, 3) == 3 { load = avg }
        thermal = ProcessInfo.processInfo.thermalState

        if tickCount % 10 == 0 { disk = readDisk() }
        if tickCount % 5 == 0 { battery = readBattery() }
        let io = diskIOReader.sample()
        diskRead = io.read; diskWrite = io.write
        push(&readHistory, io.read)
        push(&writeHistory, io.write)

        if tickCount % 2 == 0 {
            refreshProcesses()
            runningApps = readRunningApps()
            temps = tempReader.read()
            if hasFans { fans = smc?.fanSpeeds() ?? [] }
        }
        if tickCount % 5 == 0 { refreshSlowReadings() }
        Alerts.shared.check(self)
        updateMenuBar()
        tickCount += 1
    }

    /// Metrics the user chose to show in the menu bar, each with its own symbol.
    var menuBarItems: [MenuBarItem] {
        let s = MenuBarSettings.shared
        typealias C = MenuBarPalette
        var items: [MenuBarItem] = []
        if s.cpu {
            items.append(MenuBarItem(id: "cpu", icon: "cpu", text: fmtPct(cpu), widest: ["100%"], color: C.cpu, level: cpu))
        }
        if s.mem {
            items.append(MenuBarItem(id: "mem", icon: "memorychip",
                                     text: s.memAmount ? fmtBytes(mem.used) : fmtPct(mem.fraction),
                                     widest: s.memAmount ? ["88.8 GB", "888 MB"] : ["100%"],
                                     color: C.mem, level: mem.fraction))
        }
        if s.gpu, let g = gpu {
            items.append(MenuBarItem(id: "gpu", icon: "cube.transparent", text: fmtPct(g), widest: ["100%"], color: C.gpu, level: g))
        }
        if s.disk {
            items.append(MenuBarItem(id: "disk", icon: "internaldrive", text: fmtBytes(disk.free, decimal: true),
                                     widest: ["88.8 GB", "888 MB"], color: C.disk, level: disk.fraction))
        }
        if s.net {
            items.append(MenuBarItem(id: "down", icon: "arrow.down", text: fmtRateCompact(netDown), widest: ["888 MB/s"], color: C.down))
            items.append(MenuBarItem(id: "up", icon: "arrow.up", text: fmtRateCompact(netUp), widest: ["888 MB/s"], color: C.up))
        }
        if s.battery, let b = battery {
            let severity = b.onAC ? 0 : (b.percent <= 20 ? 0.9 : (b.percent <= 40 ? 0.7 : 0))
            items.append(MenuBarItem(id: "bat", icon: batterySymbol(b), text: "\(b.percent)%", widest: ["100%"],
                                     color: C.battery, level: severity))
        }
        if s.thermal {
            var severity: Double = thermal == .nominal ? 0 : (thermal == .fair ? 0.7 : 0.9)
            if let t = temps.cpu { severity = max(severity, t >= 90 ? 0.9 : (t >= 75 ? 0.7 : 0)) }
            items.append(MenuBarItem(id: "temp", icon: "thermometer.medium", text: thermalLabel,
                                     widest: temps.cpu != nil ? [fmtTemp(100)] : [L("Normal"), L("Warm"), L("Hot"), L("Critical")],
                                     color: C.thermal, level: severity))
        }
        if s.fan, let rpm = fans.max() {
            items.append(MenuBarItem(id: "fan", icon: "fan", text: "\(Int(rpm)) rpm", widest: ["8888 rpm"], color: C.down))
        }
        if items.isEmpty { items.append(MenuBarItem(id: "app", icon: "waveform.path.ecg", text: "")) }
        if Updater.shared.availableVersion != nil {
            items.append(MenuBarItem(id: "update", icon: "arrow.down.circle.fill", text: "", color: Palette.mem[0], level: 0.0))
        }
        return items
    }

    /// Renders the strip into one template image (the menu bar only reliably shows a single image),
    /// and only when what it displays has changed.
    func updateMenuBar() {
        let items = menuBarItems
        let mode = MenuBarSettings.shared.color
        let signature = "\(mode.rawValue)|" + items.map {
            $0.icon + $0.text + (mode == .byLoad ? "\(MenuBarPalette.color(for: $0, mode: mode))" : "")
        }.joined(separator: "|")
        guard signature != menuBar.signature else { return }
        let renderer = ImageRenderer(content: MenuBarStrip(items: items, mode: mode))
        renderer.scale = NSScreen.main?.backingScaleFactor ?? 2
        guard let image = renderer.nsImage else { return }
        image.isTemplate = mode == .mono
        menuBar.signature = signature
        menuBar.image = image
    }

    /// Battery details and connection info: a little slower to read, so off the main thread.
    private func refreshSlowReadings() {
        guard !slowBusy else { return }
        slowBusy = true
        DispatchQueue.global(qos: .utility).async { [weak self] in
            let detail = readBatteryDetail()
            var conn = readConnection()
            if demoMode, !conn.ip.isEmpty { conn.ip = "192.168.1.20" }
            DispatchQueue.main.async {
                guard let self else { return }
                self.batteryDetail = detail
                self.conn = conn
                self.slowBusy = false
            }
        }
    }

    /// Asks first, then closes the process (politely, or by force).
    func endProcess(_ p: ProcInfo, force: Bool) {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = force ? L("Force quit “%@”?", p.name) : L("Quit “%@”?", p.name)
        alert.informativeText = force ? L("Unsaved changes in this app will be lost.") : L("The app will be asked to close.")
        alert.addButton(withTitle: force ? L("Force Quit") : L("Quit"))
        alert.addButton(withTitle: L("Cancel"))
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        close(p, force: force)
    }

    /// The row's close button: one dialog offering Quit, Force Quit or Cancel.
    func askToClose(_ p: ProcInfo) {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = L("Close “%@”?", p.name)
        alert.informativeText = L("Quit asks the app to close. Force Quit closes it at once, and unsaved changes will be lost.")
        alert.addButton(withTitle: L("Quit"))
        alert.addButton(withTitle: L("Force Quit"))
        alert.addButton(withTitle: L("Cancel"))
        switch alert.runModal() {
        case .alertFirstButtonReturn: close(p, force: false)
        case .alertSecondButtonReturn: close(p, force: true)
        default: break
        }
    }

    private func close(_ p: ProcInfo, force: Bool) {
        var ok = false
        if !force, let app = NSRunningApplication(processIdentifier: p.id) { ok = app.terminate() }
        if !ok { ok = kill(p.id, force ? SIGKILL : SIGTERM) == 0 }
        if !ok {
            let failed = NSAlert()
            failed.messageText = L("Could not close “%@”", p.name)
            failed.informativeText = L("SystemPulse is not allowed to close system processes or apps of other users.")
            failed.runModal()
        }
        refreshProcesses()
        // Apps take a moment to exit; update the list again once they have.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in self?.runningApps = readRunningApps() }
    }

    private func refreshProcesses() {
        guard !psBusy else { return }
        psBusy = true
        DispatchQueue.global(qos: .utility).async { [weak self] in
            var all = readProcesses()
            if demoMode {   // screenshots for the README: generic app names instead of the real ones
                let names = ["Safari", "Xcode", "Final Cut Pro", "Music", "Mail", "Photos", "Finder", "Notes",
                             "Messages", "Maps", "Preview", "Terminal", "Calendar", "Keynote", "Pages", "Numbers"]
                all = all.sorted { $0.cpu + $0.mem / 1e8 > $1.cpu + $1.mem / 1e8 }.prefix(names.count).enumerated()
                    .map { ProcInfo(id: $1.id, name: names[$0], cpu: $1.cpu, mem: $1.mem) }
            }
            let byCPU = Array(all.sorted { $0.cpu > $1.cpu }.prefix(8))
            let byMem = Array(all.sorted { $0.mem > $1.mem }.prefix(8))
            DispatchQueue.main.async {
                guard let self else { return }
                self.topCPU = byCPU
                self.topMem = byMem
                self.psBusy = false
            }
        }
    }

    var thermalText: String {
        switch thermal {
        case .nominal: return L("Normal")
        case .fair: return L("Warm")
        case .serious: return L("Hot")
        case .critical: return L("Critical")
        @unknown default: return "—"
        }
    }

    /// CPU temperature in degrees when the Mac exposes it, otherwise the thermal state word.
    var thermalLabel: String { temps.cpu.map(fmtTemp) ?? thermalText }

    var pressureText: String {
        switch mem.pressure {
        case 4: return L("Critical")
        case 2: return L("High")
        default: return L("Normal")
        }
    }
}

// MARK: - Tema

extension Color {
    init(hex: UInt32, alpha: Double = 1) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: alpha)
    }
}

enum Palette {
    static let bgTop = Color(hex: 0x0A0C12)
    static let bgBottom = Color(hex: 0x11141D)
    static let cpu = [Color(hex: 0x4FACFE), Color(hex: 0x00F2FE)]
    static let mem = [Color(hex: 0x43E97B), Color(hex: 0x38F9D7)]
    static let gpu = [Color(hex: 0xB06AFF), Color(hex: 0xFF6AD5)]
    static let disk = [Color(hex: 0xFFB347), Color(hex: 0xFF7A59)]
    static let down = Color(hex: 0x38F9D7)
    static let up = Color(hex: 0xFF6AD5)
    static let warn = Color(hex: 0xFFB347)
    static let danger = Color(hex: 0xFF5C7A)
    static let textDim = Color.white.opacity(0.5)
    static let textFaint = Color.white.opacity(0.32)

    /// Yük seviyesine göre renk (çekirdek çubukları için).
    static func heat(_ v: Double) -> [Color] {
        if v > 0.85 { return [Color(hex: 0xFF5C7A), Color(hex: 0xFF8A5C)] }
        if v > 0.6 { return disk }
        return cpu
    }
}

struct Card: ViewModifier {
    var padding: CGFloat = 16
    func body(content: Content) -> some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(LinearGradient(colors: [Color.white.opacity(0.065), Color.white.opacity(0.03)],
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.08), lineWidth: 1)
            )
    }
}

extension View {
    func card(padding: CGFloat = 16) -> some View { modifier(Card(padding: padding)) }
}

// MARK: - Bileşenler

struct RingGauge: View {
    let value: Double
    let colors: [Color]
    var lineWidth: CGFloat = 8

    var body: some View {
        ZStack {
            Circle().stroke(Color.white.opacity(0.07), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: max(0.002, min(1, value)))
                .stroke(LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing),
                        style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .shadow(color: colors[0].opacity(0.55), radius: 7)
        }
    }
}

struct SectionTitle: View {
    let icon: String
    let title: String
    let colors: [Color]
    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: icon)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(LinearGradient(colors: colors, startPoint: .leading, endPoint: .trailing))
            Text(upper(title))
                .font(.system(size: 11, weight: .semibold))
                .tracking(1.2)
                .foregroundStyle(Palette.textDim)
        }
    }
}

struct StatCard: View {
    let title: String
    let icon: String
    let value: Double
    let big: String
    let detail: String
    let colors: [Color]

    var body: some View {
        HStack(spacing: 14) {
            ZStack {
                RingGauge(value: value, colors: colors)
                Image(systemName: icon)
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom))
            }
            .frame(width: 60, height: 60)

            VStack(alignment: .leading, spacing: 2) {
                Text(upper(title))
                    .font(.system(size: 10.5, weight: .semibold))
                    .tracking(1.2)
                    .foregroundStyle(Palette.textDim)
                Text(big)
                    .font(.system(size: 27, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.white)
                Text(detail)
                    .font(.system(size: 11))
                    .monospacedDigit()
                    .foregroundStyle(Palette.textDim)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            Spacer(minLength: 0)
        }
        .card()
    }
}

struct PercentChart: View {
    let data: [Double]
    let colors: [Color]

    var body: some View {
        let off = Monitor.historyLen - data.count
        Chart {
            ForEach(Array(data.enumerated()), id: \.offset) { i, v in
                AreaMark(x: .value("t", i + off), y: .value("v", v))
                    .interpolationMethod(.monotone)
                    .foregroundStyle(LinearGradient(colors: [colors[0].opacity(0.38), colors[0].opacity(0.0)],
                                                    startPoint: .top, endPoint: .bottom))
                LineMark(x: .value("t", i + off), y: .value("v", v))
                    .interpolationMethod(.monotone)
                    .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                    .foregroundStyle(LinearGradient(colors: colors, startPoint: .leading, endPoint: .trailing))
            }
        }
        .chartXAxis(.hidden)
        .chartXScale(domain: 0...(Monitor.historyLen - 1))
        .chartYScale(domain: 0...100)
        .chartYAxis {
            AxisMarks(position: .trailing, values: [0, 50, 100]) { value in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 1, dash: [2, 4]))
                    .foregroundStyle(Color.white.opacity(0.09))
                AxisValueLabel {
                    Text("\(value.as(Int.self) ?? 0)%")
                        .font(.system(size: 9))
                        .foregroundStyle(Palette.textFaint)
                }
            }
        }
        .shadow(color: colors[0].opacity(0.35), radius: 8, y: 2)
    }
}

/// Shown at the top right of the window while a newer version is waiting.
struct UpdateButton: View {
    @ObservedObject private var updater = Updater.shared
    var body: some View {
        if let version = updater.availableVersion {
            Button { updater.installNow() } label: {
                HStack(spacing: 6) {
                    if updater.busy {
                        ProgressView().controlSize(.mini)
                        Text(L("Updating…"))
                    } else {
                        Image(systemName: "arrow.down.circle.fill")
                        Text(L("Update to %@", version))
                    }
                }
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(Color.black.opacity(0.85))
                .padding(.horizontal, 11)
                .padding(.vertical, 6)
                .background(Capsule().fill(LinearGradient(colors: Palette.mem, startPoint: .leading, endPoint: .trailing)))
            }
            .buttonStyle(.plain)
            .disabled(updater.busy)
            .help(L("Version %@ is available.", version))
        }
    }
}

/// Same update offer at the top of the menu bar panel.
struct MenuPanelUpdateRow: View {
    @ObservedObject private var updater = Updater.shared
    var body: some View {
        if updater.availableVersion != nil {
            UpdateButton().frame(maxWidth: .infinity)
            Divider().overlay(Color.white.opacity(0.08))
        }
    }
}

struct Pill: View {
    let icon: String
    let text: String
    var tint: Color = .white.opacity(0.75)
    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: icon).font(.system(size: 11, weight: .medium))
            Text(text).font(.system(size: 11.5, weight: .medium)).monospacedDigit()
        }
        .foregroundStyle(tint)
        .padding(.horizontal, 11)
        .padding(.vertical, 6)
        .background(Capsule().fill(Color.white.opacity(0.06)))
        .overlay(Capsule().strokeBorder(Color.white.opacity(0.08), lineWidth: 1))
    }
}

struct LegendRow: View {
    let color: Color
    let label: String
    let value: String
    var body: some View {
        HStack(spacing: 7) {
            RoundedRectangle(cornerRadius: 2).fill(color).frame(width: 8, height: 8)
            Text(label).font(.system(size: 11.5)).foregroundStyle(Palette.textDim)
            Spacer(minLength: 4)
            Text(value).font(.system(size: 11.5, weight: .medium)).monospacedDigit().foregroundStyle(.white.opacity(0.9))
        }
    }
}

// MARK: - Kartlar

struct HeaderView: View {
    @EnvironmentObject var m: Monitor
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text(appName)
                    .font(.system(size: 22, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                Text([m.machineName, m.chip, m.osVersion].filter { !$0.isEmpty }.joined(separator: "  ·  "))
                    .font(.system(size: 12))
                    .foregroundStyle(Palette.textDim)
            }
            Spacer()
            Pill(icon: "clock", text: fmtUptime(m.uptime))
            if let rpm = m.fans.max() { Pill(icon: "fan", text: "\(Int(rpm)) rpm") }
            Pill(icon: "thermometer.medium", text: m.thermalLabel,
                 tint: m.thermal == .nominal ? .white.opacity(0.75) : (m.thermal == .fair ? Palette.warn : Palette.danger))
            if let b = m.battery {
                Pill(icon: !b.charging && b.onAC ? "powerplug" : batterySymbol(b),
                     text: "\(b.percent)%",
                     tint: b.percent <= 20 && !b.onAC ? Palette.danger : .white.opacity(0.75))
            }
            UpdateButton()
            Button {
                openWindow(id: "settings")
            } label: {
                Image(systemName: "gearshape").font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.white.opacity(0.75))
                    .frame(width: 28, height: 28)
                    .background(Circle().fill(Color.white.opacity(0.06)))
                    .overlay(Circle().strokeBorder(Color.white.opacity(0.08), lineWidth: 1))
            }
            .buttonStyle(.plain)
            .help(L("Settings"))
        }
    }
}

struct CPUCard: View {
    @EnvironmentObject var m: Monitor

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                SectionTitle(icon: "cpu", title: L("Processor"), colors: Palette.cpu)
                Spacer()
                Text(L("Load  %@", m.load.map { String(format: "%.2f", $0) }.joined(separator: "  ")))
                    .font(.system(size: 11)).monospacedDigit()
                    .foregroundStyle(Palette.textFaint)
            }
            PercentChart(data: m.cpuHistory, colors: Palette.cpu)
                .frame(height: 120)

            VStack(alignment: .leading, spacing: 6) {
                Text(coreLabel)
                    .font(.system(size: 10.5))
                    .foregroundStyle(Palette.textFaint)
                HStack(alignment: .bottom, spacing: 5) {
                    ForEach(Array(m.cores.enumerated()), id: \.offset) { _, v in
                        GeometryReader { geo in
                            ZStack(alignment: .bottom) {
                                RoundedRectangle(cornerRadius: 3, style: .continuous)
                                    .fill(Color.white.opacity(0.06))
                                RoundedRectangle(cornerRadius: 3, style: .continuous)
                                    .fill(LinearGradient(colors: Palette.heat(v), startPoint: .bottom, endPoint: .top))
                                    .frame(height: max(3, geo.size.height * v))
                            }
                        }
                    }
                }
                .frame(height: 46)
            }
        }
        .card()
    }

    private var coreLabel: String {
        if m.perfCores > 0 && m.effCores > 0 {
            let p = m.clusterGHz.p.map { String(format: " (%.2f GHz)", $0) } ?? ""
            let e = m.clusterGHz.e.map { String(format: " (%.2f GHz)", $0) } ?? ""
            return L("%ld cores  ·  %ld performance%@ + %ld efficiency%@", m.coreCount, m.perfCores, p, m.effCores, e)
        }
        return L("%ld cores", m.coreCount)
    }
}

struct MemoryCard: View {
    @EnvironmentObject var m: Monitor

    private static let appColor = Color(hex: 0x43E97B)
    private static let wiredColor = Color(hex: 0x4FACFE)
    private static let compColor = Color(hex: 0xFFB347)
    private static let cacheColor = Color.white.opacity(0.28)

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                SectionTitle(icon: "memorychip", title: L("Memory"), colors: Palette.mem)
                Spacer()
                Text(L("Pressure: %@", m.pressureText))
                    .font(.system(size: 11))
                    .foregroundStyle(m.mem.pressure >= 4 ? Palette.danger : (m.mem.pressure >= 2 ? Palette.warn : Palette.textFaint))
            }
            PercentChart(data: m.memHistory, colors: Palette.mem)
                .frame(height: 120)

            GeometryReader { geo in
                let w = geo.size.width
                HStack(spacing: 2) {
                    segment(Self.appColor, m.mem.app, w)
                    segment(Self.wiredColor, m.mem.wired, w)
                    segment(Self.compColor, m.mem.compressed, w)
                    segment(Self.cacheColor, m.mem.cached, w)
                    Spacer(minLength: 0)
                }
                .background(Color.white.opacity(0.06))
                .clipShape(Capsule())
            }
            .frame(height: 8)

            HStack(alignment: .top, spacing: 22) {
                VStack(spacing: 5) {
                    LegendRow(color: Self.appColor, label: L("App"), value: fmtBytes(m.mem.app))
                    LegendRow(color: Self.wiredColor, label: L("Wired"), value: fmtBytes(m.mem.wired))
                }
                VStack(spacing: 5) {
                    LegendRow(color: Self.compColor, label: L("Compressed"), value: fmtBytes(m.mem.compressed))
                    LegendRow(color: Self.cacheColor, label: L("Cached"), value: fmtBytes(m.mem.cached))
                }
            }
        }
        .card()
    }

    private func segment(_ color: Color, _ bytes: Double, _ width: CGFloat) -> some View {
        Rectangle().fill(color)
            .frame(width: max(0, width * bytes / m.mem.total - 2))
    }
}

struct NetworkCard: View {
    @EnvironmentObject var m: Monitor

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle(icon: "network", title: L("Network"), colors: [Palette.down, Palette.up])

            HStack(spacing: 26) {
                rate(icon: "arrow.down", label: L("Download"), value: m.netDown, color: Palette.down)
                rate(icon: "arrow.up", label: L("Upload"), value: m.netUp, color: Palette.up)
                Spacer(minLength: 0)
            }

            let off = Monitor.historyLen - m.downHistory.count
            Chart {
                ForEach(Array(m.downHistory.enumerated()), id: \.offset) { i, v in
                    AreaMark(x: .value("t", i + off), y: .value("v", v))
                        .interpolationMethod(.monotone)
                        .foregroundStyle(LinearGradient(colors: [Palette.down.opacity(0.3), Palette.down.opacity(0)],
                                                        startPoint: .top, endPoint: .bottom))
                    LineMark(x: .value("t", i + off), y: .value("v", v), series: .value("s", "down"))
                        .interpolationMethod(.monotone)
                        .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round))
                        .foregroundStyle(Palette.down)
                }
                ForEach(Array(m.upHistory.enumerated()), id: \.offset) { i, v in
                    LineMark(x: .value("t", i + off), y: .value("v", v), series: .value("s", "up"))
                        .interpolationMethod(.monotone)
                        .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round))
                        .foregroundStyle(Palette.up)
                }
            }
            .chartXAxis(.hidden)
            .chartXScale(domain: 0...(Monitor.historyLen - 1))
            .chartYScale(domain: 0...max(32 * 1024, (m.downHistory + m.upHistory).max() ?? 0) * 1.15)
            .chartYAxis {
                AxisMarks(position: .trailing, values: .automatic(desiredCount: 3)) { value in
                    AxisGridLine(stroke: StrokeStyle(lineWidth: 1, dash: [2, 4]))
                        .foregroundStyle(Color.white.opacity(0.09))
                    AxisValueLabel {
                        Text(fmtRate(value.as(Double.self) ?? 0))
                            .font(.system(size: 9))
                            .foregroundStyle(Palette.textFaint)
                    }
                }
            }
            .frame(minHeight: 130)

            Text(L("Since boot  ↓ %@   ↑ %@", fmtBytes(m.netTotalRx), fmtBytes(m.netTotalTx)))
                .font(.system(size: 11)).monospacedDigit()
                .foregroundStyle(Palette.textFaint)
        }
        .card()
    }

    private func rate(icon: String, label: String, value: Double, color: Color) -> some View {
        HStack(spacing: 9) {
            Image(systemName: icon)
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(color)
                .frame(width: 24, height: 24)
                .background(Circle().fill(color.opacity(0.15)))
            VStack(alignment: .leading, spacing: 0) {
                Text(label).font(.system(size: 10.5)).foregroundStyle(Palette.textDim)
                Text(fmtRate(value))
                    .font(.system(size: 17, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.white)
            }
        }
    }
}

struct ProcessCard: View {
    @EnvironmentObject var m: Monitor

    var body: some View {
        let byMemory = m.sortByMemory
        let list = byMemory ? m.topMem : m.topCPU
        let maxCPU = max(100, list.map(\.cpu).max() ?? 100)
        let maxMem = max(1, list.map(\.mem).max() ?? 1)

        VStack(alignment: .leading, spacing: 10) {
            HStack {
                SectionTitle(icon: "list.bullet.rectangle", title: L("Top processes"), colors: Palette.gpu)
                Spacer()
                Picker("", selection: $m.sortByMemory) {
                    Text(L("CPU")).tag(false)
                    Text(L("Memory")).tag(true)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 130)
            }

            VStack(spacing: 3) {
                ForEach(list) { p in
                    let frac = byMemory ? p.mem / maxMem : p.cpu / maxCPU
                    HStack(spacing: 8) {
                        Text(p.name)
                            .font(.system(size: 12))
                            .foregroundStyle(.white.opacity(0.9))
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Spacer(minLength: 6)
                        Text(String(format: "%.1f%%", p.cpu))
                            .font(.system(size: 11.5, weight: byMemory ? .regular : .semibold)).monospacedDigit()
                            .foregroundStyle(byMemory ? Palette.textDim : Color.white)
                            .frame(width: 58, alignment: .trailing)
                        Text(fmtBytes(p.mem))
                            .font(.system(size: 11.5, weight: byMemory ? .semibold : .regular)).monospacedDigit()
                            .foregroundStyle(byMemory ? Color.white : Palette.textDim)
                            .frame(width: 66, alignment: .trailing)
                        Button { m.askToClose(p) } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 13))
                                .foregroundStyle(.white.opacity(0.38))
                        }
                        .buttonStyle(.plain)
                        .help(L("Close “%@”?", p.name))
                    }
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .contentShape(Rectangle())
                    .contextMenu {
                        Button(L("Quit “%@”", p.name)) { m.endProcess(p, force: false) }
                        Button(L("Force Quit “%@”", p.name)) { m.endProcess(p, force: true) }
                    }
                    .background(alignment: .leading) {
                        GeometryReader { geo in
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(LinearGradient(colors: [(byMemory ? Palette.mem[0] : Palette.cpu[0]).opacity(0.22), .clear],
                                                     startPoint: .leading, endPoint: .trailing))
                                .frame(width: max(4, geo.size.width * min(1, frac)))
                        }
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .card()
    }
}

struct HardwareCard: View {
    @EnvironmentObject var m: Monitor
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 18, alignment: .topLeading), count: 3)

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionTitle(icon: "info.circle", title: L("Hardware"), colors: Palette.disk)
            if m.specs.isEmpty {
                Text(L("Reading hardware info…"))
                    .font(.system(size: 12))
                    .foregroundStyle(Palette.textFaint)
            } else {
                LazyVGrid(columns: columns, alignment: .leading, spacing: 14) {
                    ForEach(m.specs) { spec in
                        HStack(alignment: .top, spacing: 10) {
                            Image(systemName: spec.icon)
                                .font(.system(size: 13, weight: .medium))
                                .foregroundStyle(LinearGradient(colors: Palette.cpu, startPoint: .top, endPoint: .bottom))
                                .frame(width: 30, height: 30)
                                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.white.opacity(0.06)))
                            VStack(alignment: .leading, spacing: 2) {
                                Text(spec.label)
                                    .font(.system(size: 10.5))
                                    .foregroundStyle(Palette.textDim)
                                Text(spec.value)
                                    .font(.system(size: 12.5, weight: .medium))
                                    .foregroundStyle(.white.opacity(0.92))
                                    .fixedSize(horizontal: false, vertical: true)
                                    .textSelection(.enabled)
                            }
                            Spacer(minLength: 0)
                        }
                    }
                }
            }
        }
        .card()
    }
}

// MARK: - Ana pencere

struct ContentView: View {
    @EnvironmentObject var m: Monitor

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                HeaderView().padding(.bottom, 4)

                HStack(spacing: 14) {
                    StatCard(title: L("Processor"), icon: "cpu", value: m.cpu, big: fmtPct(m.cpu),
                             detail: L("%ld cores", m.coreCount) + (m.temps.cpu.map { "  ·  " + fmtTemp($0) }
                                 ?? m.clusterGHz.p.map { String(format: "  ·  %.2f GHz", $0) } ?? ""),
                             colors: Palette.cpu)
                    StatCard(title: L("Memory"), icon: "memorychip", value: m.mem.fraction, big: fmtPct(m.mem.fraction),
                             detail: "\(fmtBytes(m.mem.used)) / \(fmtBytes(m.mem.total))", colors: Palette.mem)
                    StatCard(title: "GPU", icon: "display", value: m.gpu ?? 0, big: m.gpu.map(fmtPct) ?? "—",
                             detail: (m.gpu == nil ? L("No data") : L("Graphics")) + (m.temps.gpu.map { "  ·  " + fmtTemp($0) } ?? ""),
                             colors: Palette.gpu)
                    StatCard(title: "Disk", icon: "internaldrive", value: m.disk.fraction, big: fmtPct(m.disk.fraction),
                             detail: L("%@ free", fmtBytes(m.disk.free, decimal: true)) + (m.temps.ssd.map { "  ·  " + fmtTemp($0) } ?? ""),
                             colors: Palette.disk)
                }
                .fixedSize(horizontal: false, vertical: true)

                RunningAppsCard().fixedSize(horizontal: false, vertical: true)

                HStack(alignment: .top, spacing: 14) {
                    CPUCard()
                    MemoryCard()
                }
                .fixedSize(horizontal: false, vertical: true)

                HStack(alignment: .top, spacing: 14) {
                    NetworkCard()
                    ProcessCard()
                }
                .fixedSize(horizontal: false, vertical: true)

                HStack(alignment: .top, spacing: 14) {
                    if m.battery != nil { BatteryCard() }
                    DiskIOCard()
                    ConnectionCard()
                }
                .fixedSize(horizontal: false, vertical: true)

                HStack(alignment: .top, spacing: 14) {
                    CleanupCard()
                    StartupCard()
                }
                .fixedSize(horizontal: false, vertical: true)

                HardwareCard()
            }
            .padding(.horizontal, 22)
            .padding(.bottom, 14)
            .padding(.top, 6)
        }
        // Pinned under the scrolling content so the credit is always visible.
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 0) {
                Divider().overlay(Color.white.opacity(0.08))
                CreditLink().padding(.vertical, 8)
            }
            .frame(maxWidth: .infinity)
            .background(Palette.bgBottom)
        }
        .background {
            ZStack {
                LinearGradient(colors: [Palette.bgTop, Palette.bgBottom], startPoint: .top, endPoint: .bottom)
                RadialGradient(colors: [Palette.cpu[0].opacity(0.17), .clear],
                               center: UnitPoint(x: 0.08, y: 0.0), startRadius: 0, endRadius: 620)
                RadialGradient(colors: [Palette.gpu[0].opacity(0.14), .clear],
                               center: UnitPoint(x: 0.95, y: 1.0), startRadius: 0, endRadius: 580)
            }
            .ignoresSafeArea()
        }
        .frame(minWidth: 900, minHeight: 640)
    }
}

// MARK: - Menü çubuğu paneli

struct MiniRow: View {
    let label: String
    let value: Double
    let text: String
    let colors: [Color]

    var body: some View {
        VStack(spacing: 5) {
            HStack {
                Text(label).font(.system(size: 12)).foregroundStyle(Palette.textDim)
                Spacer()
                Text(text).font(.system(size: 12, weight: .semibold)).monospacedDigit().foregroundStyle(.white)
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.08))
                    Capsule()
                        .fill(LinearGradient(colors: colors, startPoint: .leading, endPoint: .trailing))
                        .frame(width: max(5, geo.size.width * min(1, value)))
                        .shadow(color: colors[0].opacity(0.5), radius: 4)
                }
            }
            .frame(height: 5)
        }
    }
}

/// The strip of "symbol + value" pairs drawn into the menu bar image.
struct MenuBarStrip: View {
    let items: [MenuBarItem]
    var mode: MenuBarColorMode = .mono
    var body: some View {
        HStack(spacing: 9) {
            ForEach(items) { item in
                HStack(spacing: 3) {
                    // Fixed-width symbol slot (battery symbols differ in width).
                    Image(systemName: item.icon).font(.system(size: 12.5, weight: .medium))
                        .frame(width: item.icon.hasPrefix("battery") ? 24 : (item.icon.hasPrefix("arrow") ? 11 : 17))
                    if !item.text.isEmpty {
                        // Reserve room for the widest value so changing numbers never move their neighbours.
                        ZStack(alignment: .leading) {
                            ForEach(item.widest, id: \.self) { Text($0).hidden() }
                            Text(item.text)
                        }
                        .font(.system(size: 12.5, weight: .medium)).monospacedDigit()
                    }
                }
                .foregroundStyle(MenuBarPalette.color(for: item, mode: mode))
            }
        }
        .frame(height: 18)
        .fixedSize()
    }
}

struct MenuBarLabel: View {
    @ObservedObject var state: MenuBarState
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Group {
            if let image = state.image {
                Image(nsImage: image)
            } else {
                Image(systemName: "waveform.path.ecg")
            }
        }
        // macOS sometimes launches the app with only the menu bar item (e.g. when the window was
        // closed last time). The label always exists, so it makes sure the window shows at launch.
        .task {
            try? await Task.sleep(nanoseconds: 600_000_000)
            if !NSApp.windows.contains(where: { $0.title == appName }) {
                openWindow(id: "main")
                NSApp.activate(ignoringOtherApps: true)
            }
            if ProcessInfo.processInfo.environment["SNAPSHOT"] != nil { openWindow(id: "settings") }   // debug capture
            if ProcessInfo.processInfo.environment["SNAPSHOT_TOOLS"] != nil {
                Cleaner.shared.scan(); openWindow(id: "cleanup")
                StartupManager.shared.refresh(); openWindow(id: "startup")
            }
        }
    }
}

struct MenuPanel: View {
    @EnvironmentObject var m: Monitor
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            MenuPanelUpdateRow()
            MiniRow(label: L("Processor"), value: m.cpu, text: fmtPct(m.cpu), colors: Palette.cpu)
            MiniRow(label: L("Memory"), value: m.mem.fraction,
                    text: "\(fmtBytes(m.mem.used)) / \(fmtBytes(m.mem.total))", colors: Palette.mem)
            if let g = m.gpu {
                MiniRow(label: "GPU", value: g, text: fmtPct(g), colors: Palette.gpu)
            }
            MiniRow(label: "Disk", value: m.disk.fraction, text: L("%@ free", fmtBytes(m.disk.free, decimal: true)), colors: Palette.disk)

            HStack {
                Label(fmtRate(m.netDown), systemImage: "arrow.down").foregroundStyle(Palette.down)
                Spacer()
                Label(fmtRate(m.netUp), systemImage: "arrow.up").foregroundStyle(Palette.up)
            }
            .font(.system(size: 12, weight: .medium)).monospacedDigit()

            Divider().overlay(Color.white.opacity(0.08))

            VStack(spacing: 4) {
                ForEach(m.topCPU.prefix(5)) { p in
                    HStack {
                        Text(p.name).font(.system(size: 11.5)).foregroundStyle(.white.opacity(0.85)).lineLimit(1)
                        Spacer()
                        Text(String(format: "%.1f%%", p.cpu))
                            .font(.system(size: 11.5)).monospacedDigit().foregroundStyle(Palette.textDim)
                    }
                }
            }

            Divider().overlay(Color.white.opacity(0.08))

            HStack {
                Button(L("Open Window")) {
                    openWindow(id: "main")
                    NSApp.activate(ignoringOtherApps: true)
                }
                Spacer()
                Button {
                    openWindow(id: "settings")
                    NSApp.activate(ignoringOtherApps: true)
                } label: {
                    Label(L("Customize"), systemImage: "slider.horizontal.3")
                }
                Spacer()
                Button(L("Quit")) { NSApp.terminate(nil) }
            }
            .buttonStyle(.borderless)
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(.white.opacity(0.8))

            CreditLink(size: 11).frame(maxWidth: .infinity)
        }
        .padding(16)
        .frame(width: 290)
        .background(LinearGradient(colors: [Palette.bgTop, Palette.bgBottom], startPoint: .top, endPoint: .bottom))
    }
}

// MARK: - Uygulama

final class AppDelegate: NSObject, NSApplicationDelegate {
    // Pencere kapansa da menü çubuğunda çalışmaya devam et.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    // Hata ayıklama: SNAPSHOT=/yol/dosya.png ile başlatılırsa pencereyi PNG'ye yazıp çıkar.
    func applicationDidFinishLaunching(_ notification: Notification) {
        MainActor.assumeIsolated {
            if MenuBarSettings.shared.alertsEnabled { Alerts.shared.requestPermission() }
            if !demoMode, ProcessInfo.processInfo.environment["SNAPSHOT"] == nil || ProcessInfo.processInfo.environment["SNAPSHOT_UPDATE"] != nil {
                Updater.shared.start()
            }
        }
        guard let path = ProcessInfo.processInfo.environment["SNAPSHOT"] else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 14) {
            guard let view = NSApp.windows.first(where: { $0.title == appName })?.contentView,
                  let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { exit(1) }
            view.cacheDisplay(in: view.bounds, to: rep)
            try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
            // Pencerenin altında kalan donanım kartını ayrıca çiz.
            MainActor.assumeIsolated {
                // Menü çubuğu şeridi (beyaz zemin üstünde) — görsel kontrol için.
                let strip = ImageRenderer(content: VStack(alignment: .leading, spacing: 0) {
                    MenuBarStrip(items: Monitor.shared.menuBarItems, mode: MenuBarSettings.shared.color)
                        .padding(8).background(Color.white)
                    MenuBarStrip(items: Monitor.shared.menuBarItems, mode: .colorful).padding(8).background(Color.white)
                    MenuBarStrip(items: Monitor.shared.menuBarItems, mode: .colorful).padding(8).background(Color(hex: 0x1E1E22))
                    MenuBarStrip(items: Monitor.shared.menuBarItems, mode: .byLoad).padding(8).background(Color(hex: 0x1E1E22))
                })
                strip.scale = 3
                if let tiff = strip.nsImage?.tiffRepresentation, let r = NSBitmapImageRep(data: tiff) {
                    try? r.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path + ".menubar.png"))
                }
                if let v = NSApp.windows.first(where: { $0.title == L("Settings") })?.contentView,
                   let r = v.bitmapImageRepForCachingDisplay(in: v.bounds) {
                    v.cacheDisplay(in: v.bounds, to: r)
                    try? r.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path + ".settings.png"))
                }
                for (title, suffix) in [(L("Disk cleanup"), ".cleanup.png"), (L("Startup items"), ".startup.png")] {
                    if let v = NSApp.windows.first(where: { $0.title == title })?.contentView,
                       let r = v.bitmapImageRepForCachingDisplay(in: v.bounds) {
                        v.cacheDisplay(in: v.bounds, to: r)
                        try? r.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path + suffix))
                    }
                }
                let row = ImageRenderer(content: VStack(spacing: 14) {
                    HStack(alignment: .top, spacing: 14) { BatteryCard(); DiskIOCard(); ConnectionCard() }
                        .fixedSize(horizontal: false, vertical: true)
                    CreditLink()
                }.environmentObject(Monitor.shared).frame(width: 996).padding(22).background(Palette.bgBottom).environment(\.colorScheme, .dark))
                row.scale = 2
                if let tiff = row.nsImage?.tiffRepresentation, let r = NSBitmapImageRep(data: tiff) {
                    try? r.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path + ".row.png"))
                }
                let renderer = ImageRenderer(content: HardwareCard().environmentObject(Monitor.shared)
                    .frame(width: 996).padding(22).background(Palette.bgBottom).environment(\.colorScheme, .dark))
                renderer.scale = 2
                if let tiff = renderer.nsImage?.tiffRepresentation, let r = NSBitmapImageRep(data: tiff) {
                    try? r.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path + ".hw.png"))
                }
            }
            exit(0)
        }
    }
}

let appName = "SystemPulse"
/// DEMO=1 hides real process names and the local IP, for taking README screenshots.
let demoMode = ProcessInfo.processInfo.environment["DEMO"] != nil
let appVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""

@main
struct SystemPulseApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    // Bilerek @StateObject değil: App gövdesi her ölçümde yeniden değerlendirilmesin.
    private let monitor = Monitor.shared

    var body: some Scene {
        Window(appName, id: "main") {
            ContentView()
                .environmentObject(monitor)
                .preferredColorScheme(.dark)
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1040, height: 800)
        // Pencere kapalıyken çıkılmış olsa bile açılışta pencere gelsin.
        .defaultLaunchBehavior(.presented)
        .restorationBehavior(.disabled)

        Window(L("Settings"), id: "settings") {
            SettingsView()
                .environmentObject(monitor)
                .preferredColorScheme(.dark)
        }
        .windowResizability(.contentSize)
        .defaultLaunchBehavior(.suppressed)
        .restorationBehavior(.disabled)

        Window(L("Disk cleanup"), id: "cleanup") {
            CleanupView().preferredColorScheme(.dark)
        }
        .defaultSize(width: 620, height: 640)
        .defaultLaunchBehavior(.suppressed)
        .restorationBehavior(.disabled)

        Window(L("Startup items"), id: "startup") {
            StartupView().preferredColorScheme(.dark)
        }
        .defaultSize(width: 620, height: 640)
        .defaultLaunchBehavior(.suppressed)
        .restorationBehavior(.disabled)

        MenuBarExtra {
            MenuPanel()
                .environmentObject(monitor)
                .preferredColorScheme(.dark)
        } label: {
            MenuBarLabel(state: monitor.menuBar)
        }
        .menuBarExtraStyle(.window)
    }
}
