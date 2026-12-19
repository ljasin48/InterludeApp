import SwiftUI

enum DaylightTheme {
    static let pine = Color(red: 0.09, green: 0.38, blue: 0.34)
    static let mist = Color(red: 0.72, green: 0.90, blue: 0.84)
    static let cream = Color(red: 0.99, green: 0.94, blue: 0.86)
    static let apricot = Color(red: 0.96, green: 0.78, blue: 0.58)
    static let deepSea = Color(red: 0.07, green: 0.16, blue: 0.18)
    static let dusk = Color(red: 0.18, green: 0.12, blue: 0.24)

    static let leaf = Color(red: 0.16, green: 0.62, blue: 0.40)
    static let amber = Color(red: 0.90, green: 0.52, blue: 0.16)
    static let sky = Color(red: 0.24, green: 0.48, blue: 0.86)
    static let water = Color(red: 0.12, green: 0.62, blue: 0.74)
    static let rose = Color(red: 0.78, green: 0.36, blue: 0.52)
    static let lilac = Color(red: 0.55, green: 0.40, blue: 0.78)
    static let tomato = Color(red: 0.82, green: 0.35, blue: 0.28)

    static func backgroundColors(for colorScheme: ColorScheme) -> [Color] {
        colorScheme == .dark ? [deepSea, dusk] : [cream, apricot.opacity(0.55), mist]
    }

    static func titleColor(for colorScheme: ColorScheme) -> Color {
        colorScheme == .dark ? mist : pine
    }

    static func detailColor(_ tint: Color, for colorScheme: ColorScheme) -> Color {
        colorScheme == .dark ? tint.mix(with: .white, by: 0.62) : tint
    }

    static func color(named name: String) -> Color {
        switch name {
        case "leaf": leaf
        case "amber": amber
        case "sky": sky
        case "water": water
        case "rose": rose
        case "lilac": lilac
        case "tomato": tomato
        case "mist": mist
        default: pine
        }
    }

    static let swatches: [DaylightSwatch] = [
        DaylightSwatch(name: "tomato", color: tomato),
        DaylightSwatch(name: "amber", color: amber),
        DaylightSwatch(name: "leaf", color: leaf),
        DaylightSwatch(name: "pine", color: pine),
        DaylightSwatch(name: "water", color: water),
        DaylightSwatch(name: "sky", color: sky),
        DaylightSwatch(name: "lilac", color: lilac),
        DaylightSwatch(name: "rose", color: rose),
    ]
}

struct DaylightSwatch: Identifiable {
    let name: String
    let color: Color
    var id: String { name }
}

enum InterludeIcon {
    static func isEmoji(_ value: String) -> Bool {
        value.unicodeScalars.contains { !$0.isASCII }
    }

    static func firstEmoji(in value: String) -> String? {
        for cluster in value {
            let piece = String(cluster)
            if isEmoji(piece) {
                return piece
            }
        }
        return nil
    }
}

enum InterludeSymbol {
    static let options = [
        "slider.horizontal.3",
        "figure.walk",
        "cup.and.saucer",
        "eye",
        "lungs",
        "drop.fill",
        "fork.knife",
        "figure.flexibility",
        "timer",
        "book",
        "laptopcomputer",
        "moon",
        "sun.max",
        "heart",
        "leaf",
        "flame",
        "bell",
        "pencil",
        "music.note",
        "bed.double",
        "brain.head.profile",
        "dumbbell",
        "figure.mind.and.body",
        "star",
    ]
}

enum InterludeSnooze: Equatable {
    case oneHour
    case restOfToday

    func endDate(from date: Date, calendar: Calendar = .current) -> Date {
        switch self {
        case .oneHour:
            return date.addingTimeInterval(60 * 60)
        case .restOfToday:
            let start = calendar.startOfDay(for: date)
            return calendar.date(byAdding: .day, value: 1, to: start) ?? date.addingTimeInterval(24 * 60 * 60)
        }
    }
}

struct SavedInterlude: Identifiable {
    let id: UUID
    var name: String
    var symbolName: String
    var tint: Color
    var tintName: String
    /// Minutes between notifications.
    var repeatMinutes: Int
    /// Minute past the hour when the interval begins. Nil starts immediately.
    var startMinute: Int?
    var isEnabled = true
    var snoozedUntil: Date?
    /// Calendar weekdays that can notify. 1 is Sunday through 7 Saturday. Empty never notifies.
    var activeWeekdays: Set<Int>
    /// Minutes from midnight when the window opens. Equal to the end covers the whole day.
    var activeStartMinutes: Int
    /// Minutes from midnight when the window closes. Earlier than the start wraps past midnight.
    var activeEndMinutes: Int
    /// When an immediate interval began. The first alert is one interval after this.
    var phaseAnchor: Date

