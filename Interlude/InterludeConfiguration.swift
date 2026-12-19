import SwiftUI

struct InterludeConfiguration: View {
    @Binding var interlude: SavedInterlude

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dismiss) private var dismiss
    @FocusState private var nameFocused: Bool
    @State private var showsIconPicker = false

    var body: some View {
        ScrollView {
            editor
                .padding(16)
                .frame(maxWidth: 880)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            Button {
                nameFocused = false
                dismiss()
            } label: {
                Text("Save")
                    .font(.headline)
                    .foregroundStyle(colorScheme == .dark ? DaylightTheme.deepSea : .white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
                    .background(
                        colorScheme == .dark ? DaylightTheme.detailColor(interlude.tint, for: .dark) : interlude.tint,
                        in: RoundedRectangle(cornerRadius: 22, style: .continuous)
                    )
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 16)
            .accessibilityLabel("Save")
        }
        .presentationCornerRadius(22)
        .presentationBackground {
            CardGlassBackground(tint: interlude.tint)
        }
        .onAppear {
            InterludeNotifications.requestAccess()
        }
        .sheet(isPresented: $showsIconPicker) {
            IconPicker(
                selection: $interlude.symbolName,
                tintName: $interlude.tintName,
                tint: $interlude.tint
            )
        }
    }

    private var editor: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 12) {
                Button {
                    nameFocused = false
                    showsIconPicker = true
                } label: {
                    InterludeDecal(symbolName: interlude.symbolName, tint: interlude.tint)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Choose icon")

                VStack(alignment: .leading, spacing: 2) {
                    nameField
                    Text(scheduleDescription)
                        .font(.subheadline)
                        .foregroundStyle(DaylightTheme.detailColor(interlude.tint, for: colorScheme))
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            intervalControls

            activeHoursControls
        }
    }

    private var nameField: some View {
        TextField("Name", text: $interlude.name)
            .focused($nameFocused)
            .font(.headline)
            .foregroundStyle(DaylightTheme.titleColor(for: colorScheme))
            .tint(.clear)
            .overlay(alignment: .leading) {
                if nameFocused {
                    HStack(spacing: 2) {
                        Text(interlude.name)
                            .font(.headline)
                            .hidden()
                        TitleCursor(color: DaylightTheme.titleColor(for: colorScheme))
                    }
                    .accessibilityHidden(true)
                }
            }
    }

    private var intervalControls: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionHeader("Frequency")
            intervalSlider("Hours", value: repeatHoursSlider, range: 0...Double(InterludeSchedule.maxHours), step: 1)
            intervalSlider("Minutes", value: repeatMinutesSlider, range: minuteSliderRange, step: Double(InterludeSchedule.minuteStep))
            intervalSlider(
                "Start",
                value: startChoice,
                range: 0...Double(55 / InterludeSchedule.minuteStep + 1),
                step: 1,
                valueText: interlude.startMinute.map { String(format: ":%02d", $0) } ?? "Now"
            )
        }
    }

    private func sectionHeader(_ title: String) -> some View {
        Text(title)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(DaylightTheme.titleColor(for: colorScheme))
    }

    private func intervalSlider(
        _ title: String,
        value: Binding<Double>,
        range: ClosedRange<Double>,
        step: Double,
        valueText: String? = nil
    ) -> some View {
        let shown = valueText ?? "\(Int(value.wrappedValue.rounded()))"
        return HStack(spacing: 12) {
            Text("\(title): \(shown)")
                .font(.subheadline)
                .foregroundStyle(DaylightTheme.detailColor(interlude.tint, for: colorScheme))
                .frame(width: 118, alignment: .leading)
            Slider(value: value, in: range, step: step)
                .tint(interlude.tint)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(title)
        .accessibilityValue(shown)
    }

    private var repeatHoursSlider: Binding<Double> {
        Binding(
            get: { Double(interlude.repeatMinutes / 60) },
            set: { newValue in
                let minutePart = interlude.repeatMinutes % 60
                let next = InterludeSchedule.minutes(hours: Int(newValue.rounded()), minutePart: minutePart)
                guard next != interlude.repeatMinutes else { return }
                interlude.repeatMinutes = next
                interlude.phaseAnchor = Date()
            }
        )
    }

    private var repeatMinutesSlider: Binding<Double> {
        Binding(
            get: { Double(interlude.repeatMinutes % 60) },
            set: { newValue in
                let hours = interlude.repeatMinutes / 60
                let next = InterludeSchedule.minutes(hours: hours, minutePart: Int(newValue.rounded()))
                guard next != interlude.repeatMinutes else { return }
                interlude.repeatMinutes = next
                interlude.phaseAnchor = Date()
            }
        )
    }

    private var minuteSliderRange: ClosedRange<Double> {
        let start = interlude.repeatMinutes >= 60 ? 0 : InterludeSchedule.minuteStep
        return Double(start)...55
    }

    private var startChoice: Binding<Double> {
        Binding(
            get: {
                guard let minute = interlude.startMinute else { return 0 }
                return Double(minute / InterludeSchedule.minuteStep + 1)
            },
            set: { newValue in
                let index = Int(newValue.rounded())
                let next: Int? = index <= 0 ? nil : (index - 1) * InterludeSchedule.minuteStep
                guard next != interlude.startMinute else { return }
                interlude.startMinute = next
                interlude.phaseAnchor = Date()
            }
        )
    }

    private var activeHoursControls: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionHeader("Enable")
            HStack(spacing: 6) {
                ForEach(Self.weekdays) { day in
                    weekdayToggle(day)
                }
            }
            timeRow("Start", minutes: $interlude.activeStartMinutes)
            timeRow("End", minutes: $interlude.activeEndMinutes)
            if !interlude.activeWeekdays.isEmpty, interlude.activeStartMinutes == interlude.activeEndMinutes {
                Text("All day")
                    .font(.subheadline)
                    .foregroundStyle(DaylightTheme.detailColor(interlude.tint, for: colorScheme))
            }
        }
    }

    private func weekdayToggle(_ day: ActiveWeekday) -> some View {
        let selected = interlude.activeWeekdays.contains(day.weekday)
        return Button {
            var days = interlude.activeWeekdays
            if selected {
                days.remove(day.weekday)
            } else {
                days.insert(day.weekday)
            }
            interlude.activeWeekdays = days
        } label: {
            Text(day.letter)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(weekdayForeground(selected))
                .frame(maxWidth: .infinity)
                .frame(height: 40)
                .background(weekdayPlate(selected), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(day.name)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func weekdayForeground(_ selected: Bool) -> Color {
        if selected {
            return colorScheme == .dark ? DaylightTheme.deepSea : .white
        }
        return DaylightTheme.titleColor(for: colorScheme)
    }

    private func weekdayPlate(_ selected: Bool) -> Color {
        if selected {
            return colorScheme == .dark ? DaylightTheme.detailColor(interlude.tint, for: .dark) : interlude.tint
        }
        return interlude.tint.opacity(0.2)
    }

    private func timeRow(_ title: String, minutes: Binding<Int>) -> some View {
        HStack(spacing: 12) {
            Text(title)
                .font(.subheadline)
                .foregroundStyle(DaylightTheme.detailColor(interlude.tint, for: colorScheme))
                .frame(width: 118, alignment: .leading)
            DatePicker(title, selection: dayTime(minutes), displayedComponents: .hourAndMinute)
                .labelsHidden()
                .tint(interlude.tint)
        }
    }

    private func dayTime(_ minutes: Binding<Int>) -> Binding<Date> {
        Binding(
            get: {
                let calendar = Calendar.current
                var parts = calendar.dateComponents([.year, .month, .day], from: Date())
                parts.hour = minutes.wrappedValue / 60
                parts.minute = minutes.wrappedValue % 60
                parts.second = 0
                return calendar.date(from: parts) ?? Date()
            },
            set: { newDate in
                let parts = Calendar.current.dateComponents([.hour, .minute], from: newDate)
                let total = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
                minutes.wrappedValue = ((total % 1440) + 1440) % 1440
            }
        )
    }

    private static let weekdays = [
        ActiveWeekday(weekday: 1, letter: "S", name: "Sunday"),
        ActiveWeekday(weekday: 2, letter: "M", name: "Monday"),
        ActiveWeekday(weekday: 3, letter: "T", name: "Tuesday"),
        ActiveWeekday(weekday: 4, letter: "W", name: "Wednesday"),
        ActiveWeekday(weekday: 5, letter: "T", name: "Thursday"),
        ActiveWeekday(weekday: 6, letter: "F", name: "Friday"),
        ActiveWeekday(weekday: 7, letter: "S", name: "Saturday"),
    ]

    private var scheduleDescription: String {
        let every = InterludeSchedule.everyPhrase(interlude.repeatMinutes)
        guard let minute = interlude.startMinute else {
            return "\(every), starting now"
        }
        let next = InterludeSchedule.nextAlignedFire(
            startMinute: minute,
            intervalMinutes: interlude.repeatMinutes,
            after: Date()
        )
        let time = next.formatted(date: .omitted, time: .shortened)
        return "\(every), starting at \(time)"
    }

}

private struct ActiveWeekday: Identifiable {
    let weekday: Int
    let letter: String
    let name: String
    var id: Int { weekday }
}

private struct CardGlassBackground: View {
    let tint: Color

    var body: some View {
        Color.clear
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .glassEffect(
                .regular.tint(tint.opacity(0.45)),
                in: RoundedRectangle(cornerRadius: 22, style: .continuous)
            )
    }
}

private struct TitleCursor: View {
    let color: Color
    @State private var bright = false

    var body: some View {
        RoundedRectangle(cornerRadius: 1, style: .continuous)
            .fill(color)
            .frame(width: 2, height: 18)
            .opacity(bright ? 1 : 0.2)
            .onAppear {
                withAnimation(.easeInOut(duration: 0.7).repeatForever(autoreverses: true)) {
                    bright = true
                }
            }
    }
}

#if os(iOS)
import UIKit
#elseif os(macOS)
import AppKit
#endif

private struct IconPicker: View {
    @Binding var selection: String
    @Binding var tintName: String
    @Binding var tint: Color

    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @FocusState private var emojiFocused: Bool
    @State private var emojiDraft = ""
    @State private var emojiRequest = 0

    private let columns = [GridItem(.adaptive(minimum: 64), spacing: 12)]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .center, spacing: 12) {
                    Text("Icon")
                        .font(.headline)
                        .foregroundStyle(DaylightTheme.titleColor(for: colorScheme))
                }
                colorChoices
                LazyVGrid(columns: columns, spacing: 12) {
                    ForEach(InterludeSymbol.options, id: \.self) { symbol in
                        Button {
                            selection = symbol
                            dismiss()
                        } label: {
                            Image(systemName: symbol)
                                .font(.title3.weight(.semibold))
                                .foregroundStyle(selection == symbol ? .white : DaylightTheme.titleColor(for: colorScheme))
                                .frame(maxWidth: .infinity)
                                .frame(height: 56)
                                .background(
                                    selection == symbol ? tint : tint.opacity(0.2),
                                    in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                                )
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(symbol)
                        .accessibilityAddTraits(selection == symbol ? .isSelected : [])
                    }
                }
                emojiChoice
            }
            .padding(16)
            .frame(maxWidth: 880)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .presentationCornerRadius(22)
        .presentationDragIndicator(.visible)
        .presentationBackground {
            CardGlassBackground(tint: tint)
        }
        .onChange(of: emojiDraft) { _, newValue in
            acceptEmoji(newValue)
        }
        .onChange(of: emojiRequest) { _, request in
            guard request > 0 else { return }
            emojiFocused = true
            #if os(macOS)
            DispatchQueue.main.async {
                NSApplication.shared.orderFrontCharacterPalette(nil)
            }
            #endif
        }
    }

    private var colorChoices: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Color")
                .font(.subheadline)
                .foregroundStyle(DaylightTheme.detailColor(tint, for: colorScheme))
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(DaylightTheme.swatches) { swatch in
                        Button {
                            tintName = swatch.name
                            tint = swatch.color
                        } label: {
                            Circle()
                                .fill(swatch.color)
                                .frame(width: 28, height: 28)
                                .overlay {
                                    if tintName == swatch.name {
                                        Circle()
                                            .strokeBorder(DaylightTheme.titleColor(for: colorScheme), lineWidth: 2)
                                            .padding(2)
                                    }
                                }
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(swatch.name)
                        .accessibilityAddTraits(tintName == swatch.name ? .isSelected : [])
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var emojiChoice: some View {
        if emojiRequest == 0 {
            Button(action: openEmojiKeyboard) {
                HStack(spacing: 12) {
                    emojiPlate
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Any emoji")
                            .font(.headline)
                            .foregroundStyle(DaylightTheme.titleColor(for: colorScheme))
                        Text(emojiHint)
                            .font(.subheadline)
                            .foregroundStyle(DaylightTheme.detailColor(tint, for: colorScheme))
                    }
                    Spacer(minLength: 0)
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Any emoji")
            .accessibilityHint(emojiHint)
            .accessibilityAddTraits(InterludeIcon.isEmoji(selection) ? .isSelected : [])
        } else {
            HStack(spacing: 12) {
                emojiPlate
                emojiInput
            }
        }
    }

    private var emojiPlate: some View {
        Group {
            if InterludeIcon.isEmoji(selection) {
                Text(selection)
                    .font(.title2)
                    .lineLimit(1)
                    .minimumScaleFactor(0.4)
            } else {
                Image(systemName: "face.smiling")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(DaylightTheme.titleColor(for: colorScheme))
            }
        }
        .frame(width: 52, height: 52)
        .background(
            InterludeIcon.isEmoji(selection) ? tint : tint.opacity(0.2),
            in: RoundedRectangle(cornerRadius: 14, style: .continuous)
        )
    }

    private var emojiHint: String {
        #if os(macOS)
        "Opens the character palette"
        #else
        "Opens the emoji keyboard"
        #endif
    }

    @ViewBuilder
    private var emojiInput: some View {
        #if os(iOS)
        EmojiField(
            text: $emojiDraft,
            request: emojiRequest,
            textColor: UIColor(DaylightTheme.titleColor(for: colorScheme))
        )
        .frame(maxWidth: .infinity, minHeight: 28, alignment: .leading)
        #elseif os(macOS)
        TextField("Any emoji", text: $emojiDraft)
            .focused($emojiFocused)
            .textFieldStyle(.plain)
            .font(.headline)
            .foregroundStyle(DaylightTheme.titleColor(for: colorScheme))
        #endif
    }

    private func openEmojiKeyboard() {
        emojiRequest += 1
    }

    private func acceptEmoji(_ value: String) {
        guard let emoji = InterludeIcon.firstEmoji(in: value) else {
            if !value.isEmpty {
                emojiDraft = ""
            }
            return
        }
        selection = emoji
        emojiDraft = ""
        emojiFocused = false
        dismiss()
    }
}

#if os(iOS)
private struct EmojiField: UIViewRepresentable {
    @Binding var text: String
    var request: Int
    var textColor: UIColor

    func makeUIView(context: Context) -> EmojiTextField {
        let field = EmojiTextField(frame: .zero)
        field.addTarget(context.coordinator, action: #selector(Coordinator.changed(_:)), for: .editingChanged)
        return field
    }

    func updateUIView(_ uiView: EmojiTextField, context: Context) {
        uiView.textColor = textColor
        uiView.tintColor = textColor
        uiView.attributedPlaceholder = NSAttributedString(
            string: "Any emoji",
            attributes: [.foregroundColor: textColor.withAlphaComponent(0.45)]
        )
        guard context.coordinator.appliedRequest != request else { return }
        context.coordinator.appliedRequest = request
        guard request > 0 else { return }
        DispatchQueue.main.async {
            uiView.becomeFirstResponder()
            uiView.reloadInputViews()
        }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: EmojiTextField, context: Context) -> CGSize? {
        CGSize(width: proposal.width ?? 28, height: max(proposal.height ?? 28, 28))
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(text: $text)
    }

    final class Coordinator: NSObject {
        var text: Binding<String>
        var appliedRequest = 0

        init(text: Binding<String>) {
            self.text = text
        }

        @objc func changed(_ field: UITextField) {
            let value = field.text ?? ""
            guard !value.isEmpty else { return }
            field.text = ""
            let binding = text
            DispatchQueue.main.async {
                binding.wrappedValue = value
            }
        }
    }
}

private final class EmojiTextField: UITextField {
    override init(frame: CGRect) {
        super.init(frame: frame)
        borderStyle = .none
        backgroundColor = .clear
        font = .preferredFont(forTextStyle: .headline)
        adjustsFontForContentSizeCategory = true
        autocorrectionType = .no
        autocapitalizationType = .none
        spellCheckingType = .no
        smartDashesType = .no
        smartQuotesType = .no
        smartInsertDeleteType = .no
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
    }

    override var textInputContextIdentifier: String? { "" }

    override var textInputMode: UITextInputMode? {
        UITextInputMode.activeInputModes.first { $0.primaryLanguage == "emoji" } ?? super.textInputMode
    }
}
#endif

