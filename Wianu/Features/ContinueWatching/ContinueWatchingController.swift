import Foundation
import Observation
import WebKit

struct ContinueWatchingEntry: Identifiable, Equatable, Codable {
    let id: String
    let titleID: String?
    let title: String
    let episodeID: String?
    let episodeTitle: String?
    let season: Int?
    let episode: Int?
    let storeOffer: Bool?
    let progress: Double?
    let url: URL
}

struct ContinueWatchingSnapshot: Codable {
    let entries: [ContinueWatchingEntry]
    let updatedAt: Date
    var profileID: String?
}

private struct ContinueWatchingProfile: Decodable {
    let profileID: String
}

private struct ContinueWatchingDiagnostics: Decodable {
    let diagnostics: String
}

private struct ContinueWatchingPayload: Decodable {
    let entries: [ContinueWatchingPayloadItem]
    let partial: Bool
    let startsAtBeginning: Bool?
    let profileID: String?
}

private struct ContinueWatchingPayloadItem: Decodable {
    let id: String
    let titleID: String?
    let title: String
    let episodeID: String?
    let episodeTitle: String?
    let season: Int?
    let episode: Int?
    let storeOffer: Bool?
    let progress: Double?
    // False means the reader could not determine the current episode; nil keeps legacy snapshot behavior.
    let episodeMetadataKnown: Bool?
    let url: URL?

    func episodeChanged(from previous: ContinueWatchingEntry?) -> Bool {
        guard let previous else { return false }

        if let episodeID, let previousID = previous.episodeID {
            return episodeID != previousID
        }

        return episodeMetadataKnown == true && (season != previous.season || episode != previous.episode)
    }
}

@MainActor
@Observable
final class ContinueWatchingController: NSObject, WKScriptMessageHandler, Identifiable {
    let adapter: ContinueWatchingAdapter
    var id: ContinueWatchingService {
        adapter.id
    }

    private(set) var entries: [ContinueWatchingEntry] = []
    private(set) var updatedAt: Date?
    private(set) var responseError = false
    private(set) var refreshID: UUID?
    private(set) var diagnostics: String?
    private(set) var storageError = false
    private(set) var profileID: String?

    private var handlerName: String {
        "continueWatching_" + id.rawValue
    }

    private let fileStore: JSONFileStore<ContinueWatchingSnapshot?>?
    private let refreshTimeout: Duration
    @ObservationIgnored
    private var refreshTask: Task<Void, Never>?

    init(
        adapter: ContinueWatchingAdapter,
        fileStore: JSONFileStore<ContinueWatchingSnapshot?>? = nil,
        refreshTimeout: Duration = .seconds(20)
    ) {
        self.adapter = adapter
        self.fileStore = fileStore
        self.refreshTimeout = refreshTimeout
        super.init()

        do {
            if let snapshot = try fileStore?.load(defaultValue: nil) {
                entries = snapshot.entries
                updatedAt = snapshot.updatedAt
                profileID = snapshot.profileID
            }
        } catch {
            storageError = true
        }
    }

    func install(in controller: WKUserContentController, script: String? = nil) {
        controller.add(self, contentWorld: .page, name: handlerName)
        controller.addUserScript(WKUserScript(
            source: script ?? adapter.observerScript,
            injectionTime: .atDocumentStart,
            forMainFrameOnly: true,
            in: .page
        ))
    }

    @discardableResult
    func beginRefresh() -> Task<Void, Never> {
        refreshTask?.cancel()
        responseError = false
        let id = UUID()
        refreshID = id
        let timeout = refreshTimeout

        let task = Task { [weak self] in
            do {
                try await Task.sleep(for: timeout)
            } catch { return }

            self?.finishRefreshIfWaiting(id)
        }
        refreshTask = task
        return task
    }

    func finishRefreshIfWaiting(_ id: UUID) {
        guard refreshID == id else { return }

        endRefresh()
        responseError = true
    }

    private func endRefresh() {
        refreshTask?.cancel()
        refreshTask = nil
        refreshID = nil
    }

    func clear() {
        entries = []
        diagnostics = nil
        updatedAt = nil
        profileID = nil
        responseError = false
        endRefresh()

        saveSnapshot(nil)
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.name == handlerName, message.frameInfo.isMainFrame, message.world == .page,
              let url = message.frameInfo.request.url,
              let json = message.body as? String
        else { return }

        receive(json: json, from: url)
    }

