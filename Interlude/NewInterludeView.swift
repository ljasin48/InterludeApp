import SwiftUI

struct NewInterludeView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    var onAdd: (SavedInterlude, Bool) -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("Add an interlude")
                    .font(.headline)
                    .foregroundStyle(DaylightTheme.titleColor(for: colorScheme))

                Text("Choose suggested interludes or create your own.")
                    .font(.subheadline)
                    .foregroundStyle(DaylightTheme.titleColor(for: colorScheme).opacity(0.72))

                ForEach(InterludeLibrary.suggestions) { template in
                    Button {
                        add(template.makeInterlude(), edit: false)
                    } label: {
                        SuggestionCard(
                            name: template.name,
                            detail: template.detail,
                            symbolName: template.symbolName,
                            tint: template.tint
                        )
                    }
                    .buttonStyle(.plain)
                }

                Button {
                    add(customInterlude, edit: true)
                } label: {
                    SuggestionCard(
                        name: "Custom interlude",
                        detail: "Tap the card to configure it",
                        symbolName: "slider.horizontal.3",
                        tint: DaylightTheme.pine
                    )
                }
                .buttonStyle(.plain)
            }
            .padding(16)
            .frame(maxWidth: 880)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .presentationCornerRadius(22)
        .presentationDragIndicator(.visible)
        .presentationBackground {
            LinearGradient(
                colors: DaylightTheme.backgroundColors(for: colorScheme),
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
    }

    private var customInterlude: SavedInterlude {
        SavedInterlude(
            name: "Custom interlude",
            symbolName: "slider.horizontal.3",
            tint: DaylightTheme.pine,
            tintName: "pine",
            repeatMinutes: 25
        )
    }

    private func add(_ interlude: SavedInterlude, edit: Bool) {
        onAdd(interlude, edit)
        dismiss()
    }
}

#Preview("Add") {
    NewInterludeView { _, _ in }
}
