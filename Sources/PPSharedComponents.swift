import AVFoundation
import AVKit
import SwiftUI

struct PPPosterTile: View {
    let summary: PPMediaSummary

    private let width: CGFloat = 210
    private let height: CGFloat = 296

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ZStack(alignment: .topLeading) {
                AsyncImage(url: summary.posterURL) { phase in
                    switch phase {
                    case .success(let img):
                        img.resizable().scaledToFill()
                    default:
                        ZStack {
                            Color.white.opacity(0.08)
                            Image(systemName: summary.kind == .movie ? "film" : "tv")
                                .font(.title2)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .frame(width: width, height: height)
                .clipped()

                LinearGradient(
                    colors: [.clear, .black.opacity(0.84)],
                    startPoint: .center,
                    endPoint: .bottom
                )

                HStack {
                    badge(summary.kind.rawValue, color: Color.accentColor)
                    Spacer()
                    if !summary.rating.isEmpty {
                        badge("★ \(summary.rating)", color: .black.opacity(0.75))
                    }
                }
                .padding(10)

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
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))

            Text(summary.title)
                .font(.callout.weight(.semibold))
                .lineLimit(2)
                .multilineTextAlignment(.leading)
                .frame(width: width, alignment: .leading)
                .foregroundStyle(.primary)
        }
    }

    private func badge(_ text: String, color: Color) -> some View {
        Text(text)
            .font(.caption2.weight(.bold))
            .foregroundStyle(.white)
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(color, in: Capsule())
    }
}

struct PPLoadingOverlay: View {
    let message: String

    var body: some View {
        ZStack {
            Color.black.opacity(0.76)
                .ignoresSafeArea()

            VStack(spacing: 18) {
                ProgressView()
                    .scaleEffect(1.4)
                Text(message)
                    .font(.headline)
                    .foregroundStyle(.white)
            }
            .padding(40)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        }
    }
}

struct PPNativeVideoController: UIViewControllerRepresentable {
    let stream: PPPlayableStream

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
        controller.player = player
        controller.showsPlaybackControls = true
        player.play()
        return controller
    }

    func updateUIViewController(_ uiViewController: AVPlayerViewController, context: Context) {}

    static func dismantleUIViewController(_ uiViewController: AVPlayerViewController, coordinator: ()) {
        uiViewController.player?.pause()
        uiViewController.player = nil
    }
}

struct PPFullScreenPlayerView: View {
    let stream: PPPlayableStream

    var body: some View {
        PPNativeVideoController(stream: stream)
            .ignoresSafeArea()
            .onAppear {
                PPHistoryStore.shared.record(stream: stream)
            }
    }
}
