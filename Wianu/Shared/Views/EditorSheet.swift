import SwiftUI

struct EditorSheet<Content: View>: View {
    var width: CGFloat = 460
    let title: LocalizedStringKey
    let actionTitle: LocalizedStringKey
    let canSave: Bool
    let save: () -> Void
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            EditorSheetHeader(title: title) {
                Button(actionTitle, action: save)
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
                    .disabled(!canSave)
            }

            content
        }
        .padding(20)
        .frame(width: width)
        .presentationSizing(.fitted)
    }
}

struct EditorSheetHeader<Action: View>: View {
    @Environment(\.dismiss) private var dismiss

    let title: LocalizedStringKey
    @ViewBuilder let action: Action

    var body: some View {
        ZStack {
            Text(title)
                .font(.title3.weight(.semibold))
                .accessibilityAddTraits(.isHeader)

            HStack {
                Button("Cancel", role: .cancel, action: dismiss.callAsFunction)
                    .buttonStyle(.bordered)
                    .keyboardShortcut(.cancelAction)
                Spacer()
                action
            }
            .controlSize(.large)
            .buttonBorderShape(.capsule)
        }
    }
}

extension View {
    func editorFields() -> some View {
        textFieldStyle(.plain)
            .multilineTextAlignment(.trailing)
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .background(.quaternary.opacity(0.55), in: .rect(cornerRadius: 14))
    }
}
