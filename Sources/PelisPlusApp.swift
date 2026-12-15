import SwiftUI

enum PPRootTab: Hashable {
    case home
    case movies
    case series
    case favorites
    case history
    case search
}

struct PPServerSheetTarget: Identifiable {
    let id = UUID()
    let context: PPEpisodeContext
    let initialError: String?

    init(context: PPEpisodeContext, initialError: String? = nil) {
        self.context = context
        self.initialError = initialError
    }
}

@main
struct PelisPlusHDApp: App {
    var body: some Scene {
        WindowGroup {
            PPRootTabView()
        }
    }
}

struct PPRootTabView: View {
    @State private var selectedTab: PPRootTab = .home
    @State private var navigationPath: [PPNavTarget] = []

    @State private var serverSheetTarget: PPServerSheetTarget?
    @State private var activeStream: PPPlayableStream?
    @State private var isLoadingStream = false
    @State private var playbackError: String?

    var body: some View {
        NavigationStack(path: $navigationPath) {
            ZStack {
                PPAmbientBackground()

                TabView(selection: $selectedTab) {
                    PPHomeScreen(
                        onSelectMedia: openMedia,
                        onQuickPlaySummary: quickPlayFromSummary,
                        onQuickPlayHistory: quickPlayFromHistory
                    )
                    .tag(PPRootTab.home)
                    .tabItem {
                        Label("Inicio", systemImage: "house.fill")
                    }

                    PPMoviesScreen(
                        onSelectMedia: openMedia
                    )
                    .tag(PPRootTab.movies)
                    .tabItem {
                        Label("Películas", systemImage: "film.fill")
                    }

                    PPSeriesCatalogScreen(
                        onSelectMedia: openMedia
                    )
                    .tag(PPRootTab.series)
                    .tabItem {
                        Label("Series", systemImage: "tv.fill")
                    }

                    PPFavoritesScreen(
                        onSelectMedia: openMedia,
                        onBrowseCatalog: { selectedTab = .movies }
                    )
                    .tag(PPRootTab.favorites)
                    .tabItem {
                        Label("Favoritos", systemImage: "heart.fill")
                    }

                    PPHistoryScreen(
                        onSelectMedia: openMedia,
                        onQuickPlayHistory: quickPlayFromHistory,
                        onBrowseCatalog: { selectedTab = .movies }
                    )
                    .tag(PPRootTab.history)
                    .tabItem {
                        Label("Historial", systemImage: "clock.arrow.circlepath")
                    }

                    PPSearchScreen(
                        onSelectMedia: openMedia
                    )
                    .tag(PPRootTab.search)
                    .tabItem {
                        Label("Buscar", systemImage: "magnifyingglass")
                    }
                }
            }
            .navigationDestination(for: PPNavTarget.self) { target in
                PPDetailScreen(
                    mediaURL: target.summary.url,
                    isPlayerPresented: activeStream != nil,
                    onPlayContext: presentOrAutoPlay,
                    onLoadAndPlayEpisode: playEpisode
                )
            }
        }
        .overlay {
            if isLoadingStream {
                PPLoadingOverlay(message: "Conectando servidor HD sin publicidad…")
            }
        }
        .sheet(item: $serverSheetTarget) { target in
            PPServerResolverSheet(
                context: target.context,
                initialError: target.initialError,
                onLoadEpisode: playEpisode,
                onPlayStream: { stream in activeStream = stream }
            )
        }
        .fullScreenCover(item: $activeStream) { stream in
            PPFullScreenPlayerView(stream: stream) { failedMessage in
                activeStream = nil
                playbackError = failedMessage
            }
        }
        .alert("No se pudo reproducir", isPresented: Binding(
            get: { playbackError != nil },
            set: { if !$0 { playbackError = nil } }
        )) {
            Button("Aceptar", role: .cancel) {}
        } message: {
            Text(playbackError ?? "")
        }
    }

