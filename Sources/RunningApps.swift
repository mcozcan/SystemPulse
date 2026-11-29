// Open applications, the memory each one uses, and a button to close them.
import SwiftUI
import AppKit
import Darwin

struct RunningApp: Identifiable {
    let id: Int32
    let name: String
    let icon: NSImage?
    let mem: Double   // bytes, helper processes included
}

/// The app a helper process belongs to (what Activity Monitor groups by).
@_silgen_name("responsibility_get_pid_responsible_for_pid")
private func responsiblePID(_ pid: pid_t) -> pid_t

private func footprint(_ pid: pid_t) -> Double {
    var info = rusage_info_v2()
    let ok = withUnsafeMutablePointer(to: &info) {
        $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { proc_pid_rusage(pid, RUSAGE_INFO_V2, $0) }
    }
    return ok == 0 ? Double(info.ri_phys_footprint) : 0
}

/// Dock apps, plus menu bar apps installed in an Applications folder. Sorted by name so rows stay put.
@MainActor
func readRunningApps() -> [RunningApp] {
    if demoMode { return demoApps() }
    let own = ProcessInfo.processInfo.processIdentifier
    let apps = NSWorkspace.shared.runningApplications.filter { app in
        let path = app.bundleURL?.path ?? ""
        // Finder relaunches itself, and closing ourselves is what Quit in the menu is for.
        if app.processIdentifier == own || app.bundleIdentifier == "com.apple.finder" { return false }
        if app.activationPolicy == .regular { return true }
        return app.activationPolicy == .accessory
            && (path.hasPrefix("/Applications/") || path.hasPrefix(NSHomeDirectory() + "/Applications/"))
    }

    var pids = [pid_t](repeating: 0, count: 8192)
    let count = proc_listallpids(&pids, Int32(pids.count * MemoryLayout<pid_t>.size))
    var totals: [pid_t: Double] = [:]
    for pid in pids.prefix(max(0, Int(count))) where pid > 0 {
        totals[responsiblePID(pid), default: 0] += footprint(pid)
    }

    return apps.map { app in
        let pid = app.processIdentifier
        return RunningApp(id: pid, name: app.localizedName ?? "?", icon: app.icon, mem: totals[pid] ?? footprint(pid))
    }
    .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
}

/// Screenshots for the README: built-in apps with sample sizes instead of what is really open.
private func demoApps() -> [RunningApp] {
    let sample: [(String, String, Double)] = [
        ("Calendar", "/System/Applications/Calendar.app", 142), ("Mail", "/System/Applications/Mail.app", 386),
        ("Maps", "/System/Applications/Maps.app", 274), ("Music", "/System/Applications/Music.app", 318),
        ("Notes", "/System/Applications/Notes.app", 196), ("Safari", "/Applications/Safari.app", 1240),
    ]
    return sample.enumerated().map { i, a in
        RunningApp(id: -Int32(i + 1), name: a.0, icon: NSWorkspace.shared.icon(forFile: a.1), mem: a.2 * 1_048_576)
    }
}

struct RunningAppsCard: View {
    @EnvironmentObject var m: Monitor
    private let columns = [GridItem(.adaptive(minimum: 250), spacing: 10)]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(icon: "square.grid.2x2", title: L("Open apps"), colors: Palette.cpu)
            LazyVGrid(columns: columns, alignment: .leading, spacing: 8) {
                ForEach(m.runningApps) { app in
                    HStack(spacing: 9) {
                        if let icon = app.icon {
                            Image(nsImage: icon).resizable().frame(width: 24, height: 24)
                        }
                        Text(app.name)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.white.opacity(0.9))
                            .lineLimit(1)
                        Spacer(minLength: 4)
                        Text(app.mem > 0 ? fmtBytes(app.mem) : "—")
                            .font(.system(size: 11.5)).monospacedDigit()
                            .foregroundStyle(Palette.textDim)
                        Button { m.askToClose(ProcInfo(id: app.id, name: app.name, cpu: 0, mem: app.mem)) } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 15))
                                .foregroundStyle(.white.opacity(0.45))
                        }
                        .buttonStyle(.plain)
                        .help(L("Close “%@”?", app.name))
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color.white.opacity(0.05)))
                }
            }
        }
        .card()
    }
}
