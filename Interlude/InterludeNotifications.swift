import Foundation
import UserNotifications

enum InterludeNotifications {
    static func requestAccess() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    /// Repeating notifications for interludes that are always on. A weekday or time window gets individual notifications inside that window. Snoozed interludes resume when the snooze ends.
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
        let intervalMinutes = max(interlude.repeatMinutes, 1)
        let interval = TimeInterval(intervalMinutes * 60)
        let identifier = identifier(for: interlude.id)
        if !interlude.isAlwaysActive {
            let earliest = interlude.isSnoozed(at: now) ? (interlude.snoozedUntil ?? now) : now
            let fires = interlude.upcomingActiveFires(after: earliest, count: slots)
            scheduleFires(fires, for: interlude, identifier: identifier, pending: pending, keep: &keep, center: center)
            return
        }
        if let startMinute = interlude.startMinute {
            let earliest = interlude.isSnoozed(at: now) ? (interlude.snoozedUntil ?? now) : now
            let startAt = InterludeSchedule.nextClockMinute(startMinute, after: earliest)
            let marks = InterludeSchedule.dailyMarks(intervalMinutes: intervalMinutes, startMinute: startMinute)
            let marksMatchStart = marks.flatMap { InterludeSchedule.soonest($0, after: earliest) }
                .map { abs($0.timeIntervalSince(startAt)) < 2 } ?? false
            if !interlude.isSnoozed(at: now), let marks, marks.count <= slots, marksMatchStart {
                scheduleMarks(marks, for: interlude, identifier: identifier, pending: pending, keep: &keep, center: center)
                return
            }
            let fires = InterludeSchedule.upcomingFires(
                startMinute: startMinute,
                intervalMinutes: intervalMinutes,
                after: earliest,
                count: slots
            )
            scheduleFires(fires, for: interlude, identifier: identifier, pending: pending, keep: &keep, center: center)
            return
        }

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
        var fires: [Date] = []
        for index in 0..<slots {
            fires.append(next.addingTimeInterval(interval * Double(index)))
        }
        scheduleFires(fires, for: interlude, identifier: identifier, pending: pending, keep: &keep, center: center)
    }

    private static func scheduleMarks(
        _ marks: [InterludeSchedule.ClockMark],
        for interlude: SavedInterlude,
        identifier: String,
        pending: [UNNotificationRequest],
        keep: inout Set<String>,
        center: UNUserNotificationCenter
    ) {
        for mark in marks {
            let id = markIdentifier(identifier, mark: mark)
            if let existing = pending.first(where: { $0.identifier == id }),
               matchesMark(existing, mark: mark, name: interlude.name, body: interlude.detail) {
                keep.insert(id)
                continue
            }
            var components = DateComponents()
            components.calendar = Calendar.current
            if let hour = mark.hour {
                components.hour = hour
            }
            components.minute = mark.minute
            components.second = 0
            let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: true)
            center.add(UNNotificationRequest(identifier: id, content: content(for: interlude), trigger: trigger))
            keep.insert(id)
        }
    }

    private static func scheduleFires(
        _ fires: [Date],
        for interlude: SavedInterlude,
        identifier: String,
        pending: [UNNotificationRequest],
        keep: inout Set<String>,
        center: UNUserNotificationCenter
    ) {
        for (index, fire) in fires.enumerated() {
            let id = "\(identifier).\(index)"
            if let existing = pending.first(where: { $0.identifier == id }),
               matchesFire(existing, at: fire, name: interlude.name, body: interlude.detail) {
                keep.insert(id)
                continue
            }
            let delay = max(1, fire.timeIntervalSinceNow)
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: delay, repeats: false)
            center.add(UNNotificationRequest(identifier: id, content: content(for: interlude), trigger: trigger))
            keep.insert(id)
        }
    }

    private static func markIdentifier(_ identifier: String, mark: InterludeSchedule.ClockMark) -> String {
        if let hour = mark.hour {
            return "\(identifier).h\(hour)m\(mark.minute)"
        }
        return "\(identifier).m\(mark.minute)"
    }

    private static func matchesMark(_ request: UNNotificationRequest, mark: InterludeSchedule.ClockMark, name: String, body: String) -> Bool {
        guard let trigger = request.trigger as? UNCalendarNotificationTrigger, trigger.repeats else { return false }
        let components = trigger.dateComponents
        return components.hour == mark.hour
            && components.minute == mark.minute
            && request.content.title == name
            && request.content.body == body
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

    /// Anchors for immediate intervals, taken from the repeating alert already on the system.
    static func storedPhaseAnchors(matching interludes: [SavedInterlude], completion: @escaping @MainActor ([UUID: Date]) -> Void) {
        UNUserNotificationCenter.current().getPendingNotificationRequests { requests in
            var anchors: [UUID: Date] = [:]
            for interlude in interludes where interlude.startMinute == nil && interlude.isAlwaysActive && interlude.isEnabled {
                let id = identifier(for: interlude.id)
                guard let request = requests.first(where: { $0.identifier == id }),
                      let trigger = request.trigger as? UNTimeIntervalNotificationTrigger,
                      trigger.repeats,
                      let next = trigger.nextTriggerDate() else {
                    continue
                }
                let interval = TimeInterval(max(interlude.repeatMinutes, 1) * 60)
                anchors[interlude.id] = next.addingTimeInterval(-interval)
            }
            Task { @MainActor in
                completion(anchors)
            }
        }
    }
}
