import SwiftUI

struct TMDBProviderPicker: View {
    let providers: [TMDBProvider]
    @Binding var selection: [TMDBProviderReference]
    @State private var isPresented = false
    @State private var query = ""

    private var filteredProviders: [TMDBProvider] {
        let trimmedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)

        guard !trimmedQuery.isEmpty else { return providers }

        return providers.filter {
            $0.name.localizedCaseInsensitiveContains(trimmedQuery)
        }
    }

    var body: some View {
        let selectionLabel = selection.isEmpty ? "None" : selection.map(\.name).joined(separator: ", ")

        Button {
            isPresented.toggle()
        } label: {
            HStack(spacing: 6) {
                Text("Providers").fixedSize()
                Spacer()
                Text(selectionLabel)
                    .lineLimit(1)
                    .foregroundStyle(selection.isEmpty ? .secondary : .primary)

                Image(systemName: "chevron.up.chevron.down")
                    .foregroundStyle(.secondary)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("TMDB providers")
        .accessibilityValue(selectionLabel)
        .popover(isPresented: $isPresented, arrowEdge: .bottom) {
            VStack(spacing: 8) {
                TextField("Search providers", text: $query)
                    .textFieldStyle(.roundedBorder)

                List(filteredProviders) { provider in
                    providerToggle(provider)
                }
                .listStyle(.plain)

                HStack {
                    Button("Clear All") { selection.removeAll() }
                        .disabled(selection.isEmpty)

                    Spacer()

                    Button("Done") { isPresented = false }
                }
            }
            .multilineTextAlignment(.leading)
            .controlSize(.regular)
            .padding(12)
            .frame(width: 320, height: 360)
        }
    }

    private func providerToggle(_ provider: TMDBProvider) -> some View {
        Toggle(provider.name, isOn: Binding(
            get: { selection.contains(where: { $0.id == provider.id }) },
            set: { isSelected in
                if isSelected {
                    selection.append(TMDBProviderReference(id: provider.id, name: provider.name))
                } else {
                    selection.removeAll { $0.id == provider.id }
                }
            }
        ))
        .toggleStyle(.checkbox)
    }
}
