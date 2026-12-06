import SwiftUI

struct PPFavoritesScreen: View {
    let onSelectMedia: (PPMediaSummary) -> Void
    var onBrowseCatalog: (() -> Void)? = nil

    @ObservedObject private var favorites = PPFavoritesStore.shared

    private let columns = [
        GridItem(.adaptive(minimum: 220, maximum: 256), spacing: 36)
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                PPSectionHeader(
                    title: "Mis Favoritos",
                    subtitle: "\(favorites.items.count)",
                    systemImage: "heart.fill"
                )

                if favorites.items.isEmpty {
                    VStack(spacing: 18) {
                        Image(systemName: "heart.slash")
                            .font(.system(size: 62))
                            .foregroundStyle(.secondary)
                        Text("Aún no tienes favoritos guardados")
                            .font(.title3.weight(.semibold))
                        Text("Abre cualquier película, serie o anime y presiona «Me gusta» para añadirlo aquí.")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                        if let onBrowseCatalog {
                            Button {
                                onBrowseCatalog()
                            } label: {
                                Label("Explorar catálogo", systemImage: "film.fill")
                            }
                            .buttonStyle(.bordered)
                            .padding(.top, 8)
                        }
                    }
                    .padding(50)
                    .frame(maxWidth: .infinity)
                    .background(.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                    .padding(.horizontal, 60)
                    .padding(.top, 60)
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
                    .padding(.horizontal, 60)
                }
            }
            .padding(.top, 46)
            .padding(.bottom, 80)
        }
        .scrollClipDisabled()
    }
}

struct PPHistoryScreen: View {
    let onSelectMedia: (PPMediaSummary) -> Void
    let onQuickPlayHistory: (PPHistoryEntry) -> Void
    var onBrowseCatalog: (() -> Void)? = nil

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
                    PPSectionHeader(
                        title: "Historial de reproducción",
                        subtitle: "\(history.entries.count)",
                        systemImage: "clock.arrow.circlepath"
                    )

                    if !history.entries.isEmpty {
                        Button {
                            confirmClear = true
                        } label: {
                            Label("Limpiar todo", systemImage: "trash")
                                .foregroundStyle(.red)
                        }
                        .buttonStyle(.bordered)
                        .padding(.trailing, 60)
                    }
                }
                .focusSection()

                if history.entries.isEmpty {
                    VStack(spacing: 18) {
                        Image(systemName: "clock.arrow.circlepath")
                            .font(.system(size: 62))
                            .foregroundStyle(.secondary)
                        Text("Tu historial está vacío")
                            .font(.title3.weight(.semibold))
                        Text("Todas las películas y capítulos que reproduzcas aparecerán aquí para reanudarlos al instante.")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                        if let onBrowseCatalog {
                            Button {
                                onBrowseCatalog()
                            } label: {
                                Label("Explorar catálogo", systemImage: "film.fill")
                            }
                            .buttonStyle(.bordered)
                            .padding(.top, 8)
                        }
                    }
                    .padding(50)
                    .frame(maxWidth: .infinity)
                    .background(.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                    .padding(.horizontal, 60)
                    .padding(.top, 60)
                } else {
                    LazyVStack(spacing: 18) {
                        ForEach(history.entries) { entry in
                            historyRow(entry)
                        }
                    }
                    .padding(.horizontal, 60)
                }
            }
            .padding(.top, 46)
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
                HStack(spacing: 22) {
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
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

                    VStack(alignment: .leading, spacing: 6) {
                        Text(entry.title)
                            .font(.headline)
                            .lineLimit(1)
                        Text(entry.subtitle)
                            .font(.callout.weight(.medium))
                            .foregroundStyle(Color.accentColor)
                            .lineLimit(1)
                        Text("Visto \(formatter.localizedString(for: entry.watchedAt, relativeTo: Date()))")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    Spacer()

                    Image(systemName: "play.circle.fill")
                        .font(.title)
                        .foregroundStyle(Color.accentColor)
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(.card)

            Button {
                let summary = PPMediaSummary(
                    id: PPFavoritesStore.normalize(entry.url),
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

            Button {
                history.remove(entry)
            } label: {
                Image(systemName: "trash")
                    .foregroundStyle(.red)
                    .frame(width: 44, height: 60)
            }
            .buttonStyle(.bordered)
        }
    }
}
