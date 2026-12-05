import SwiftUI

struct PPFavoritesScreen: View {
    let onSelectMedia: (PPMediaSummary) -> Void

    @ObservedObject private var favorites = PPFavoritesStore.shared

    private let columns = [
        GridItem(.adaptive(minimum: 210, maximum: 250), spacing: 36)
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                Text("Favoritos (\(favorites.items.count))")
                    .font(.title2.weight(.bold))
                    .padding(.horizontal, 40)

                if favorites.items.isEmpty {
                    VStack(spacing: 16) {
                        Image(systemName: "heart.slash")
                            .font(.system(size: 60))
                            .foregroundStyle(.secondary)
                        Text("Aún no tienes favoritos guardados")
                            .font(.title3.weight(.semibold))
                        Text("Abre cualquier película, serie o anime y presiona «Me gusta» para añadirlo aquí.")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 110)
                } else {
                    LazyVGrid(columns: columns, spacing: 44) {
                        ForEach(favorites.items) { fav in
                            let summary = PPMediaSummary(
                                id: fav.id,
                                title: fav.title,
                                year: fav.year,
                                rating: "",
                                kind: fav.kind,
                                url: fav.url,
                                posterURL: fav.posterURL,
                                seasonNumber: nil,
                                episodeNumber: nil
                            )
                            Button {
                                onSelectMedia(summary)
                            } label: {
                                PPPosterTile(summary: summary)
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
}

struct PPHistoryScreen: View {
    let onSelectMedia: (PPMediaSummary) -> Void
    let onQuickPlayHistory: (PPHistoryEntry) -> Void

    @ObservedObject private var history = PPHistoryStore.shared
    @State private var confirmClear = false

    private let formatter: RelativeDateTimeFormatter = {
        let df = RelativeDateTimeFormatter()
        df.locale = Locale(identifier: "es")
        df.unitsStyle = .short
        return df
    }()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                HStack {
                    Text("Historial (\(history.entries.count))")
                        .font(.title2.weight(.bold))

                    Spacer()

                    if !history.entries.isEmpty {
                        Button(role: .destructive) {
                            confirmClear = true
                        } label: {
                            Label("Limpiar todo", systemImage: "trash")
                        }
                        .buttonStyle(.bordered)
                    }
                }
                .padding(.horizontal, 40)
                .focusSection()

                if history.entries.isEmpty {
                    VStack(spacing: 16) {
                        Image(systemName: "clock.arrow.circlepath")
                            .font(.system(size: 60))
                            .foregroundStyle(.secondary)
                        Text("Tu historial está vacío")
                            .font(.title3.weight(.semibold))
                        Text("Todas las películas y capítulos que veas aparecerán aquí para reanudarlos al instante.")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 110)
                } else {
                    LazyVStack(spacing: 18) {
                        ForEach(history.entries) { entry in
                            historyRow(entry)
                        }
                    }
                    .padding(.horizontal, 40)
                }
            }
            .padding(.top, 56)
            .padding(.bottom, 80)
        }
        .scrollClipDisabled()
        .alert("¿Limpiar historial?", isPresented: $confirmClear) {
            Button("Cancelar", role: .cancel) {}
            Button("Limpiar", role: .destructive) {
                history.clearAll()
            }
        } message: {
            Text("Se borrarán los títulos vistos guardados en este Apple TV.")
        }
    }

    private func historyRow(_ entry: PPHistoryEntry) -> some View {
        HStack(spacing: 18) {
            Button {
                onQuickPlayHistory(entry)
            } label: {
                HStack(spacing: 20) {
                    AsyncImage(url: entry.posterURL) { phase in
                        switch phase {
                        case .success(let img):
                            img.resizable().scaledToFill()
                        default:
                            ZStack {
                                Color.white.opacity(0.08)
                                Image(systemName: entry.kind == .movie ? "film" : "tv")
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    .frame(width: 96, height: 136)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

                    VStack(alignment: .leading, spacing: 5) {
                        Text(entry.title)
                            .font(.headline)
                            .lineLimit(1)
                        Text(entry.subtitle)
                            .font(.callout)
                            .foregroundStyle(Color.accentColor)
                            .lineLimit(1)
                        Text("Visto \(formatter.localizedString(for: entry.watchedAt, relativeTo: Date()))")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    Spacer()

                    Image(systemName: "play.circle.fill")
                        .font(.title2)
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(.card)

            Button {
                let summary = PPMediaSummary(
                    id: entry.url.absoluteString,
                    title: entry.title,
                    year: "",
                    rating: "",
                    kind: entry.kind,
                    url: entry.url,
                    posterURL: entry.posterURL,
                    seasonNumber: nil,
                    episodeNumber: nil
                )
                onSelectMedia(summary)
            } label: {
                Label("Ficha", systemImage: "info.circle")
                    .frame(height: 60)
            }
            .buttonStyle(.bordered)

            Button(role: .destructive) {
                history.remove(entry)
            } label: {
                Image(systemName: "trash")
                    .frame(width: 44, height: 60)
            }
            .buttonStyle(.bordered)
        }
    }
}