    init(
        id: UUID = UUID(),
        name: String,
        symbolName: String,
        tint: Color,
        tintName: String = "pine",
        repeatMinutes: Int,
        startMinute: Int? = nil,
        isEnabled: Bool = true,
        snoozedUntil: Date? = nil,
        activeWeekdays: Set<Int> = [1, 2, 3, 4, 5, 6, 7],
        activeStartMinutes: Int = 0,
        activeEndMinutes: Int = 0,
        phaseAnchor: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.symbolName = symbolName
        self.tint = tint
        self.tintName = tintName
        self.repeatMinutes = InterludeSchedule.normalized(repeatMinutes)
        self.startMinute = InterludeSchedule.normalizedStart(startMinute)
        self.isEnabled = isEnabled
        self.snoozedUntil = snoozedUntil
        self.activeWeekdays = activeWeekdays.filter { (1...7).contains($0) }
        self.activeStartMinutes = Self.dayMinute(activeStartMinutes)
        self.activeEndMinutes = Self.dayMinute(activeEndMinutes)
        self.phaseAnchor = phaseAnchor
    }

    var detail: String {
        InterludeSchedule.phrase(every: repeatMinutes, startingAt: startMinute)
    }

    /// Every weekday, with the same start and end, stays on around the clock.
    var isAlwaysActive: Bool {
        activeWeekdays.count == 7 && activeStartMinutes == activeEndMinutes
    }

    func isSnoozed(at date: Date) -> Bool {
        guard let snoozedUntil else { return false }
        return date < snoozedUntil
    }

    func isSnoozedForRestOfToday(at date: Date, calendar: Calendar = .current) -> Bool {
        guard isSnoozed(at: date), let snoozedUntil else { return false }
        let midnight = InterludeSnooze.restOfToday.endDate(from: date, calendar: calendar)
        return abs(snoozedUntil.timeIntervalSince(midnight)) < 1
    }

    func isWithinActiveHours(at date: Date, calendar: Calendar = .current) -> Bool {
        if activeWeekdays.isEmpty { return false }
        let weekday = calendar.component(.weekday, from: date)
        if activeStartMinutes == activeEndMinutes {
            return activeWeekdays.contains(weekday)
        }
        let minuteOfDay = calendar.component(.hour, from: date) * 60 + calendar.component(.minute, from: date)
        if activeEndMinutes > activeStartMinutes {
            return activeWeekdays.contains(weekday)
                && minuteOfDay >= activeStartMinutes
                && minuteOfDay < activeEndMinutes
        }
        if minuteOfDay >= activeStartMinutes {
            return activeWeekdays.contains(weekday)
        }
        if minuteOfDay < activeEndMinutes {
            let previous = weekday == 1 ? 7 : weekday - 1
            return activeWeekdays.contains(previous)
        }
        return false
    }

    /// Enabled interludes notify on their interval unless they are snoozed or outside their hours.
    func shouldNotify(at date: Date) -> Bool {
        isEnabled && !isSnoozed(at: date) && isWithinActiveHours(at: date)
    }

    /// Interval hits that fall inside the weekday and time window.
    func upcomingActiveFires(after date: Date, count: Int, calendar: Calendar = .current) -> [Date] {
        guard count > 0, !activeWeekdays.isEmpty else { return [] }
        let interval = TimeInterval(max(repeatMinutes, 1) * 60)
        var next: Date
        if let startMinute {
            next = InterludeSchedule.nextAlignedFire(
                startMinute: startMinute,
                intervalMinutes: repeatMinutes,
                after: date,
                calendar: calendar
            )
        } else {
            next = Self.nextPhaseFire(anchor: phaseAnchor, interval: interval, after: date)
        }
        var fires: [Date] = []
        fires.reserveCapacity(count)
        for _ in 0..<20_000 {
            if fires.count == count { break }
            if isWithinActiveHours(at: next, calendar: calendar) {
                fires.append(next)
            }
            next = next.addingTimeInterval(interval)
        }
        return fires
    }

    /// The next alert. Immediate intervals keep the phase that began at `phaseAnchor`.
    func nextTrigger(after date: Date, calendar: Calendar = .current) -> Date? {
        guard isEnabled, !activeWeekdays.isEmpty else { return nil }
        let earliest = isSnoozed(at: date) ? (snoozedUntil ?? date) : date
        if isAlwaysActive {
            if let startMinute {
                return InterludeSchedule.upcomingFires(
                    startMinute: startMinute,
                    intervalMinutes: repeatMinutes,
                    after: earliest,
                    count: 1,
                    calendar: calendar
                ).first
            }
            let interval = TimeInterval(max(repeatMinutes, 1) * 60)
            return Self.nextPhaseFire(anchor: phaseAnchor, interval: interval, after: earliest)
        }
        return upcomingActiveFires(after: earliest, count: 1, calendar: calendar).first
    }

