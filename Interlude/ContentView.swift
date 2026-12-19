import SwiftUI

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
            .onReceive(NotificationCenter.default.publisher(for: .interludeLibraryDidChange)) { _ in
                reloadLibrary()
            }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active {
                    reloadLibrary()
                    openAddIfRequested()
                    InterludeNotifications.sync(interludes)
                    InterludeBackgroundRefresh.schedule()
                } else if phase == .background {
                    InterludeNotifications.sync(interludes)
                    InterludeBackgroundRefresh.schedule()
                }
            }
            .onAppear {
                openAddIfRequested()
                InterludeNotifications.sync(interludes)
            }
        }
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 16) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Interlude")
                    .font(.largeTitle.weight(.semibold))
                    .foregroundStyle(DaylightTheme.titleColor(for: colorScheme))
                Text("Scheduled notifications")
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
                    onSnooze: { snooze(interlude.id, $0, at: .now) },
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

    private func snooze(_ id: UUID, _ option: InterludeSnooze, at date: Date) {
        guard let index = interludes.firstIndex(where: { $0.id == id }) else { return }
        interludes[index].snooze(option, at: date)
    }

    private func reloadLibrary() {
        let stored = InterludeLibraryStore.loadInterludes()
        guard stored.map(\.id) != interludes.map(\.id)
                || zip(stored, interludes).contains(where: { lhs, rhs in
                    lhs.snoozedUntil != rhs.snoozedUntil
                        || lhs.isEnabled != rhs.isEnabled
                        || lhs.phaseAnchor != rhs.phaseAnchor
                }) else { return }
        interludes = stored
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
    var onSnooze: (InterludeSnooze) -> Void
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
            if interlude.isSnoozedForRestOfToday(at: now) {
                return "Snoozed for today \u{00B7} \(interlude.detail)"
            }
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
                Capsule()
                    .fill(DaylightTheme.detailColor(interlude.tint, for: colorScheme))
                    .scaleEffect(x: progress.fraction, y: 1, anchor: .leading)
            }
            .clipShape(Capsule())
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
            Button("Snooze for 1 hour", systemImage: "moon.zzz") { onSnooze(.oneHour) }
            Button("Snooze for today", systemImage: "moon.zzz") { onSnooze(.restOfToday) }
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


