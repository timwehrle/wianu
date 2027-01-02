import SwiftUI

struct WatchlistItemEditorView: View {
    @Environment(\.dismiss) private var dismiss
    @FocusState private var titleFocused: Bool

    let item: WatchlistItem?
    let onSave: (String, Int?, URL?) -> Void

    @State private var title: String
    @State private var year: String
    @State private var urlString: String

    init(
        item: WatchlistItem? = nil,
        onSave: @escaping (String, Int?, URL?) -> Void
    ) {
        self.item = item
        self.onSave = onSave
        _title = State(initialValue: item?.title ?? "")
        _year = State(initialValue: item?.year.map(String.init) ?? "")
        _urlString = State(initialValue: item?.url?.absoluteString ?? "")
    }

    var body: some View {
        EditorSheet(
            title: item == nil ? "Add Title" : "Edit Title",
            actionTitle: item == nil ? "Add" : "Save",
            canSave: isValid,
            save: save
        ) {
            VStack(spacing: 11) {
                LabeledContent("Title") {
                    TextField("Title", text: $title, prompt: Text("Movie or TV show"))
                        .focused($titleFocused)
                }
                Divider()
                LabeledContent("Year") {
                    TextField("Year", text: $year, prompt: Text("Optional"))
                }
                if !yearIsValid {
                    validationMessage("Enter a year between 1888 and 2100.")
                }
                Divider()
                LabeledContent("Link") {
                    TextField("Link", text: $urlString, prompt: Text("Optional"))
                        .autocorrectionDisabled()
                }
                if !urlIsValid {
                    validationMessage("Enter a valid HTTPS link.")
                }
            }
            .editorFields()
        }
        .defaultFocus($titleFocused, true)
    }

    private var trimmedTitle: String {
        title.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var trimmedYear: String {
        year.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var parsedYear: Int? {
        Int(trimmedYear)
    }

    private var yearIsValid: Bool {
        trimmedYear.isEmpty
            || (trimmedYear.count == 4
                && parsedYear.map { (1888 ... 2100).contains($0) } == true)
    }

    private var trimmedURLString: String {
        urlString.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var parsedURL: URL? {
        guard !trimmedURLString.isEmpty else { return nil }

        let value = trimmedURLString.contains("://")
            ? trimmedURLString
            : "https://\(trimmedURLString)"

        guard let url = URL(string: value),
              url.scheme?.lowercased() == "https",
              url.host() != nil,
              url.user() == nil,
              url.password() == nil
        else { return nil }

        return url
    }

    private var urlIsValid: Bool {
        trimmedURLString.isEmpty || parsedURL != nil
    }

    private var isValid: Bool {
        !trimmedTitle.isEmpty && yearIsValid && urlIsValid
    }

    private func validationMessage(_ message: LocalizedStringKey) -> some View {
        Text(message)
            .font(.callout)
            .foregroundStyle(.red)
    }

    private func save() {
        guard isValid else { return }

        onSave(trimmedTitle, parsedYear, parsedURL)
        dismiss()
    }
}