    static func nextPhaseFire(anchor: Date, interval: TimeInterval, after date: Date) -> Date {
        let interval = max(interval, 1)
        let elapsed = date.timeIntervalSince(anchor)
        let steps = Int(elapsed / interval) + 1
        return anchor.addingTimeInterval(interval * Double(max(steps, 1)))
    }

    private static func dayMinute(_ minutes: Int) -> Int {
        ((minutes % 1440) + 1440) % 1440
    }

    mutating func setEnabled(_ enabled: Bool) {
        let wasEnabled = isEnabled
        isEnabled = enabled
        if !enabled {
            snoozedUntil = nil
        } else if !wasEnabled {
            phaseAnchor = Date()
        }
    }

    /// Duration snooze. A stored 15-minute snooze from an older build still uses this date.
    mutating func snooze(for minutes: Int, at date: Date) {
        isEnabled = true
        snoozedUntil = date.addingTimeInterval(TimeInterval(max(minutes, 0) * 60))
    }

    mutating func snooze(_ option: InterludeSnooze, at date: Date, calendar: Calendar = .current) {
        isEnabled = true
        snoozedUntil = option.endDate(from: date, calendar: calendar)
    }

    mutating func endSnooze() {
        snoozedUntil = nil
        phaseAnchor = Date()
    }
}

enum InterludeSchedule {
    static let minuteStep = 5
    static let maxHours = 23

    static func minutes(hours: Int, minutePart: Int) -> Int {
        let hours = min(maxHours, max(0, hours))
        let snapped = Int((Double(minutePart) / Double(minuteStep)).rounded()) * minuteStep
        if snapped >= 60 {
            let extraHours = snapped / 60
            if hours + extraHours > maxHours {
                return maxHours * 60 + 55
            }
            return compose(hours: hours + extraHours, minutePart: snapped % 60)
        }
        return compose(hours: hours, minutePart: snapped)
    }

    static func normalized(_ minutes: Int) -> Int {
        let capped = max(0, minutes)
        return self.minutes(hours: capped / 60, minutePart: capped % 60)
    }

    static func everyPhrase(_ minutes: Int) -> String {
        let hours = minutes / 60
        let minutePart = minutes % 60
        if hours == 0 {
            if minutePart == 1 { return "Every minute" }
            return "Every \(minutePart) min"
        }
        if minutePart == 0 {
            return hours == 1 ? "Every hour" : "Every \(hours) hours"
        }
        let hourText = hours == 1 ? "1 hr" : "\(hours) hr"
        return "Every \(hourText) \(minutePart) min"
    }

    static func phrase(every minutes: Int, startingAt startMinute: Int?) -> String {
        let base = everyPhrase(minutes)
        guard let startMinute else { return base }
        return "\(base) at :\(String(format: "%02d", startMinute))"
    }

    static func normalizedStart(_ minute: Int?) -> Int? {
        guard let minute else { return nil }
        let snapped = Int((Double(minute) / Double(minuteStep)).rounded()) * minuteStep
        if snapped >= 60 { return 0 }
        return min(55, max(0, snapped))
    }

    struct ClockMark: Hashable {
        var hour: Int?
        var minute: Int
    }

    /// Clock times that repeat every day. Nil when the interval does not land on the same times each day.
    static func dailyMarks(intervalMinutes: Int, startMinute: Int) -> [ClockMark]? {
        let interval = max(intervalMinutes, 1)
        let day = 1440
        guard day % interval == 0 else { return nil }
        var hoursByMinute: [Int: Set<Int>] = [:]
        for step in 0..<(day / interval) {
            let total = (startMinute + step * interval) % day
            hoursByMinute[total % 60, default: []].insert(total / 60)
        }
        var marks: [ClockMark] = []
        for minute in hoursByMinute.keys.sorted() {
            let hours = hoursByMinute[minute] ?? []
            if hours.count == 24 {
                marks.append(ClockMark(hour: nil, minute: minute))
            } else {
                for hour in hours.sorted() {
                    marks.append(ClockMark(hour: hour, minute: minute))
                }
            }
        }
        return marks
    }

    /// Next fire on the repeating clock grid when the interval divides the day. Otherwise the next start minute.
    static func nextAlignedFire(
        startMinute: Int,
        intervalMinutes: Int,
        after date: Date,
        calendar: Calendar = .current
    ) -> Date {
        let interval = max(intervalMinutes, 1)
        if 1440 % interval == 0 {
            return nextGridFire(startMinute: startMinute, intervalMinutes: interval, after: date, calendar: calendar)
        }
        return nextClockMinute(startMinute, after: date, calendar: calendar)
    }

