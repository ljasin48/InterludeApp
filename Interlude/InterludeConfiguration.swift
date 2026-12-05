import SwiftUI

struct InterludeConfiguration: View {
    @Binding var interlude: SavedInterlude

    @Environment(\.colorScheme) private var colorScheme
    @FocusState private var nameFocused: Bool
    @State private var showsIconPicker = false

    var body: some View {
        ScrollView {
            editor
                .padding(16)
                .frame(maxWidth: 880)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .presentationCornerRadius(22)
        .presentationBackground {
            CardGlassBackground(tint: interlude.tint)
        }
        .onAppear {
            InterludeNotifications.requestAccess()
        }
        .sheet(isPresented: $showsIconPicker) {
            IconPicker(selection: $interlude.symbolName, tint: interlude.tint)
        }
    }

    private var editor: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center, spacing: 12) {
                Button {
                    nameFocused = false
                    showsIconPicker = true
                } label: {
                    InterludeDecal(symbolName: interlude.symbolName, tint: interlude.tint)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Choose icon")

                nameField
            }

            appearanceControls

            Stepper(value: $interlude.repeatMinutes, in: 1...180) {
                Text(InterludeSchedule.everyPhrase(interlude.repeatMinutes))
            }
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

    private var appearanceControls: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Color")
                .font(.subheadline)
                .foregroundStyle(DaylightTheme.detailColor(interlude.tint, for: colorScheme))
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(DaylightTheme.swatches) { swatch in
                        Button {
                            interlude.tintName = swatch.name
                            interlude.tint = swatch.color
                        } label: {
                            Circle()
                                .fill(swatch.color)
                                .frame(width: 28, height: 28)
                                .overlay {
                                    if interlude.tintName == swatch.name {
                                        Circle()
                                            .strokeBorder(DaylightTheme.titleColor(for: colorScheme), lineWidth: 2)
                                            .padding(2)
                                    }
                                }
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(swatch.name)
                        .accessibilityAddTraits(interlude.tintName == swatch.name ? .isSelected : [])
                    }
                }
            }
        }
    }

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
    let tint: Color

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

