import SwiftUI

struct HomeFeature: View {
    @Environment(\.colorScheme) private var colorScheme
    let media: TMDBMediaResult
    let artworkURL: URL?
    let position: Int
    let count: Int
    let previous: () -> Void
    let next: () -> Void
    let action: () -> Void

    var body: some View {
        Color.black
            .frame(height: 680)
            .overlay {
                HomeArtwork(
                    url: artworkURL,
                    contentMode: .fill,
                    placeholderTitle: nil,
                    alignment: .top,
                    backgroundColor: .black
                )
            }
            .overlay {
                LinearGradient(
                    stops: [
                        .init(color: .black.opacity(0.95), location: 0),
                        .init(color: .black.opacity(0.7), location: 0.3),
                        .init(color: .clear, location: 0.7)
                    ],
                    startPoint: .leading,
                    endPoint: .trailing
                )

                LinearGradient(
                    colors: [.clear, .black.opacity(0.65)],
                    startPoint: .center,
                    endPoint: .bottom
                )
            }
            .overlay(alignment: .bottom) {
                LinearGradient(
                    colors: [.clear, Color(nsColor: .windowBackgroundColor)],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(height: 260)
                .environment(\.colorScheme, colorScheme)
            }
            .overlay(alignment: .bottomLeading) {
                VStack(alignment: .leading, spacing: 12) {
                    Text(media.title)
                        .font(.system(size: 38, weight: .bold))
                        .lineLimit(2)
                        .shadow(color: .black.opacity(0.7), radius: 4)
                    Text([media.year, media.mediaType == .movie ? "Movie" : "TV Show"]
                        .compactMap(\.self).joined(separator: " · "))
                        .foregroundStyle(.secondary)
                    Button("Where to Watch", systemImage: "play.fill", action: action)
                        .buttonStyle(.borderedProminent)
                        .tint(.white)
                        .foregroundStyle(.black)
                        .controlSize(.large)
                }
                .frame(maxWidth: 420, alignment: .leading)
                .padding(.horizontal, 32)
                .padding(.bottom, 160)
            }
            .overlay(alignment: .topTrailing) {
                if count > 1 {
                    HStack(spacing: 8) {
                        Button("Previous Pick", systemImage: "chevron.left", action: previous)
                        Text("\(position) / \(count)")
                            .font(.caption.monospacedDigit().weight(.medium))
                            .accessibilityLabel("Pick \(position) of \(count)")
                        Button("Next Pick", systemImage: "chevron.right", action: next)
                    }
                    .labelStyle(.iconOnly)
                    .controlSize(.small)
                    .padding(.horizontal, 32)
                    .padding(.top, 80)
                }
            }
            .environment(\.colorScheme, .dark)
            .foregroundStyle(.white)
            .clipped()
    }
}