    static func upcomingFires(startMinute: Int, intervalMinutes: Int, after date: Date, count: Int, calendar: Calendar = .current) -> [Date] {
        guard count > 0 else { return [] }
        let interval = TimeInterval(max(intervalMinutes, 1) * 60)
        var next = nextAlignedFire(
            startMinute: startMinute,
            intervalMinutes: intervalMinutes,
            after: date,
            calendar: calendar
        )
        var fires: [Date] = []
        fires.reserveCapacity(count)
        for _ in 0..<count {
            fires.append(next)
            next = next.addingTimeInterval(interval)
        }
        return fires
    }

    /// The next time the clock shows this minute past the hour.
    static func nextClockMinute(_ minute: Int, after date: Date, calendar: Calendar = .current) -> Date {
        let minute = min(59, max(0, minute))
        let parts = calendar.dateComponents([.year, .month, .day, .hour], from: date)
        var target = DateComponents()
        target.year = parts.year
        target.month = parts.month
        target.day = parts.day
        target.hour = parts.hour
        target.minute = minute
        target.second = 0
        let thisHour = calendar.date(from: target) ?? date
        if thisHour > date {
            return thisHour
        }
        return calendar.date(byAdding: .hour, value: 1, to: thisHour) ?? thisHour.addingTimeInterval(3600)
    }

    static func soonest(_ marks: [ClockMark], after date: Date, calendar: Calendar = .current) -> Date? {
        marks.map { nextOccurrence($0, after: date, calendar: calendar) }.min()
    }

    /// Walks the daily grid that begins at `startMinute` minutes after midnight.
    private static func nextGridFire(
        startMinute: Int,
        intervalMinutes: Int,
        after date: Date,
        calendar: Calendar
    ) -> Date {
        let startMinute = min(59, max(0, startMinute))
        let interval = max(intervalMinutes, 1)
        var day = calendar.startOfDay(for: date)
        for _ in 0..<3 {
            var step = 0
            while true {
                let total = startMinute + step * interval
                guard let fire = calendar.date(byAdding: .minute, value: total, to: day) else { break }
                if fire > date { return fire }
                if total >= 1440 + startMinute { break }
                step += 1
                if step > 2_000 { break }
            }
            day = calendar.date(byAdding: .day, value: 1, to: day) ?? day.addingTimeInterval(86_400)
        }
        return date.addingTimeInterval(TimeInterval(interval * 60))
    }

    private static func nextOccurrence(_ mark: ClockMark, after date: Date, calendar: Calendar = .current) -> Date {
        guard let hour = mark.hour else {
            return nextClockMinute(mark.minute, after: date, calendar: calendar)
        }
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        var target = DateComponents()
        target.year = parts.year
        target.month = parts.month
        target.day = parts.day
        target.hour = hour
        target.minute = mark.minute
        target.second = 0
        let today = calendar.date(from: target) ?? date
        if today > date {
            return today
        }
        return calendar.date(byAdding: .day, value: 1, to: today) ?? today.addingTimeInterval(86400)
    }

    private static func compose(hours: Int, minutePart: Int) -> Int {
        let hours = min(maxHours, max(0, hours))
        var minutePart = min(55, max(0, minutePart))
        if hours == 0, minutePart == 0 {
            minutePart = minuteStep
        }
        return hours * 60 + minutePart
    }

    static func clock(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds.rounded(.up)))
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        let secs = total % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, secs)
        }
        return String(format: "%d:%02d", minutes, secs)
    }
}

struct InterludeTemplate: Identifiable {
    let name: String
    let symbolName: String
    let tintName: String
    let repeatMinutes: Int

    var id: String { name }

    var tint: Color { DaylightTheme.color(named: tintName) }

    var detail: String {
        InterludeSchedule.everyPhrase(repeatMinutes)
    }

    func makeInterlude() -> SavedInterlude {
        SavedInterlude(
            name: name,
            symbolName: symbolName,
            tint: tint,
            tintName: tintName,
            repeatMinutes: repeatMinutes
        )
    }
}

enum InterludeLibrary {
    static let suggestions: [InterludeTemplate] = [
        InterludeTemplate(name: "Stand up", symbolName: "figure.walk", tintName: "leaf", repeatMinutes: 45),
        InterludeTemplate(name: "Take a break", symbolName: "cup.and.saucer", tintName: "amber", repeatMinutes: 60),
        InterludeTemplate(name: "Look away", symbolName: "eye", tintName: "sky", repeatMinutes: 20),
        InterludeTemplate(name: "Breathe", symbolName: "lungs", tintName: "lilac", repeatMinutes: 60),
        InterludeTemplate(name: "Drink water", symbolName: "drop.fill", tintName: "water", repeatMinutes: 60),
        InterludeTemplate(name: "Stretch", symbolName: "figure.flexibility", tintName: "rose", repeatMinutes: 30),
    ]
}
