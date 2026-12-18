import SwiftUI
import Testing
@testable import Wianu

@MainActor
@Suite("Update reminder")
struct UpdateReminderTests {
    @Test func `the reminder moves to the toolbar only when the sidebar is hidden`() {
        let version = "1.11.0"
        #expect(UpdateReminder(version: version, columnVisibility: .automatic) == .sidebar(version))
        #expect(UpdateReminder(version: version, columnVisibility: .detailOnly) == .toolbar(version))
        #expect(UpdateReminder(version: version, columnVisibility: .all) == .sidebar(version))
    }

    @Test func `no reminder appears in either location without an available update`() {
        #expect(UpdateReminder(version: nil, columnVisibility: .all) == nil)
        #expect(UpdateReminder(version: nil, columnVisibility: .detailOnly) == nil)
    }
}
