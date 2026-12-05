// Disk cleanup: finds caches, logs, old installers, Xcode build data and large files,
// and moves the ones the user picks to the Trash (or deletes them).
import SwiftUI
import AppKit

enum CleanupCategory: Int, CaseIterable, Identifiable {
    case caches, logs, installers, developer, largeFiles
    var id: Int { rawValue }

    var title: String {
        switch self {
        case .caches: return L("App caches")
        case .logs: return L("Logs")
        case .installers: return L("Installers in Downloads")
        case .developer: return L("Xcode data")
        case .largeFiles: return L("Large files")
        }
    }

    var hint: String {
        switch self {
        case .caches: return L("Apps rebuild these when needed.")
        case .logs: return L("Old diagnostic logs.")
        case .installers: return L("DMG and PKG files you have probably installed already.")
        case .developer: return L("Build data that Xcode creates again.")
        case .largeFiles: return L("Files over 500 MB in your home folder. Check them before removing.")
        }
    }

    var icon: String {
        switch self {
        case .caches: return "archivebox"
        case .logs: return "doc.text"
        case .installers: return "shippingbox"
        case .developer: return "hammer"
        case .largeFiles: return "doc.zipper"
        }
    }

    /// Safe to pre-select: rebuilt automatically, never the user's own documents.
    var selectedByDefault: Bool { self == .caches || self == .logs || self == .developer }
}

struct CleanupItem: Identifiable, Sendable {
    var id: URL { url }
    let url: URL
    let name: String
    let size: Double
    let category: CleanupCategory
}

extension CleanupCategory: Sendable {}

@MainActor
final class Cleaner: ObservableObject {
    static let shared = Cleaner()

    @Published private(set) var items: [CleanupItem] = []
    @Published var selected: Set<URL> = []
    @Published private(set) var scanning = false
    @Published private(set) var scanned = false
    @Published private(set) var message: String?

    var selectedSize: Double { items.filter { selected.contains($0.url) }.reduce(0) { $0 + $1.size } }
    var totalSize: Double { items.reduce(0) { $0 + $1.size } }

    func items(in category: CleanupCategory) -> [CleanupItem] { items.filter { $0.category == category } }

    func scan() {
        guard !scanning else { return }
        scanning = true
        message = nil
        Task.detached(priority: .utility) {
            let found = Self.findItems()
            await MainActor.run {
                self.items = found
                self.selected = Set(found.filter { $0.category.selectedByDefault }.map(\.url))
                self.scanning = false
                self.scanned = true
            }
        }
    }

    func toggle(_ item: CleanupItem) {
        if selected.contains(item.url) { selected.remove(item.url) } else { selected.insert(item.url) }
    }

    /// Asks first: Move to Trash (can be undone) or Delete Permanently.
    func cleanSelected() {
        let chosen = items.filter { selected.contains($0.url) }
        guard !chosen.isEmpty else { return }
        let size = chosen.reduce(0) { $0 + $1.size }

        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = L("Remove %ld items (%@)?", chosen.count, fmtBytes(size, decimal: true))
        alert.informativeText = L("Move to Trash lets you get them back; the space is freed when you empty the Trash. Delete Permanently frees it now and cannot be undone.")
        alert.addButton(withTitle: L("Move to Trash"))
        alert.addButton(withTitle: L("Delete Permanently"))
        alert.addButton(withTitle: L("Cancel"))
        let answer = alert.runModal()
        guard answer != .alertThirdButtonReturn else { return }
        let permanently = answer == .alertSecondButtonReturn

        var freed: Double = 0
        var failed = 0
        for item in chosen {
            do {
                if permanently {
                    try FileManager.default.removeItem(at: item.url)
                } else {
                    try FileManager.default.trashItem(at: item.url, resultingItemURL: nil)
                }
                freed += item.size
            } catch {
                failed += 1
            }
        }
        let done = Set(chosen.map(\.url))
        items.removeAll { done.contains($0.url) && FileManager.default.fileExists(atPath: $0.url.path) == false }
        selected.subtract(done)

        var text = permanently ? L("%@ freed.", fmtBytes(freed, decimal: true))
                               : L("%@ moved to the Trash. Empty the Trash to free the space.", fmtBytes(freed, decimal: true))
        if failed > 0 { text += " " + L("%ld items could not be removed (in use or protected).", failed) }
        message = text
    }

