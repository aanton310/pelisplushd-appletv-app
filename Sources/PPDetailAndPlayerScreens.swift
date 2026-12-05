import SwiftUI

struct PPDetailScreen: View {
    let mediaURL: URL
    let onPlayContext: (PPEpisodeContext, Bool) -> Void
    let onLoadAndPlayEpisode: (URL, Int, Int, String, URL, URL?, Bool) -> Void

    @ObservedObject private var favorites = PPFavoritesStore.shared
    @ObservedObject private var history = PPHistoryStore.shared

    @State private var detail: PPTitleDetail?
    @State private var selectedSeasonIndex = 0
    @State private var isLoading = true
    @State private var isPreparingMovie = false
    @State private var errorMessage: String?

    var body: some View {
        Group {
            if isLoading {
                VStack(spacing: 16) {
                    ProgressView().scaleEffect(1.4)
                    Text("Cargando ficha…")
                        .font(.headline)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let errorMessage {
                VStack(spacing: 18) {
                    Text(errorMessage).font(.headline)
                    Button("Reintentar") { Task { await loadDetail() } }
                        .buttonStyle(.borderedProminent)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let detail {
                ScrollView {
                    VStack(alignment: .leading, spacing: 40) {
                        headerSection(detail)
                        if !detail.seasons.isEmpty {
                            seasonsAndEpisodesSection(detail)
                        }
                    }
                    .padding(.horizontal, 60)
                    .padding(.vertical, 44)
                }
                .scrollClipDisabled()
            }
        }
        .background {
            ZStack {
                Color(red: 0.05, green: 0.07, blue: 0.12)
                if let posterURL = detail?.posterURL {
                    GeometryReader { geo in
                        AsyncImage(url: posterURL) { phase in
                            if case .success(let img) = phase {
                                img
                                    .resizable()
                                    .scaledToFill()
                                    .frame(width: geo.size.width, height: geo.size.height)
                                    .clipped()
                                    .blur(radius: 56)
                                    .opacity(0.32)
                            }
                        }
                    }
                }
            }
            .ignoresSafeArea()
        }
        .task {
            if detail == nil {
                await loadDetail()
            }
        }
    }

    private func headerSection(_ detail: PPTitleDetail) -> some View {
        let isFav = favorites.isFavorite(detail.url)

        return HStack(alignment: .top, spacing: 44) {
            AsyncImage(url: detail.posterURL) { phase in
                switch phase {
                case .success(let img):
                    img.resizable().scaledToFill()
                default:
                    Color.white.opacity(0.1)
                }
            }
            .frame(width: 300, height: 430)
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .shadow(radius: 20)

            VStack(alignment: .leading, spacing: 16) {
                Text(detail.title)
                    .font(.largeTitle.weight(.bold))

                HStack(spacing: 10) {
                    chip(detail.kind.rawValue)
                    if !detail.year.isEmpty { chip(detail.year) }
                    if !detail.rating.isEmpty { chip("★ \(detail.rating)") }
                    if !detail.country.isEmpty { chip(detail.country) }
                    if !detail.studio.isEmpty { chip(detail.studio) }
                }
                .lineLimit(1)

                if !detail.genres.isEmpty {
                    Text(detail.genres.joined(separator: " · "))
                        .font(.callout.weight(.medium))
                        .foregroundStyle(Color.accentColor)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Text(detail.synopsis)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .lineLimit(5)
                    .fixedSize(horizontal: false, vertical: true)

                HStack(spacing: 18) {
                    if !detail.playerLinks.isEmpty {
                        Button {
                            Task { await prepareAndPlayMovie(detail, chooseServer: false) }
                        } label: {
                            if isPreparingMovie {
                                ProgressView()
                            } else {
                                Label("Ver ahora (Sin anuncios)", systemImage: "play.fill")
                            }
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(isPreparingMovie)

                        Button {
                            Task { await prepareAndPlayMovie(detail, chooseServer: true) }
                        } label: {
                            Label("Idioma / Servidores", systemImage: "captions.bubble")
                        }
                        .buttonStyle(.bordered)
                        .disabled(isPreparingMovie)
                    } else if let firstSeason = detail.seasons.first,
                              let firstEp = firstSeason.episodes.first,
                              let epEndpoint = detail.episodeEndpoint {
                        Button {
                            onLoadAndPlayEpisode(
                                epEndpoint,
                                firstEp.season,
                                firstEp.episode,
                                detail.title,
                                detail.url,
                                detail.posterURL,
                                false
                            )
                        } label: {
                            Label("Ver T\(firstEp.season) · E\(firstEp.episode)", systemImage: "play.fill")
                        }
                        .buttonStyle(.borderedProminent)
                    }

                    Button {
                        _ = favorites.toggle(detail: detail)
                    } label: {
                        Label(
                            isFav ? "En Favoritos" : "Me gusta",
                            systemImage: isFav ? "heart.fill" : "heart"
                        )
                    }
                    .buttonStyle(.bordered)
                    .tint(isFav ? .pink : .white)
                }
                .padding(.top, 6)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func seasonsAndEpisodesSection(_ detail: PPTitleDetail) -> some View {
        let safeIdx = min(selectedSeasonIndex, max(0, detail.seasons.count - 1))
        let currentSeason = detail.seasons[safeIdx]

        return VStack(alignment: .leading, spacing: 20) {
            if detail.seasons.count > 1 {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 14) {
                        ForEach(Array(detail.seasons.enumerated()), id: \.element.id) { idx, season in
                            Button(season.title) {
                                selectedSeasonIndex = idx
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(safeIdx == idx ? Color.accentColor : Color.white.opacity(0.16))
                        }
                    }
                    .padding(.vertical, 8)
                }
                .scrollClipDisabled()
            } else {
                Text(currentSeason.title)
                    .font(.title3.weight(.bold))
            }

            LazyVStack(spacing: 14) {
                ForEach(currentSeason.episodes) { ep in
                    let watched = history.isEpisodeWatched(seriesURL: detail.url, season: ep.season, episode: ep.episode)
                    Button {
                        if let epEndpoint = detail.episodeEndpoint {
                            onLoadAndPlayEpisode(
                                epEndpoint,
                                ep.season,
                                ep.episode,
                                detail.title,
                                detail.url,
                                detail.posterURL,
                                true
                            )
                        }
                    } label: {
                        HStack(spacing: 22) {
                            Text("T\(ep.season) E\(ep.episode)")
                                .font(.headline.monospacedDigit())
                                .foregroundStyle(Color.accentColor)
                                .frame(width: 110, alignment: .leading)

                            Text(ep.title)
                                .font(.headline)
                                .lineLimit(1)

                            Spacer()

                            Text("HD")
                                .font(.caption.weight(.bold))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 5)
                                .background(.white.opacity(0.14), in: Capsule())

                            Image(systemName: watched ? "checkmark.circle.fill" : "play.circle.fill")
                                .font(.title2)
                                .foregroundStyle(watched ? .green : .white)
                        }
                        .padding(.horizontal, 28)
                        .padding(.vertical, 18)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .buttonStyle(.card)
                }
            }
        }
    }

    private func chip(_ text: String) -> some View {
        Text(text)
            .font(.caption2.weight(.semibold))
            .padding(.horizontal, 12)
            .padding(.vertical, 5)
            .background(.white.opacity(0.14), in: Capsule())
    }

    private func loadDetail() async {
        isLoading = true
        errorMessage = nil
        do {
            detail = try await PPService.shared.fetchDetail(url: mediaURL)
        } catch {
            errorMessage = error.localizedDescription
        }
        isLoading = false
    }

    private func prepareAndPlayMovie(_ detail: PPTitleDetail, chooseServer: Bool) async {
        isPreparingMovie = true
        do {
            let ctx = try await PPService.shared.buildContext(forMovie: detail)
            isPreparingMovie = false
            onPlayContext(ctx, chooseServer)
        } catch {
            isPreparingMovie = false
            errorMessage = error.localizedDescription
        }
    }
}

struct PPServerResolverSheet: View {
    let context: PPEpisodeContext
    let onLoadEpisode: (URL, Int, Int, String, URL, URL?, Bool) -> Void
    let onPlayStream: (PPPlayableStream) -> Void

    @Environment(\.dismiss) private var dismiss

    @State private var selectedLanguage = "TODOS"
    @State private var resolvingID: String?
    @State private var errorMessage: String?

    private var languages: [String] {
        let raw = context.servers.filter { $0.provider.isPlayableOnTV }.map(\.language)
        var unique = ["TODOS"]
        for lang in raw where !unique.contains(lang) {
            unique.append(lang)
        }
        return unique
    }

    private var filteredServers: [PPVideoServer] {
        let playable = context.servers.filter { $0.provider.isPlayableOnTV }
        if selectedLanguage == "TODOS" { return playable }
        return playable.filter { $0.language == selectedLanguage }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                Text(context.title)
                    .font(.title2.weight(.bold))

                Text(context.subtitle)
                    .font(.headline)
                    .foregroundStyle(.secondary)

                HStack(spacing: 18) {
                    if !filteredServers.isEmpty {
                        Button {
                            Task { await autoPlay() }
                        } label: {
                            Label("Reproducir HD (Sin anuncios)", systemImage: "play.fill")
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(resolvingID != nil)
                    }

                    if let prev = context.prevEpisode, let epEndpoint = context.episodeEndpoint {
                        Button {
                            dismiss()
                            onLoadEpisode(epEndpoint, prev.season, prev.episode, context.title, context.seriesURL, context.posterURL, true)
                        } label: {
                            Label("Anterior T\(prev.season) E\(prev.episode)", systemImage: "backward.fill")
                        }
                        .buttonStyle(.bordered)
                    }

                    if let next = context.nextEpisode, let epEndpoint = context.episodeEndpoint {
                        Button {
                            dismiss()
                            onLoadEpisode(epEndpoint, next.season, next.episode, context.title, context.seriesURL, context.posterURL, true)
                        } label: {
                            Label("Siguiente T\(next.season) E\(next.episode)", systemImage: "forward.fill")
                        }
                        .buttonStyle(.bordered)
                    }
                }

                if languages.count > 2 {
                    HStack(spacing: 14) {
                        ForEach(languages, id: \.self) { lang in
                            Button(lang) {
                                selectedLanguage = lang
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(selectedLanguage == lang ? Color.accentColor : Color.white.opacity(0.16))
                        }
                    }
                }

                if let errorMessage {
                    Text(errorMessage)
                        .font(.callout)
                        .foregroundStyle(.red)
                }

                Text("Servidores compatibles (Apple TV)")
                    .font(.headline)
                    .padding(.top, 8)

                VStack(spacing: 14) {
                    ForEach(filteredServers) { server in
                        Button {
                            Task { await playServer(server) }
                        } label: {
                            HStack {
                                Label(server.provider.rawValue, systemImage: "play.tv")
                                Spacer()
                                if resolvingID == server.id {
                                    ProgressView()
                                } else {
                                    Text(server.language)
                                        .font(.caption.weight(.bold))
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 4)
                                        .background(.white.opacity(0.15), in: Capsule())
                                }
                            }
                            .padding(.horizontal, 24)
                            .padding(.vertical, 16)
                        }
                        .buttonStyle(.card)
                        .disabled(resolvingID != nil)
                    }

                    if filteredServers.isEmpty {
                        Text("No hay servidores compatibles (VOE, Vidhide, Streamwish o MediaFire) para este idioma.")
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .padding(60)
        }
    }

    private func autoPlay() async {
        resolvingID = "auto"
        errorMessage = nil
        let preferred = selectedLanguage == "TODOS" ? "LAT" : selectedLanguage
        do {
            let stream = try await PPService.shared.resolveBestPlayableStream(for: context, preferredLanguage: preferred)
            dismiss()
            onPlayStream(stream)
        } catch {
            errorMessage = error.localizedDescription
        }
        resolvingID = nil
    }

    private func playServer(_ server: PPVideoServer) async {
        resolvingID = server.id
        errorMessage = nil
        do {
            let stream = try await PPService.shared.resolveStream(for: server, context: context)
            dismiss()
            onPlayStream(stream)
        } catch {
            errorMessage = "Error en \(server.provider.rawValue): \(error.localizedDescription)"
        }
        resolvingID = nil
    }
}
