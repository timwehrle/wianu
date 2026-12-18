import SwiftUI

enum UpdateReminder: Equatable {
    case sidebar(String)
    case toolbar(String)

    init?(version: String?, columnVisibility: NavigationSplitViewVisibility) {
        guard let version else { return nil }

        self = columnVisibility == .detailOnly ? .toolbar(version) : .sidebar(version)
    }
}

struct UpdateReminderView: View {
    let version: String
    let action: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            Divider()
            Button(action: action) {
                HStack(spacing: 10) {
                    Image(systemName: "arrow.down.circle")
                        .font(.title2)
                        .foregroundStyle(.tint)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Update Available")
                            .fontWeight(.medium)
                        Text("Version \(version)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                }
                .padding(.vertical, 12)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Show the available update")
        }
        .padding(.horizontal)
    }
}
