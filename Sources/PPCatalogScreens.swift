import SwiftUI

private struct PPCatalogGridSection: View {
    let items: [PPMediaSummary]
    let hasMore: Bool
    let isLoadingMore: Bool
    let nextPage: Int
    let onSelectMedia: (PPMediaSummary) -> Void
    let onLoadMore: () -> Void

    private let columns = [
        GridItem(.adaptive(minimum: 220, maximum: 256), spacing: 36)
    ]

    var body: some View {
        VStack(spacing: 26) {
            LazyVGrid(columns: columns, spacing: 44) {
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

            if hasMore {
                HStack {
                    Spacer()
                    Button {
                        onLoadMore()
                    } label: {
                        if isLoadingMore {
                            ProgressView()
                        } else {
                            Label("Cargar más (Pág. \(nextPage))", systemImage: "plus.circle.fill")
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(isLoadingMore)
                    Spacer()
                }
                .padding(.top, 10)
            }
        }
    }
}

struct PPMoviesScreen: View {
    let onSelectMedia: (PPMediaSummary) -> Void

    @State private var selectedFilter: PPMovieFilter = .recent
    @State private var items: [PPMediaSummary] = []
    @State private var page = 1
    @State private var hasMore = false
    @State private var isLoading = false
    @State private var errorMessage: String?
    @State private var activeTask: Task<Void, Never>?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                PPSectionHeader(
                    title: "Películas · \(selectedFilter.rawValue)",
                    subtitle: items.isEmpty ? nil : "\(items.count) títulos",
                    systemImage: "film.fill"
                )

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 14) {
                        ForEach(PPMovieFilter.allCases) { filter in
                            Button(filter.rawValue) {
                                selectedFilter = filter
                                startReload()
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(selectedFilter == filter ? Color.accentColor : Color.white.opacity(0.16))
                        }
                    }
                    .padding(.horizontal, 60)
                    .padding(.vertical, 12)
                }
                .scrollClipDisabled()
                .frame(maxWidth: .infinity, alignment: .leading)
                .focusSection()

                if isLoading && items.isEmpty {
                    VStack(spacing: 16) {
                        ProgressView().scaleEffect(1.4)
                        Text("Cargando películas…")
                            .font(.headline)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 100)
                } else if let errorMessage, items.isEmpty {
                    VStack(spacing: 16) {
                        Text(errorMessage).font(.headline)
                        Button("Reintentar") { Task { await reload() } }
                            .buttonStyle(.borderedProminent)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 100)
                } else {
                    PPCatalogGridSection(
                        items: items,
                        hasMore: hasMore,
                        isLoadingMore: isLoading,
                        nextPage: page + 1,
                        onSelectMedia: onSelectMedia,
                        onLoadMore: { Task { await loadMore() } }
                    )
                }
            }
            .padding(.top, 46)
            .padding(.bottom, 80)
        }
        .scrollClipDisabled()
        .task {
            if items.isEmpty {
                await reload()
            }
        }
    }

    private func startReload() {
        activeTask?.cancel()
        activeTask = Task {
            await reload()
        }
    }

    private func reload() async {
        isLoading = true
        errorMessage = nil
        page = 1
        items = []
        do {
            let res = try await PPService.shared.fetchListing(path: selectedFilter.path, page: 1)
            guard !Task.isCancelled else { return }
            items = res.items
            hasMore = res.hasNextPage
        } catch is CancellationError {
            return
        } catch {
            guard !Task.isCancelled else { return }
            errorMessage = error.localizedDescription
        }
        isLoading = false
    }

    private func loadMore() async {
        guard !isLoading, hasMore else { return }
        isLoading = true
        let nextPage = page + 1
        do {
            let res = try await PPService.shared.fetchListing(path: selectedFilter.path, page: nextPage)
            let existing = Set(items.map(\.id))
            items.append(contentsOf: res.items.filter { !existing.contains($0.id) })
            page = nextPage
            hasMore = res.hasNextPage
        } catch {
            errorMessage = error.localizedDescription
        }
        isLoading = false
    }
}

struct PPSeriesCatalogScreen: View {
    let onSelectMedia: (PPMediaSummary) -> Void

