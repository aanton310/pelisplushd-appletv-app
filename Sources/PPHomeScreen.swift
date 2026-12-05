import SwiftUI

struct PPHomeScreen: View {
    let onSelectMedia: (PPMediaSummary) -> Void
    let onQuickPlaySummary: (PPMediaSummary) -> Void
    let onQuickPlayHistory: (PPHistoryEntry) -> Void

    @ObservedObject private var history = PPHistoryStore.shared

    @State private var activeDomain = ""
    @State private var latestEpisodes: [PPMediaSummary] = []
    @State private var movies: [PPMediaSummary] = []
    @State private var series: [PPMediaSummary] = []
    @State private var animes: [PPMediaSummary] = []
    @State private var isLoading = true
    @State private var errorMessage: String?

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 38) {
                if isLoading && movies.isEmpty && series.isEmpty {
                    VStack(spacing: 22) {
                        Image("PelisPlusLogo")
                            .resizable()
                            .scaledToFit()
                            .frame(height: 68)
                        ProgressView().scaleEffect(1.4)
                        Text("Cargando PelisPlusHD sin publicidad…")
                            .font(.headline)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 140)
                } else if let errorMessage, movies.isEmpty && series.isEmpty {
                    VStack(spacing: 18) {
                        Image(systemName: "wifi.exclamationmark")
                            .font(.system(size: 54))
                            .foregroundStyle(Color.accentColor)
                        Text(errorMessage)
                            .font(.headline)
                            .multilineTextAlignment(.center)
                        Button("Reintentar") {
                            Task { await loadHome() }
                        }
                        .buttonStyle(.borderedProminent)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 120)
                } else {
                    if !history.entries.isEmpty {
                        continueWatchingShelf
                    }

                    if !movies.isEmpty {
                        shelfSection(title: "Películas recientes", items: movies, directEpisodePlay: false)
                    }

                    if !series.isEmpty {
                        shelfSection(title: "Series destacadas", items: series, directEpisodePlay: false)
                    }

                    if !latestEpisodes.isEmpty {
                        shelfSection(title: "Últimos episodios", items: latestEpisodes, directEpisodePlay: true)
                    }

                    if !animes.isEmpty {
                        shelfSection(title: "Anime en HD", items: animes, directEpisodePlay: false)
                    }

                    if !activeDomain.isEmpty {
                        Text("Conectado a \(activeDomain) · Sin anuncios ni ventanas emergentes")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 40)
                    }
                }
            }
            .padding(.top, 56)
            .padding(.bottom, 80)
        }
        .scrollClipDisabled()
        .task {
            if movies.isEmpty && series.isEmpty {
                await loadHome()
            }
        }
    }

    private var continueWatchingShelf: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Continuar viendo")
                .font(.title3.weight(.bold))
                .padding(.horizontal, 40)

            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 28) {
                    ForEach(history.entries.prefix(12)) { entry in
                        let summary = PPMediaSummary(
                            id: entry.id,
                            title: entry.title,
                            year: "",
                            rating: "",
                            kind: entry.kind,
                            url: entry.url,
                            posterURL: entry.posterURL,
                            seasonNumber: entry.season,
                            episodeNumber: entry.episode
                        )
                        Button {
                            onQuickPlayHistory(entry)
                        } label: {
                            PPPosterTile(summary: summary)
                        }
                        .buttonStyle(.card)
                    }
                }
                .padding(.horizontal, 40)
                .padding(.vertical, 22)
            }
            .scrollClipDisabled()
        }
        .focusSection()
    }

    private func shelfSection(title: String, items: [PPMediaSummary], directEpisodePlay: Bool) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(title)
                .font(.title3.weight(.bold))
                .padding(.horizontal, 40)

            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 28) {
                    ForEach(items) { item in
                        Button {
                            if directEpisodePlay {
                                onQuickPlaySummary(item)
                            } else {
                                onSelectMedia(item)
                            }
                        } label: {
                            PPPosterTile(summary: item)
                        }
                        .buttonStyle(.card)
                    }
                }
                .padding(.horizontal, 40)
                .padding(.vertical, 22)
            }
            .scrollClipDisabled()
        }
        .focusSection()
    }

    private func loadHome() async {
        isLoading = true
        errorMessage = nil
        do {
            let feed = try await PPService.shared.fetchHome()
            activeDomain = feed.activeDomain
            latestEpisodes = feed.latestEpisodes
            movies = feed.movies
            series = feed.series
            animes = feed.animes
        } catch {
            errorMessage = error.localizedDescription
        }
        isLoading = false
    }
}
