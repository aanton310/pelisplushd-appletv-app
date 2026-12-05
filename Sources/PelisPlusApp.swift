import SwiftUI

struct PPServerSheetTarget: Identifiable {
    let id = UUID()
    let context: PPEpisodeContext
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
    @State private var selectedTab = 0
    @State private var homePath: [PPNavTarget] = []
    @State private var moviesPath: [PPNavTarget] = []
    @State private var seriesPath: [PPNavTarget] = []
    @State private var favoritesPath: [PPNavTarget] = []
    @State private var historyPath: [PPNavTarget] = []
    @State private var searchPath: [PPNavTarget] = []

    @State private var serverSheetTarget: PPServerSheetTarget?
    @State private var activeStream: PPPlayableStream?
    @State private var isLoadingStream = false
    @State private var playbackError: String?

    var body: some View {
        TabView(selection: $selectedTab) {
            NavigationStack(path: $homePath) {
                PPHomeScreen(
                    onSelectMedia: { openMedia($0, inTab: 0) },
                    onQuickPlaySummary: quickPlayFromSummary,
                    onQuickPlayHistory: quickPlayFromHistory
                )
                .navigationDestination(for: PPNavTarget.self) { target in
                    PPDetailScreen(
                        mediaURL: target.summary.url,
                        onPlayContext: presentOrAutoPlay,
                        onLoadAndPlayEpisode: playEpisode
                    )
                }
            }
            .tabItem {
                Label("Inicio", systemImage: "house.fill")
            }
            .tag(0)

            NavigationStack(path: $moviesPath) {
                PPMoviesScreen(
                    onSelectMedia: { openMedia($0, inTab: 1) }
                )
                .navigationDestination(for: PPNavTarget.self) { target in
                    PPDetailScreen(
                        mediaURL: target.summary.url,
                        onPlayContext: presentOrAutoPlay,
                        onLoadAndPlayEpisode: playEpisode
                    )
                }
            }
            .tabItem {
                Label("Películas", systemImage: "film.fill")
            }
            .tag(1)

            NavigationStack(path: $seriesPath) {
                PPSeriesCatalogScreen(
                    onSelectMedia: { openMedia($0, inTab: 2) }
                )
                .navigationDestination(for: PPNavTarget.self) { target in
                    PPDetailScreen(
                        mediaURL: target.summary.url,
                        onPlayContext: presentOrAutoPlay,
                        onLoadAndPlayEpisode: playEpisode
                    )
                }
            }
            .tabItem {
                Label("Series", systemImage: "tv.fill")
            }
            .tag(2)

            NavigationStack(path: $favoritesPath) {
                PPFavoritesScreen(
                    onSelectMedia: { openMedia($0, inTab: 3) }
                )
                .navigationDestination(for: PPNavTarget.self) { target in
                    PPDetailScreen(
                        mediaURL: target.summary.url,
                        onPlayContext: presentOrAutoPlay,
                        onLoadAndPlayEpisode: playEpisode
                    )
                }
            }
            .tabItem {
                Label("Favoritos", systemImage: "heart.fill")
            }
            .tag(3)

            NavigationStack(path: $historyPath) {
                PPHistoryScreen(
                    onSelectMedia: { openMedia($0, inTab: 4) },
                    onQuickPlayHistory: quickPlayFromHistory
                )
                .navigationDestination(for: PPNavTarget.self) { target in
                    PPDetailScreen(
                        mediaURL: target.summary.url,
                        onPlayContext: presentOrAutoPlay,
                        onLoadAndPlayEpisode: playEpisode
                    )
                }
            }
            .tabItem {
                Label("Historial", systemImage: "clock.arrow.circlepath")
            }
            .tag(4)

            NavigationStack(path: $searchPath) {
                PPSearchScreen(
                    onSelectMedia: { openMedia($0, inTab: 5) }
                )
                .navigationDestination(for: PPNavTarget.self) { target in
                    PPDetailScreen(
                        mediaURL: target.summary.url,
                        onPlayContext: presentOrAutoPlay,
                        onLoadAndPlayEpisode: playEpisode
                    )
                }
            }
            .tabItem {
                Label("Buscar", systemImage: "magnifyingglass")
            }
            .tag(5)
        }
        .overlay {
            if isLoadingStream {
                PPLoadingOverlay(message: "Conectando servidor HD sin publicidad…")
            }
        }
        .sheet(item: $serverSheetTarget) { target in
            PPServerResolverSheet(
                context: target.context,
                onLoadEpisode: playEpisode,
                onPlayStream: { stream in activeStream = stream }
            )
        }
        .fullScreenCover(item: $activeStream) { stream in
            PPFullScreenPlayerView(stream: stream)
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

    private func openMedia(_ summary: PPMediaSummary, inTab tab: Int) {
        let target = PPNavTarget(summary: summary)
        switch tab {
        case 0: homePath.append(target)
        case 1: moviesPath.append(target)
        case 2: seriesPath.append(target)
        case 3: favoritesPath.append(target)
        case 4: historyPath.append(target)
        case 5: searchPath.append(target)
        default: break
        }
    }

    private func presentOrAutoPlay(_ context: PPEpisodeContext, showSheetDirectly: Bool) {
        if showSheetDirectly {
            serverSheetTarget = PPServerSheetTarget(context: context)
            return
        }
        isLoadingStream = true
        Task {
            do {
                let stream = try await PPService.shared.resolveBestPlayableStream(for: context)
                isLoadingStream = false
                activeStream = stream
            } catch {
                isLoadingStream = false
                serverSheetTarget = PPServerSheetTarget(context: context)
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
                        openMedia(summary, inTab: selectedTab)
                    }
                } catch {
                    isLoadingStream = false
                    playbackError = error.localizedDescription
                }
            }
        } else {
            openMedia(summary, inTab: selectedTab)
        }
    }

    private func quickPlayFromHistory(_ entry: PPHistoryEntry) {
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
                    openMedia(summary, inTab: selectedTab)
                }
            } catch {
                isLoadingStream = false
                playbackError = error.localizedDescription
            }
        }
    }
}