    func reveal(_ item: CleanupItem) { NSWorkspace.shared.activateFileViewerSelecting([item.url]) }

    // MARK: - Scanning (background)

    nonisolated private static func findItems() -> [CleanupItem] {
        let fm = FileManager.default
        let home = fm.homeDirectoryForCurrentUser
        let lib = home.appendingPathComponent("Library")
        let ownID = Bundle.main.bundleIdentifier ?? ""
        var out: [CleanupItem] = []

        // Each app's cache folder. Apple's own are left alone: some are protected or in constant use.
        for url in children(of: lib.appendingPathComponent("Caches")) {
            let name = url.lastPathComponent
            if name.hasPrefix("com.apple.") || name == ownID { continue }
            let size = allocatedSize(url)
            if size >= 10_000_000 { out.append(CleanupItem(url: url, name: displayName(forCache: name), size: size, category: .caches)) }
        }

        for url in children(of: lib.appendingPathComponent("Logs")) {
            let size = allocatedSize(url)
            if size >= 5_000_000 { out.append(CleanupItem(url: url, name: url.lastPathComponent, size: size, category: .logs)) }
        }

        let installerTypes: Set<String> = ["dmg", "pkg", "mpkg", "xip", "iso"]
        for url in children(of: home.appendingPathComponent("Downloads"))
        where installerTypes.contains(url.pathExtension.lowercased()) {
            out.append(CleanupItem(url: url, name: url.lastPathComponent, size: allocatedSize(url), category: .installers))
        }

        let dev = lib.appendingPathComponent("Developer")
        for (path, name) in [("Xcode/DerivedData", "DerivedData"),
                             ("Xcode/iOS DeviceSupport", "iOS DeviceSupport"),
                             ("Xcode/Archives", "Archives"),
                             ("CoreSimulator/Caches", "Simulator caches")] {
            let url = dev.appendingPathComponent(path)
            guard fm.fileExists(atPath: url.path) else { continue }
            let size = allocatedSize(url)
            if size >= 10_000_000 { out.append(CleanupItem(url: url, name: name, size: size, category: .developer)) }
        }

        out += largeFiles(in: home, skipping: [lib.path, home.appendingPathComponent(".Trash").path],
                          already: Set(out.map(\.url.path)))
        return out.sorted { $0.size > $1.size }
    }

    /// Files of 500 MB or more under the home folder (not inside Library or app bundles).
    nonisolated private static func largeFiles(in home: URL, skipping: [String], already: Set<String>) -> [CleanupItem] {
        let keys: [URLResourceKey] = [.isRegularFileKey, .totalFileAllocatedSizeKey, .fileAllocatedSizeKey]
        guard let walker = FileManager.default.enumerator(at: home, includingPropertiesForKeys: keys,
                                                          options: [.skipsHiddenFiles, .skipsPackageDescendants],
                                                          errorHandler: { _, _ in true }) else { return [] }
        var out: [CleanupItem] = []
        for case let url as URL in walker {
            if skipping.contains(where: { url.path.hasPrefix($0) }) || url.lastPathComponent == "node_modules" {
                walker.skipDescendants()
                continue
            }
            guard let v = try? url.resourceValues(forKeys: Set(keys)), v.isRegularFile == true else { continue }
            let size = Double(v.totalFileAllocatedSize ?? v.fileAllocatedSize ?? 0)
            if size >= 500_000_000, !already.contains(url.path) {
                let folder = url.deletingLastPathComponent().path.replacingOccurrences(of: home.path, with: "~")
                out.append(CleanupItem(url: url, name: "\(url.lastPathComponent)  —  \(folder)", size: size, category: .largeFiles))
            }
        }
        return out
    }

