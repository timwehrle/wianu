import SwiftUI

struct LetterboxdImportView: View {
    let url: URL
    let existingItems: [WatchlistItem]
    let client: TMDBClient
    let onFinish: (LetterboxdImportModel) -> Void

    @State private var model = LetterboxdImportModel()
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        progress
            .interactiveDismissDisabled()
            .presentationSizing(.fitted)
            .task {
                await model.load(from: url, existingItems: existingItems, client: client)
                guard !Task.isCancelled else { return }

                dismiss()
                onFinish(model)
            }
    }

    private var progress: some View {
        VStack(spacing: 20) {
            EditorSheetHeader(title: "Letterboxd Import") { EmptyView() }

            VStack(alignment: .leading, spacing: 10) {
                if model.totalCount == 0 {
                    Text("Reading watchlist…")
                    ProgressView().progressViewStyle(.linear)
                } else {
                    HStack {
                        Text(model.currentTitle.isEmpty ? "Looking up films…" : model.currentTitle)
                            .lineLimit(1)
                        Spacer()
                        Text("\(model.entries.count) of \(model.totalCount) checked")
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                            .fixedSize()
                    }
                    ProgressView(value: Double(model.entries.count), total: Double(model.totalCount))
                }
            }
        }
        .padding(20)
        .frame(width: 460)
    }
}
