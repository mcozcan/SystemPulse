// Threshold notifications.
import Foundation
import UserNotifications

@MainActor
final class Alerts: NSObject, UNUserNotificationCenterDelegate {
    static let shared = Alerts()
    /// Minimum time between two notifications of the same kind.
    private let cooldown: TimeInterval = 15 * 60
    private var lastFired: [String: Date] = [:]
    private var cpuTicks = 0
    private var tempTicks = 0

    func requestPermission() {
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        center.requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    /// Called once per second with fresh readings.
    func check(_ m: Monitor) {
        let s = MenuBarSettings.shared
        guard s.alertsEnabled else { cpuTicks = 0; tempTicks = 0; return }

        // CPU: must stay above the limit for 20 s, so short spikes don't notify.
        cpuTicks = s.alertCPU && m.cpu * 100 >= s.cpuLimit ? cpuTicks + 1 : 0
        if cpuTicks >= 20 {
            fire("cpu", L("High processor load"),
                 L("Processor has been above %@ for a while.", "\(Int(s.cpuLimit))%"))
            cpuTicks = 0
        }

        if let t = m.temps.cpu {
            tempTicks = s.alertTemp && t >= s.tempLimit ? tempTicks + 1 : 0
            if tempTicks >= 10 {
                fire("temp", L("High temperature"), L("Processor temperature reached %@.", fmtTemp(t)))
                tempTicks = 0
            }
        }

        if s.alertMem && m.mem.pressure >= 4 {
            fire("mem", L("Memory is almost full"), L("Memory pressure is critical. Closing some apps will help."))
        }

        if s.alertDisk && m.disk.total > 1 {
            let freePct = m.disk.free / m.disk.total * 100
            if freePct <= s.diskLimit {
                fire("disk", L("Disk is almost full"), L("Only %@ free.", fmtBytes(m.disk.free, decimal: true)))
            }
        }
    }

    private func fire(_ id: String, _ title: String, _ body: String) {
        let now = Date()
        if let last = lastFired[id], now.timeIntervalSince(last) < cooldown { return }
        lastFired[id] = now
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "systempulse.\(id)", content: content, trigger: nil))
    }

    /// Show banners even while SystemPulse is the frontmost app.
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                            withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound])
    }
}