    nonisolated private static func children(of folder: URL) -> [URL] {
        (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil,
                                                      options: [.skipsHiddenFiles])) ?? []
    }

    nonisolated private static func allocatedSize(_ url: URL) -> Double {
        let keys: Set<URLResourceKey> = [.isRegularFileKey, .totalFileAllocatedSizeKey, .fileAllocatedSizeKey]
        if let v = try? url.resourceValues(forKeys: keys), v.isRegularFile == true {
            return Double(v.totalFileAllocatedSize ?? v.fileAllocatedSize ?? 0)
        }
        guard let walker = FileManager.default.enumerator(at: url, includingPropertiesForKeys: Array(keys),
                                                          options: [], errorHandler: { _, _ in true }) else { return 0 }
        var total: Double = 0
        for case let file as URL in walker {
            if let v = try? file.resourceValues(forKeys: keys), v.isRegularFile == true {
                total += Double(v.totalFileAllocatedSize ?? v.fileAllocatedSize ?? 0)
            }
        }
        return total
    }

    /// "com.spotify.client" → "Spotify" when that app is installed; otherwise the folder name.
    nonisolated private static func displayName(forCache folder: String) -> String {
        if let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: folder) {
            return FileManager.default.displayName(atPath: appURL.path).replacingOccurrences(of: ".app", with: "")
        }
        return folder
    }
}

// MARK: - Views

/// Main window: what can be freed, and the button that opens the cleanup window.
struct CleanupCard: View {
    @ObservedObject private var cleaner = Cleaner.shared
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(icon: "sparkles", title: L("Disk cleanup"), colors: Palette.disk)
            Group {
                if cleaner.scanning {
                    HStack(spacing: 8) { ProgressView().controlSize(.small); Text(L("Scanning…")) }
                } else if cleaner.scanned {
                    Text(L("%@ can be freed", fmtBytes(cleaner.totalSize, decimal: true)))
                        .font(.system(size: 20, weight: .bold, design: .rounded)).foregroundStyle(.white)
                } else {
                    Text(L("Find caches, logs, old installers and large files you can remove."))
                }
            }
            .font(.system(size: 12)).foregroundStyle(Palette.textDim)
            Spacer(minLength: 0)
            HStack(spacing: 10) {
                Button {
                    if !cleaner.scanned { cleaner.scan() }
                    openWindow(id: "cleanup")
                    NSApp.activate(ignoringOtherApps: true)
                } label: {
                    Label(cleaner.scanned ? L("Review…") : L("Scan"), systemImage: "magnifyingglass")
                }
                .controlSize(.small)
                Spacer(minLength: 0)
                Link(destination: byteBroomURL) {
                    // Falls back to the bare name when the card is narrow.
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 3) {
                            Text(L("Deeper cleanup: ByteBroom"))
                            Image(systemName: "arrow.up.right").font(.system(size: 8, weight: .bold))
                        }
                        HStack(spacing: 3) {
                            Text("ByteBroom")
                            Image(systemName: "arrow.up.right").font(.system(size: 8, weight: .bold))
                        }
                    }
                    .font(.system(size: 11, weight: .medium)).foregroundStyle(Palette.cpu[0].opacity(0.9))
                    .lineLimit(1)
                }
                .buttonStyle(.plain)
                .help(byteBroomURL.absoluteString)
            }
        }
        .card()
    }
}

