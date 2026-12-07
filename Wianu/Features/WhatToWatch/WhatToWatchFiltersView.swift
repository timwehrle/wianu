import SwiftUI

struct WhatToWatchFiltersView: View {
    @Binding var mood: WatchMood
    @Binding var type: TMDBMediaType
    @Binding var runtime: Int
    @Binding var excludedProviders: Set<Int>
    let providers: [TMDBProviderReference]
    let region: String
    let isSearching: Bool
    let search: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            VStack(alignment: .leading, spacing: 6) {
                Text("What to Watch")
                    .font(.largeTitle.bold())
                Text("Find something that fits the moment.")
                    .foregroundStyle(.secondary)
            }

            moodSelector
            Divider()
            viewingOptions

            Button(action: search) {
                WatchLoadingLabel("Find Something to Watch", systemImage: "magnifyingglass", isLoading: isSearching)
            }
            .accessibilityLabel(isSearching ? "Finding suggestions" : "Find Something to Watch")
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(isSearching || providers.allSatisfy { excludedProviders.contains($0.id) })
        }
    }

    private var moodSelector: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("What are you in the mood for?")
                .font(.title3.weight(.semibold))

            ViewThatFits(in: .horizontal) {
                moodPicker
                    .pickerStyle(.segmented)
                    .fixedSize(horizontal: true, vertical: false)
                moodPicker
                    .pickerStyle(.menu)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Text(mood.description)
                .font(.subheadline)
                .foregroundStyle(.secondary)

            Text("Suggestions use TMDB genres and keywords, so results may vary.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var moodPicker: some View {
        Picker("Mood", selection: $mood) {
            ForEach(WatchMood.allCases) { option in
                Text(option.rawValue).tag(option)
            }
        }
        .labelsHidden()
        .controlSize(.large)
    }

    private var viewingOptions: some View {
        VStack(alignment: .leading, spacing: 20) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .top, spacing: 32) {
                    mediaTypePicker
                    if type == .movie {
                        runtimePicker
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                VStack(alignment: .leading, spacing: 16) {
                    mediaTypePicker
                    if type == .movie {
                        runtimePicker
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            serviceSelector
        }
    }

    private var mediaTypePicker: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("I’m looking for").font(.headline)
            Picker("Type", selection: $type) {
                Text("Movies").tag(TMDBMediaType.movie)
                Text("TV Shows").tag(TMDBMediaType.tv)
            }
            .labelsHidden()
            .pickerStyle(.segmented)
            .controlSize(.large)
            .fixedSize(horizontal: true, vertical: false)
        }
    }

    private var runtimePicker: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Time available").font(.headline)
            Picker("Maximum runtime", selection: $runtime) {
                Text("Any length").tag(0)
                Text("Up to 90 minutes").tag(90)
                Text("Up to 120 minutes").tag(120)
            }
            .labelsHidden()
            .controlSize(.large)
            .fixedSize(horizontal: true, vertical: false)
        }
    }

    private var serviceSelector: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("Your services").font(.headline)
                Text(region).font(.caption).foregroundStyle(.secondary)
            }
            if providers.isEmpty {
                Text("Add providers to your sites to find titles available on your services.")
                    .foregroundStyle(.secondary)
            } else {
                Menu {
                    ForEach(providers, id: \.id) { provider in
                        Toggle(provider.name, isOn: Binding(
                            get: { !excludedProviders.contains(provider.id) },
                            set: { enabled in
                                if enabled {
                                    excludedProviders.remove(provider.id)
                                } else {
                                    excludedProviders.insert(provider.id)
                                }
                            }
                        ))
                    }
                } label: {
                    Label(serviceSelectionTitle, systemImage: "checklist")
                }
                .menuStyle(.button)
                .buttonStyle(.bordered)
                .controlSize(.large)

                Text(selectedServiceNames)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: 460, alignment: .leading)
    }

    private var selectedProviders: [TMDBProviderReference] {
        providers.filter { !excludedProviders.contains($0.id) }
    }

    private var serviceSelectionTitle: String {
        if selectedProviders.isEmpty {
            return "Select Services"
        }
        if selectedProviders.count == providers.count {
            return "All Services"
        }
        return "\(selectedProviders.count) Selected"
    }

    private var selectedServiceNames: String {
        if selectedProviders.isEmpty {
            return "Choose at least one service."
        }
        return selectedProviders.map(\.name).joined(separator: ", ")
    }
}
