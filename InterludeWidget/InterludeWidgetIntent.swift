import AppIntents
import WidgetKit

public struct InterludeEntity: AppEntity {
    public static var typeDisplayRepresentation = TypeDisplayRepresentation(name: "Interlude")
    public static var defaultQuery = InterludeEntityQuery()

    public var id: String
    public var name: String
    public var symbolName: String

    public var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(name)")
    }

    public init(id: String, name: String, symbolName: String) {
        self.id = id
        self.name = name
        self.symbolName = symbolName
    }

    init(_ interlude: WidgetInterlude) {
        self.init(id: interlude.id.uuidString, name: interlude.name, symbolName: interlude.symbolName)
    }
}

public struct InterludeEntityQuery: EntityQuery, EntityStringQuery {
    public init() {}

    public func entities(for identifiers: [InterludeEntity.ID]) async throws -> [InterludeEntity] {
        let wanted = Set(identifiers.map { $0.lowercased() })
        return WidgetLibrary.load().map(InterludeEntity.init).filter { wanted.contains($0.id.lowercased()) }
    }

    public func entities(matching string: String) async throws -> [InterludeEntity] {
        WidgetLibrary.load().map(InterludeEntity.init).filter {
            $0.name.localizedCaseInsensitiveContains(string)
        }
    }

    public func suggestedEntities() async throws -> [InterludeEntity] {
        WidgetLibrary.load().map(InterludeEntity.init)
    }

    public func defaultResult() async -> InterludeEntity? {
        WidgetLibrary.load().first.map(InterludeEntity.init)
    }
}

public struct SelectInterludeIntent: WidgetConfigurationIntent {
    public static var title: LocalizedStringResource = "Choose Interlude"
    public static var description = IntentDescription("The interlude shown in the small widget.")

    @Parameter(title: "Interlude")
    public var interlude: InterludeEntity?

    public init() {}

    public static var parameterSummary: some ParameterSummary {
        When(\.$interlude, .hasAnyValue) {
            Summary("\(\.$interlude)")
        } otherwise: {
            Summary("Choose an interlude")
        }
    }
}

enum WidgetLibrary {
    static func load() -> [WidgetInterlude] {
        guard let data = UserDefaults(suiteName: "group.com.loganjasin.Interlude")?.data(forKey: "interludes"),
              let interludes = try? JSONDecoder().decode([WidgetInterlude].self, from: data) else {
            return []
        }
        return interludes
    }

    static func chosen(_ configuration: SelectInterludeIntent, from interludes: [WidgetInterlude]) -> WidgetInterlude? {
        if let id = configuration.interlude?.id,
           let match = interludes.first(where: { $0.id.uuidString.caseInsensitiveCompare(id) == .orderedSame }) {
            return match
        }
        return interludes.first { $0.isAvailable(at: Date()) } ?? interludes.first
    }

    static func timeline(for interludes: [WidgetInterlude], selectedID: String? = nil) -> Timeline<InterludeEntry> {
        let now = Date()
        let calendar = Calendar.current
        let cap = now.addingTimeInterval(60 * 60)
        var refresh = cap
        for interlude in interludes {
            if let change = interlude.nextWindowChange(after: now), change < refresh {
                refresh = change
            }
            if let snooze = interlude.snoozedUntil, snooze > now, snooze < refresh {
                refresh = snooze
            }
        }
        var dates = [now]
        var minute = 1
        while minute < 60 {
            guard let date = calendar.date(byAdding: .minute, value: minute, to: now), date < refresh else { break }
            dates.append(date)
            minute += 1
        }
        if refresh < cap {
            dates.append(refresh)
        }
        let entries = dates.map { InterludeEntry(date: $0, interludes: interludes, selectedID: selectedID) }
        return Timeline(entries: entries, policy: .after(refresh))
    }
}

struct SmallProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> InterludeEntry {
        InterludeEntry(date: .now, interludes: [Provider.samples[0]])
    }

    func snapshot(for configuration: SelectInterludeIntent, in context: Context) async -> InterludeEntry {
        let stored = WidgetLibrary.load()
        let interludes = context.isPreview && stored.isEmpty ? Provider.samples : stored
        let selectedID = WidgetLibrary.chosen(configuration, from: stored)?.id.uuidString
        return InterludeEntry(date: .now, interludes: interludes, selectedID: selectedID)
    }

    func timeline(for configuration: SelectInterludeIntent, in context: Context) async -> Timeline<InterludeEntry> {
        let interludes = WidgetLibrary.load()
        let selectedID = WidgetLibrary.chosen(configuration, from: interludes)?.id.uuidString
        return WidgetLibrary.timeline(for: interludes, selectedID: selectedID)
    }
}
