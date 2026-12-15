import SwiftUI

struct PPDetailScreen: View {
    private enum PPDetailFocusTarget: Hashable {
        case resume
        case play
        case servers
        case favorite
        case synopsisToggle
    }

    let mediaURL: URL
    var isPlayerPresented: Bool = false
    let onPlayContext: (PPEpisodeContext, Bool) -> Void
    let onLoadAndPlayEpisode: (URL, Int, Int, String, URL, URL?, Bool) -> Void

    @ObservedObject private var favorites = PPFavoritesStore.shared
    @ObservedObject private var history = PPHistoryStore.shared

    @State private var detail: PPTitleDetail?
    @State private var selectedSeasonIndex = 0
    @State private var isLoading = true
    @State private var isPreparingMovie = false
    @State private var showFullSynopsis = false
    @State private var errorMessage: String?
    @State private var actionErrorMessage: String?
    @FocusState private var focusedAction: PPDetailFocusTarget?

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
            } else if let errorMessage, detail == nil {
                VStack(spacing: 18) {
                    Text(errorMessage).font(.headline)
                    Button("Reintentar") { Task { await loadDetail() } }
                        .buttonStyle(.borderedProminent)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let detail {
                ScrollView {
                    VStack(alignment: .leading, spacing: 42) {
                        headerSection(detail)
                        if !detail.seasons.isEmpty {
                            seasonsAndEpisodesSection(detail)
                        }
                    }
                    .padding(.horizontal, 60)
                    .padding(.top, 52)
                    .padding(.bottom, 72)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            ZStack {
                PPAmbientBackground()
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
                                    .opacity(0.30)
                            }
                        }
                    }
                    LinearGradient(
                        colors: [.black.opacity(0.25), .black.opacity(0.75)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                }
            }
            .ignoresSafeArea()
        }
        .alert("No se pudo abrir los servidores", isPresented: Binding(
            get: { actionErrorMessage != nil },
            set: { if !$0 { actionErrorMessage = nil } }
        )) {
            Button("Aceptar", role: .cancel) {}
        } message: {
            Text(actionErrorMessage ?? "")
        }
        .task(id: mediaURL.absoluteString) {
            await loadDetail()
        }
        .onChange(of: isPlayerPresented) { _, presented in
            if !presented {
                restoreDefaultFocus()
            }
        }
        .onAppear {
            if detail != nil && !isPlayerPresented && focusedAction == nil {
                restoreDefaultFocus()
            }
        }
    }

    private func restoreDefaultFocus() {
        guard let detail else { return }
        let target: PPDetailFocusTarget = resumeEpisodeMatch(in: detail) != nil
            ? .resume
            : ((!detail.playerLinks.isEmpty || (detail.seasons.first?.episodes.isEmpty == false && detail.episodeEndpoint != nil)) ? .play : .favorite)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
            if focusedAction == nil {
                focusedAction = target
            }
        }
    }

    private func resumeEpisodeMatch(in detail: PPTitleDetail) -> PPEpisodeLink? {
        guard let entry = history.entries.first(where: { $0.url == detail.url }),
              let s = entry.season, let e = entry.episode else {
            return nil
        }
        for season in detail.seasons {
            if let ep = season.episodes.first(where: { $0.season == s && $0.episode == e }) {
                return ep
            }
        }
        return nil
    }

    private func headerSection(_ detail: PPTitleDetail) -> some View {
        let isFav = favorites.isFavorite(detail.url)

        return HStack(alignment: .top, spacing: 46) {
            AsyncImage(url: detail.posterURL) { phase in
                switch phase {
                case .success(let img):
                    img.resizable().scaledToFill()
                default:
                    Color.white.opacity(0.1)
                }
            }
            .frame(width: 310, height: 446)
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .strokeBorder(.white.opacity(0.2), lineWidth: 1)
            )
            .shadow(radius: 24)

            VStack(alignment: .leading, spacing: 18) {
                Text(detail.title)
                    .font(.largeTitle.weight(.bold))

                HStack(spacing: 10) {
                    chip(detail.kind.rawValue, highlight: true)
                    if !detail.year.isEmpty { chip(detail.year) }
                    if !detail.rating.isEmpty { chip("★ \(detail.rating)", starGold: true) }
                    if !detail.country.isEmpty { chip(detail.country) }
                    if !detail.studio.isEmpty { chip(detail.studio) }
                }
                .lineLimit(1)

                if !detail.genres.isEmpty {
                    Text(detail.genres.joined(separator: " · "))
                        .font(.callout.weight(.semibold))
                        .foregroundStyle(Color.accentColor)
                        .fixedSize(horizontal: false, vertical: true)
                }

                VStack(alignment: .leading, spacing: 10) {
                    Text(detail.synopsis)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .lineLimit(showFullSynopsis ? nil : 7)
                        .fixedSize(horizontal: false, vertical: true)

                    if detail.synopsis.count > 260 {
                        Button(showFullSynopsis ? "Mostrar menos" : "Leer sinopsis completa") {
                            showFullSynopsis.toggle()
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(Color.white.opacity(0.16))
                        .focused($focusedAction, equals: .synopsisToggle)
                    }
                }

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
                        .focused($focusedAction, equals: .play)
                        .disabled(isPreparingMovie)

                        Button {
                            Task { await prepareAndPlayMovie(detail, chooseServer: true) }
                        } label: {
                            Label("Idioma / Servidores", systemImage: "captions.bubble")
                        }
                        .buttonStyle(.bordered)
                        .focused($focusedAction, equals: .servers)
                        .disabled(isPreparingMovie)
                    } else if let firstSeason = detail.seasons.first,
                              let firstEp = firstSeason.episodes.first,
                              let epEndpoint = detail.episodeEndpoint {
                        if let resumeEp = resumeEpisodeMatch(in: detail) {
                            Button {
                                onLoadAndPlayEpisode(
                                    epEndpoint,
                                    resumeEp.season,
                                    resumeEp.episode,
                                    detail.title,
                                    detail.url,
                                    detail.posterURL,
                                    false
                                )
                            } label: {
                                Label("Continuar T\(resumeEp.season) · E\(resumeEp.episode)", systemImage: "play.circle.fill")
                            }
                            .buttonStyle(.borderedProminent)
                            .focused($focusedAction, equals: .resume)
                        }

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
                        .tint(resumeEpisodeMatch(in: detail) == nil ? Color.accentColor : Color.white.opacity(0.18))
                        .focused($focusedAction, equals: .play)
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
                    .focused($focusedAction, equals: .favorite)
                }
                .padding(.top, 8)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .focusSection()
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
                .focusSection()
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

                            if watched {
                                Text("Visto")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(.green)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 5)
                                    .background(.green.opacity(0.16), in: Capsule())
                            }

                            Text("HD")
                                .font(.caption.weight(.bold))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 5)
                                .background(.white.opacity(0.14), in: Capsule())

                            Image(systemName: watched ? "checkmark.circle.fill" : "play.circle.fill")
                                .font(.title2)
                                .foregroundStyle(watched ? .green : .primary)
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

    private func chip(_ text: String, highlight: Bool = false, starGold: Bool = false) -> some View {
        Text(text)
            .font(.caption2.weight(.bold))
            .foregroundStyle(starGold ? .yellow : .white)
            .padding(.horizontal, 12)
            .padding(.vertical, 5)
            .background(
                highlight ? Color.accentColor.opacity(0.85) : Color.white.opacity(0.14),
                in: Capsule()
            )
    }

    private func loadDetail() async {
        isLoading = true
        showFullSynopsis = false
        errorMessage = nil
        do {
            let fetched = try await PPService.shared.fetchDetail(url: mediaURL)
            detail = fetched
            isLoading = false
            let hasPlayAction = !fetched.playerLinks.isEmpty || (fetched.seasons.first?.episodes.isEmpty == false && fetched.episodeEndpoint != nil)
            focusedAction = hasPlayAction ? .play : .favorite
        } catch {
            errorMessage = error.localizedDescription
            isLoading = false
        }
    }

    private func prepareAndPlayMovie(_ detail: PPTitleDetail, chooseServer: Bool) async {
        isPreparingMovie = true
        do {
            let ctx = try await PPService.shared.buildContext(forMovie: detail)
            isPreparingMovie = false
            onPlayContext(ctx, chooseServer)
        } catch {
            isPreparingMovie = false
            actionErrorMessage = error.localizedDescription
        }
    }
}

