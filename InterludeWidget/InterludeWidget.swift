import WidgetKit
import SwiftUI

struct WidgetInterlude: Decodable, Identifiable {
    var id: UUID
    var name: String
    var symbolName: String
    var tintName: String
    var detail: String
    var isEnabled: Bool?
    var snoozedUntil: Date?
    var activeWeekdays: Set<Int>
    var activeStartMinutes: Int
    var activeEndMinutes: Int
    var repeatMinutes: Int
    var startMinute: Int?
    var phaseAnchor: Date

    init(
        id: UUID,
        name: String,
        symbolName: String,
        tintName: String,
        detail: String,
        isEnabled: Bool? = true,
        snoozedUntil: Date? = nil,
        activeWeekdays: Set<Int> = [1, 2, 3, 4, 5, 6, 7],
        activeStartMinutes: Int = 0,
        activeEndMinutes: Int = 0,
        repeatMinutes: Int = 20,
        startMinute: Int? = nil,
        phaseAnchor: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.symbolName = symbolName
        self.tintName = tintName
        self.detail = detail
        self.isEnabled = isEnabled
        self.snoozedUntil = snoozedUntil
        self.activeWeekdays = activeWeekdays.filter { (1...7).contains($0) }
        self.activeStartMinutes = Self.dayMinute(activeStartMinutes)
        self.activeEndMinutes = Self.dayMinute(activeEndMinutes)
        self.repeatMinutes = max(repeatMinutes, 1)
        self.startMinute = startMinute
        self.phaseAnchor = phaseAnchor
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        name = try container.decode(String.self, forKey: .name)
        symbolName = try container.decodeIfPresent(String.self, forKey: .symbolName) ?? "circle"
        tintName = try container.decodeIfPresent(String.self, forKey: .tintName) ?? "pine"
        detail = try container.decodeIfPresent(String.self, forKey: .detail) ?? ""
        isEnabled = try container.decodeIfPresent(Bool.self, forKey: .isEnabled)
        snoozedUntil = try container.decodeIfPresent(Date.self, forKey: .snoozedUntil)
        if let days = try container.decodeIfPresent([Int].self, forKey: .activeWeekdays) {
            activeWeekdays = Set(days.filter { (1...7).contains($0) })
        } else {
            activeWeekdays = [1, 2, 3, 4, 5, 6, 7]
        }
        activeStartMinutes = Self.dayMinute(try container.decodeIfPresent(Int.self, forKey: .activeStartMinutes) ?? 0)
        activeEndMinutes = Self.dayMinute(try container.decodeIfPresent(Int.self, forKey: .activeEndMinutes) ?? 0)
        repeatMinutes = max(try container.decodeIfPresent(Int.self, forKey: .repeatMinutes) ?? 25, 1)
        startMinute = try container.decodeIfPresent(Int.self, forKey: .startMinute)
        phaseAnchor = try container.decodeIfPresent(Date.self, forKey: .phaseAnchor) ?? Date()
    }

    func isAvailable(at date: Date) -> Bool {
        if isEnabled == false { return false }
        if let snoozedUntil, snoozedUntil > date { return false }
        return isInsideWindow(at: date)
    }

    /// Elapsed fraction of the current interval. The bar fills as the alert gets closer.
    func fillFraction(at date: Date) -> Double {
        guard let next = nextTrigger(after: date) else { return 0 }
        let remaining = next.timeIntervalSince(date)
        guard remaining.isFinite, remaining > 0 else { return 1 }
        let interval = TimeInterval(max(repeatMinutes, 1) * 60)
        return 1 - min(1, remaining / max(interval, remaining))
    }

