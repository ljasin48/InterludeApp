import Foundation
import UserNotifications

enum InterludeNotifications {
    static let categoryIdentifier = "interlude.reminder"
    static let snoozeHourAction = "interlude.snooze.hour"
    static let snoozeTodayAction = "interlude.snooze.today"
    static let interludeIDKey = "interludeID"
    /// Leave a few of iOS's 64 pending slots free.
    static let pendingBudget = 60

    static func prepare() {
        let hour = UNNotificationAction(identifier: snoozeHourAction, title: "Snooze for 1 hour", options: [])
        let today = UNNotificationAction(identifier: snoozeTodayAction, title: "Snooze for today", options: [])
        let category = UNNotificationCategory(
            identifier: categoryIdentifier,
            actions: [hour, today],
            intentIdentifiers: [],
            options: []
        )
        UNUserNotificationCenter.current().setNotificationCategories([category])
        requestAccess()
    }

    static func requestAccess() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    static func syncFromStore(completion: (() -> Void)? = nil) {
        sync(InterludeLibraryStore.loadInterludes(), completion: completion)
    }

    /// Repeating notifications for interludes that are always on. A weekday or time window gets individual notifications inside that window. Snoozed interludes resume when the snooze ends.
    static func sync(_ interludes: [SavedInterlude], completion: (() -> Void)? = nil) {
        if interludes.contains(where: \.isEnabled) {
            requestAccess()
        }
        let center = UNUserNotificationCenter.current()
        let now = Date()
        center.getPendingNotificationRequests { requests in
            let pending = requests.filter { $0.identifier.hasPrefix("interlude.") }
            var keep: Set<String> = []
            let enabled = interludes.filter(\.isEnabled)
            var remaining = pendingBudget
            for (index, interlude) in enabled.enumerated() {
                let leftover = enabled.count - index
                let slots = max(1, remaining / leftover)
                let used = schedule(interlude, now: now, slots: slots, pending: pending, keep: &keep, center: center)
                remaining = max(0, remaining - used)
            }
            let stale = pending.map(\.identifier).filter { !keep.contains($0) }
            if !stale.isEmpty {
                center.removePendingNotificationRequests(withIdentifiers: stale)
            }
            completion?()
        }
    }

    @discardableResult
    private static func schedule(
        _ interlude: SavedInterlude,
        now: Date,
        slots: Int,
        pending: [UNNotificationRequest],
        keep: inout Set<String>,
        center: UNUserNotificationCenter
    ) -> Int {
        let intervalMinutes = max(interlude.repeatMinutes, 1)
        let interval = TimeInterval(intervalMinutes * 60)
        let identifier = identifier(for: interlude.id)
        if !interlude.isAlwaysActive {
            let earliest = interlude.isSnoozed(at: now) ? (interlude.snoozedUntil ?? now) : now
            let fires = interlude.upcomingActiveFires(after: earliest, count: slots)
            scheduleFires(fires, for: interlude, identifier: identifier, pending: pending, keep: &keep, center: center)
            return fires.count
        }
        if let startMinute = interlude.startMinute {
            let earliest = interlude.isSnoozed(at: now) ? (interlude.snoozedUntil ?? now) : now
            let marks = InterludeSchedule.dailyMarks(intervalMinutes: intervalMinutes, startMinute: startMinute)
            if !interlude.isSnoozed(at: now), let marks, marks.count <= slots {
                scheduleMarks(marks, for: interlude, identifier: identifier, now: now, pending: pending, keep: &keep, center: center)
                return marks.count
            }
            let fires = InterludeSchedule.upcomingFires(
                startMinute: startMinute,
                intervalMinutes: intervalMinutes,
                after: earliest,
                count: slots
            )
            scheduleFires(fires, for: interlude, identifier: identifier, pending: pending, keep: &keep, center: center)
            return fires.count
        }

        guard interlude.isSnoozed(at: now), let until = interlude.snoozedUntil else {
            if let existing = pending.first(where: { $0.identifier == identifier }),
               matchesRepeating(existing, interlude: interlude, seconds: interval),
               (existing.trigger as? UNTimeIntervalNotificationTrigger)?.nextTriggerDate().map({ $0 > now }) ?? false {
                keep.insert(identifier)
                return 1
            }
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(interval, 60), repeats: true)
            center.add(UNNotificationRequest(identifier: identifier, content: content(for: interlude), trigger: trigger))
            keep.insert(identifier)
            return 1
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
        return fires.count
    }