    private func openMedia(_ summary: PPMediaSummary) {
        let target = PPNavTarget(summary: summary)
        guard navigationPath.last?.id != target.id else { return }
        navigationPath.append(target)
    }

    private func presentOrAutoPlay(_ context: PPEpisodeContext, showSheetDirectly: Bool) {
        if showSheetDirectly {
            serverSheetTarget = PPServerSheetTarget(context: context)
            return
        }
        guard !isLoadingStream else { return }
        isLoadingStream = true
        Task {
            do {
                let stream = try await PPService.shared.resolveBestPlayableStream(for: context)
                isLoadingStream = false
                activeStream = stream
            } catch {
                isLoadingStream = false
                serverSheetTarget = PPServerSheetTarget(
                    context: context,
                    initialError: error.localizedDescription
                )
            }
        }
    }

    private func playEpisode(
        endpoint: URL,
        season: Int,
        episode: Int,
        seriesTitle: String,
        seriesURL: URL,
        posterURL: URL?,
        chooseServer: Bool
    ) {
        guard !isLoadingStream else { return }
        isLoadingStream = true
        Task {
            do {
                let context = try await PPService.shared.fetchEpisodeContext(
                    endpoint: endpoint,
                    season: season,
                    episode: episode,
                    seriesTitle: seriesTitle,
                    seriesURL: seriesURL,
                    posterURL: posterURL
                )
                isLoadingStream = false
                presentOrAutoPlay(context, showSheetDirectly: chooseServer)
            } catch {
                isLoadingStream = false
                playbackError = error.localizedDescription
            }
        }
    }

    private func quickPlayFromSummary(_ summary: PPMediaSummary) {
        guard !isLoadingStream else { return }
        if let season = summary.seasonNumber, let episode = summary.episodeNumber {
            isLoadingStream = true
            Task {
                do {
                    let detail = try await PPService.shared.fetchDetail(url: summary.url)
                    if let epEndpoint = detail.episodeEndpoint {
                        let ctx = try await PPService.shared.fetchEpisodeContext(
                            endpoint: epEndpoint,
                            season: season,
                            episode: episode,
                            seriesTitle: detail.title,
                            seriesURL: detail.url,
                            posterURL: detail.posterURL
                        )
                        isLoadingStream = false
                        presentOrAutoPlay(ctx, showSheetDirectly: false)
                    } else {
                        isLoadingStream = false
                        openMedia(summary)
                    }
                } catch {
                    isLoadingStream = false
                    playbackError = error.localizedDescription
                }
            }
        } else {
            openMedia(summary)
        }
    }

    private func quickPlayFromHistory(_ entry: PPHistoryEntry) {
        guard !isLoadingStream else { return }
        isLoadingStream = true
        Task {
            do {
                let detail = try await PPService.shared.fetchDetail(url: entry.url)
                if detail.kind == .movie {
                    let ctx = try await PPService.shared.buildContext(forMovie: detail)
                    isLoadingStream = false
                    presentOrAutoPlay(ctx, showSheetDirectly: false)
                } else if let s = entry.season, let e = entry.episode, let epEndpoint = detail.episodeEndpoint {
                    let ctx = try await PPService.shared.fetchEpisodeContext(
                        endpoint: epEndpoint,
                        season: s,
                        episode: e,
                        seriesTitle: detail.title,
                        seriesURL: detail.url,
                        posterURL: detail.posterURL
                    )
                    isLoadingStream = false
                    presentOrAutoPlay(ctx, showSheetDirectly: false)
                } else {
                    isLoadingStream = false
                    let summary = PPMediaSummary(
                        id: detail.id,
                        title: detail.title,
                        year: detail.year,
                        rating: detail.rating,
                        kind: detail.kind,
                        url: detail.url,
                        posterURL: detail.posterURL,
                        seasonNumber: nil,
                        episodeNumber: nil
                    )
                    openMedia(summary)
                }
            } catch {
                isLoadingStream = false
                playbackError = error.localizedDescription
            }
        }
    }
}
