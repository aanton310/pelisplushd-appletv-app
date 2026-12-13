import SwiftUI

private struct PPCatalogGridSection: View {
    let items: [PPMediaSummary]
    let hasMore: Bool
    let isLoadingMore: Bool
    let nextPage: Int
    @FocusState.Binding var focusedItemID: String?
    let onSelectMedia: (PPMediaSummary) -> Void
    let onLoadMore: () -> Void

    private let columns = [
        GridItem(.adaptive(minimum: 220, maximum: 256), spacing: 36)
    ]

    var body: some View {
        let rows = stride(from: 0, to: items.count, by: 5).map {
            Array(items[$0..<min($0 + 5, items.count)])
        }
        VStack(spacing: 26) {
            LazyVStack(alignment: .leading, spacing: 44) {
                ForEach(Array(rows.enumerated()), id: \.offset) { _, rowItems in
                    HStack(spacing: 36) {
                        ForEach(rowItems) { item in
                            let itemKey = String(describing: item.id)
                            Button {
                                onSelectMedia(item)
                            } label: {
                                PPPosterTile(summary: item)
                            }
                            .buttonStyle(.card)
                            .id(itemKey)
                            .focused($focusedItemID, equals: itemKey)
                        }
                        Spacer(minLength: 0)
                    }
                }
            }
            .padding(.horizontal, 60)

            if hasMore {
                HStack {
                    Spacer()
                    Button {
                        guard !isLoadingMore else { return }
                        onLoadMore()
                    } label: {
                        HStack(spacing: 12) {
                            ZStack {
                                if isLoadingMore {
                                    ProgressView()
                                } else {
                                    Image(systemName: "plus.circle.fill")
                                }
                            }
                            .frame(width: 28, height: 28)
                            Text(isLoadingMore ? "Cargando página \(nextPage)…" : "Cargar más (Pág. \(nextPage))")
                        }
                        .frame(minWidth: 460)
                    }
                    .buttonStyle(.borderedProminent)
                    .id("pp_load_more")
                    .focused($focusedItemID, equals: "pp_load_more")
                    Spacer()
                }
                .frame(maxWidth: .infinity)
                .padding(.top, 10)
                .focusSection()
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
    @State private var pendingFocusID: String?
    @FocusState private var focusedItemID: String?

    var body: some View {
        ScrollViewReader { proxy in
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
                        focusedItemID: $focusedItemID,
                        onSelectMedia: onSelectMedia,
                        onLoadMore: { Task { await loadMore() } }
                    )
                }
            }
            .padding(.top, 46)
            .padding(.bottom, 80)
        }
        .scrollClipDisabled()
        .onChange(of: pendingFocusID) { _, targetID in
            guard let targetID else { return }
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(60))
                proxy.scrollTo(targetID, anchor: .center)
                try? await Task.sleep(for: .milliseconds(150))
                focusedItemID = targetID
                try? await Task.sleep(for: .milliseconds(80))
                if focusedItemID != targetID {
                    proxy.scrollTo(targetID, anchor: .center)
                    focusedItemID = targetID
                }
                pendingFocusID = nil
            }
        }
        }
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
            let newItems = res.items.filter { !existing.contains($0.id) }
            items.append(contentsOf: newItems)
            page = nextPage
            hasMore = res.hasNextPage && !newItems.isEmpty
            pendingFocusID = newItems.first.map { String(describing: $0.id) } ?? items.last.map { String(describing: $0.id) }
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
    @State private var pendingFocusID: String?
    @FocusState private var focusedItemID: String?

    var body: some View {
        ScrollViewReader { proxy in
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
                        focusedItemID: $focusedItemID,
                        onSelectMedia: onSelectMedia,
                        onLoadMore: { Task { await loadMore() } }
                    )
                }
            }
            .padding(.top, 46)
            .padding(.bottom, 80)
        }
        .scrollClipDisabled()
        .onChange(of: pendingFocusID) { _, targetID in
            guard let targetID else { return }
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(60))
                proxy.scrollTo(targetID, anchor: .center)
                try? await Task.sleep(for: .milliseconds(150))
                focusedItemID = targetID
                try? await Task.sleep(for: .milliseconds(80))
                if focusedItemID != targetID {
                    proxy.scrollTo(targetID, anchor: .center)
                    focusedItemID = targetID
                }
                pendingFocusID = nil
            }
        }
        }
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
            let newItems = res.items.filter { !existing.contains($0.id) }
            items.append(contentsOf: newItems)
            page = nextPage
            hasMore = res.hasNextPage && !newItems.isEmpty
            pendingFocusID = newItems.first.map { String(describing: $0.id) } ?? items.last.map { String(describing: $0.id) }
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
    @State private var recentQueries: [String] = []
    @State private var selectedKindFilter: PPMediaKind? = nil
    @State private var page = 1
    @State private var hasMore = false
    @State private var isSearching = false
    @State private var isLoadingMore = false
    @State private var hasExecutedSearch = false
    @State private var errorMessage: String?
    @State private var activeSearchTask: Task<Void, Never>?
    @State private var pendingFocusID: String?
    @FocusState private var focusedItemID: String?

    private let quickSuggestions = ["Batman", "Marvel", "Spider-Man", "Dragon Ball", "Terror", "Comedia"]

    private var normalizedQuery: String {
        PPService.normalizeSearchQuery(query)
    }

    private var filteredResults: [PPMediaSummary] {
        guard let selectedKindFilter else { return results }
        return results.filter { $0.kind == selectedKindFilter }
    }

    var body: some View {
        ScrollViewReader { proxy in
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                if !results.isEmpty {
                    PPSectionHeader(
                        title: "Resultados para «\(activeQuery)»",
                        subtitle: "\(filteredResults.count) resultados",
                        systemImage: "magnifyingglass"
                    )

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

                if isSearching || (!normalizedQuery.isEmpty && activeQuery != normalizedQuery && errorMessage == nil) {
                    VStack(spacing: 16) {
                        ProgressView().scaleEffect(1.4)
                        Text("Buscando «\(normalizedQuery)» en PelisPlusHD…")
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
                            triggerSearch(immediate: true)
                        }
                        .buttonStyle(.borderedProminent)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 70)
                } else if normalizedQuery.isEmpty {
                    suggestionsContent
                } else if hasExecutedSearch && results.isEmpty {
                    VStack(spacing: 18) {
                        Image(systemName: "magnifyingglass.circle")
                            .font(.system(size: 56))
                            .foregroundStyle(.secondary)
                        Text("No se encontraron títulos para «\(activeQuery)».")
                            .font(.title3.weight(.semibold))
                        Text("Prueba con otra palabra clave o selecciona una sugerencia.")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                        Button {
                            clearSearch()
                        } label: {
                            Label("Limpiar búsqueda", systemImage: "xmark.circle")
                        }
                        .buttonStyle(.borderedProminent)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 60)
                } else if !results.isEmpty {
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
                            isLoadingMore: isLoadingMore,
                            nextPage: page + 1,
                            focusedItemID: $focusedItemID,
                            onSelectMedia: onSelectMedia,
                            onLoadMore: { Task { await loadMoreResults() } }
                        )
                    }
                }
            }
            .padding(.top, 24)
            .padding(.bottom, 80)
        }
        .onChange(of: pendingFocusID) { _, targetID in
            guard let targetID else { return }
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(60))
                proxy.scrollTo(targetID, anchor: .center)
                try? await Task.sleep(for: .milliseconds(150))
                focusedItemID = targetID
                try? await Task.sleep(for: .milliseconds(80))
                if focusedItemID != targetID {
                    proxy.scrollTo(targetID, anchor: .center)
                    focusedItemID = targetID
                }
                pendingFocusID = nil
            }
        }
        }
        .searchable(text: $query, prompt: "Buscar películas, series o anime")
        .onSubmit(of: .search) {
            triggerSearch(immediate: true)
        }
        .onChange(of: query) { _, newValue in
            handleQueryChanged(newValue)
        }
    }

    private var suggestionsContent: some View {
        VStack(alignment: .leading, spacing: 26) {
            if !recentQueries.isEmpty {
                VStack(alignment: .leading, spacing: 14) {
                    PPSectionHeader(title: "Búsquedas recientes", systemImage: "clock.arrow.circlepath")

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 14) {
                            ForEach(recentQueries, id: \.self) { term in
                                Button {
                                    query = term
                                    triggerSearch(immediate: true)
                                } label: {
                                    Label(term, systemImage: "clock.arrow.circlepath")
                                }
                                .buttonStyle(.borderedProminent)
                                .tint(Color.white.opacity(0.18))
                            }
                        }
                        .padding(.horizontal, 60)
                        .padding(.vertical, 8)
                    }
                    .scrollClipDisabled()
                }
                .focusSection()
            }

            VStack(alignment: .leading, spacing: 14) {
                PPSectionHeader(title: "Sugerencias rápidas (toca para buscar)", systemImage: "sparkles")

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 14) {
                        ForEach(quickSuggestions, id: \.self) { term in
                            Button(term) {
                                query = term
                                triggerSearch(immediate: true)
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(Color.white.opacity(0.16))
                        }
                    }
                    .padding(.horizontal, 60)
                    .padding(.vertical, 8)
                }
                .scrollClipDisabled()
            }
            .focusSection()

            Text("Usa el teclado superior de Apple TV o elige una sugerencia para buscar en el catálogo.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 60)
        }
    }

    private func handleQueryChanged(_ newValue: String) {
        let normalized = PPService.normalizeSearchQuery(newValue)
        activeSearchTask?.cancel()
        errorMessage = nil

        if normalized.isEmpty {
            activeQuery = ""
            selectedKindFilter = nil
            results = []
            page = 1
            hasMore = false
            hasExecutedSearch = false
            isSearching = false
            isLoadingMore = false
            return
        }

        guard normalized.count >= 2 else { return }
        activeSearchTask = Task {
            try? await Task.sleep(nanoseconds: 450_000_000)
            guard !Task.isCancelled else { return }
            await performSearch(normalized)
        }
    }

    private func triggerSearch(immediate: Bool) {
        let normalized = normalizedQuery
        guard !normalized.isEmpty else { return }
        activeSearchTask?.cancel()
        activeSearchTask = Task {
            if !immediate {
                try? await Task.sleep(nanoseconds: 250_000_000)
                guard !Task.isCancelled else { return }
            }
            await performSearch(normalized)
        }
    }

    private func clearSearch() {
        activeSearchTask?.cancel()
        query = ""
        activeQuery = ""
        selectedKindFilter = nil
        page = 1
        hasMore = false
        results = []
        hasExecutedSearch = false
        errorMessage = nil
        isSearching = false
        isLoadingMore = false
    }

    private func performSearch(_ normalized: String) async {
        selectedKindFilter = nil
        page = 1
        hasMore = false
        results = []
        isSearching = true
        isLoadingMore = false
        errorMessage = nil
        do {
            let res = try await PPService.shared.search(query: normalized, page: 1)
            guard !Task.isCancelled else { return }
            results = res.items
            activeQuery = normalized
            hasExecutedSearch = true
            hasMore = res.hasNextPage
            if !res.items.isEmpty {
                recentQueries.removeAll { $0.caseInsensitiveCompare(normalized) == .orderedSame }
                recentQueries.insert(normalized, at: 0)
                if recentQueries.count > 8 {
                    recentQueries = Array(recentQueries.prefix(8))
                }
            }
        } catch is CancellationError {
            return
        } catch {
            guard !Task.isCancelled else { return }
            errorMessage = error.localizedDescription
            activeQuery = normalized
            hasExecutedSearch = true
        }
        isSearching = false
    }

    private func loadMoreResults() async {
        guard !isSearching, !isLoadingMore, hasMore, !activeQuery.isEmpty else { return }
        isLoadingMore = true
        errorMessage = nil
        let nextPage = page + 1
        do {
            let res = try await PPService.shared.search(query: activeQuery, page: nextPage)
            let existing = Set(results.map(\.id))
            let newItems = res.items.filter { !existing.contains($0.id) }
            results.append(contentsOf: newItems)
            page = nextPage
            hasMore = res.hasNextPage && !newItems.isEmpty
            pendingFocusID = newItems.first.map { String(describing: $0.id) } ?? results.last.map { String(describing: $0.id) }
        } catch {
            errorMessage = error.localizedDescription
        }
        isLoadingMore = false
    }
}
