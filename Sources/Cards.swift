// Battery, disk activity and connection cards, the settings window and the credit line.
import SwiftUI
import Charts

let creditName = "mcozcan.com"
let creditURL = URL(string: "https://mcozcan.com")!

struct InfoRow: View {
    let label: String
    let value: String
    var body: some View {
        HStack(spacing: 8) {
            Text(label).font(.system(size: 11.5)).foregroundStyle(Palette.textDim)
            Spacer(minLength: 4)
            Text(value).font(.system(size: 11.5, weight: .medium)).monospacedDigit()
                .foregroundStyle(.white.opacity(0.9)).lineLimit(1).truncationMode(.middle)
        }
    }
}

/// Two rate series (bytes/s) on a shared, auto-scaled axis.
struct RateChart: View {
    let primary: [Double]
    let secondary: [Double]
    let primaryColor: Color
    let secondaryColor: Color

    var body: some View {
        let off = Monitor.historyLen - primary.count
        Chart {
            ForEach(Array(primary.enumerated()), id: \.offset) { i, v in
                AreaMark(x: .value("t", i + off), y: .value("v", v))
                    .interpolationMethod(.monotone)
                    .foregroundStyle(LinearGradient(colors: [primaryColor.opacity(0.3), primaryColor.opacity(0)],
                                                    startPoint: .top, endPoint: .bottom))
                LineMark(x: .value("t", i + off), y: .value("v", v), series: .value("s", "a"))
                    .interpolationMethod(.monotone)
                    .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round))
                    .foregroundStyle(primaryColor)
            }
            ForEach(Array(secondary.enumerated()), id: \.offset) { i, v in
                LineMark(x: .value("t", i + off), y: .value("v", v), series: .value("s", "b"))
                    .interpolationMethod(.monotone)
                    .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round))
                    .foregroundStyle(secondaryColor)
            }
        }
        .chartXAxis(.hidden)
        .chartXScale(domain: 0...(Monitor.historyLen - 1))
        .chartYScale(domain: 0...max(32 * 1024, (primary + secondary).max() ?? 0) * 1.15)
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
    }
}

struct RateLabel: View {
    let icon: String
    let label: String
    let value: Double
    let color: Color
    var body: some View {
        HStack(spacing: 9) {
            Image(systemName: icon)
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(color)
                .frame(width: 24, height: 24)
                .background(Circle().fill(color.opacity(0.15)))
            VStack(alignment: .leading, spacing: 0) {
                Text(label).font(.system(size: 10.5)).foregroundStyle(Palette.textDim)
                Text(fmtRate(value))
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.white)
            }
        }
    }
}

struct DiskIOCard: View {
    @EnvironmentObject var m: Monitor
    private static let readColor = Color(hex: 0xFFB347)
    private static let writeColor = Color(hex: 0xFF5C7A)

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle(icon: "internaldrive", title: L("Disk activity"), colors: Palette.disk)
            HStack(spacing: 18) {
                RateLabel(icon: "arrow.up.doc", label: L("Read"), value: m.diskRead, color: Self.readColor)
                RateLabel(icon: "arrow.down.doc", label: L("Write"), value: m.diskWrite, color: Self.writeColor)
                Spacer(minLength: 0)
            }
            RateChart(primary: m.readHistory, secondary: m.writeHistory,
                      primaryColor: Self.readColor, secondaryColor: Self.writeColor)
                .frame(minHeight: 90)
        }
        .card()
    }
}

