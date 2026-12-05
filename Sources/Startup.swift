// What starts with the Mac: login items (apps that open at login) and background
// launch agents/daemons. Login items and agents can be turned off and back on.
import SwiftUI
import AppKit

struct StartupItem: Identifiable {
    enum Kind { case loginItem, agent, daemon }
    let id: String          // label for launchd jobs, path for login items
    let name: String
    let detail: String
    let kind: Kind
    let icon: NSImage?
    let plist: URL?
    var enabled: Bool
    var running: Bool

    /// Daemons run as root; changing them needs an administrator, so they are shown read-only.
    var canChange: Bool { kind != .daemon }
}

@MainActor
final class StartupManager: ObservableObject {
    static let shared = StartupManager()

    @Published private(set) var items: [StartupItem] = []
    @Published private(set) var loaded = false
    @Published private(set) var loginItemsDenied = false

    private let uid = getuid()
    private var domain: String { "gui/\(uid)" }

    var enabledCount: Int { items.filter(\.enabled).count }

    func refresh() {
        let login = readLoginItems()
        let disabled = disabledLabels()
        let running = runningLabels()
        var list = login
        let home = FileManager.default.homeDirectoryForCurrentUser
        for (folder, kind) in [(home.appendingPathComponent("Library/LaunchAgents"), StartupItem.Kind.agent),
                               (URL(fileURLWithPath: "/Library/LaunchAgents"), .agent),
                               (URL(fileURLWithPath: "/Library/LaunchDaemons"), .daemon)] {
            for item in readJobs(in: folder, kind: kind, disabled: disabled, running: running) { list.append(item) }
        }
        items = list.sorted {
            if $0.kind != $1.kind { return order($0.kind) < order($1.kind) }
            return $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
        }
        loaded = true
    }

    private func order(_ k: StartupItem.Kind) -> Int {
        switch k { case .loginItem: return 0; case .agent: return 1; case .daemon: return 2 }
    }

    /// Agents: `launchctl disable` keeps it off at next login, `bootout` stops it now. Both are per user
    /// and can be undone with the same switch.
    /// Login items: macOS has no "off" state for them, so switching off removes the login item and
    /// remembers it here; switching on adds it back.
    func setEnabled(_ item: StartupItem, _ on: Bool) {
        if item.kind == .loginItem {
            setLoginItem(item, on)
            refresh()
            return
        }
        guard item.kind == .agent else { return }
        if on {
            launchctl(["enable", "\(domain)/\(item.id)"])
            if let plist = item.plist { launchctl(["bootstrap", domain, plist.path]) }
        } else {
            launchctl(["disable", "\(domain)/\(item.id)"])
            launchctl(["bootout", "\(domain)/\(item.id)"])
        }
        refresh()
    }

    /// Login items switched off in SystemPulse: [name, path] pairs, so they can be switched back on.
    private static let offKey = "startup.offLoginItems"
    private var offLoginItems: [[String]] {
        get { UserDefaults.standard.array(forKey: Self.offKey) as? [[String]] ?? [] }
        set { UserDefaults.standard.set(newValue, forKey: Self.offKey) }
    }

