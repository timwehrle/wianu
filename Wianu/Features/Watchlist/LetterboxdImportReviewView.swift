import SwiftUI

struct LetterboxdImportReviewView: View {
    @State var entries: [ImportReviewEntry]
    let skipped: Int
    let commit: ([WatchlistItem]) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        EditorSheet(
            width: 640,
            title: "Review Letterboxd Import",
            actionTitle: entries.count == 1 ? "Import Film" : "Import \(entries.count) Films",
            canSave: !entries.isEmpty,
            save: importFilms
        ) {
            summary

            List($entries) { $entry in
                HStack(spacing: 12) {
                    statusDot(entry.status.color)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(entry.item.title + (entry.item.year.map { " (\($0))" } ?? ""))
                            .fontWeight(.medium)
                            .accessibilityValue(Text(entry.status.label))
                        if let error = entry.error {
                            Text("Search failed: \(error)").font(.caption).foregroundStyle(.secondary)
                        } else if let reason = entry.reviewReason,
                                  entry.selectedID == nil || entry.idWithoutMetadata != nil
                        {
                            Text(reason).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    Spacer(minLength: 0)
                    matchPicker(for: $entry)
                }
                .padding(.vertical, 9)
                .listRowBackground(Color.clear)
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background(.quaternary.opacity(0.55))
            .clipShape(.rect(cornerRadius: 14))
            .frame(height: 350)

            Text("Films without a TMDB match keep their Letterboxd details.")
                .font(.callout)
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private func matchPicker(for entryBinding: Binding<ImportReviewEntry>) -> some View {
        let entry = entryBinding.wrappedValue
        if entry.candidates.isEmpty, entry.idWithoutMetadata == nil {
            Text("Keep original").foregroundStyle(.secondary)
        } else {
            Picker("TMDB match for \(entry.item.title)", selection: entryBinding.selectedID) {
                Text("Keep original").tag(Int?.none)
                if let movieID = entry.idWithoutMetadata {
                    Text("Use linked film").tag(Optional(movieID))
                }
                ForEach(entry.candidates) { candidate in
                    Text(candidate.title + (candidate.year.map { " (\($0))" } ?? ""))
                        .tag(Optional(candidate.id))
                }
            }
            .labelsHidden()
            .frame(width: 230, alignment: .trailing)
        }
    }

    private func importFilms() {
        commit(entries.map(\.resolvedItem))
        dismiss()
    }

    private var summary: some View {
        let matched = entries.count { $0.selectedID != nil }
        let unmatched = entries.count { $0.classification == .unmatched }

        return HStack(spacing: 16) {
            HStack(spacing: 6) {
                statusDot(.green)
                Text("\(matched) matched")
            }
            HStack(spacing: 6) {
                statusDot(.orange)
                Text("\(entries.count - matched - unmatched) to review")
            }
            HStack(spacing: 6) {
                statusDot(.secondary)
                Text("\(unmatched) unmatched")
            }
            if skipped > 0 {
                Spacer()
                Text("\(skipped) skipped")
                    .help("Duplicate or invalid entries")
            }
        }
        .foregroundStyle(.secondary)
    }

    private func statusDot(_ color: Color) -> some View {
        Circle().fill(color).frame(width: 8, height: 8).accessibilityHidden(true)
    }
}

private extension ImportReviewEntry {
    var status: (color: Color, label: LocalizedStringKey) {
        if selectedID != nil { return (.green, "Matched") }
        if classification == .unmatched { return (.secondary, "Unmatched") }
        return (.orange, "Needs review")
    }
}