struct BatteryCard: View {
    @EnvironmentObject var m: Monitor

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(icon: "battery.75", title: L("Battery"), colors: Palette.mem)
            if let b = m.battery {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("\(b.percent)%")
                        .font(.system(size: 27, weight: .bold, design: .rounded)).monospacedDigit()
                        .foregroundStyle(.white)
                    Text(b.charging ? L("Charging") : (b.onAC ? L("Plugged in") : L("On battery")))
                        .font(.system(size: 12)).foregroundStyle(Palette.textDim)
                }
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.08))
                        Capsule()
                            .fill(LinearGradient(colors: b.percent <= 20 && !b.onAC ? [Palette.danger, Palette.warn] : Palette.mem,
                                                 startPoint: .leading, endPoint: .trailing))
                            .frame(width: max(6, geo.size.width * Double(b.percent) / 100))
                    }
                }
                .frame(height: 6)

                VStack(spacing: 6) {
                    if let min = m.batteryDetail?.minutes {
                        InfoRow(label: b.charging ? L("Until full") : L("Time remaining"),
                                value: L("%ldh %ldm", min / 60, min % 60))
                    }
                    if let w = m.batteryDetail?.watts {
                        InfoRow(label: w >= 0 ? L("Charging power") : L("Power draw"), value: String(format: "%.1f W", abs(w)))
                    }
                    if let w = m.batteryDetail?.adapterWatts {
                        InfoRow(label: L("Power adapter"), value: "\(w) W")
                    }
                    if let t = m.batteryDetail?.tempC ?? m.temps.battery {
                        InfoRow(label: L("Temperature"), value: fmtTemp(t))
                    }
                    if let c = m.batteryDetail?.cycles {
                        InfoRow(label: L("Cycle count"), value: "\(c)")
                    }
                }
                .padding(.top, 2)
            }
            Spacer(minLength: 0)
        }
        .card()
    }
}

struct ConnectionCard: View {
    @EnvironmentObject var m: Monitor

    var body: some View {
        let c = m.conn
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(icon: c.isWiFi ? "wifi" : "cable.connector", title: L("Connection"), colors: [Palette.down, Palette.cpu[0]])
            if c.interface.isEmpty {
                Text(L("Not connected"))
                    .font(.system(size: 20, weight: .bold, design: .rounded)).foregroundStyle(.white.opacity(0.6))
            } else {
                Text(c.isWiFi ? (c.ssid.isEmpty ? "Wi-Fi" : c.ssid) : L("Ethernet"))
                    .font(.system(size: 20, weight: .bold, design: .rounded)).foregroundStyle(.white)
                    .lineLimit(1)
                VStack(spacing: 6) {
                    InfoRow(label: L("Local IP"), value: c.ip)
                    InfoRow(label: L("Interface"), value: c.interface)
                    if let rssi = c.rssi {
                        InfoRow(label: L("Signal"), value: "\(signalWord(rssi))  ·  \(rssi) dBm")
                    }
                    if let rate = c.rate {
                        InfoRow(label: L("Link speed"), value: "\(Int(rate)) Mbps")
                    }
                }
                .textSelection(.enabled)
                .padding(.top, 2)
            }
            Spacer(minLength: 0)
        }
        .card()
    }

    private func signalWord(_ rssi: Int) -> String {
        rssi >= -55 ? L("Excellent") : (rssi >= -67 ? L("Good") : (rssi >= -75 ? L("Fair") : L("Weak")))
    }
}

/// "Made by mcozcan.com" — opens the site.
struct CreditLink: View {
    var size: CGFloat = 11.5
    @ObservedObject private var settings = MenuBarSettings.shared
    var body: some View {
        Link(destination: creditURL) {
            HStack(spacing: 5) {
                Image(systemName: "waveform.path.ecg").font(.system(size: size - 1, weight: .semibold))
                Text(L("Made by %@", creditName)).font(.system(size: size, weight: .medium))
                Image(systemName: "arrow.up.right").font(.system(size: size - 3, weight: .bold))
            }
            .foregroundStyle(Palette.cpu[0].opacity(0.9))
        }
        .buttonStyle(.plain)
        .help(creditURL.absoluteString)
        .id(settings.language)   // redraw the text when the language changes
    }
}

// MARK: - Sister app

let byteBroomURL = URL(string: "https://github.com/mcozcan/ByteBroom")!

