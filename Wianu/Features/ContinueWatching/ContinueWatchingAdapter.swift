import Foundation

enum ContinueWatchingService: String, CaseIterable, Identifiable, Sendable {
    case hboMax, netflix, primeVideo, disneyPlus, appleTV

    var id: Self {
        self
    }
}

struct ContinueWatchingAdapter: Identifiable {
    let id: ContinueWatchingService
    let name: String
    let hosts: [String]
    let homePath: String

    static let hboMax = Self(id: .hboMax, name: "HBO Max", hosts: ["hbomax.com"], homePath: "/")
    static let netflix = Self(id: .netflix, name: "Netflix", hosts: ["netflix.com"], homePath: "/browse")
    static let primeVideo = Self(
        id: .primeVideo, name: "Prime Video",
        hosts: ["primevideo.com", "amazon.com", "amazon.de", "amazon.co.uk"], homePath: "/"
    )
    static let disneyPlus = Self(id: .disneyPlus, name: "Disney+", hosts: ["disneyplus.com"], homePath: "/home")
    static let appleTV = Self(id: .appleTV, name: "Apple TV", hosts: ["tv.apple.com"], homePath: "/")
    static let all: [Self] = [.hboMax, .netflix, .primeVideo, .disneyPlus, .appleTV]

    func matches(_ url: URL?) -> Bool {
        guard let host = url?.host()?.lowercased() else { return false }

        return hosts.contains { host == $0 || host.hasSuffix("." + $0) }
    }

    func refreshURL(for siteURL: URL) -> URL? {
        guard matches(siteURL), var components = URLComponents(url: siteURL, resolvingAgainstBaseURL: false)
        else { return nil }

        components.path = id == .primeVideo && !(siteURL.host()?.hasSuffix("primevideo.com") ?? false)
            ? "/gp/video/storefront" : homePath
        components.query = nil
        components.fragment = nil

        return components.url
    }

    func playbackURL(id contentID: String, supplied: URL?) -> URL? {
        guard !contentID.isEmpty, contentID.count <= 150,
              contentID.range(of: "^[A-Za-z0-9._-]+$", options: .regularExpression) != nil
        else { return nil }

        if id == .hboMax {
            guard UUID(uuidString: contentID) != nil else { return nil }

            return URL(string: "https://www.hbomax.com/video/watch/" + contentID.lowercased())
        }

        guard let supplied, matches(supplied), supplied.scheme == "https",
              supplied.user == nil, supplied.password == nil else { return nil }

        switch id {
        case .netflix:
            let previewID = URLComponents(url: supplied, resolvingAgainstBaseURL: false)?
                .queryItems?.first { $0.name == "jbv" }?.value
            let matchesPath = ["/watch/" + contentID, "/title/" + contentID].contains(supplied.path)
            let matchesPreview = supplied.path == "/browse" && previewID == contentID

            guard contentID.allSatisfy(\.isNumber), matchesPath || matchesPreview else { return nil }

        case .primeVideo:
            guard supplied.path.contains("/detail/") else { return nil }

        case .disneyPlus:
            guard supplied.path.contains("/play/") || supplied.path.contains("/video/")
                || supplied.path.contains("/browse/entity-") else { return nil }

        case .appleTV:
            guard supplied.path.contains("/episode/") || supplied.path.contains("/movie/")
                || supplied.path.contains("/show/") else { return nil }

        case .hboMax:
            return nil
        }

        return supplied
    }

    var observerScript: String {
        ContinueWatchingScripts.source(for: self)
    }
}

extension ContinueWatchingService {
    var providerKey: String {
        rawValue.lowercased()
    }

    func accepts(_ value: String) -> Bool {
        let uuid = #/[a-f0-9]{8}(?:-[a-f0-9]{4}){3}-[a-f0-9]{12}/#
        switch self {
        case .netflix: return value.wholeMatch(of: #/[0-9]{6,8}/#) != nil
        case .primeVideo: return value.wholeMatch(of: #/0[A-Z0-9]{25}/#) != nil
        case .appleTV: return value.wholeMatch(of: #/umc\.cmc\.[a-z0-9]{22,25}/#) != nil
        case .hboMax: return value.wholeMatch(of: uuid) != nil
        case .disneyPlus:
            let prefix = "entity-"
            return value.hasPrefix(prefix) && value.dropFirst(prefix.count).wholeMatch(of: uuid) != nil
        }
    }

    func titleURL(id: String, type: TMDBMediaType, region: String) -> URL? {
        guard accepts(id) else { return nil }

        let kind = type == .movie ? "movie" : "show"
        switch self {
        case .netflix: return URL(string: "https://www.netflix.com/title/" + id)
        case .primeVideo: return URL(string: "https://www.primevideo.com/detail/" + id)
        case .appleTV: return URL(string: "https://tv.apple.com/\(kind)/" + id)
        case .disneyPlus: return URL(string: "https://www.disneyplus.com/browse/" + id)
        case .hboMax:
            guard region.utf8.count == 2, region.allSatisfy({ $0.isASCII && $0.isLetter }) else { return nil }

            return URL(string: "https://www.hbomax.com/\(region.lowercased())/en/\(kind)/" + id)
        }
    }

    func titleID(for entry: ContinueWatchingEntry) -> String? {
        if let titleID = entry.titleID { return accepts(titleID) ? titleID : nil }

        // Older snapshots can contain only the playback ID.
        let candidate: String
        switch self {
        case .hboMax:
            guard entry.episode == nil, entry.episodeTitle == nil else { return nil }

            candidate = entry.id.lowercased()
        case .appleTV:
            guard !entry.url.path.contains("/episode/") else { return nil }

            candidate = entry.id
        case .disneyPlus:
            candidate = entry.url.path.contains("/browse/entity-") ? entry.url.lastPathComponent : entry.id
        case .netflix, .primeVideo:
            candidate = entry.id
        }
        return accepts(candidate) ? candidate : nil
    }
}