    func receive(json: String, from url: URL) {
        guard adapter.matches(url), json.utf8.count <= 128_000, let data = json.data(using: .utf8) else { return }

        if let report = try? JSONDecoder().decode(ContinueWatchingDiagnostics.self, from: data) {
            diagnostics = String(report.diagnostics.prefix(16000))
            return
        }

        let decoder = JSONDecoder()
        var payload = try? decoder.decode(ContinueWatchingPayload.self, from: data)
        if payload == nil,
           let profile = try? decoder.decode(ContinueWatchingProfile.self, from: data),
           let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           object["entries"] == nil
        {
            guard !profile.profileID.isEmpty, profile.profileID.count <= 150 else { return }

            if profileID != profile.profileID {
                entries = []
                updatedAt = nil
                profileID = profile.profileID
                saveSnapshot(nil)
            }
            return
        }

        if profileID != nil, payload?.profileID == nil {
            return
        }

        if let profileID = payload?.profileID,
           profileID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || profileID.count > 150
        {
            responseError = true
            endRefresh()
            return
        }
        if payload == nil, let items = try? decoder.decode([ContinueWatchingPayloadItem].self, from: data) {
            payload = ContinueWatchingPayload(entries: items, partial: false, startsAtBeginning: nil, profileID: nil)
        }

        guard let payload, let received = merge(payload) else {
            responseError = true
            endRefresh()
            return
        }

        if let profile = payload.profileID {
            profileID = profile
        }

        if entries != received {
            entries = received
        }

        let receivedAt = Date.now
        updatedAt = receivedAt
        responseError = false
        endRefresh()

        saveSnapshot(ContinueWatchingSnapshot(entries: received, updatedAt: receivedAt, profileID: profileID))
    }

    private func merge(_ payload: ContinueWatchingPayload) -> [ContinueWatchingEntry]? {
        let items = payload.entries
        guard items.count <= 100, items.allSatisfy({ !$0.title.isEmpty && $0.title.count <= 500 }) else {
            return nil
        }

        let profileChanged = payload.profileID != nil && payload.profileID != profileID
        let priorEntries = profileChanged ? [] : entries
        let previousEntries = Dictionary(priorEntries.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var seen: Set<String> = []
        var received: [ContinueWatchingEntry] = []

        for item in items {
            guard let destination = adapter.playbackURL(id: item.id, supplied: item.url) else {
                return nil
            }
            guard seen.insert(item.id).inserted else { continue }

            let previous = previousEntries[item.id]
            let changedEpisode = item.episodeChanged(from: previous)
            let preserveEpisode = item.episodeMetadataKnown == false && !changedEpisode
            let preserveProgress = !changedEpisode && (id == .netflix || item.episodeMetadataKnown != nil)

            received.append(ContinueWatchingEntry(
                id: item.id,
                titleID: item.titleID.flatMap { id.accepts($0) ? $0 : nil },
                title: item.title,
                episodeID: item.episodeID ?? (preserveEpisode ? previous?.episodeID : nil),
                episodeTitle: preserveEpisode ? previous?.episodeTitle : item.episodeTitle,
                season: preserveEpisode ? previous?.season : item.season,
                episode: preserveEpisode ? previous?.episode : item.episode,
                storeOffer: item.storeOffer,
                progress: item.progress.flatMap { (0 ... 1).contains($0) ? $0 : nil }
                    ?? (preserveProgress ? previous?.progress : nil),
                url: destination
            ))
        }

        guard payload.partial else { return received }

        if id == .netflix, payload.startsAtBeginning == true {
            let remaining = priorEntries.lazy.filter { !seen.contains($0.id) }
            return received + remaining.prefix(100 - received.count)
        }

        let updates = Dictionary(received.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let additions = received.filter { previousEntries[$0.id] == nil }.prefix(max(0, 100 - priorEntries.count))
        return priorEntries.map { updates[$0.id] ?? $0 } + additions
    }

    private func saveSnapshot(_ snapshot: ContinueWatchingSnapshot?) {
        do {
            try fileStore?.save(snapshot)
            storageError = false
        } catch {
            storageError = true
        }
    }
}
