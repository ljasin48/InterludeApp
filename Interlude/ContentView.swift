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
        DaylightSwatch(name: "pine", color: pine),
        DaylightSwatch(name: "leaf", color: leaf),
        DaylightSwatch(name: "amber", color: amber),
        DaylightSwatch(name: "sky", color: sky),
        DaylightSwatch(name: "water", color: water),
        DaylightSwatch(name: "rose", color: rose),
        DaylightSwatch(name: "lilac", color: lilac),
        DaylightSwatch(name: "tomato", color: tomato),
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
            next = InterludeSchedule.nextClockMinute(startMinute, after: date, calendar: calendar)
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

    mutating func snooze(for minutes: Int, at date: Date) {
        isEnabled = true
        snoozedUntil = date.addingTimeInterval(TimeInterval(minutes * 60))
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

    static func upcomingFires(startMinute: Int, intervalMinutes: Int, after date: Date, count: Int, calendar: Calendar = .current) -> [Date] {
        guard count > 0 else { return [] }
        let interval = TimeInterval(max(intervalMinutes, 1) * 60)
        var next = nextClockMinute(startMinute, after: date, calendar: calendar)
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
        var hours = min(maxHours, max(0, hours))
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

struct ContentView: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.scenePhase) private var scenePhase

    @State private var interludes: [SavedInterlude]
    @State private var isAdding: Bool
    @State private var editingID: UUID? = nil
    @State private var pendingEditID: UUID? = nil

    init() {
        let stored = InterludeLibraryStore.loadInterludes()
        _interludes = State(initialValue: stored)
        _isAdding = State(initialValue: stored.isEmpty)
        InterludeLibraryStore.save(stored)
    }

    fileprivate init(previewInterludes: [SavedInterlude]) {
        _interludes = State(initialValue: previewInterludes)
        _isAdding = State(initialValue: previewInterludes.isEmpty)
    }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 0) {
                header
                    .padding(.horizontal, 24)
                    .padding(.top, 24)

                GeometryReader { proxy in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 16) {
                            if interludes.isEmpty {
                                emptyState
                            } else {
                                interludeColumn
                            }
                        }
                        .padding(24)
                        .frame(maxWidth: 880)
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: proxy.size.height, alignment: .bottom)
                    }
                }
            }
            .daylightBackground()
            .tint(DaylightTheme.pine)
            .toolbar(.hidden, for: .navigationBar)
            .sheet(isPresented: $isAdding, onDismiss: presentPendingEdit) {
                NewInterludeView { interlude, edit in
                    interludes.append(interlude)
                    if edit {
                        pendingEditID = interlude.id
                    }
                }
            }
            .sheet(isPresented: isEditing) {
                if let editingID, let index = interludes.firstIndex(where: { $0.id == editingID }) {
                    InterludeConfiguration(interlude: $interludes[index])
                        .presentationDragIndicator(.visible)
                }
            }
            .onChange(of: libraryToken) { _, _ in
                InterludeLibraryStore.save(interludes)
                InterludeNotifications.sync(interludes)
            }
            .onOpenURL { url in
                if InterludeQuickAction.matches(url) {
                    isAdding = true
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: .interludeAdd)) { _ in
                _ = InterludeQuickAction.shared.consumeAdd()
                isAdding = true
            }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active {
                    openAddIfRequested()
                    InterludeNotifications.sync(interludes)
                    alignPhaseAnchors()
                }
            }
            .onAppear {
                openAddIfRequested()
                InterludeNotifications.sync(interludes)
                alignPhaseAnchors()
            }
        }
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 16) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Interlude")
                    .font(.largeTitle.weight(.semibold))
                    .foregroundStyle(DaylightTheme.titleColor(for: colorScheme))
                Text("A notification at each interval.")
                    .font(.title3)
                    .foregroundStyle(DaylightTheme.titleColor(for: colorScheme).opacity(0.72))
            }
            .accessibilityElement(children: .combine)

            Spacer(minLength: 12)

            Button {
                isAdding = true
            } label: {
                Image(systemName: "plus")
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(DaylightTheme.titleColor(for: colorScheme))
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(.glass)
            .buttonBorderShape(.circle)
            .accessibilityLabel("Add interlude")
        }
    }

    private var emptyState: some View {
        Button {
            isAdding = true
        } label: {
            Text("Add new interlude")
                .font(.headline)
                .foregroundStyle(colorScheme == .dark ? DaylightTheme.deepSea : .white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 16)
                .background(
                    colorScheme == .dark ? DaylightTheme.mist : DaylightTheme.pine,
                    in: RoundedRectangle(cornerRadius: 22, style: .continuous)
                )
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Add new interlude")
    }

    private var isEditing: Binding<Bool> {
        Binding(
            get: { editingID != nil },
            set: { if !$0 { editingID = nil } }
        )
    }

    private func presentPendingEdit() {
        guard let id = pendingEditID else { return }
        pendingEditID = nil
        Task { @MainActor in
            editingID = id
        }
    }

    private func openAddIfRequested() {
        if InterludeQuickAction.shared.consumeAdd() {
            isAdding = true
        }
    }

    private func alignPhaseAnchors() {
        let snapshot = interludes
        InterludeNotifications.storedPhaseAnchors(matching: snapshot) { anchors in
            for index in interludes.indices {
                guard let anchor = anchors[interludes[index].id] else { continue }
                if abs(interludes[index].phaseAnchor.timeIntervalSince(anchor)) > 1 {
                    interludes[index].phaseAnchor = anchor
                }
            }
        }
    }

    private var tracksSnooze: Bool {
        interludes.contains { $0.snoozedUntil != nil }
    }

    private var tracksActiveHours: Bool {
        interludes.contains { !$0.isAlwaysActive }
    }

    private var libraryToken: String {
        interludes.map { interlude in
            let snooze = interlude.snoozedUntil?.timeIntervalSince1970 ?? 0
            let start = interlude.startMinute.map(String.init) ?? "now"
            let days = interlude.activeWeekdays.sorted().map(String.init).joined(separator: ",")
            let anchor = interlude.phaseAnchor.timeIntervalSince1970
            return "\(interlude.id)|\(interlude.name)|\(interlude.symbolName)|\(interlude.tintName)|\(interlude.repeatMinutes)|\(start)|\(interlude.isEnabled)|\(snooze)|\(days)|\(interlude.activeStartMinutes)|\(interlude.activeEndMinutes)|\(anchor)"
        }.joined(separator: ";")
    }

    private var tracksCountdown: Bool {
        interludes.contains { $0.isEnabled }
    }

    private var interludeColumn: some View {
        Group {
            if tracksSnooze || tracksCountdown || tracksActiveHours {
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    interludeStack(at: context.date)
                        .onChange(of: context.date) { _, date in
                            if tracksSnooze {
                                advanceSnooze(to: date)
                            }
                        }
                }
            } else {
                interludeStack(at: .now)
            }
        }
    }

    private func interludeStack(at date: Date) -> some View {
        VStack(spacing: 16) {
            ForEach($interludes) { $interlude in
                InterludeCard(
                    interlude: $interlude,
                    now: date,
                    onEdit: { editingID = interlude.id },
                    onSetEnabled: { setEnabled(interlude.id, enabled: $0) },
                    onSnooze: { snooze(interlude.id, minutes: $0, at: .now) },
                    onEndSnooze: { endSnooze(interlude.id) },
                    onRemove: { removeInterlude(interlude.id) }
                )
                .swipeToRemove { removeInterlude(interlude.id) }
            }
        }
    }

    private func setEnabled(_ id: UUID, enabled: Bool) {
        guard let index = interludes.firstIndex(where: { $0.id == id }) else { return }
        interludes[index].setEnabled(enabled)
    }

    private func snooze(_ id: UUID, minutes: Int, at date: Date) {
        guard let index = interludes.firstIndex(where: { $0.id == id }) else { return }
        interludes[index].snooze(for: minutes, at: date)
    }

    private func endSnooze(_ id: UUID) {
        guard let index = interludes.firstIndex(where: { $0.id == id }) else { return }
        interludes[index].endSnooze()
    }

    private func removeInterlude(_ id: UUID) {
        if editingID == id {
            editingID = nil
        }
        withAnimation(.snappy) {
            interludes.removeAll { $0.id == id }
        }
    }

    private func advanceSnooze(to date: Date) {
        for index in interludes.indices {
            if let until = interludes[index].snoozedUntil, date >= until {
                interludes[index].endSnooze()
            }
        }
    }
}