    @State private var selectedFilter: PPSeriesFilter = .allSeries
    @State private var items: [PPMediaSummary] = []
    @State private var page = 1
    @State private var hasMore = false
    @State private var isLoading = false
    @State private var errorMessage: String?
    @State private var activeTask: Task<Void, Never>?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                PPSectionHeader(
                    title: "Series y Anime · \(selectedFilter.rawValue)",
                    subtitle: items.isEmpty ? nil : "\(items.count) títulos",
                    systemImage: "tv.fill"
                )

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 14) {
                        ForEach(PPSeriesFilter.allCases) { filter in
                            Button(filter.rawValue) {
                                selectedFilter = filter
                                startReload()
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(selectedFilter == filter ? Color.accentColor : Color.white.opacity(0.16))
                        }
                    }
                    .padding(.horizontal, 60)
                    .padding(.vertical, 12)
                }
                .scrollClipDisabled()
                .frame(maxWidth: .infinity, alignment: .leading)
                .focusSection()

                if isLoading && items.isEmpty {
                    VStack(spacing: 16) {
                        ProgressView().scaleEffect(1.4)
                        Text("Cargando series…")
                            .font(.headline)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 100)
                } else if let errorMessage, items.isEmpty {
                    VStack(spacing: 16) {
                        Text(errorMessage).font(.headline)
                        Button("Reintentar") { Task { await reload() } }
                            .buttonStyle(.borderedProminent)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 100)
                } else {
                    PPCatalogGridSection(
                        items: items,
                        hasMore: hasMore,
                        isLoadingMore: isLoading,
                        nextPage: page + 1,
                        onSelectMedia: onSelectMedia,
                        onLoadMore: { Task { await loadMore() } }
                    )
                }
            }
            .padding(.top, 46)
            .padding(.bottom, 80)
        }
        .scrollClipDisabled()
        .task {
            if items.isEmpty {
                await reload()
            }
        }
    }

    private func startReload() {
        activeTask?.cancel()
        activeTask = Task {
            await reload()
        }
    }

    private func reload() async {
        isLoading = true
        errorMessage = nil
        page = 1
        items = []
        do {
            let res = try await PPService.shared.fetchListing(path: selectedFilter.path, page: 1)
            guard !Task.isCancelled else { return }
            items = res.items
            hasMore = res.hasNextPage
        } catch is CancellationError {
            return
        } catch {
            guard !Task.isCancelled else { return }
            errorMessage = error.localizedDescription
        }
        isLoading = false
    }

    private func loadMore() async {
        guard !isLoading, hasMore else { return }
        isLoading = true
        let nextPage = page + 1
        do {
            let res = try await PPService.shared.fetchListing(path: selectedFilter.path, page: nextPage)
            let existing = Set(items.map(\.id))
            items.append(contentsOf: res.items.filter { !existing.contains($0.id) })
            page = nextPage
            hasMore = res.hasNextPage
        } catch {
            errorMessage = error.localizedDescription
        }
        isLoading = false
    }
}

struct PPSearchScreen: View {
    let onSelectMedia: (PPMediaSummary) -> Void

    @State private var query = ""
    @State private var activeQuery = ""
    @State private var results: [PPMediaSummary] = []
    @State private var selectedKindFilter: PPMediaKind? = nil
    @State private var page = 1
    @State private var hasMore = false
    @State private var isSearching = false
    @State private var didSearch = false
    @State private var errorMessage: String?
    @State private var activeSearchTask: Task<Void, Never>?

    private let quickSuggestions = ["Batman", "Marvel", "Spider-Man", "Dragon Ball", "Terror", "Comedia"]

