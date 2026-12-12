import SwiftUI

nonisolated struct HomeShelfLayout: Equatable, Sendable {
    static let inset: CGFloat = 32
    static let spacing: CGFloat = 20
    static let weeklySpacing: CGFloat = 28

    let posterWidth: CGFloat
    var numberWidth: CGFloat {
        posterWidth / 2
    }

    var weeklyStride: CGFloat {
        posterWidth + numberWidth + Self.weeklySpacing
    }

    init(width: CGFloat) {
        // Each of the five Weekly picks reserves half a poster for its number.
        let available = width - 2 * Self.inset - 4 * Self.weeklySpacing
        posterWidth = max(120, (available / 7.5).rounded(.down))
    }
}

struct HomeShelf<Content: View>: View {
    let title: String
    var subtitle: String?
    let layout: HomeShelfLayout
    var isNumbered = false
    @ViewBuilder let content: Content
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var position = ScrollPosition(x: 0)
    @State private var isAtStart = true
    @State private var isAtEnd = false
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
                if metrics.maximumOffset > 0 {
                    HStack(spacing: 8) {
                        HomeNavigationButton("Previous Titles", systemImage: "chevron.left") { page(by: -1) }
                            .disabled(isAtStart)
                        HomeNavigationButton("Next Titles", systemImage: "chevron.right") { page(by: 1) }
                            .disabled(isAtEnd)
                    }
                    .accessibilityLabel("\(title) navigation")
                }
            }
            .padding(.horizontal, HomeShelfLayout.inset)
            ScrollView(.horizontal) {
                LazyHStack(spacing: isNumbered ? HomeShelfLayout.weeklySpacing : HomeShelfLayout.spacing) { content }
                    .padding(.horizontal, HomeShelfLayout.inset)
                    .padding(.vertical, 4)
                    .overlay(alignment: .leading) {
                        Color.clear.frame(width: 1)
                            .onScrollVisibilityChange(threshold: 1) { isAtStart = $0 }
                    }
                    .overlay(alignment: .trailing) {
                        Color.clear.frame(width: 1)
                            .onScrollVisibilityChange(threshold: 1) { isAtEnd = $0 }
                    }
            }
            .frame(height: layout.posterWidth * 1.5 + 8)
            .scrollIndicators(.never, axes: .horizontal)
            .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
            .scrollPosition($position)
            .onScrollGeometryChange(for: HomeShelfScrollMetrics.self) { geometry in
                HomeShelfScrollMetrics(
                    offset: max(0, geometry.contentOffset.x + geometry.contentInsets.leading),
                    viewportWidth: geometry.containerSize.width,
                    contentWidth: geometry.contentSize.width
                        + geometry.contentInsets.leading + geometry.contentInsets.trailing,
                    leadingInset: geometry.contentInsets.leading
                )
            } action: { _, updated in
                metrics = updated
            }
        }
    }

    private func page(by direction: CGFloat) {
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.25)) {
            let stride = isNumbered ? layout.weeklyStride : layout.posterWidth + HomeShelfLayout.spacing
            position.scrollTo(x: metrics.destination(direction: direction, cardStride: stride) - metrics.leadingInset)
        }
    }
}

struct HomeShelfScrollMetrics: Equatable {
    let offset: CGFloat
    let viewportWidth: CGFloat
    let contentWidth: CGFloat
    var leadingInset: CGFloat = 0

    var maximumOffset: CGFloat {
        max(0, contentWidth - viewportWidth)
    }

    func destination(direction: CGFloat, cardStride: CGFloat) -> CGFloat {
        // Keep one card overlapping between pages to preserve the reader's place.
        let pageWidth = max(cardStride, viewportWidth - cardStride)
        return min(maximumOffset, max(0, offset + direction * pageWidth))
    }
}

struct HomeNavigationButton: View {
    let title: String
    let systemImage: String
    let action: () -> Void

    init(_ title: String, systemImage: String, action: @escaping () -> Void) {
        self.title = title
        self.systemImage = systemImage
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .frame(width: 20, height: 20)
        }
        .buttonStyle(.glass)
        .buttonBorderShape(.circle)
        .controlSize(.small)
        .accessibilityLabel(title)
        .help(title)
    }
}