/// ByteBroom's app icon (bundled as ByteBroom.png).
struct ByteBroomIcon: View {
    let size: CGFloat
    var body: some View {
        Group {
            if let img = Bundle.main.image(forResource: "ByteBroom") {
                Image(nsImage: img).resizable().interpolation(.high)
            } else {
                Image(systemName: "sparkles").font(.system(size: size * 0.5)).foregroundStyle(Palette.disk[0])
            }
        }
        .frame(width: size, height: size)
    }
}

/// ByteBroom, the same maker's disk cleaner (large files, junk, duplicates) for Mac, Windows and Linux.
struct ByteBroomPromo: View {
    @ObservedObject private var settings = MenuBarSettings.shared
    var body: some View {
        Link(destination: byteBroomURL) {
            HStack(spacing: 12) {
                ByteBroomIcon(size: 38)
                VStack(alignment: .leading, spacing: 2) {
                    Text("ByteBroom").font(.system(size: 13, weight: .semibold)).foregroundStyle(.white)
                    Text(L("Find large files, junk and duplicates and free up disk space. Free, for Mac, Windows and Linux."))
                        .font(.system(size: 11)).foregroundStyle(Palette.textDim)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                HStack(spacing: 4) {
                    Text(L("Get it"))
                    Image(systemName: "arrow.up.right").font(.system(size: 9, weight: .bold))
                }
                .font(.system(size: 11.5, weight: .semibold)).foregroundStyle(Palette.cpu[0])
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(byteBroomURL.absoluteString)
        .id(settings.language)
    }
}

// MARK: - Settings window

struct SettingsSection<Content: View>: View {
    let title: String
    let content: Content
    init(_ title: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text(upper(title))
                .font(.system(size: 10.5, weight: .semibold)).tracking(1.1)
                .foregroundStyle(Palette.textDim)
            content
        }
        .card(padding: 14)
        .fixedSize(horizontal: false, vertical: true)
    }
}

struct SettingsView: View {
    @ObservedObject var s: MenuBarSettings = .shared
    @ObservedObject private var updater = Updater.shared
    @EnvironmentObject var m: Monitor

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                SettingsSection(L("Show in menu bar")) {
                    toggle("cpu", L("Processor"), $s.cpu)
                    toggle("memorychip", L("Memory"), $s.mem)
                    if s.mem {
                        Picker("", selection: $s.memAmount) {
                            Text(L("Percent")).tag(false)
                            Text(L("Amount")).tag(true)
                        }
                        .pickerStyle(.segmented).labelsHidden().controlSize(.small)
                        .padding(.leading, 28)
                    }
                    toggle("cube.transparent", L("GPU"), $s.gpu)
                    toggle("internaldrive", L("Disk (free space)"), $s.disk)
                    toggle("arrow.up.arrow.down", L("Network"), $s.net)
                    toggle("battery.75", L("Battery"), $s.battery)
                    toggle("thermometer.medium", L("Temperature"), $s.thermal)
                    if !m.fans.isEmpty { toggle("fan", L("Fan speed"), $s.fan) }
                }

                SettingsSection(L("Colors")) {
                    Picker("", selection: $s.colorMode) {
                        Text(L("Mono")).tag(0)
                        Text(L("Colorful")).tag(1)
                        Text(L("By load")).tag(2)
                    }
                    .pickerStyle(.segmented).labelsHidden()
                    hint(L("By load: green is fine, orange is busy, red is critical."))
                }

                SettingsSection(L("General")) {
                    HStack(spacing: 10) {
                        Image(systemName: "globe").font(.system(size: 12.5, weight: .medium))
                            .foregroundStyle(.white.opacity(0.8)).frame(width: 18)
                        Text(L("Language")).font(.system(size: 12.5)).foregroundStyle(.white.opacity(0.92))
                        Spacer(minLength: 0)
                        Picker("", selection: $s.language) {
                            Text(L("System default")).tag("")
                            ForEach(appLanguages, id: \.code) { Text($0.name).tag($0.code) }
                        }
                        .labelsHidden().controlSize(.small).fixedSize()
                    }
                    toggle("power", L("Open SystemPulse at login"), $s.launchAtLogin)
                    if !s.loginError.isEmpty { hint(s.loginError).foregroundStyle(Palette.warn) }
                }

                SettingsSection(L("Alerts")) {
                    toggle("bell.badge", L("Send notifications"), $s.alertsEnabled)
                    if s.alertsEnabled {
                        Divider().overlay(Color.white.opacity(0.08))
                        toggle("cpu", L("Processor above %@", "\(Int(s.cpuLimit))%"), $s.alertCPU)
                        if s.alertCPU { Slider(value: $s.cpuLimit, in: 50...100, step: 5).controlSize(.small).padding(.leading, 28) }
                        if m.temps.cpu != nil {
                            toggle("thermometer.medium", L("Temperature above %@", fmtTemp(s.tempLimit)), $s.alertTemp)
                            if s.alertTemp { Slider(value: $s.tempLimit, in: 60...105, step: 5).controlSize(.small).padding(.leading, 28) }
                        }
                        toggle("memorychip", L("Memory pressure is critical"), $s.alertMem)
                        toggle("internaldrive", L("Free disk space below %@", "\(Int(s.diskLimit))%"), $s.alertDisk)
                        if s.alertDisk { Slider(value: $s.diskLimit, in: 5...30, step: 5).controlSize(.small).padding(.leading, 28) }
                        hint(L("Each alert repeats at most once every 15 minutes."))
                    }
                }

                SettingsSection(L("Updates")) {
                    toggle("arrow.triangle.2.circlepath", L("Install updates automatically"), $s.autoUpdate)
                    hint(L("SystemPulse checks at launch and every 6 hours. When this is off, an Update button appears instead."))
                    Divider().overlay(Color.white.opacity(0.08))
                    HStack(spacing: 10) {
                        Button(L("Check for updates")) { updater.check() }
                            .controlSize(.small)
                            .disabled(updater.busy)
                        if updater.busy { ProgressView().controlSize(.small) }
                        Spacer(minLength: 0)
                        if case .available = updater.phase {
                            Button(L("Update now")) { updater.installNow() }
                                .controlSize(.small)
                        }
                    }
                    if let text = updateStatus { hint(text) }
                }

                SettingsSection(L("More from %@", creditName)) {
                    ByteBroomPromo()
                }

                HStack {
                    Text("\(appName) \(appVersion)").font(.system(size: 11.5)).foregroundStyle(Palette.textFaint)
                    Spacer()
                    CreditLink()
                }
                .padding(.horizontal, 4)
            }
            .padding(18)
        }
        .frame(width: 400)
        .frame(minHeight: 420, idealHeight: 640)
        .background(LinearGradient(colors: [Palette.bgTop, Palette.bgBottom], startPoint: .top, endPoint: .bottom).ignoresSafeArea())
    }

    private var updateStatus: String? {
        switch updater.phase {
        case .idle: return nil
        case .checking: return L("Checking for updates…")
        case .upToDate: return L("SystemPulse is up to date.")
        case .downloading(let v): return L("Downloading version %@…", v)
        case .installing(let v): return L("Installing version %@. SystemPulse will reopen.", v)
        case .available(let v): return L("Version %@ is available.", v)
        case .checkFailed: return L("Could not check for updates. Check your internet connection.")
        case .installFailed: return L("Could not install the update.")
        }
    }

    private func toggle(_ icon: String, _ title: String, _ value: Binding<Bool>) -> some View {
        Toggle(isOn: value) {
            HStack(spacing: 10) {
                Image(systemName: icon).font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(.white.opacity(0.8)).frame(width: 18)
                Text(title).font(.system(size: 12.5)).foregroundStyle(.white.opacity(0.92))
                Spacer(minLength: 0)
            }
        }
        .toggleStyle(.switch)
        .controlSize(.small)
    }

    private func hint(_ text: String) -> some View {
        Text(text).font(.system(size: 11)).foregroundStyle(Palette.textFaint)
            .fixedSize(horizontal: false, vertical: true)
    }
}