    private static func scheduleMarks(
        _ marks: [InterludeSchedule.ClockMark],
        for interlude: SavedInterlude,
        identifier: String,
        now: Date,
        pending: [UNNotificationRequest],
        keep: inout Set<String>,
        center: UNUserNotificationCenter
    ) {
        for mark in marks {
            let id = markIdentifier(identifier, mark: mark)
            if let existing = pending.first(where: { $0.identifier == id }),
               matchesMark(existing, mark: mark, interlude: interlude),
               (existing.trigger as? UNCalendarNotificationTrigger)?.nextTriggerDate().map({ $0 > now }) ?? false {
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
               matchesFire(existing, at: fire, interlude: interlude) {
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

    private static func matchesMark(_ request: UNNotificationRequest, mark: InterludeSchedule.ClockMark, interlude: SavedInterlude) -> Bool {
        guard let trigger = request.trigger as? UNCalendarNotificationTrigger, trigger.repeats else { return false }
        let components = trigger.dateComponents
        return components.hour == mark.hour
            && components.minute == mark.minute
            && matchesContent(request, interlude: interlude)
    }

    private static func matchesRepeating(_ request: UNNotificationRequest, interlude: SavedInterlude, seconds: TimeInterval) -> Bool {
        guard let trigger = request.trigger as? UNTimeIntervalNotificationTrigger else { return false }
        return trigger.repeats
            && abs(trigger.timeInterval - seconds) < 1.5
            && matchesContent(request, interlude: interlude)
    }

    private static func matchesFire(_ request: UNNotificationRequest, at fire: Date, interlude: SavedInterlude) -> Bool {
        guard let trigger = request.trigger as? UNTimeIntervalNotificationTrigger,
              !trigger.repeats,
              let upcoming = trigger.nextTriggerDate() else {
            return false
        }
        return abs(upcoming.timeIntervalSince(fire)) < 2
            && matchesContent(request, interlude: interlude)
    }

    private static func matchesContent(_ request: UNNotificationRequest, interlude: SavedInterlude) -> Bool {
        request.content.title == interlude.name
            && request.content.body == ""
            && request.content.categoryIdentifier == categoryIdentifier
            && (request.content.userInfo[interludeIDKey] as? String) == interlude.id.uuidString
    }

    private static func content(for interlude: SavedInterlude) -> UNMutableNotificationContent {
        let content = UNMutableNotificationContent()
        content.title = interlude.name
        content.sound = .default
        content.categoryIdentifier = categoryIdentifier
        content.userInfo = [interludeIDKey: interlude.id.uuidString]
        return content
    }

    static func identifier(for id: UUID) -> String {
        "interlude.\(id.uuidString)"
    }

    static func handleSnoozeAction(_ identifier: String, interludeID: UUID, at date: Date = Date()) {
        var interludes = InterludeLibraryStore.loadInterludes()
        guard let index = interludes.firstIndex(where: { $0.id == interludeID }) else { return }
        switch identifier {
        case snoozeHourAction:
            interludes[index].snooze(.oneHour, at: date)
        case snoozeTodayAction:
            interludes[index].snooze(.restOfToday, at: date)
        default:
            return
        }
        InterludeLibraryStore.save(interludes)
        sync(interludes)
        NotificationCenter.default.post(name: .interludeLibraryDidChange, object: nil)
    }
}

extension Notification.Name {
    static let interludeLibraryDidChange = Notification.Name("com.loganjasin.Interlude.libraryDidChange")
}
