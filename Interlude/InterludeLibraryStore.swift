import Foundation
import WidgetKit

struct InterludeRecord: Codable, Identifiable {
    var id: UUID
    var name: String
    var symbolName: String
    var tintName: String
    var detail: String
    var repeatMinutes: Int
    var startMinute: Int?
    var isEnabled: Bool
    var snoozedUntil: Date?
    var activeWeekdays: [Int]
    var activeStartMinutes: Int
    var activeEndMinutes: Int
    var phaseAnchor: Date

    /// Older libraries stored a timer length here when repeatMinutes was 0.
    private var legacyDurationMinutes: Int?

    enum CodingKeys: String, CodingKey {
        case id, name, symbolName, tintName, detail, repeatMinutes, startMinute, isEnabled, snoozedUntil
        case activeWeekdays, activeStartMinutes, activeEndMinutes, phaseAnchor
        case legacyDurationMinutes = "durationMinutes"
    }

    init(
        id: UUID,
        name: String,
        symbolName: String,
        tintName: String,
        detail: String,
        repeatMinutes: Int,
        startMinute: Int?,
        isEnabled: Bool,
        snoozedUntil: Date?,
        activeWeekdays: [Int],
        activeStartMinutes: Int,
        activeEndMinutes: Int,
        phaseAnchor: Date
    ) {
        self.id = id
        self.name = name
        self.symbolName = symbolName
        self.tintName = tintName
        self.detail = detail
        self.repeatMinutes = repeatMinutes
        self.startMinute = startMinute
        self.isEnabled = isEnabled
        self.snoozedUntil = snoozedUntil
        self.activeWeekdays = activeWeekdays
        self.activeStartMinutes = activeStartMinutes
        self.activeEndMinutes = activeEndMinutes
        self.phaseAnchor = phaseAnchor
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        name = try container.decode(String.self, forKey: .name)
        symbolName = try container.decodeIfPresent(String.self, forKey: .symbolName) ?? "timer"
        tintName = try container.decodeIfPresent(String.self, forKey: .tintName) ?? "pine"
        detail = try container.decodeIfPresent(String.self, forKey: .detail) ?? ""
        repeatMinutes = try container.decodeIfPresent(Int.self, forKey: .repeatMinutes) ?? 0
        startMinute = try container.decodeIfPresent(Int.self, forKey: .startMinute)
        legacyDurationMinutes = try container.decodeIfPresent(Int.self, forKey: .legacyDurationMinutes)
        isEnabled = try container.decodeIfPresent(Bool.self, forKey: .isEnabled) ?? true
        snoozedUntil = try container.decodeIfPresent(Date.self, forKey: .snoozedUntil)
        if let days = try container.decodeIfPresent([Int].self, forKey: .activeWeekdays) {
            activeWeekdays = days.filter { (1...7).contains($0) }
        } else {
            activeWeekdays = Array(1...7)
        }
        activeStartMinutes = Self.dayMinute(try container.decodeIfPresent(Int.self, forKey: .activeStartMinutes) ?? 0)
        activeEndMinutes = Self.dayMinute(try container.decodeIfPresent(Int.self, forKey: .activeEndMinutes) ?? 0)
        phaseAnchor = try container.decodeIfPresent(Date.self, forKey: .phaseAnchor) ?? Date()
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(name, forKey: .name)
        try container.encode(symbolName, forKey: .symbolName)
        try container.encode(tintName, forKey: .tintName)
        try container.encode(detail, forKey: .detail)
        try container.encode(repeatMinutes, forKey: .repeatMinutes)
        try container.encodeIfPresent(startMinute, forKey: .startMinute)
        try container.encode(isEnabled, forKey: .isEnabled)
        try container.encode(snoozedUntil, forKey: .snoozedUntil)
        try container.encode(activeWeekdays, forKey: .activeWeekdays)
        try container.encode(activeStartMinutes, forKey: .activeStartMinutes)
        try container.encode(activeEndMinutes, forKey: .activeEndMinutes)
        try container.encode(phaseAnchor, forKey: .phaseAnchor)
    }

    private static func dayMinute(_ minutes: Int) -> Int {
        ((minutes % 1440) + 1440) % 1440
    }

    /// Timers had no repeat, so their old length becomes the notification interval.
    var intervalMinutes: Int {
        let minutes = repeatMinutes > 0 ? repeatMinutes : (legacyDurationMinutes ?? 25)
        return InterludeSchedule.normalized(minutes)
    }
}

enum InterludeLibraryStore {
    static let suiteName = "group.com.loganjasin.Interlude"
    static let storageKey = "interludes"

    static func save(_ interludes: [SavedInterlude]) {
        let records = interludes.map { interlude in
            InterludeRecord(
                id: interlude.id,
                name: interlude.name,
                symbolName: interlude.symbolName,
                tintName: interlude.tintName,
                detail: interlude.detail,
                repeatMinutes: interlude.repeatMinutes,
                startMinute: interlude.startMinute,
                isEnabled: interlude.isEnabled,
                snoozedUntil: interlude.snoozedUntil,
                activeWeekdays: interlude.activeWeekdays.sorted(),
                activeStartMinutes: interlude.activeStartMinutes,
                activeEndMinutes: interlude.activeEndMinutes,
                phaseAnchor: interlude.phaseAnchor
            )
        }
        guard let data = try? JSONEncoder().encode(records) else { return }
        UserDefaults(suiteName: suiteName)?.set(data, forKey: storageKey)
        WidgetCenter.shared.reloadAllTimelines()
    }

    static func loadInterludes() -> [SavedInterlude] {
        guard let data = UserDefaults(suiteName: suiteName)?.data(forKey: storageKey),
              let records = try? JSONDecoder().decode([InterludeRecord].self, from: data) else {
            return []
        }
        return records.map { record in
            SavedInterlude(
                id: record.id,
                name: record.name,
                symbolName: record.symbolName,
                tint: DaylightTheme.color(named: record.tintName),
                tintName: record.tintName,
                repeatMinutes: record.intervalMinutes,
                startMinute: record.startMinute,
                isEnabled: record.isEnabled,
                snoozedUntil: record.snoozedUntil.flatMap { $0 > Date() ? $0 : nil },
                activeWeekdays: Set(record.activeWeekdays),
                activeStartMinutes: record.activeStartMinutes,
                activeEndMinutes: record.activeEndMinutes,
                phaseAnchor: record.phaseAnchor
            )
        }
    }
}
