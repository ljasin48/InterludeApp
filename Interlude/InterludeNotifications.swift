import Foundation
import UserNotifications

enum InterludeNotifications {
    static func requestAccess() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    /// One repeating notification per active interlude. Snoozed interludes get a short run of notifications that starts when the snooze ends, so they resume if the app is not open.
    static func sync(_ interludes: [SavedInterlude]) {
        if interludes.contains(where: \.isEnabled) {
            requestAccess()
        }
        let center = UNUserNotificationCenter.current()
        let now = Date()
        let slots = max(1, 48 / max(interludes.filter(\.isEnabled).count, 1))
        center.getPendingNotificationRequests { requests in
            let pending = requests.filter { $0.identifier.hasPrefix("interlude.") }
            var keep: Set<String> = []
            for interlude in interludes where interlude.isEnabled {
                schedule(interlude, now: now, slots: slots, pending: pending, keep: &keep, center: center)
            }
            let stale = pending.map(\.identifier).filter { !keep.contains($0) }
            if !stale.isEmpty {
                center.removePendingNotificationRequests(withIdentifiers: stale)
            }
        }
    }

    private static func schedule(
        _ interlude: SavedInterlude,
        now: Date,
        slots: Int,
        pending: [UNNotificationRequest],
        keep: inout Set<String>,
        center: UNUserNotificationCenter
    ) {
        let interval = TimeInterval(max(interlude.repeatMinutes, 1) * 60)
        let identifier = identifier(for: interlude.id)
        guard interlude.isSnoozed(at: now), let until = interlude.snoozedUntil else {
            if let existing = pending.first(where: { $0.identifier == identifier }),
               matchesRepeating(existing, name: interlude.name, body: interlude.detail, seconds: interval) {
                keep.insert(identifier)
                return
            }
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: interval, repeats: true)
            center.add(UNNotificationRequest(identifier: identifier, content: content(for: interlude), trigger: trigger))
            keep.insert(identifier)
            return
        }

        var next = until
        if next.timeIntervalSince(now) < 1 {
            next = now.addingTimeInterval(interval)
        }
        for index in 0..<slots {
            let fire = next.addingTimeInterval(interval * Double(index))
            let id = "\(identifier).\(index)"
            if let existing = pending.first(where: { $0.identifier == id }),
               matchesFire(existing, at: fire, name: interlude.name, body: interlude.detail) {
                keep.insert(id)
                continue
            }
            let delay = max(1, fire.timeIntervalSince(now))
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: delay, repeats: false)
            center.add(UNNotificationRequest(identifier: id, content: content(for: interlude), trigger: trigger))
            keep.insert(id)
        }
    }

    private static func matchesRepeating(_ request: UNNotificationRequest, name: String, body: String, seconds: TimeInterval) -> Bool {
        guard let trigger = request.trigger as? UNTimeIntervalNotificationTrigger else { return false }
        return trigger.repeats
            && trigger.timeInterval == seconds
            && request.content.title == name
            && request.content.body == body
    }

    private static func matchesFire(_ request: UNNotificationRequest, at fire: Date, name: String, body: String) -> Bool {
        guard let trigger = request.trigger as? UNTimeIntervalNotificationTrigger,
              !trigger.repeats,
              let upcoming = trigger.nextTriggerDate() else {
            return false
        }
        return abs(upcoming.timeIntervalSince(fire)) < 2
            && request.content.title == name
            && request.content.body == body
    }

    private static func content(for interlude: SavedInterlude) -> UNMutableNotificationContent {
        let content = UNMutableNotificationContent()
        content.title = interlude.name
        content.body = interlude.detail
        content.sound = .default
        return content
    }

    private static func identifier(for id: UUID) -> String {
        "interlude.\(id.uuidString)"
    }
}