struct PPServerResolverSheet: View {
    let context: PPEpisodeContext
    let initialError: String?
    let onLoadEpisode: (URL, Int, Int, String, URL, URL?, Bool) -> Void
    let onPlayStream: (PPPlayableStream) -> Void

    @Environment(\.dismiss) private var dismiss

    @State private var selectedLanguage = "TODOS"
    @State private var resolvingID: String?
    @State private var errorMessage: String?

    init(
        context: PPEpisodeContext,
        initialError: String? = nil,
        onLoadEpisode: @escaping (URL, Int, Int, String, URL, URL?, Bool) -> Void,
        onPlayStream: @escaping (PPPlayableStream) -> Void
    ) {
        self.context = context
        self.initialError = initialError
        self.onLoadEpisode = onLoadEpisode
        self.onPlayStream = onPlayStream
        _errorMessage = State(initialValue: initialError)
    }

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
                HStack(spacing: 22) {
                    AsyncImage(url: context.posterURL) { phase in
                        if case .success(let img) = phase {
                            img.resizable().scaledToFill()
                        } else {
                            Color.white.opacity(0.08)
                        }
                    }
                    .frame(width: 96, height: 138)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

                    VStack(alignment: .leading, spacing: 6) {
                        Text(context.title)
                            .font(.title2.weight(.bold))
                        Text(context.subtitle)
                            .font(.headline)
                            .foregroundStyle(.secondary)
                    }
                }