struct SuggestionCard: View {
    @Environment(\.colorScheme) private var colorScheme

    let name: String
    let detail: String
    let symbolName: String
    let tint: Color

    var body: some View {
        HStack(spacing: 16) {
            InterludeDecal(symbolName: symbolName, tint: tint)

            VStack(alignment: .leading, spacing: 4) {
                Text(name)
                    .font(.headline)
                Text(detail)
                    .font(.subheadline)
                    .foregroundStyle(DaylightTheme.detailColor(tint, for: colorScheme))
            }

            Spacer(minLength: 0)
        }
        .padding(16)
        .frame(maxWidth: .infinity, minHeight: 88, alignment: .leading)
        .glassEffect(.regular.tint(tint.opacity(0.45)), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .contentShape(.interaction, RoundedRectangle(cornerRadius: 22, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

private struct InterludeCard: View {
    @Environment(\.colorScheme) private var colorScheme

    @Binding var interlude: SavedInterlude
    let now: Date
    var onEdit: () -> Void
    var onSetEnabled: (Bool) -> Void
    var onSnooze: (Int) -> Void
    var onEndSnooze: () -> Void
    var onRemove: () -> Void

    private var isAvailable: Bool {
        interlude.shouldNotify(at: now)
    }

    private var statusDetail: String {
        if !interlude.isEnabled {
            return "Off \u{00B7} \(interlude.detail)"
        }
        if !interlude.isWithinActiveHours(at: now) {
            return "Disabled \u{00B7} \(interlude.detail)"
        }
        if interlude.isSnoozed(at: now), let until = interlude.snoozedUntil {
            let remaining = InterludeSchedule.clock(until.timeIntervalSince(now))
            return "Snoozed \u{00B7} \(remaining) \u{00B7} \(interlude.detail)"
        }
        return interlude.detail
    }

    var body: some View {
        front
    }

    private var front: some View {
        GlassEffectContainer(spacing: 12) {
            cardChrome
        }
        .overlay(alignment: .topTrailing) {
            availabilityMenu
                .padding(.top, 24)
                .padding(.trailing, 16)
        }
        .opacity(isAvailable ? 1 : 0.72)
        .accessibilityHint("Configure")
        .accessibilityAction(named: "Configure") { onEdit() }
        .accessibilityAction(named: "Remove") { onRemove() }
    }

    private var cardChrome: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 16) {
                InterludeDecal(symbolName: interlude.symbolName, tint: interlude.tint)

                VStack(alignment: .leading, spacing: 4) {
                    Text(interlude.name)
                        .font(.headline)
                    Text(statusDetail)
                        .font(.subheadline)
                        .foregroundStyle(DaylightTheme.detailColor(interlude.tint, for: colorScheme))
                }

                Spacer(minLength: 0)
            }
            .padding(.trailing, 52)

            if let progress = triggerProgress {
                countdownBar(progress)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, minHeight: 88, alignment: .leading)
        .glassEffect(.regular.tint(interlude.tint.opacity(isAvailable ? 0.45 : 0.2)), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .contentShape(.interaction, RoundedRectangle(cornerRadius: 22, style: .continuous))
        .onTapGesture { onEdit() }
    }

    /// Elapsed fraction of the current interval. The bar fills as the alert gets closer.
    private var triggerProgress: (fraction: Double, remaining: TimeInterval)? {
        guard isAvailable, let next = interlude.nextTrigger(after: now) else { return nil }
        let remaining = next.timeIntervalSince(now)
        guard remaining.isFinite, remaining > 0 else { return nil }
        let interval = TimeInterval(max(interlude.repeatMinutes, 1) * 60)
        let fraction = 1 - min(1, remaining / max(interval, remaining))
        return (fraction, remaining)
    }

    private func countdownBar(_ progress: (fraction: Double, remaining: TimeInterval)) -> some View {
        Capsule()
            .fill(interlude.tint.opacity(0.22))
            .frame(height: 6)
            .overlay(alignment: .leading) {
                GeometryReader { proxy in
                    Capsule()
                        .fill(DaylightTheme.detailColor(interlude.tint, for: colorScheme))
                        .frame(width: max(0, proxy.size.width * progress.fraction))
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Time until next interlude")
            .accessibilityValue(InterludeSchedule.clock(progress.remaining))
    }

    private var availabilityMenu: some View {
        Menu {
            if interlude.isEnabled {
                Button("Disable", systemImage: "power") { onSetEnabled(false) }
            } else {
                Button("Enable", systemImage: "power") { onSetEnabled(true) }
            }
            if interlude.isSnoozed(at: now) {
                Button("End snooze", systemImage: "alarm") { onEndSnooze() }
            }
            Button("Snooze 15 min", systemImage: "moon.zzz") { onSnooze(15) }
            Button("Snooze 1 hour", systemImage: "moon.zzz") { onSnooze(60) }
        } label: {
            controlIcon(availabilitySymbol)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Snooze or disable")
    }

    private func controlIcon(_ systemName: String) -> some View {
        Image(systemName: systemName)
            .font(.body.weight(.bold))
            .foregroundStyle(colorScheme == .dark ? DaylightTheme.deepSea : .white)
            .frame(width: 36, height: 36)
            .background(controlPlate, in: Circle())
    }

    private var controlPlate: Color {
        colorScheme == .dark ? DaylightTheme.detailColor(interlude.tint, for: .dark) : interlude.tint
    }

    private var availabilitySymbol: String {
        if !interlude.isEnabled { return "power" }
        if interlude.isSnoozed(at: now) { return "moon.zzz.fill" }
        return "moon.zzz"
    }
}

struct InterludeDecal: View {
    let symbolName: String
    let tint: Color

    var body: some View {
        Group {
            if InterludeIcon.isEmoji(symbolName) {
                Text(symbolName)
                    .font(.title2)
                    .lineLimit(1)
                    .minimumScaleFactor(0.4)
            } else {
                Image(systemName: symbolName)
                    .font(.title2)
                    .foregroundStyle(.white)
            }
        }
        .frame(width: 52, height: 52)
        .background(tint, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .accessibilityHidden(true)
    }
}

struct DaylightBackground: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        content.background {
            LinearGradient(
                colors: DaylightTheme.backgroundColors(for: colorScheme),
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()
        }
    }
}

extension View {
    func daylightBackground() -> some View {
        modifier(DaylightBackground())
    }

    func swipeToRemove(perform onRemove: @escaping () -> Void) -> some View {
        modifier(SwipeToRemoveModifier(onRemove: onRemove))
    }
}

private struct SwipeToRemoveModifier: ViewModifier {
    var onRemove: () -> Void
    @State private var offset: CGFloat = 0
    @State private var restingOffset: CGFloat = 0
    @State private var cardWidth: CGFloat = 0
    @State private var cardHeight: CGFloat = 0

    private let buttonWidth: CGFloat = 76
    private let buttonGap: CGFloat = 8

    private var openOffset: CGFloat { -(buttonWidth + buttonGap) }

    private var revealedWidth: CGFloat {
        min(buttonWidth, max(0, -offset - buttonGap))
    }

    func body(content: Content) -> some View {
        ZStack(alignment: .trailing) {
            Button(action: delete) {
                Image(systemName: "trash")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.white)
                    .frame(width: buttonWidth, height: cardHeight)
                    .background(.red, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            }
            .buttonStyle(.plain)
            .frame(width: revealedWidth, height: cardHeight, alignment: .trailing)
            .clipped()
            .disabled(revealedWidth < buttonWidth - 1)
            .accessibilityLabel("Remove")

            content
                .onGeometryChange(for: CGSize.self) { proxy in
                    proxy.size
                } action: { _, size in
                    cardWidth = size.width
                    cardHeight = size.height
                }
                .offset(x: offset)
                .simultaneousGesture(drag)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func delete() {
        let travel = -(max(cardWidth, 1) + buttonWidth)
        withAnimation(.easeOut(duration: 0.18)) {
            offset = travel
        } completion: {
            onRemove()
        }
    }

    private var drag: some Gesture {
        DragGesture(minimumDistance: 16)
            .onChanged { value in
                let width = value.translation.width
                guard abs(width) > abs(value.translation.height) else { return }
                let raw = restingOffset + width
                guard raw < 0 || restingOffset < 0 else { return }
                offset = resisted(raw)
            }
            .onEnded { value in
                let width = value.translation.width
                guard abs(width) > abs(value.translation.height) else {
                    withAnimation(.snappy) { offset = restingOffset }
                    return
                }
                let raw = restingOffset + width
                if raw < openOffset - 64 {
                    delete()
                    return
                }
                let opened = raw < openOffset / 2
                withAnimation(.snappy) {
                    restingOffset = opened ? openOffset : 0
                    offset = restingOffset
                }
            }
    }

    private func resisted(_ raw: CGFloat) -> CGFloat {
        let limited = min(0, raw)
        guard limited < openOffset else { return limited }
        let extra = limited - openOffset
        return openOffset + extra * 0.28
    }
}

#Preview("Empty") {
    ContentView()
}

#Preview("With interludes") {
    ContentView(previewInterludes: [
        SavedInterlude(name: "Look away", symbolName: "eye", tint: DaylightTheme.sky, tintName: "sky", repeatMinutes: 20),
        SavedInterlude(name: "Breathe", symbolName: "lungs", tint: DaylightTheme.lilac, tintName: "lilac", repeatMinutes: 60),
        SavedInterlude(name: "Take a break", symbolName: "cup.and.saucer", tint: DaylightTheme.amber, tintName: "amber", repeatMinutes: 60),
    ])
}