    func nextTrigger(after date: Date, calendar: Calendar = .current) -> Date? {
        guard isEnabled != false, !activeWeekdays.isEmpty else { return nil }
        let earliest = snoozedUntil.flatMap { $0 > date ? $0 : nil } ?? date
        let interval = TimeInterval(max(repeatMinutes, 1) * 60)
        let alwaysOn = activeWeekdays.count == 7 && activeStartMinutes == activeEndMinutes
        if alwaysOn, let startMinute {
            return Self.nextAlignedFire(
                startMinute: startMinute,
                intervalMinutes: repeatMinutes,
                after: earliest,
                calendar: calendar
            )
        }
        var next = startMinute.map {
            Self.nextAlignedFire(
                startMinute: $0,
                intervalMinutes: repeatMinutes,
                after: earliest,
                calendar: calendar
            )
        } ?? Self.nextPhaseFire(anchor: phaseAnchor, interval: interval, after: earliest)
        if alwaysOn { return next }
        for _ in 0..<20_000 {
            if isInsideWindow(at: next, calendar: calendar) { return next }
            next = next.addingTimeInterval(interval)
        }
        return nil
    }

    func nextWindowChange(after date: Date, calendar: Calendar = .current) -> Date? {
        let alwaysOn = activeWeekdays.count == 7 && activeStartMinutes == activeEndMinutes
        if alwaysOn || activeWeekdays.isEmpty { return nil }
        let day = calendar.startOfDay(for: date)
        var soonest: Date?
        for offset in 0..<8 {
            guard let startDay = calendar.date(byAdding: .day, value: offset, to: day) else { continue }
            for minutes in [activeStartMinutes, activeEndMinutes] {
                guard let mark = calendar.date(byAdding: .minute, value: minutes, to: startDay), mark > date else { continue }
                if let current = soonest {
                    if mark < current { soonest = mark }
                } else {
                    soonest = mark
                }
            }
        }
        return soonest
    }

    private func isInsideWindow(at date: Date, calendar: Calendar = .current) -> Bool {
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

    private static func dayMinute(_ minutes: Int) -> Int {
        ((minutes % 1440) + 1440) % 1440
    }

    private static func nextPhaseFire(anchor: Date, interval: TimeInterval, after date: Date) -> Date {
        let interval = max(interval, 1)
        let elapsed = date.timeIntervalSince(anchor)
        let steps = Int(elapsed / interval) + 1
        return anchor.addingTimeInterval(interval * Double(max(steps, 1)))
    }

    private static func nextAlignedFire(
        startMinute: Int,
        intervalMinutes: Int,
        after date: Date,
        calendar: Calendar
    ) -> Date {
        let interval = max(intervalMinutes, 1)
        if 1440 % interval == 0 {
            return nextGridFire(startMinute: startMinute, intervalMinutes: interval, after: date, calendar: calendar)
        }
        return nextClockMinute(startMinute, after: date, calendar: calendar)
    }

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

    private static func nextClockMinute(_ minute: Int, after date: Date, calendar: Calendar) -> Date {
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
        if thisHour > date { return thisHour }
        return calendar.date(byAdding: .hour, value: 1, to: thisHour) ?? thisHour.addingTimeInterval(3600)
    }

    private enum CodingKeys: String, CodingKey {
        case id, name, symbolName, tintName, detail, isEnabled, snoozedUntil
        case activeWeekdays, activeStartMinutes, activeEndMinutes
        case repeatMinutes, startMinute, phaseAnchor
    }
}

struct InterludeEntry: TimelineEntry {
    let date: Date
    let interludes: [WidgetInterlude]
    var selectedID: String? = nil
}

struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> InterludeEntry {
        InterludeEntry(date: .now, interludes: Provider.samples)
    }

    func getSnapshot(in context: Context, completion: @escaping (InterludeEntry) -> Void) {
        let interludes = WidgetLibrary.load()
        let shown = context.isPreview && interludes.isEmpty ? Provider.samples : interludes
        completion(InterludeEntry(date: .now, interludes: shown))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<InterludeEntry>) -> Void) {
        completion(WidgetLibrary.timeline(for: WidgetLibrary.load()))
    }

    static let samples: [WidgetInterlude] = [
        WidgetInterlude(id: UUID(), name: "Look away", symbolName: "eye", tintName: "sky", detail: "Every 20 min"),
        WidgetInterlude(id: UUID(), name: "Breathe", symbolName: "lungs", tintName: "lilac", detail: "Every hour"),
        WidgetInterlude(id: UUID(), name: "Take a break", symbolName: "cup.and.saucer", tintName: "amber", detail: "Every hour"),
        WidgetInterlude(id: UUID(), name: "Drink water", symbolName: "drop.fill", tintName: "water", detail: "Every hour"),
        WidgetInterlude(id: UUID(), name: "Stretch", symbolName: "figure.flexibility", tintName: "rose", detail: "Every 30 min"),
        WidgetInterlude(id: UUID(), name: "Stand up", symbolName: "figure.walk", tintName: "leaf", detail: "Every 45 min"),
    ]
}

