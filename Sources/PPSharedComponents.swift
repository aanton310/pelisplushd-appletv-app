import AVFoundation
import AVKit
import SwiftUI

struct PPAmbientBackground: View {
    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.035, green: 0.055, blue: 0.115),
                    Color(red: 0.055, green: 0.095, blue: 0.190),
                    Color(red: 0.030, green: 0.045, blue: 0.090)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            RadialGradient(
                colors: [
                    Color.accentColor.opacity(0.16),
                    Color.clear
                ],
                center: .topTrailing,
                startRadius: 40,
                endRadius: 900
            )
        }
        .ignoresSafeArea()
    }
}

struct PPSectionHeader: View {
    let title: String
    let subtitle: String?
    let systemImage: String

    init(title: String, subtitle: String? = nil, systemImage: String) {
        self.title = title
        self.subtitle = subtitle
        self.systemImage = systemImage
    }

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: systemImage)
                .font(.title3.weight(.semibold))
                .foregroundStyle(Color.accentColor)

            Text(title)
                .font(.title3.weight(.bold))

            if let subtitle, !subtitle.isEmpty {
                Text(subtitle)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(.white.opacity(0.08), in: Capsule())
            }

            Spacer()
        }
        .padding(.horizontal, 60)
    }
}

struct PPPosterTile: View {
    let summary: PPMediaSummary

    private let width: CGFloat = 220
    private let height: CGFloat = 314

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ZStack(alignment: .topLeading) {
                AsyncImage(url: summary.posterURL) { phase in
                    switch phase {
                    case .success(let img):
                        img.resizable().scaledToFill()
                    default:
                        ZStack {
                            LinearGradient(
                                colors: [Color.white.opacity(0.08), Color.white.opacity(0.03)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                            Image(systemName: summary.kind == .movie ? "film" : "tv")
                                .font(.title)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .frame(width: width, height: height)
                .clipped()

                LinearGradient(
                    colors: [
                        .black.opacity(0.32),
                        .clear,
                        .black.opacity(0.88)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )

                HStack(spacing: 6) {
                    badge(summary.kind.rawValue, color: kindColor(summary.kind))
                    Spacer(minLength: 4)
                    if !summary.rating.isEmpty {
                        HStack(spacing: 3) {
                            Image(systemName: "star.fill")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(.yellow)
                            Text(summary.rating)
                                .font(.caption2.weight(.bold))
                                .lineLimit(1)
                                .foregroundStyle(.white)
                        }
                        .fixedSize(horizontal: true, vertical: false)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(.black.opacity(0.76), in: Capsule())
                    }
                }
                .padding(8)

                if let s = summary.seasonNumber, let e = summary.episodeNumber {
                    VStack {
                        Spacer()
                        HStack {
                            badge("T\(s) · E\(e)", color: .orange)
                            Spacer()
                        }
                        .padding(10)
                    }
                } else if !summary.year.isEmpty {
                    VStack {
                        Spacer()
                        HStack {
                            Text(summary.year)
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 4)
                                .background(.ultraThinMaterial, in: Capsule())
                            Spacer()
                        }
                        .padding(10)
                    }
                }
            }
            .frame(width: width, height: height)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(.white.opacity(0.14), lineWidth: 1)
            )

            Text(summary.title)
                .font(.callout.weight(.semibold))
                .lineLimit(2)
                .multilineTextAlignment(.leading)
                .frame(width: width, height: 50, alignment: .topLeading)
                .foregroundStyle(.primary)
        }
    }

    private func kindColor(_ kind: PPMediaKind) -> Color {
        switch kind {
        case .movie: return Color.accentColor
        case .series: return Color(red: 0.16, green: 0.56, blue: 0.96)
        case .anime: return Color(red: 0.72, green: 0.34, blue: 0.95)
        }
    }

    private func badge(_ text: String, color: Color) -> some View {
        Text(text)
            .font(.caption2.weight(.bold))
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
            .foregroundStyle(.white)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(color, in: Capsule())
    }
}

struct PPLoadingOverlay: View {
    let message: String

    var body: some View {
        ZStack {
            Color.black.opacity(0.78)
                .ignoresSafeArea()

            VStack(spacing: 18) {
                ProgressView()
                    .scaleEffect(1.4)
                Text(message)
                    .font(.headline)
                    .foregroundStyle(.white)
            }
            .padding(.horizontal, 44)
            .padding(.vertical, 34)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .strokeBorder(.white.opacity(0.16), lineWidth: 1)
            )
        }
    }
}

struct PPNativeVideoController: UIViewControllerRepresentable {
    let stream: PPPlayableStream
    let onPlaybackReady: () -> Void
    let onPlaybackFailed: (String) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(
            onPlaybackReady: onPlaybackReady,
            onPlaybackFailed: onPlaybackFailed
        )
    }