                HStack(spacing: 18) {
                    if !filteredServers.isEmpty {
                        Button {
                            Task { await autoPlay() }
                        } label: {
                            if resolvingID == "auto" {
                                ProgressView()
                            } else {
                                Label("Reproducir HD (Sin anuncios)", systemImage: "play.fill")
                            }
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(resolvingID != nil)
                    }

                    if let prev = context.prevEpisode, let epEndpoint = context.episodeEndpoint {
                        Button {
                            switchEpisode(endpoint: epEndpoint, season: prev.season, episode: prev.episode)
                        } label: {
                            Label("Anterior T\(prev.season) E\(prev.episode)", systemImage: "backward.fill")
                        }
                        .buttonStyle(.bordered)
                        .disabled(resolvingID != nil)
                    }

                    if let next = context.nextEpisode, let epEndpoint = context.episodeEndpoint {
                        Button {
                            switchEpisode(endpoint: epEndpoint, season: next.season, episode: next.episode)
                        } label: {
                            Label("Siguiente T\(next.season) E\(next.episode)", systemImage: "forward.fill")
                        }
                        .buttonStyle(.bordered)
                        .disabled(resolvingID != nil)
                    }

                    Button {
                        dismiss()
                    } label: {
                        Label("Cerrar", systemImage: "xmark.circle")
                    }
                    .buttonStyle(.bordered)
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
                        .padding(16)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(.red.opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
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
                                if server.provider == .vidhide {
                                    Text("Recomendado")
                                        .font(.caption2.weight(.bold))
                                        .foregroundStyle(.green)
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 4)
                                        .background(.green.opacity(0.18), in: Capsule())
                                }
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
                        Text("No hay servidores compatibles (Vidhide, Filemoon, MediaFire, Streamwish o VOE) para este idioma.")
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .padding(60)
        }
    }

    private func switchEpisode(endpoint: URL, season: Int, episode: Int) {
        dismiss()
        Task {
            try? await Task.sleep(for: .milliseconds(320))
            onLoadEpisode(endpoint, season, episode, context.seriesTitle, context.seriesURL, context.posterURL, true)
        }
    }

    private func autoPlay() async {
        resolvingID = "auto"
        errorMessage = nil
        let isStrict = selectedLanguage != "TODOS"
        let preferred = isStrict ? selectedLanguage : "LAT"
        do {
            let stream = try await PPService.shared.resolveBestPlayableStream(
                for: context,
                preferredLanguage: preferred,
                strictLanguage: isStrict
            )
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
