import SwiftUI

enum HomeShelfLayout {
    static let posterWidth: CGFloat = 180
    static let spacing: CGFloat = 20
}

struct HomeShelf<Content: View>: View {
    let title: String
    var subtitle: String?
    var isNumbered = false
    @ViewBuilder let content: Content
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var position = ScrollPosition(x: 0)
    @State private var metrics = HomeShelfScrollMetrics(offset: 0, viewportWidth: 0, contentWidth: 0)

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(.title2.bold())
                    if let subtitle {
                        Text(subtitle).font(.subheadline).foregroundStyle(.secondary)
                    }
                }
                Spacer()
                HStack(spacing: 8) {
                    Button("Previous Titles", systemImage: "chevron.left") { page(by: -1) }
                        .disabled(metrics.offset <= 1)
                    Button("Next Titles", systemImage: "chevron.right") { page(by: 1) }
                        .disabled(metrics.offset >= metrics.maximumOffset - 1)
                }
                .labelStyle(.iconOnly)
                .controlSize(.small)
                .accessibilityLabel("\(title) navigation")
            }
            .padding(.horizontal, 32)
            ScrollView(.horizontal) {
                LazyHStack(spacing: isNumbered ? 28 : HomeShelfLayout.spacing) { content }
                    .padding(.horizontal, 32)
                    .padding(.vertical, 4)
            }
            .frame(height: 290)
            .scrollIndicators(.visible, axes: .horizontal)
            .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
            .scrollPosition($position)
            .onScrollGeometryChange(for: HomeShelfScrollMetrics.self) { geometry in
                HomeShelfScrollMetrics(
                    offset: max(0, geometry.contentOffset.x),
                    viewportWidth: geometry.containerSize.width,
                    contentWidth: geometry.contentSize.width
                )
            } action: { _, updated in
                metrics = updated
            }
        }
    }

    private func page(by direction: CGFloat) {
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.25)) {
            position.scrollTo(x: metrics.destination(direction: direction))
        }
    }
}

struct HomeShelfScrollMetrics: Equatable {
    let offset: CGFloat
    let viewportWidth: CGFloat
    let contentWidth: CGFloat

    var maximumOffset: CGFloat {
        max(0, contentWidth - viewportWidth)
    }

    func destination(direction: CGFloat) -> CGFloat {
        // Keep one card overlapping between pages to preserve the reader's place.
        let cardStride = HomeShelfLayout.posterWidth + HomeShelfLayout.spacing
        let pageWidth = max(cardStride, viewportWidth - cardStride)
        return min(maximumOffset, max(0, offset + direction * pageWidth))
    }
}
