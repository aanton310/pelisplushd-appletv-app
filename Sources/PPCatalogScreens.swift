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
            .padding(.horizontal, 40)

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
                                Task { await reload() }
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(selectedFilter == filter ? Color.accentColor : Color.white.opacity(0.16))
                        }
                    }
                    .padding(.horizontal, 40)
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

    private func reload() async {
        isLoading = true
        errorMessage = nil
        page = 1
        items = []
        do {
            let res = try await PPService.shared.fetchListing(path: selectedFilter.path, page: 1)
            items = res.items
            hasMore = res.hasNextPage
        } catch {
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
                                Task { await reload() }
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(selectedFilter == filter ? Color.accentColor : Color.white.opacity(0.16))
                        }
                    }
                    .padding(.horizontal, 40)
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

    private func reload() async {
        isLoading = true
        errorMessage = nil
        page = 1
        items = []
        do {
            let res = try await PPService.shared.fetchListing(path: selectedFilter.path, page: 1)
            items = res.items
            hasMore = res.hasNextPage
        } catch {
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
    @State private var page = 1
    @State private var hasMore = false
    @State private var isSearching = false
    @State private var didSearch = false
    @State private var errorMessage: String?

    private let quickSuggestions = ["Batman", "Marvel", "Spider-Man", "Dragon Ball", "Terror", "Comedia"]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                PPSectionHeader(
                    title: "Buscar en PelisPlusHD",
                    subtitle: results.isEmpty ? nil : "\(results.count) resultados",
                    systemImage: "magnifyingglass"
                )

                HStack(spacing: 18) {
                    TextField("Buscar películas, series o anime…", text: $query)
                        .autocorrectionDisabled(true)
                        .onSubmit {
                            Task { await performSearch() }
                        }

                    Button {
                        Task { await performSearch() }
                    } label: {
                        Label("Buscar", systemImage: "magnifyingglass")
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(isSearching || query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                .padding(.horizontal, 40)
                .focusSection()

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 14) {
                        ForEach(quickSuggestions, id: \.self) { term in
                            Button(term) {
                                query = term
                                Task { await performSearch() }
                            }
                            .buttonStyle(.bordered)
                        }
                    }
                    .padding(.horizontal, 40)
                    .padding(.vertical, 6)
                }
                .scrollClipDisabled()
                .focusSection()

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
                            Task { await performSearch() }
                        }
                        .buttonStyle(.borderedProminent)
                    }
                    .padding(.horizontal, 40)
                } else if didSearch && results.isEmpty {
                    Text("No se encontraron títulos para «\(activeQuery)».")
                        .font(.headline)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 40)
                        .padding(.top, 50)
                } else if results.isEmpty {
                    Text("Escribe o elige una sugerencia para buscar en el catálogo.")
                        .font(.headline)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 40)
                        .padding(.top, 50)
                } else {
                    if let errorMessage {
                        Text(errorMessage)
                            .font(.callout)
                            .foregroundStyle(.red)
                            .padding(.horizontal, 40)
                    }

                    PPCatalogGridSection(
                        items: results,
                        hasMore: hasMore,
                        isLoadingMore: isSearching,
                        nextPage: page + 1,
                        onSelectMedia: onSelectMedia,
                        onLoadMore: { Task { await loadMoreResults() } }
                    )
                }
            }
            .padding(.top, 46)
            .padding(.bottom, 80)
        }
        .scrollClipDisabled()
    }

    private func performSearch() async {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        activeQuery = trimmed
        page = 1
        hasMore = false
        results = []
        isSearching = true
        didSearch = true
        errorMessage = nil
        do {
            let res = try await PPService.shared.search(query: trimmed, page: 1)
            results = res.items
            hasMore = res.hasNextPage
        } catch {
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