    private func setLoginItem(_ item: StartupItem, _ on: Bool) {
        func quoted(_ s: String) -> String { "\"" + s.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"") + "\"" }
        let source = on
            ? "tell application \"System Events\" to make login item at end with properties {path:\(quoted(item.detail)), hidden:false}"
            : "tell application \"System Events\" to delete login item \(quoted(item.name))"
        var error: NSDictionary?
        NSAppleScript(source: source)?.executeAndReturnError(&error)
        if error != nil { openLoginItemsSettings(); return }
        var off = offLoginItems.filter { $0.count == 2 && $0[1] != item.detail }
        if !on { off.append([item.name, item.detail]) }
        offLoginItems = off
    }

    func openLoginItemsSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.LoginItems-Settings.extension") {
            NSWorkspace.shared.open(url)
        }
    }

    func reveal(_ item: StartupItem) {
        if let plist = item.plist { NSWorkspace.shared.activateFileViewerSelecting([plist]) }
        else { NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: item.detail)]) }
    }

    // MARK: - Reading

    /// Apps that open at login, via System Events (macOS asks once for permission).
    private func readLoginItems() -> [StartupItem] {
        var error: NSDictionary?
        let script = NSAppleScript(source: "tell application \"System Events\" to get {name, path} of every login item")
        guard let result = script?.executeAndReturnError(&error), error == nil,
              result.numberOfItems == 2,
              let names = result.atIndex(1), let paths = result.atIndex(2) else {
            loginItemsDenied = (error?[NSAppleScript.errorNumber] as? Int) == -1743
            return []
        }
        loginItemsDenied = false
        let ownID = Bundle.main.bundleIdentifier
        var out: [StartupItem] = []
        let count = min(names.numberOfItems, paths.numberOfItems)
        guard count > 0 else { return [] }
        for i in 1...count {
            let name = names.atIndex(i)?.stringValue ?? "?"
            let path = paths.atIndex(i)?.stringValue ?? ""
            if !path.isEmpty, Bundle(path: path)?.bundleIdentifier == ownID { continue }   // ourselves: switch in Settings
            out.append(StartupItem(id: "login:" + path, name: name, detail: path, kind: .loginItem,
                                   icon: path.isEmpty ? nil : NSWorkspace.shared.icon(forFile: path),
                                   plist: nil, enabled: true, running: false))
        }
        return out + switchedOffLoginItems(excluding: Set(out.map(\.detail)))
    }

    /// Login items this app switched off, while their app is still installed.
    private func switchedOffLoginItems(excluding present: Set<String>) -> [StartupItem] {
        offLoginItems.compactMap { pair in
            guard pair.count == 2, !present.contains(pair[1]), FileManager.default.fileExists(atPath: pair[1]) else { return nil }
            return StartupItem(id: "login:" + pair[1], name: pair[0], detail: pair[1], kind: .loginItem,
                               icon: NSWorkspace.shared.icon(forFile: pair[1]), plist: nil, enabled: false, running: false)
        }
    }

    private func readJobs(in folder: URL, kind: StartupItem.Kind, disabled: Set<String>, running: Set<String>) -> [StartupItem] {
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        var out: [StartupItem] = []
        for url in files where url.pathExtension == "plist" {
            guard let dict = NSDictionary(contentsOf: url) as? [String: Any],
                  let label = dict["Label"] as? String, !label.hasPrefix("com.apple.") else { continue }
            let program = (dict["Program"] as? String) ?? (dict["ProgramArguments"] as? [String])?.first ?? ""
            let app = owningApp(program)
            let off = (dict["Disabled"] as? Bool ?? false) || (kind != .daemon && disabled.contains(label))
            out.append(StartupItem(id: label, name: app.name ?? prettyName(label), detail: program.isEmpty ? url.path : program,
                                   kind: kind, icon: app.icon, plist: url,
                                   enabled: !off, running: running.contains(label)))
        }
        return out
    }

    /// "/Applications/Foo.app/Contents/…/helper" → ("Foo", icon).
    private func owningApp(_ program: String) -> (name: String?, icon: NSImage?) {
        guard let r = program.range(of: ".app/") else { return (nil, nil) }
        let appPath = String(program[..<r.lowerBound]) + ".app"
        guard FileManager.default.fileExists(atPath: appPath) else { return (nil, nil) }
        let name = (appPath as NSString).lastPathComponent.replacingOccurrences(of: ".app", with: "")
        return (name, NSWorkspace.shared.icon(forFile: appPath))
    }

    /// "com.google.keystone.agent" → "google keystone agent".
    private func prettyName(_ label: String) -> String {
        let parts = label.split(separator: ".").map(String.init)
        let skip: Set<String> = ["com", "org", "net", "io", "de", "co", "app"]
        let words = parts.filter { !skip.contains($0.lowercased()) }
        return words.isEmpty ? label : words.joined(separator: " ")
    }

    /// Labels switched off for this user (`launchctl print-disabled`).
    private func disabledLabels() -> Set<String> {
        var out = Set<String>()
        for line in launchctl(["print-disabled", domain]).split(separator: "\n") {
            let parts = line.components(separatedBy: "=>")
            guard parts.count == 2 else { continue }
            let value = parts[1].trimmingCharacters(in: .whitespaces)
            guard value.hasPrefix("disabled") || value.hasPrefix("true") else { continue }
            out.insert(parts[0].trimmingCharacters(in: .whitespaces).trimmingCharacters(in: CharacterSet(charactersIn: "\"")))
        }
        return out
    }

    /// Labels with a running process (`launchctl list`: PID, status, label).
    private func runningLabels() -> Set<String> {
        var out = Set<String>()
        for line in launchctl(["list"]).split(separator: "\n").dropFirst() {
            let cols = line.split(separator: "\t")
            if cols.count == 3, cols[0] != "-" { out.insert(String(cols[2])) }
        }
        return out
    }

    @discardableResult
    private func launchctl(_ args: [String]) -> String {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/launchctl")
        p.arguments = args
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = FileHandle.nullDevice
        guard (try? p.run()) != nil else { return "" }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        return String(decoding: data, as: UTF8.self)
    }
}

// MARK: - Views

