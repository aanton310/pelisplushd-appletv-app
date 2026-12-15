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

    private var featuredItem: PPMediaSummary? {
        movies.first ?? series.first ?? animes.first
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 40) {
                if isLoading && movies.isEmpty && series.isEmpty {
                    VStack(spacing: 22) {
                        Image("PelisPlusLogo")
                            .resizable()
                            .scaledToFit()
                            .frame(height: 76)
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
                    if let hero = featuredItem {
                        heroSpotlightBanner(hero)
                    }

                    if !history.entries.isEmpty {
                        continueWatchingShelf
                    }

                    if !movies.isEmpty {
                        shelfSection(
                            title: "Películas recientes",
                            subtitle: "\(movies.count)",
                            systemImage: "film.stack.fill",
                            items: movies,
                            directEpisodePlay: false
                        )
                    }

                    if !series.isEmpty {
                        shelfSection(
                            title: "Series destacadas",
                            subtitle: "\(series.count)",
                            systemImage: "tv.fill",
                            items: series,
                            directEpisodePlay: false
                        )
                    }

                    if !latestEpisodes.isEmpty {
                        shelfSection(
                            title: "Últimos episodios",
                            subtitle: "\(latestEpisodes.count)",
                            systemImage: "sparkles.tv.fill",
                            items: latestEpisodes,
                            directEpisodePlay: true
                        )
                    }

                    if !animes.isEmpty {
                        shelfSection(
                            title: "Anime en HD",
                            subtitle: "\(animes.count)",
                            systemImage: "play.rectangle.on.rectangle.fill",
                            items: animes,
                            directEpisodePlay: false
                        )
                    }
                }
            }
            .padding(.top, 36)
            .padding(.bottom, 80)
        }
        .scrollClipDisabled()
        .task {
            if movies.isEmpty && series.isEmpty {
                await loadHome()
            }
        }
    }

    private func heroSpotlightBanner(_ item: PPMediaSummary) -> some View {
        ZStack(alignment: .bottomLeading) {
            AsyncImage(url: item.posterURL) { phase in
                if case .success(let img) = phase {
                    img
                        .resizable()
                        .scaledToFill()
                        .blur(radius: 26)
                        .opacity(0.45)
                } else {
                    Color.white.opacity(0.05)
                }
            }
            .frame(height: 360)
            .frame(maxWidth: .infinity)
            .clipped()

            LinearGradient(
                colors: [
                    Color(red: 0.04, green: 0.06, blue: 0.14).opacity(0.95),
                    Color(red: 0.04, green: 0.06, blue: 0.14).opacity(0.65),
                    .clear
                ],
                startPoint: .leading,
                endPoint: .trailing
            )

            HStack(alignment: .center, spacing: 36) {
                AsyncImage(url: item.posterURL) { phase in
                    if case .success(let img) = phase {
                        img.resizable().scaledToFill()
                    } else {
                        Color.white.opacity(0.08)
                    }
                }
                .frame(width: 205, height: 294)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(.white.opacity(0.2), lineWidth: 1)
                )
                .shadow(radius: 18)

                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 12) {
                        Image("PelisPlusLogo")
                            .resizable()
                            .scaledToFit()
                            .frame(height: 34)

                        if !activeDomain.isEmpty {
                            Label(activeDomain, systemImage: "checkmark.shield.fill")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(.green)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(.white.opacity(0.1), in: Capsule())
                        }
                    }

                    HStack(spacing: 8) {
                        heroBadge("DESTACADO", color: Color.accentColor)
                        heroBadge(item.kind.rawValue, color: .white.opacity(0.18))
                        if !item.year.isEmpty {
                            heroBadge(item.year, color: .white.opacity(0.14))
                        }
                        if !item.rating.isEmpty {
                            heroBadge("★ \(item.rating)", color: .black.opacity(0.55))
                        }
                    }

                    Text(item.title)
                        .font(.title.weight(.bold))
                        .lineLimit(2)

                    Text("Reproducción directa en HD · Sin anuncios ni ventanas emergentes")
                        .font(.callout)
                        .foregroundStyle(.secondary)

                    Button {
                        onSelectMedia(item)
                    } label: {
                        Label("Ver ficha y reproducir", systemImage: "play.fill")
                    }
                    .buttonStyle(.borderedProminent)
                }

                Spacer()
            }
            .padding(34)
        }
        .frame(height: 360)
        .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .strokeBorder(.white.opacity(0.14), lineWidth: 1)
        )
        .padding(.horizontal, 60)
        .focusSection()
    }

    private func heroBadge(_ text: String, color: Color) -> some View {
        Text(text)
            .font(.caption2.weight(.bold))
            .foregroundStyle(.white)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(color, in: Capsule())
    }

    private var continueWatchingShelf: some View {
        VStack(alignment: .leading, spacing: 14) {
            PPSectionHeader(
                title: "Continuar viendo",
                subtitle: "\(history.entries.count)",
                systemImage: "play.circle.fill"
            )

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 28) {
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
                            onSelectMedia(summary)
                        } label: {
                            PPPosterTile(summary: summary)
                        }
                        .buttonStyle(.card)
                        .contextMenu {
                            Button(role: .destructive) {
                                history.remove(entry)
                            } label: {
                                Label("Quitar de Continuar viendo", systemImage: "trash")
                            }
                        }
                    }
                }
                .padding(.horizontal, 60)
                .padding(.vertical, 22)
            }
            .scrollClipDisabled()
        }
        .focusSection()
    }

    private func shelfSection(
        title: String,
        subtitle: String?,
        systemImage: String,
        items: [PPMediaSummary],
        directEpisodePlay: Bool
    ) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            PPSectionHeader(title: title, subtitle: subtitle, systemImage: systemImage)

            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 28) {
                    ForEach(items) { item in
                        Button {
                            onSelectMedia(item)
                        } label: {
                            PPPosterTile(summary: item)
                        }
                        .buttonStyle(.card)
                    }
                }
                .padding(.horizontal, 60)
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
