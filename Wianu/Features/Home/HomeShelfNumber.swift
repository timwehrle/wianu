import SwiftUI

struct HomeShelfNumber: View {
    let number: Int

    var body: some View {
        Text("\(number)")
            .font(.system(size: 150, weight: .black, design: .rounded))
            .monospacedDigit()
            .foregroundStyle(.secondary.opacity(0.65))
            .accessibilityHidden(true)
    }
}
