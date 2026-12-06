import Combine
import Foundation

@MainActor
final class PPFavoritesStore: ObservableObject {
    static let shared = PPFavoritesStore()

    @Published private(set) var items: [PPFavoriteMedia] = []

    private let storageKey = "pelisplushd_tv_favorites_v1"

    private init() {
        reloadFromStorage(saveIfDeduplicated: true)
    }

    func reloadFromStorage(saveIfDeduplicated: Bool = false) {
        if let data = UserDefaults.standard.data(forKey: storageKey),
           let decoded = try? JSONDecoder().decode([PPFavoriteMedia].self, from: data) {
            let deduped = Self.deduplicatedFavorites(decoded)
            items = deduped
            if saveIfDeduplicated && deduped.count != decoded.count {
                save()
            }
        } else {
            items = []
        }
    }

    func isFavorite(_ url: URL) -> Bool {
        let key = Self.normalize(url)
        return items.contains { Self.normalize($0.url) == key || $0.id == key }
    }

    func toggle(detail: PPTitleDetail) -> Bool {
        let key = Self.normalize(detail.url)
        if items.contains(where: { Self.normalize($0.url) == key || $0.id == key }) {
            items.removeAll { Self.normalize($0.url) == key || $0.id == key }
            save()
            return false
        } else {
            let entry = PPFavoriteMedia(
                id: key,
                title: detail.title,
                year: detail.year,
                kind: detail.kind,
                url: detail.url,
                posterURL: detail.posterURL,
                addedAt: Date()
            )
            items.insert(entry, at: 0)
            save()
            return true
        }
    }

    func remove(_ item: PPFavoriteMedia) {
        items.removeAll { $0.id == item.id }
        save()
    }

    private func save() {
        if let data = try? JSONEncoder().encode(items) {
            UserDefaults.standard.set(data, forKey: storageKey)
        }
    }

    nonisolated static func normalize(_ url: URL) -> String {
        let cleanPath = url.path.trimmingCharacters(in: CharacterSet(charactersIn: "/")).lowercased()
        if !cleanPath.isEmpty {
            return cleanPath
        }
        return url.absoluteString.trimmingCharacters(in: CharacterSet(charactersIn: "/")).lowercased()
    }

    private static func deduplicatedFavorites(_ list: [PPFavoriteMedia]) -> [PPFavoriteMedia] {
        var seen = Set<String>()
        var result: [PPFavoriteMedia] = []
        for item in list {
            let key = normalize(item.url)
            guard seen.insert(key).inserted else { continue }
            result.append(PPFavoriteMedia(
                id: key,
                title: item.title,
                year: item.year,
                kind: item.kind,
                url: item.url,
                posterURL: item.posterURL,
                addedAt: item.addedAt
            ))
        }
        return result
    }
}

@MainActor
final class PPHistoryStore: ObservableObject {
    static let shared = PPHistoryStore()

    @Published private(set) var entries: [PPHistoryEntry] = []

    private let storageKey = "pelisplushd_tv_history_v1"

    private init() {
        reloadFromStorage(saveIfDeduplicated: true)
    }

    func reloadFromStorage(saveIfDeduplicated: Bool = false) {
        if let data = UserDefaults.standard.data(forKey: storageKey),
           let decoded = try? JSONDecoder().decode([PPHistoryEntry].self, from: data) {
            let deduped = Self.deduplicatedHistory(decoded)
            entries = deduped
            if saveIfDeduplicated && deduped.count != decoded.count {
                save()
            }
        } else {
            entries = []
        }
    }

    func record(stream: PPPlayableStream) {
        let baseKey = PPFavoritesStore.normalize(stream.seriesURL)
        let entryID: String
        if let s = stream.season, let e = stream.episode {
            entryID = "\(baseKey)#s\(s)-e\(e)"
        } else {
            entryID = baseKey
        }

        let kind: PPMediaKind
        if stream.seriesURL.path.contains("/anime/") {
            kind = .anime
        } else if stream.seriesURL.path.contains("/serie/") {
            kind = .series
        } else {
            kind = .movie
        }

        let entry = PPHistoryEntry(
            id: entryID,
            title: stream.title,
            subtitle: stream.subtitle,
            kind: kind,
            url: stream.seriesURL,
            posterURL: stream.posterURL,
            season: stream.season,
            episode: stream.episode,
            watchedAt: Date()
        )
        entries.removeAll {
            let existingBase = PPFavoritesStore.normalize($0.url)
            if let s = stream.season, let e = stream.episode {
                return ($0.id == entryID) || (existingBase == baseKey && $0.season == s && $0.episode == e) || ($0.id == baseKey)
            }
            return ($0.id == entryID) || (existingBase == baseKey && $0.season == nil && $0.episode == nil)
        }
        entries.insert(entry, at: 0)
        if entries.count > 150 {
            entries = Array(entries.prefix(150))
        }
        save()
    }

    func isEpisodeWatched(seriesURL: URL, season: Int, episode: Int) -> Bool {
        let baseKey = PPFavoritesStore.normalize(seriesURL)
        let id = "\(baseKey)#s\(season)-e\(episode)"
        return entries.contains {
            $0.id == id || (PPFavoritesStore.normalize($0.url) == baseKey && $0.season == season && $0.episode == episode)
        }
    }

    func remove(_ entry: PPHistoryEntry) {
        entries.removeAll { $0.id == entry.id }
        save()
    }

    func clearAll() {
        entries = []
        UserDefaults.standard.removeObject(forKey: storageKey)
    }

    private func save() {
        if let data = try? JSONEncoder().encode(entries) {
            UserDefaults.standard.set(data, forKey: storageKey)
        }
    }

    private static func deduplicatedHistory(_ list: [PPHistoryEntry]) -> [PPHistoryEntry] {
        var seen = Set<String>()
        var result: [PPHistoryEntry] = []
        for entry in list {
            let baseKey = PPFavoritesStore.normalize(entry.url)
            let canonicalID: String
            if let s = entry.season, let e = entry.episode {
                canonicalID = "\(baseKey)#s\(s)-e\(e)"
            } else {
                canonicalID = baseKey
            }
            guard seen.insert(canonicalID).inserted else { continue }
            result.append(PPHistoryEntry(
                id: canonicalID,
                title: entry.title,
                subtitle: entry.subtitle,
                kind: entry.kind,
                url: entry.url,
                posterURL: entry.posterURL,
                season: entry.season,
                episode: entry.episode,
                watchedAt: entry.watchedAt
            ))
        }
        return result
    }
}
