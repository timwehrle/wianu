import SwiftUI

struct WhatToWatchResultsView: View {
    let model: AppModel
    let results: [TMDBMediaResult]
    let page: Int?
    let totalPages: Int
    let isLoading: Bool
    let error: String?
    let search: (Int) -> Void

    var body: some View {
        if isLoading {
            ProgressView("Finding suggestions…")
        }
        if let error {
            Text(error).foregroundStyle(.secondary)
            Button("Retry") {
                if let page {
                    search(page)
                }
            }
        } else if page != nil, !isLoading, results.isEmpty {
            Text("No titles found. Try another mood, more services, or a longer runtime.")
                .foregroundStyle(.secondary)
        }
        if !results.isEmpty {
            Divider().padding(.top, 8)
            HStack(alignment: .firstTextBaseline) {
                Text("Your suggestions").font(.title2.bold())
                Spacer()
                Text("Availability by JustWatch").font(.caption).foregroundStyle(.secondary)
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 180), alignment: .top)], alignment: .leading) {
                ForEach(results) { media in
                    VStack(alignment: .leading) {
                        HomePosterCard(
                            media: media,
                            posterURL: model.tmdbSearch.imageConfiguration?.posterURL(path: media.posterPath),
                            actionLabel: "Where to Watch"
                        ) {
                            model.showCommandPalette(query: media.title)
                            model.tmdbSearch.select(media)
                        }
                        Text(media.title).font(.headline).lineLimit(2)
                    }
                }
            }
            if let page, page < totalPages {
                Button("Show More") { search(page + 1) }.disabled(isLoading)
            }
        }
    }
}
