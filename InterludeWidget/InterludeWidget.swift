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

    init(
        id: UUID,
        name: String,
        symbolName: String,
        tintName: String,
        detail: String,
        isEnabled: Bool? = true,
        snoozedUntil: Date? = nil
    ) {
        self.id = id
        self.name = name
        self.symbolName = symbolName
        self.tintName = tintName
        self.detail = detail
        self.isEnabled = isEnabled
        self.snoozedUntil = snoozedUntil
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
    }

    func statusDetail(at date: Date) -> String {
        if isEnabled == false {
            return "Off \u{00B7} \(detail)"
        }
        if let snoozedUntil, snoozedUntil > date {
            return "Snoozed \u{00B7} \(detail)"
        }
        return detail
    }

    private enum CodingKeys: String, CodingKey {
        case id, name, symbolName, tintName, detail, isEnabled, snoozedUntil
    }
}

struct InterludeEntry: TimelineEntry {
    let date: Date
    let interludes: [WidgetInterlude]
}

struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> InterludeEntry {
        InterludeEntry(date: .now, interludes: Provider.samples)
    }

    func getSnapshot(in context: Context, completion: @escaping (InterludeEntry) -> Void) {
        let interludes = loadInterludes()
        completion(InterludeEntry(date: .now, interludes: interludes.isEmpty ? Provider.samples : interludes))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<InterludeEntry>) -> Void) {
        let now = Date()
        let interludes = loadInterludes()
        let entry = InterludeEntry(date: now, interludes: interludes)
        completion(Timeline(entries: [entry], policy: .after(nextRefresh(interludes, after: now))))
    }

    private func nextRefresh(_ interludes: [WidgetInterlude], after now: Date) -> Date {
        let fallback = Calendar.current.date(byAdding: .minute, value: 15, to: now) ?? now.addingTimeInterval(900)
        let dates = interludes.compactMap(\.snoozedUntil).filter { $0 > now }
        guard let soonest = dates.min() else { return fallback }
        return min(soonest, fallback)
    }

    private func loadInterludes() -> [WidgetInterlude] {
        guard let data = UserDefaults(suiteName: "group.com.loganjasin.Interlude")?.data(forKey: "interludes"),
              let interludes = try? JSONDecoder().decode([WidgetInterlude].self, from: data) else {
            return []
        }
        return interludes
    }

    static let samples: [WidgetInterlude] = [
        WidgetInterlude(id: UUID(), name: "Look away", symbolName: "eye", tintName: "sky", detail: "Every 20 min"),
        WidgetInterlude(id: UUID(), name: "Breathing", symbolName: "lungs", tintName: "lilac", detail: "Every hour"),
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

    var body: some View {
        Group {
            if entry.interludes.isEmpty {
                emptyState
            } else {
                content
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    @ViewBuilder
    private var content: some View {
        switch family {
        case .systemSmall:
            if let interlude = entry.interludes.first {
                featured(interlude)
            }
        case .systemMedium:
            rows(Array(entry.interludes.prefix(3)))
        case .systemLarge:
            rows(Array(entry.interludes.prefix(6)))
        default:
            fittedRows
        }
    }

    private var fittedRows: some View {
        GeometryReader { proxy in
            let count = max(1, Int(proxy.size.height / 40))
            rows(Array(entry.interludes.prefix(count)))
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
            Text(interlude.statusDetail(at: entry.date))
                .font(.caption)
                .foregroundStyle(tint(interlude.tintName))
                .lineLimit(2)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private func rows(_ interludes: [WidgetInterlude]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(interludes) { interlude in
                HStack(spacing: 8) {
                    symbolIcon(interlude.symbolName, font: .caption.weight(.semibold), side: 28, corner: 8, fill: tint(interlude.tintName))
                    VStack(alignment: .leading, spacing: 1) {
                        Text(interlude.name)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(titleColor)
                            .lineLimit(1)
                        Text(interlude.statusDetail(at: entry.date))
                            .font(.caption2)
                            .foregroundStyle(tint(interlude.tintName))
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
            }
        }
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

struct InterludeWidget: Widget {
    let kind: String = "InterludeWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: Provider()) { entry in
            InterludeWidgetEntryView(entry: entry)
                .containerBackground(for: .widget) {
                    WidgetBackground()
                }
        }
        .configurationDisplayName("Interludes")
        .description("Your interlude reminders on the Home Screen.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .systemExtraLarge])
    }
}

private struct WidgetBackground: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        WidgetPalette.background(for: colorScheme)
    }
}

#Preview("Empty", as: .systemSmall) {
    InterludeWidget()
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