    func makeUIViewController(context: Context) -> AVPlayerViewController {
        let controller = AVPlayerViewController()
        let options: [String: Any] = stream.headers.isEmpty
            ? [:]
            : ["AVURLAssetHTTPHeaderFieldsKey": stream.headers]
        let asset = AVURLAsset(url: stream.streamURL, options: options)
        let item = AVPlayerItem(asset: asset)

        let titleMeta = AVMutableMetadataItem()
        titleMeta.identifier = .commonIdentifierTitle
        titleMeta.value = stream.title as NSString
        titleMeta.extendedLanguageTag = "es"

        let descMeta = AVMutableMetadataItem()
        descMeta.identifier = .commonIdentifierDescription
        descMeta.value = stream.subtitle as NSString
        descMeta.extendedLanguageTag = "es"

        item.externalMetadata = [titleMeta, descMeta]

        let player = AVPlayer(playerItem: item)
        context.coordinator.observe(item: item)
        controller.player = player
        controller.showsPlaybackControls = true
        player.play()
        return controller
    }

    func updateUIViewController(_ uiViewController: AVPlayerViewController, context: Context) {}

    static func dismantleUIViewController(_ uiViewController: AVPlayerViewController, coordinator: Coordinator) {
        coordinator.invalidate()
        uiViewController.player?.pause()
        uiViewController.player = nil
    }

    final class Coordinator {
        private let onPlaybackReady: () -> Void
        private let onPlaybackFailed: (String) -> Void
        private var statusObserver: NSKeyValueObservation?
        private var failedObserver: NSObjectProtocol?
        private var didReportReady = false
        private var didReportFailure = false

        init(onPlaybackReady: @escaping () -> Void, onPlaybackFailed: @escaping (String) -> Void) {
            self.onPlaybackReady = onPlaybackReady
            self.onPlaybackFailed = onPlaybackFailed
        }

        func observe(item: AVPlayerItem) {
            statusObserver = item.observe(\.status, options: [.new]) { [weak self] observedItem, _ in
                guard let self else { return }
                switch observedItem.status {
                case .readyToPlay:
                    guard !self.didReportReady else { return }
                    self.didReportReady = true
                    DispatchQueue.main.async {
                        self.onPlaybackReady()
                    }
                case .failed:
                    self.emitFailure(for: observedItem)
                case .unknown:
                    break
                @unknown default:
                    break
                }
            }

            failedObserver = NotificationCenter.default.addObserver(
                forName: .AVPlayerItemFailedToPlayToEndTime,
                object: item,
                queue: .main
            ) { [weak self, weak item] notification in
                guard let self, let item else { return }
                let nsError = notification.userInfo?[AVPlayerItemFailedToPlayToEndTimeErrorKey] as? NSError
                self.emitFailure(for: item, fallbackError: nsError)
            }
        }

        private func emitFailure(for item: AVPlayerItem, fallbackError: NSError? = nil) {
            guard !didReportFailure else { return }
            didReportFailure = true
            let rawError = (item.error as NSError?) ?? fallbackError
            let lastLog = item.errorLog()?.events.last
            let message: String
            if let lastLog {
                message = "El reproductor no pudo cargar el video (código \(lastLog.errorStatusCode): \(lastLog.errorComment ?? rawError?.localizedDescription ?? "error de flujo"))."
            } else if let rawError {
                message = "El reproductor no pudo cargar el video: \(rawError.localizedDescription)"
            } else {
                message = "El servidor devolvió un flujo que Apple TV no pudo reproducir."
            }
            DispatchQueue.main.async {
                self.onPlaybackFailed(message)
            }
        }

        func invalidate() {
            statusObserver?.invalidate()
            statusObserver = nil
            if let failedObserver {
                NotificationCenter.default.removeObserver(failedObserver)
                self.failedObserver = nil
            }
        }

        deinit {
            invalidate()
        }
    }
}

struct PPFullScreenPlayerView: View {
    let stream: PPPlayableStream
    let onPlaybackFailed: (String) -> Void

    var body: some View {
        PPNativeVideoController(
            stream: stream,
            onPlaybackReady: {
                PPHistoryStore.shared.record(stream: stream)
            },
            onPlaybackFailed: { message in
                onPlaybackFailed(message)
            }
        )
        .ignoresSafeArea()
    }
}
