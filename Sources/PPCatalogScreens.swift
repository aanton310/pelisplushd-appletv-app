import SwiftUI

struct PPMoviesScreen: View {
    let onSelectMedia: (PPMediaSummary) -> Void

    @State private var selectedFilter: PPMovieFilter = .recent
    @State private var items: [PPMediaSummary] = []
    @State private var page = 1
    @State private var hasMore = false
    @State private var isLoading = false
    @State private var errorMessage: String?

    private let columns = [
        GridItem(.adaptive(minimum: 210, maximum: 250), spacing: 36)
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 16) {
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
                                Task { await loadMore() }
                            } label: {
                                if isLoading {
                                    ProgressView()
                                } else {
                                    Label("Cargar más (Pág. \(page + 1))", systemImage: "plus.circle")
                                }
                            }
                            .buttonStyle(.borderedProminent)
                            .disabled(isLoading)
                            Spacer()
                        }
                        .padding(.top, 18)
                    }
                }
            }
            .padding(.top, 56)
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

    private let columns = [
        GridItem(.adaptive(minimum: 210, maximum: 250), spacing: 36)
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 16) {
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
                                Task { await loadMore() }
                            } label: {
                                if isLoading {
                                    ProgressView()
                                } else {
                                    Label("Cargar más (Pág. \(page + 1))", systemImage: "plus.circle")
                                }
                            }
                            .buttonStyle(.borderedProminent)
                            .disabled(isLoading)
                            Spacer()
                        }
                        .padding(.top, 18)
                    }
                }
            }
            .padding(.top, 56)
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
    @State private var results: [PPMediaSummary] = []
    @State private var isSearching = false
    @State private var didSearch = false
    @State private var errorMessage: String?

    private let columns = [
        GridItem(.adaptive(minimum: 210, maximum: 250), spacing: 36)
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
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

                if isSearching {
                    VStack(spacing: 16) {
                        ProgressView().scaleEffect(1.4)
                        Text("Buscando en PelisPlusHD…")
                            .font(.headline)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 90)
                } else if let errorMessage {
                    Text(errorMessage)
                        .font(.headline)
                        .foregroundStyle(.red)
                        .padding(.horizontal, 40)
                } else if didSearch && results.isEmpty {
                    Text("No se encontraron títulos para «\(query)».")
                        .font(.headline)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 40)
                        .padding(.top, 50)
                } else if results.isEmpty {
                    Text("Escribe o dicta un título y presiona «Buscar».")
                        .font(.headline)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 40)
                        .padding(.top, 50)
                } else {
                    LazyVGrid(columns: columns, spacing: 44) {
                        ForEach(results) { item in
                            Button {
                                onSelectMedia(item)
                            } label: {
                                PPPosterTile(summary: item)
                            }
                            .buttonStyle(.card)
                        }
                    }
                    .padding(.horizontal, 40)
                }
            }
            .padding(.top, 56)
            .padding(.bottom, 80)
        }
        .scrollClipDisabled()
    }

    private func performSearch() async {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        isSearching = true
        didSearch = true
        errorMessage = nil
        do {
            let res = try await PPService.shared.search(query: trimmed)
            results = res.items
        } catch {
            errorMessage = error.localizedDescription
        }
        isSearching = false
    }
}