struct InterludeWidgetEntryView: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.colorScheme) private var colorScheme

    var entry: InterludeEntry

    private var visibleInterludes: [WidgetInterlude] {
        entry.interludes.filter { $0.isAvailable(at: entry.date) }
    }

    private var selectedInterlude: WidgetInterlude? {
        if let selectedID = entry.selectedID,
           let match = entry.interludes.first(where: { $0.id.uuidString.caseInsensitiveCompare(selectedID) == .orderedSame }) {
            return match
        }
        return entry.interludes.first { $0.isAvailable(at: entry.date) } ?? entry.interludes.first
    }

    var body: some View {
        Group {
            if family == .systemSmall {
                if let interlude = selectedInterlude {
                    featured(interlude)
                        .opacity(interlude.isAvailable(at: entry.date) ? 1 : 0.72)
                } else {
                    emptyState
                }
            } else if visibleInterludes.isEmpty {
                if entry.interludes.isEmpty {
                    emptyState
                }
            } else {
                fittedRows
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var listedInterludes: [WidgetInterlude] {
        if family == .systemMedium {
            return Array(visibleInterludes.prefix(3))
        }
        return visibleInterludes
    }

    private var fittedRows: some View {
        VerticalFit(spacing: 8) {
            ForEach(listedInterludes) { interlude in
                row(interlude)
            }
        }
    }

    @ViewBuilder
    private var emptyState: some View {
        if let url = WidgetAddLink.url {
            Link(destination: url) {
                Text("Add new interlude")
                    .font(.headline)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(colorScheme == .dark ? WidgetPalette.deepSea : .white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 12)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(
                        colorScheme == .dark ? WidgetPalette.mist : WidgetPalette.pine,
                        in: RoundedRectangle(cornerRadius: 16, style: .continuous)
                    )
            }
            .accessibilityLabel("Add new interlude")
        }
    }

    private func featured(_ interlude: WidgetInterlude) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            symbolIcon(interlude.symbolName, font: .title2, side: 40, corner: 12, fill: tint(interlude.tintName))
            Text(interlude.name)
                .font(.headline)
                .foregroundStyle(titleColor)
                .lineLimit(2)
            Spacer(minLength: 0)
            progressBar(interlude)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private func row(_ interlude: WidgetInterlude) -> some View {
        HStack(spacing: 8) {
            symbolIcon(interlude.symbolName, font: .caption.weight(.semibold), side: 28, corner: 8, fill: tint(interlude.tintName))
            VStack(alignment: .leading, spacing: 4) {
                Text(interlude.name)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(titleColor)
                    .lineLimit(1)
                progressBar(interlude)
            }
            Spacer(minLength: 0)
        }
    }

    private func progressBar(_ interlude: WidgetInterlude) -> some View {
        Capsule()
            .fill(tint(interlude.tintName).opacity(0.22))
            .frame(height: 6)
            .overlay(alignment: .leading) {
                Capsule()
                    .fill(barColor(interlude.tintName))
                    .scaleEffect(x: interlude.fillFraction(at: entry.date), y: 1, anchor: .leading)
            }
            .clipShape(Capsule())
            .accessibilityHidden(true)
    }

    private func barColor(_ name: String) -> Color {
        let tint = tint(name)
        return colorScheme == .dark ? tint.mix(with: .white, by: 0.62) : tint
    }

    private func symbolIcon(_ name: String, font: Font, side: CGFloat, corner: CGFloat, fill: Color) -> some View {
        Group {
            if name.unicodeScalars.contains(where: { !$0.isASCII }) {
                Text(name)
                    .font(font)
                    .lineLimit(1)
                    .minimumScaleFactor(0.4)
            } else {
                Image(systemName: name)
                    .font(font)
                    .foregroundStyle(.white)
            }
        }
        .frame(width: side, height: side)
        .background(fill, in: RoundedRectangle(cornerRadius: corner, style: .continuous))
    }

    private var titleColor: Color {
        colorScheme == .dark ? WidgetPalette.mist : WidgetPalette.pine
    }

    private func tint(_ name: String) -> Color {
        WidgetPalette.color(named: name)
    }

}

enum WidgetAddLink {
    static var url: URL? {
        var components = URLComponents()
        components.scheme = "interlude"
        components.host = "add"
        return components.url
    }
}

private enum WidgetPalette {
    static let pine = Color(red: 0.09, green: 0.38, blue: 0.34)
    static let mist = Color(red: 0.72, green: 0.90, blue: 0.84)
    static let cream = Color(red: 0.99, green: 0.94, blue: 0.86)
    static let deepSea = Color(red: 0.07, green: 0.16, blue: 0.18)
    static let dusk = Color(red: 0.18, green: 0.12, blue: 0.24)

    static func color(named name: String) -> Color {
        switch name {
        case "leaf": Color(red: 0.16, green: 0.62, blue: 0.40)
        case "amber": Color(red: 0.90, green: 0.52, blue: 0.16)
        case "sky": Color(red: 0.24, green: 0.48, blue: 0.86)
        case "water": Color(red: 0.12, green: 0.62, blue: 0.74)
        case "rose": Color(red: 0.78, green: 0.36, blue: 0.52)
        case "lilac": Color(red: 0.55, green: 0.40, blue: 0.78)
        case "tomato": Color(red: 0.82, green: 0.35, blue: 0.28)
        default: pine
        }
    }

    static func background(for colorScheme: ColorScheme) -> LinearGradient {
        let colors = colorScheme == .dark ? [deepSea, dusk] : [cream, mist]
        return LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

private struct VerticalFit: Layout {
    var spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        CGSize(width: proposal.width ?? 0, height: proposal.height ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for subview in subviews {
            let size = subview.sizeThatFits(ProposedViewSize(width: bounds.width, height: nil))
            let first = y == bounds.minY
            guard first || y + size.height <= bounds.maxY + 0.5 else {
                subview.place(
                    at: CGPoint(x: bounds.minX, y: bounds.maxY + 1),
                    anchor: .topLeading,
                    proposal: ProposedViewSize(width: 0, height: 0)
                )
                continue
            }
            subview.place(
                at: CGPoint(x: bounds.minX, y: y),
                anchor: .topLeading,
                proposal: ProposedViewSize(width: bounds.width, height: size.height)
            )
            y += size.height + spacing
        }
    }
}

struct InterludeWidget: Widget {
    let kind: String = "InterludeWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: kind, intent: SelectInterludeIntent.self, provider: SmallProvider()) { entry in
            InterludeWidgetEntryView(entry: entry)
                .containerBackground(for: .widget) {
                    WidgetBackground()
                }
        }
        .configurationDisplayName("Interludes")
        .description("Enabled interludes. The small widget shows the one you choose.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .systemExtraLarge])
    }
}

struct InterludeSmallWidget: Widget {
    let kind: String = "InterludeSmallWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: kind, intent: SelectInterludeIntent.self, provider: SmallProvider()) { entry in
            InterludeWidgetEntryView(entry: entry)
                .containerBackground(for: .widget) {
                    WidgetBackground()
                }
        }
        .configurationDisplayName("Interlude")
        .description("One interlude. Touch and hold the widget to choose which one.")
        .supportedFamilies([.systemSmall])
    }
}

private struct WidgetBackground: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        WidgetPalette.background(for: colorScheme)
    }
}

#Preview("Empty", as: .systemSmall) {
    InterludeSmallWidget()
} timeline: {
    InterludeEntry(date: .now, interludes: [])
}

#Preview(as: .systemMedium) {
    InterludeWidget()
} timeline: {
    InterludeEntry(date: .now, interludes: [
        Provider.samples[3],
        Provider.samples[0],
        Provider.samples[2],
    ])
}
