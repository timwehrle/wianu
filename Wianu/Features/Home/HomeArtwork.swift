import SwiftUI

struct HomeArtwork: View {
    let url: URL?
    let contentMode: ContentMode
    let placeholderTitle: String?
    var alignment: Alignment = .center
    var backgroundColor: Color?

    var body: some View {
        Rectangle()
            .fill(.quaternary)
            .overlay {
                if let backgroundColor {
                    backgroundColor
                }
            }
            .overlay {
                GeometryReader { geometry in
                    AsyncImage(url: url) { image in
                        image.resizable().aspectRatio(contentMode: contentMode)
                    } placeholder: {
                        VStack(spacing: 12) {
                            Image(systemName: "film").font(.largeTitle).foregroundStyle(.tertiary)
                            if let placeholderTitle {
                                Text(placeholderTitle).font(.headline).multilineTextAlignment(.center).lineLimit(3)
                            }
                        }
                        .padding(16)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                    .frame(
                        width: geometry.size.width,
                        height: geometry.size.height,
                        alignment: alignment
                    )
                    .clipped()
                }
            }
            .accessibilityHidden(true)
    }
}
