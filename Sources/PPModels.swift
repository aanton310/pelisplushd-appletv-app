import Foundation

enum PPMediaKind: String, Codable, Hashable {
    case movie = "Película"
    case series = "Serie"
    case anime = "Anime"
}

struct PPMediaSummary: Identifiable, Hashable {
    let id: String
    let title: String
    let year: String
    let rating: String
    let kind: PPMediaKind
    let url: URL
    let posterURL: URL?
    let seasonNumber: Int?
    let episodeNumber: Int?

    var isDirectEpisode: Bool {
        seasonNumber != nil && episodeNumber != nil
    }
}

struct PPEpisodeLink: Identifiable, Hashable {
    let id: String
    let season: Int
    let episode: Int
    let title: String
    let seriesURL: URL
}

struct PPSeasonGroup: Identifiable, Hashable {
    let id: Int
    let title: String
    let episodes: [PPEpisodeLink]
}

struct PPPlayerTabLink: Identifiable, Hashable {
    let id: String
    let name: String
    let url: URL
}

struct PPTitleDetail: Identifiable, Hashable {
    let id: String
    let title: String
    let year: String
    let rating: String
    let synopsis: String
    let posterURL: URL?
    let url: URL
    let kind: PPMediaKind
    let genres: [String]
    let studio: String
    let country: String
    let seasons: [PPSeasonGroup]
    let episodeEndpoint: URL?
    let playerLinks: [PPPlayerTabLink]
}

enum PPVideoProvider: String, Hashable {
    case voe = "VOE"
    case vidhide = "Vidhide"
    case streamwish = "Streamwish"
    case filemoon = "Filemoon"
    case mediafire = "MediaFire"
    case other = "Servidor"

    var isPlayableOnTV: Bool {
        self != .other
    }
}

struct PPVideoServer: Identifiable, Hashable {
    let id: String
    let name: String
    let language: String
    let provider: PPVideoProvider
    let embedURL: URL
}

struct PPEpisodeContext: Hashable {
    let title: String
    let seriesTitle: String
    let subtitle: String
    let season: Int?
    let episode: Int?
    let episodeEndpoint: URL?
    let seriesURL: URL
    let posterURL: URL?
    let prevEpisode: (season: Int, episode: Int)?
    let nextEpisode: (season: Int, episode: Int)?
    let servers: [PPVideoServer]

    static func == (lhs: PPEpisodeContext, rhs: PPEpisodeContext) -> Bool {
        lhs.title == rhs.title &&
        lhs.season == rhs.season &&
        lhs.episode == rhs.episode &&
        lhs.seriesURL == rhs.seriesURL &&
        lhs.servers == rhs.servers
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(title)
        hasher.combine(season)
        hasher.combine(episode)
        hasher.combine(seriesURL)
        hasher.combine(servers)
    }
}

struct PPPlayableStream: Identifiable, Hashable {
    let id = UUID()
    let title: String
    let subtitle: String
    let streamURL: URL
    let headers: [String: String]
    let providerName: String
    let language: String
    let seriesURL: URL
    let posterURL: URL?
    let season: Int?
    let episode: Int?
    let episodeEndpoint: URL?
    let prevSeason: Int?
    let prevEpisode: Int?
    let nextSeason: Int?
    let nextEpisode: Int?
}

struct PPFavoriteMedia: Identifiable, Codable, Hashable {
    let id: String
    let title: String
    let year: String
    let kind: PPMediaKind
    let url: URL
    let posterURL: URL?
    let addedAt: Date
}

struct PPHistoryEntry: Identifiable, Codable, Hashable {
    let id: String
    let title: String
    let subtitle: String
    let kind: PPMediaKind
    let url: URL
    let posterURL: URL?
    let season: Int?
    let episode: Int?
    let watchedAt: Date
}

enum PPMovieFilter: String, CaseIterable, Identifiable {
    case recent = "Estrenos"
    case popular = "Populares"
    case action = "Acción"
    case scifi = "Ciencia Ficción"
    case comedy = "Comedia"
    case horror = "Terror"
    case drama = "Drama"
    case animation = "Animación"
    case fantasy = "Fantasía"
    case romance = "Romance"
    case thriller = "Suspense"

    var id: String { rawValue }

    var path: String {
        switch self {
        case .recent: return "/peliculas"
        case .popular: return "/peliculas/populares"
        case .action: return "/generos/accion"
        case .scifi: return "/generos/ciencia-ficcion"
        case .comedy: return "/generos/comedia"
        case .horror: return "/generos/terror"
        case .drama: return "/generos/drama"
        case .animation: return "/generos/animacion"
        case .fantasy: return "/generos/fantasia"
        case .romance: return "/generos/romance"
        case .thriller: return "/generos/suspense"
        }
    }
}

enum PPSeriesFilter: String, CaseIterable, Identifiable {
    case allSeries = "Todas las Series"
    case popularSeries = "Series Populares"
    case animes = "Animes"
    case popularAnimes = "Animes Populares"
    case doramas = "Doramas"

    var id: String { rawValue }

    var path: String {
        switch self {
        case .allSeries: return "/series"
        case .popularSeries: return "/series/populares"
        case .animes: return "/animes"
        case .popularAnimes: return "/animes/populares"
        case .doramas: return "/generos/dorama"
        }
    }
}

struct PPNavTarget: Identifiable, Hashable {
    let id: String
    let summary: PPMediaSummary

    init(summary: PPMediaSummary) {
        self.id = PPFavoritesStore.normalize(summary.url)
        self.summary = summary
    }
}