    private var filteredResults: [PPMediaSummary] {
        guard let selectedKindFilter else { return results }
        return results.filter { $0.kind == selectedKindFilter }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                PPSectionHeader(
                    title: "Buscar en PelisPlusHD",
                    subtitle: results.isEmpty ? nil : "\(filteredResults.count) resultados",
                    systemImage: "magnifyingglass"
                )

                HStack(spacing: 18) {
                    TextField("Buscar películas, series o anime…", text: $query)
                        .autocorrectionDisabled(true)
                        .onSubmit {
                            startSearch()
                        }

                    Button {
                        startSearch()
                    } label: {
                        Label("Buscar", systemImage: "magnifyingglass")
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(isSearching || query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                    if !query.isEmpty || didSearch || !results.isEmpty {
                        Button {
                            clearSearch()
                        } label: {
                            Label("Limpiar", systemImage: "xmark.circle")
                        }
                        .buttonStyle(.bordered)
                    }
                }
                .padding(.horizontal, 60)
                .focusSection()

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 14) {
                        ForEach(quickSuggestions, id: \.self) { term in
                            Button(term) {
                                query = term
                                startSearch()
                            }
                            .buttonStyle(.bordered)
                        }
                    }
                    .padding(.horizontal, 60)
                    .padding(.vertical, 6)
                }
                .scrollClipDisabled()
                .focusSection()

                if !results.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 14) {
                            Button("Todos (\(results.count))") {
                                selectedKindFilter = nil
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(selectedKindFilter == nil ? Color.accentColor : Color.white.opacity(0.16))

                            ForEach([PPMediaKind.movie, .series, .anime], id: \.self) { kind in
                                let count = results.filter { $0.kind == kind }.count
                                if count > 0 {
                                    Button("\(kind.rawValue) (\(count))") {
                                        selectedKindFilter = kind
                                    }
                                    .buttonStyle(.borderedProminent)
                                    .tint(selectedKindFilter == kind ? Color.accentColor : Color.white.opacity(0.16))
                                }
                            }
                        }
                        .padding(.horizontal, 60)
                        .padding(.vertical, 6)
                    }
                    .scrollClipDisabled()
                    .focusSection()
                }

                if isSearching && results.isEmpty {
                    VStack(spacing: 16) {
                        ProgressView().scaleEffect(1.4)
                        Text("Buscando en PelisPlusHD…")
                            .font(.headline)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 90)
                } else if let errorMessage, results.isEmpty {
                    VStack(spacing: 16) {
                        Text(errorMessage)
                            .font(.headline)
                            .foregroundStyle(.red)
                        Button("Reintentar") {
                            startSearch()
                        }
                        .buttonStyle(.borderedProminent)
                    }
                    .padding(.horizontal, 60)
                } else if didSearch && results.isEmpty {
                    Text("No se encontraron títulos para «\(activeQuery)».")
                        .font(.headline)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 60)
                        .padding(.top, 50)
                } else if results.isEmpty {
                    Text("Escribe o elige una sugerencia para buscar en el catálogo.")
                        .font(.headline)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 60)
                        .padding(.top, 50)
                } else {
                    if let errorMessage {
                        Text(errorMessage)
                            .font(.callout)
                            .foregroundStyle(.red)
                            .padding(.horizontal, 60)
                    }

                    if filteredResults.isEmpty, let kind = selectedKindFilter {
                        Text("No hay resultados de tipo \(kind.rawValue) para «\(activeQuery)».")
                            .font(.headline)
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 60)
                            .padding(.top, 30)
                    } else {
                        PPCatalogGridSection(
                            items: filteredResults,
                            hasMore: hasMore,
                            isLoadingMore: isSearching,
                            nextPage: page + 1,
                            onSelectMedia: onSelectMedia,
                            onLoadMore: { Task { await loadMoreResults() } }
                        )
                    }
                }
            }
            .padding(.top, 46)
            .padding(.bottom, 80)
        }
        .scrollClipDisabled()
        .onChange(of: query) { _, newValue in
            if newValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                clearSearch(keepQueryText: true)
            }
        }
    }

    private func startSearch() {
        activeSearchTask?.cancel()
        activeSearchTask = Task {
            await performSearch()
        }
    }

    private func clearSearch(keepQueryText: Bool = false) {
        activeSearchTask?.cancel()
        if !keepQueryText {
            query = ""
        }
        activeQuery = ""
        selectedKindFilter = nil
        page = 1
        hasMore = false
        results = []
        didSearch = false
        errorMessage = nil
        isSearching = false
    }

    private func performSearch() async {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        activeQuery = trimmed
        selectedKindFilter = nil
        page = 1
        hasMore = false
        results = []
        isSearching = true
        didSearch = true
        errorMessage = nil
        do {
            let res = try await PPService.shared.search(query: trimmed, page: 1)
            guard !Task.isCancelled else { return }
            results = res.items
            hasMore = res.hasNextPage
        } catch is CancellationError {
            return
        } catch {
            guard !Task.isCancelled else { return }
            errorMessage = error.localizedDescription
        }
        isSearching = false
    }

    private func loadMoreResults() async {
        guard !isSearching, hasMore, !activeQuery.isEmpty else { return }
        isSearching = true
        errorMessage = nil
        let nextPage = page + 1
        do {
            let res = try await PPService.shared.search(query: activeQuery, page: nextPage)
            let existing = Set(results.map(\.id))
            results.append(contentsOf: res.items.filter { !existing.contains($0.id) })
            page = nextPage
            hasMore = res.hasNextPage
        } catch {
            errorMessage = error.localizedDescription
        }
        isSearching = false
    }
}