/// Main window: how many things start with the Mac, and the button that opens the list.
struct StartupCard: View {
    @ObservedObject private var manager = StartupManager.shared
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(icon: "power", title: L("Startup items"), colors: Palette.gpu)
            Group {
                if manager.loaded {
                    Text(L("%ld items start with your Mac", manager.enabledCount))
                        .font(.system(size: 20, weight: .bold, design: .rounded)).foregroundStyle(.white)
                } else {
                    Text(L("See which apps and background helpers start with your Mac, and turn off the ones you don't need."))
                }
            }
            .font(.system(size: 12)).foregroundStyle(Palette.textDim)
            Spacer(minLength: 0)
            Button {
                manager.refresh()
                openWindow(id: "startup")
                NSApp.activate(ignoringOtherApps: true)
            } label: {
                Label(L("Manage…"), systemImage: "list.bullet")
            }
            .controlSize(.small)
        }
        .card()
    }
}

struct StartupView: View {
    @ObservedObject private var manager = StartupManager.shared

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(L("Startup items")).font(.system(size: 18, weight: .bold, design: .rounded)).foregroundStyle(.white)
                    Text(L("Turning something off here doesn't uninstall it. You can turn it back on any time."))
                        .font(.system(size: 11)).foregroundStyle(Palette.textFaint)
                }
                Spacer()
                Button { manager.refresh() } label: { Image(systemName: "arrow.clockwise") }
                    .controlSize(.small).help(L("Refresh"))
            }
            .padding(18)

            ScrollView {
                VStack(spacing: 12) {
                    group(L("Open at login"), L("Apps that open when you log in."), .loginItem)
                    group(L("Background helpers"), L("Updaters and helpers that run in the background."), .agent)
                    group(L("System services"), L("Run for all users. Changing them needs an administrator."), .daemon)
                }
                .padding(.horizontal, 18).padding(.bottom, 12)
            }

            Divider().overlay(Color.white.opacity(0.08))
            HStack {
                if manager.loginItemsDenied {
                    Text(L("Allow SystemPulse to control System Events to see login items."))
                        .font(.system(size: 11)).foregroundStyle(Palette.warn)
                }
                Spacer()
                Button(L("Open Login Items Settings")) { manager.openLoginItemsSettings() }
                    .controlSize(.small)
            }
            .padding(14)
        }
        .frame(minWidth: 560, minHeight: 480)
        .background(LinearGradient(colors: [Palette.bgTop, Palette.bgBottom], startPoint: .top, endPoint: .bottom).ignoresSafeArea())
    }

    @ViewBuilder
    private func group(_ title: String, _ hint: String, _ kind: StartupItem.Kind) -> some View {
        let list = manager.items.filter { $0.kind == kind }
        VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 1) {
                Text(upper(title)).font(.system(size: 10.5, weight: .semibold)).tracking(1.1).foregroundStyle(Palette.textDim)
                Text(hint).font(.system(size: 11)).foregroundStyle(Palette.textFaint)
            }
            if list.isEmpty {
                Text(L("None")).font(.system(size: 12)).foregroundStyle(Palette.textFaint)
            }
            ForEach(list) { item in row(item) }
        }
        .card(padding: 12)
    }

    private func row(_ item: StartupItem) -> some View {
        HStack(spacing: 10) {
            if let icon = item.icon {
                Image(nsImage: icon).resizable().frame(width: 22, height: 22)
            } else {
                Image(systemName: "gearshape.2").font(.system(size: 13)).foregroundStyle(Palette.textDim).frame(width: 22, height: 22)
            }
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 6) {
                    Text(item.name).font(.system(size: 12.5, weight: .medium)).foregroundStyle(.white.opacity(item.enabled ? 0.92 : 0.5))
                    if item.running {
                        Text(L("Running")).font(.system(size: 9.5, weight: .semibold)).foregroundStyle(Palette.mem[0])
                    }
                }
                Text(item.detail).font(.system(size: 10.5)).foregroundStyle(Palette.textFaint)
                    .lineLimit(1).truncationMode(.middle)
            }
            .help(item.plist?.path ?? item.detail)
            Spacer(minLength: 8)
            Button { manager.reveal(item) } label: { Image(systemName: "magnifyingglass") }
                .buttonStyle(.plain).foregroundStyle(.white.opacity(0.45)).help(L("Show in Finder"))
            switch item.kind {
            case .loginItem, .agent:
                Toggle("", isOn: Binding(get: { item.enabled }, set: { manager.setEnabled(item, $0) }))
                    .labelsHidden().toggleStyle(.switch).controlSize(.mini)
            case .daemon:
                Image(systemName: item.enabled ? "lock" : "lock.slash")
                    .foregroundStyle(Palette.textFaint).help(L("Needs an administrator"))
            }
        }
    }
}