struct CleanupView: View {
    @ObservedObject private var cleaner = Cleaner.shared

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(L("Disk cleanup")).font(.system(size: 18, weight: .bold, design: .rounded)).foregroundStyle(.white)
                    Text(L("macOS may ask for access to Desktop, Documents and Downloads while scanning."))
                        .font(.system(size: 11)).foregroundStyle(Palette.textFaint)
                }
                Spacer()
                Button { cleaner.scan() } label: { Label(L("Scan again"), systemImage: "arrow.clockwise") }
                    .controlSize(.small).disabled(cleaner.scanning)
            }
            .padding(18)

            ScrollView {
                VStack(spacing: 12) {
                    if cleaner.scanning {
                        HStack(spacing: 8) { ProgressView().controlSize(.small); Text(L("Scanning…")) }
                            .font(.system(size: 12)).foregroundStyle(Palette.textDim).padding(.top, 40)
                    } else if cleaner.scanned && cleaner.items.isEmpty {
                        Text(L("Nothing to clean up.")).font(.system(size: 12)).foregroundStyle(Palette.textDim).padding(.top, 40)
                    } else {
                        ForEach(CleanupCategory.allCases) { category in
                            let list = cleaner.items(in: category)
                            if !list.isEmpty { section(category, list) }
                        }
                    }
                    if !cleaner.scanning {
                        ByteBroomPromo().card(padding: 14).fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(.horizontal, 18).padding(.bottom, 12)
            }

            Divider().overlay(Color.white.opacity(0.08))
            HStack(spacing: 12) {
                if let text = cleaner.message {
                    Text(text).font(.system(size: 11.5)).foregroundStyle(Palette.textDim).lineLimit(2)
                }
                Spacer()
                Button { cleaner.cleanSelected() } label: {
                    Text(L("Clean Up %@", fmtBytes(cleaner.selectedSize, decimal: true)))
                }
                .keyboardShortcut(.defaultAction)
                .disabled(cleaner.selected.isEmpty || cleaner.scanning)
            }
            .padding(14)
        }
        .frame(minWidth: 560, minHeight: 480)
        .background(LinearGradient(colors: [Palette.bgTop, Palette.bgBottom], startPoint: .top, endPoint: .bottom).ignoresSafeArea())
    }

    private func section(_ category: CleanupCategory, _ list: [CleanupItem]) -> some View {
        let total = list.reduce(0) { $0 + $1.size }
        let allOn = list.allSatisfy { cleaner.selected.contains($0.url) }
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Toggle("", isOn: Binding(get: { allOn }, set: { on in
                    for item in list { if on { cleaner.selected.insert(item.url) } else { cleaner.selected.remove(item.url) } }
                }))
                .labelsHidden().toggleStyle(.checkbox)
                Image(systemName: category.icon).foregroundStyle(Palette.disk[0]).frame(width: 18)
                VStack(alignment: .leading, spacing: 1) {
                    Text(category.title).font(.system(size: 13, weight: .semibold)).foregroundStyle(.white)
                    Text(category.hint).font(.system(size: 11)).foregroundStyle(Palette.textFaint)
                }
                Spacer()
                Text(fmtBytes(total, decimal: true)).font(.system(size: 12.5, weight: .semibold)).monospacedDigit()
                    .foregroundStyle(.white.opacity(0.9))
            }
            ForEach(list) { item in
                HStack(spacing: 8) {
                    Toggle("", isOn: Binding(get: { cleaner.selected.contains(item.url) }, set: { _ in cleaner.toggle(item) }))
                        .labelsHidden().toggleStyle(.checkbox)
                    Text(item.name).font(.system(size: 12)).foregroundStyle(.white.opacity(0.85))
                        .lineLimit(1).truncationMode(.middle)
                        .help(item.url.path)
                    Spacer(minLength: 6)
                    Text(fmtBytes(item.size, decimal: true)).font(.system(size: 11.5)).monospacedDigit()
                        .foregroundStyle(Palette.textDim)
                    Button { cleaner.reveal(item) } label: { Image(systemName: "magnifyingglass") }
                        .buttonStyle(.plain).foregroundStyle(.white.opacity(0.45))
                        .help(L("Show in Finder"))
                }
                .padding(.leading, 26)
            }
        }
        .card(padding: 12)
    }
}
