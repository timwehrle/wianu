import SwiftUI

struct HomePosterCard: View {
    let media: TMDBMediaResult
    let posterURL: URL?
    let actionLabel: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HomeArtwork(url: posterURL, contentMode: .fill, placeholderTitle: media.title)
                .frame(width: HomeShelfLayout.posterWidth, height: 270)
                .overlay(alignment: .bottomLeading) {
                    Text([media.year, media.mediaType == .movie ? "Movie" : "TV Show"]
                        .compactMap(\.self).joined(separator: " · "))
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.white)
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, 24)
                        .background {
                            LinearGradient(
                                colors: [.clear, .black.opacity(0.9)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        }
                }
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .overlay {
                    RoundedRectangle(cornerRadius: 10).strokeBorder(.white.opacity(0.12))
                }
                .contentShape(RoundedRectangle(cornerRadius: 10))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(actionLabel): \(media.title)")
        .help("\(media.title) — \(actionLabel)")
        .contextMenu {
            Button(actionLabel, action: action)
        }
    }
}
