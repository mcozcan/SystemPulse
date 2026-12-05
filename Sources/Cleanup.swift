// Disk cleanup lives in ByteBroom, the same maker's disk cleaner (large files, junk,
// duplicates, for Mac, Windows and Linux). SystemPulse does not scan the disk itself:
// this card opens ByteBroom when it is installed, or its download page.
import SwiftUI
import AppKit

let byteBroomBundleID = "com.mcozcan.bytebroom"

struct CleanupCard: View {
    @ObservedObject private var settings = MenuBarSettings.shared

    var body: some View {
        let installed = NSWorkspace.shared.urlForApplication(withBundleIdentifier: byteBroomBundleID)
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(icon: "sparkles", title: L("Disk cleanup"), colors: Palette.disk)
            HStack(alignment: .top, spacing: 12) {
                ByteBroomIcon(size: 40)
                VStack(alignment: .leading, spacing: 2) {
                    Text("ByteBroom").font(.system(size: 14, weight: .semibold)).foregroundStyle(.white)
                    Text(L("Find large files, junk and duplicates and free up disk space. Free, for Mac, Windows and Linux."))
                        .font(.system(size: 11.5)).foregroundStyle(Palette.textDim)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 0)
            Button {
                if let app = installed {
                    NSWorkspace.shared.openApplication(at: app, configuration: NSWorkspace.OpenConfiguration())
                } else {
                    NSWorkspace.shared.open(byteBroomURL)
                }
            } label: {
                Label(installed != nil ? L("Open ByteBroom") : L("Get ByteBroom"),
                      systemImage: installed != nil ? "arrow.up.forward.app" : "arrow.down.circle")
            }
            .controlSize(.small)
            .help(installed?.path ?? byteBroomURL.absoluteString)
        }
        .card()
        .id(settings.language)
    }
}
