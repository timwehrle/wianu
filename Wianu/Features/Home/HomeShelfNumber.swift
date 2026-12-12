import SwiftUI

struct HomeShelfNumber: View {
    let number: Int
    let width: CGFloat

    var body: some View {
        Text("\(number)")
            .font(.system(size: width * 1.7, weight: .black, design: .rounded))
            .monospacedDigit()
            .fixedSize()
            .frame(width: width, alignment: .leading)
            .foregroundStyle(.secondary.opacity(0.65))
            .accessibilityHidden(true)
    }
}
