import CommonCrypto
import CryptoKit
import Foundation

enum PPServiceError: LocalizedError {
    case invalidURL
    case networkError(String)
    case humanVerificationRequired(String)
    case streamUnavailable(String)
    case noPlayableStreamFound

    var errorDescription: String? {
        switch self {
        case .invalidURL:
            return "Dirección no válida."
        case .networkError(let msg):
            return msg
        case .humanVerificationRequired(let msg):
            return msg
        case .streamUnavailable(let msg):
            return msg
        case .noPlayableStreamFound:
            return "No se encontró un servidor compatible sin publicidad (Vidhide, Filemoon, MediaFire, Streamwish o VOE)."
        }
    }
}

private actor PPDomainCoordinator {
    private let preferredHosts = ["https://pelisplushd.bz", "https://pelisplushd.biz"]
    private var activeBaseURL = URL(string: "https://pelisplushd.bz")!
    private var didProbe = false

    func getActiveBaseURL(using session: URLSession) async -> URL {
        if didProbe {
            return activeBaseURL
        }
        for host in preferredHosts {
            guard let candidate = URL(string: host) else { continue }
            var req = URLRequest(url: candidate)
            req.httpMethod = "HEAD"
            req.timeoutInterval = 4
            if let (_, resp) = try? await session.data(for: req),
               let http = resp as? HTTPURLResponse,
               (200...399).contains(http.statusCode) {
                activeBaseURL = candidate
                didProbe = true
                return candidate
            }
        }
        didProbe = true
        return activeBaseURL
    }

    func canonicalize(_ url: URL, using session: URLSession) async -> URL {
        let base = await getActiveBaseURL(using: session)
        guard let host = url.host?.lowercased(),
              host.contains("pelisplushd."),
              let activeHost = base.host,
              host != activeHost.lowercased(),
              var comps = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
            return url
        }
        comps.scheme = base.scheme ?? "https"
        comps.host = activeHost
        return comps.url ?? url
    }
}

struct PPHomeFeed {
    let activeDomain: String
    let latestEpisodes: [PPMediaSummary]
    let movies: [PPMediaSummary]
    let series: [PPMediaSummary]
    let animes: [PPMediaSummary]
}

final class PPService {
    static let shared = PPService()

    private let domainCoordinator = PPDomainCoordinator()

    private let userAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Safari/605.1.15"
    private let session: URLSession

    private init() {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 20
        config.timeoutIntervalForResource = 45
        config.httpCookieStorage = HTTPCookieStorage.shared
        config.httpAdditionalHeaders = [
            "User-Agent": userAgent,
            "Accept-Language": "es-419,es;q=0.9,en;q=0.8"
        ]
        session = URLSession(configuration: config)
    }

    private func ensureActiveBaseURL() async -> URL {
        await domainCoordinator.getActiveBaseURL(using: session)
    }

    private func canonicalURL(for url: URL) async -> URL {
        await domainCoordinator.canonicalize(url, using: session)
    }

    // MARK: - Catalog & Home

    func fetchHome() async throws -> PPHomeFeed {
        let base = await ensureActiveBaseURL()
        let html = try await fetchHTML(url: base)
        let allCards = parseCards(in: html, base: base)

        let directEpisodes = allCards.filter { $0.isDirectEpisode }
        let titles = allCards.filter { !$0.isDirectEpisode }

        let movies = titles.filter { $0.kind == .movie }
        let series = titles.filter { $0.kind == .series }
        let animes = titles.filter { $0.kind == .anime }

        return PPHomeFeed(
            activeDomain: base.host ?? "pelisplushd.bz",
            latestEpisodes: Array(directEpisodes.prefix(24)),
            movies: Array(movies.prefix(24)),
            series: Array(series.prefix(24)),
            animes: Array(animes.prefix(24))
        )
    }

    func fetchListing(path: String, page: Int = 1) async throws -> (items: [PPMediaSummary], hasNextPage: Bool) {
        let base = await ensureActiveBaseURL()
        let urlString = "\(base.absoluteString)\(path)?page=\(page)"
        guard let url = URL(string: urlString) else {
            throw PPServiceError.invalidURL
        }
        let html = try await fetchHTML(url: url)
        let items = parseCards(in: html, base: base).filter { !$0.isDirectEpisode }
        let hasNext = html.contains("page=\(page + 1)")
        return (items, hasNext)
    }

    static func normalizeSearchQuery(_ raw: String) -> String {
        raw.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    func search(query: String, page: Int = 1) async throws -> (items: [PPMediaSummary], hasNextPage: Bool) {
        let normalized = Self.normalizeSearchQuery(query)
        guard !normalized.isEmpty else { return ([], false) }
        let base = await ensureActiveBaseURL()

        let primary = try await fetchSearchPage(term: normalized, page: page, base: base)
        if !primary.items.isEmpty || page > 1 {
            return primary
        }

        for candidate in buildSearchFallbackQueries(for: normalized) {
            try Task.checkCancellation()
            let fallback = try await fetchSearchPage(term: candidate, page: 1, base: base)
            if !fallback.items.isEmpty {
                return fallback
            }
        }
        return ([], false)
    }

    private func fetchSearchPage(term: String, page: Int, base: URL) async throws -> (items: [PPMediaSummary], hasNextPage: Bool) {
        var comps = URLComponents(url: base.appendingPathComponent("search"), resolvingAgainstBaseURL: false)
        comps?.queryItems = [
            URLQueryItem(name: "s", value: term),
            URLQueryItem(name: "page", value: String(page))
        ]
        // Percent-encode '+' explicitly so servers don't decode it as space when user searches literally
        if let rawQuery = comps?.percentEncodedQuery {
            comps?.percentEncodedQuery = rawQuery.replacingOccurrences(of: "+", with: "%2B")
        }
        guard let url = comps?.url else {
            throw PPServiceError.invalidURL
        }
        let html = try await fetchHTML(url: url)
        var seen = Set<String>()
        let items = parseCards(in: html, base: base).filter { seen.insert($0.id).inserted }
        let hasNext = html.contains("page=\(page + 1)")
        return (items, hasNext)
    }

    private func buildSearchFallbackQueries(for normalized: String) -> [String] {
        var candidates: [String] = []
        var seen = Set<String>([normalized.lowercased()])

        func appendCandidate(_ raw: String) {
            let clean = Self.normalizeSearchQuery(raw)
            let key = clean.lowercased()
            guard !clean.isEmpty, clean.count >= 2, !seen.contains(key) else { return }
            seen.insert(key)
            candidates.append(clean)
        }

        let noPunctuation = normalized.replacingOccurrences(
            of: "[:\\-—–/()\\[\\]¡!¿?'\".,·]+",
            with: " ",
            options: .regularExpression
        )
        let folded = noPunctuation.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "es_ES"))
        appendCandidate(noPunctuation)
        appendCandidate(folded)

        let strippedSeason = noPunctuation.replacingOccurrences(
            of: "\\b(temporada|season|parte|part|latino|subtitulado|hd)\\s*\\d*\\b",
            with: " ",
            options: [.regularExpression, .caseInsensitive]
        )
        appendCandidate(strippedSeason)

        if let colonPrefix = normalized.components(separatedBy: ":").first {
            appendCandidate(colonPrefix)
        }
        return candidates
    }

    // MARK: - Title Detail

    func fetchDetail(url: URL) async throws -> PPTitleDetail {
        let targetURL = await canonicalURL(for: url)
        let (html, finalURL) = try await fetchHTMLWithResponse(url: targetURL)
        let kind = detectKind(for: finalURL)

        let title = cleanText(
            firstMatch(#"(?s)<h1[^>]*class="[^"]*fiche-title[^"]*"[^>]*>(.*?)(?:<span[^>]*fiche-title-year|</h1>)"#, in: html)
                ?? firstMatch(#"(?s)<h1[^>]*>(.*?)</h1>"#, in: html)
                ?? "Título"
        )
        let year = cleanText(
            firstMatch(#"<span class="fiche-title-year">\(?(\d{4})\)?</span>"#, in: html) ?? ""
        )
        let ratingRaw = cleanText(
            firstMatch(#"(?s)fiche-stat-rating.*?</i>\s*([^<]+)"#, in: html) ?? ""
        )
        let rating = Self.sanitizeRating(ratingRaw)

        let posterBlock = firstMatch(#"(?s)<div class="fiche-poster">(.*?)</div>"#, in: html) ?? html
        let posterURL = extractBestPosterURL(from: posterBlock, base: finalURL)

        let synopsis = cleanText(
            firstMatch(#"(?s)<div class="fiche-synopsis">(.*?)</div>"#, in: html)
                ?? "Sin descripción disponible."
        )

        let genreRowHTML = firstMatch(#"(?s)<span class="item-meta-label">G[eé]neros:</span>(.*?)</div>"#, in: html) ?? ""
        let genres = allMatches(#"href="[^"]*/generos/[^"]+"[^>]*>(.*?)</a>"#, in: genreRowHTML)
            .map { cleanText($0[1]) }
            .filter { !$0.isEmpty }
        let uniqueGenres = NSOrderedSet(array: genres).array as? [String] ?? genres

        let studio = cleanText(
            firstMatch(#"(?s)<span class="item-meta-label">Productora:</span>\s*<span[^>]*>(.*?)</span>"#, in: html) ?? ""
        )
        let country = cleanText(
            firstMatch(#"(?s)<span class="item-meta-label">Pa[ií]s:</span>.*?<a[^>]*>(.*?)</a>"#, in: html) ?? ""
        )

        let endpointRaw = firstMatch(#"data-endpoint="([^"]+)""#, in: html)
        let episodeEndpoint = endpointRaw.flatMap { resolveURL($0, relativeTo: finalURL) }

        // Seasons & episodes (Series / Anime)
        var seasons: [PPSeasonGroup] = []
        let seasonPanes = html.components(separatedBy: #"id="temporada-"#)
        for pane in seasonPanes.dropFirst() {
            guard let seasonNumStr = firstMatch(#"^(\d+)""#, in: pane),
                  let seasonNum = Int(seasonNumStr) else { continue }
            var episodes: [PPEpisodeLink] = []
            for m in allMatches(#"(?s)<a[^>]*data-episode-link[^>]*data-season="(\d+)"[^>]*data-episode="(\d+)"[^>]*>(.*?)</a>"#, in: pane) {
                let sNum = Int(m[1]) ?? seasonNum
                let eNum = Int(m[2]) ?? (episodes.count + 1)
                let epTitle = cleanText(m[3])
                episodes.append(PPEpisodeLink(
                    id: "s\(sNum)-e\(eNum)",
                    season: sNum,
                    episode: eNum,
                    title: epTitle,
                    seriesURL: finalURL
                ))
            }
            if !episodes.isEmpty {
                seasons.append(PPSeasonGroup(
                    id: seasonNum,
                    title: "Temporada \(seasonNum)",
                    episodes: episodes
                ))
            }
        }

        // Player links (Movie `video[N] = '...'` tabs)
        var serverLabels: [String: String] = [:]
        for m in allMatches(#"(?s)<li[^>]*data-id="(\d+)"[^>]*>\s*<a[^>]*>(.*?)</a>"#, in: html) {
            serverLabels[m[1]] = cleanText(m[2])
        }

        var playerLinks: [PPPlayerTabLink] = []
        for m in allMatches(#"video\[(\d+)\]\s*=\s*['"](https?://[^'"]+)['"]"#, in: html) {
            let idx = m[1]
            let raw = decodeEntities(m[2])
            guard let pURL = URL(string: raw) else { continue }
            let label = serverLabels[idx] ?? "Servidor \(idx)"
            playerLinks.append(PPPlayerTabLink(id: "tab-\(idx)", name: label, url: pURL))
        }

        return PPTitleDetail(
            id: finalURL.absoluteString,
            title: title,
            year: year,
            rating: rating,
            synopsis: synopsis,
            posterURL: posterURL,
            url: finalURL,
            kind: kind,
            genres: uniqueGenres,
            studio: studio,
            country: country,
            seasons: seasons,
            episodeEndpoint: episodeEndpoint,
            playerLinks: playerLinks
        )
    }

    // MARK: - Context Resolution (Movie or Series Episode -> Decrypted Video Servers)

    func buildContext(forMovie detail: PPTitleDetail) async throws -> PPEpisodeContext {
        var expandedServers: [PPVideoServer] = []
        for link in detail.playerLinks {
            if link.url.host?.contains("embed69") == true || link.name.lowercased().contains("embed69") {
                let decrypted = (try? await resolveEmbed69(url: link.url, referer: detail.url.absoluteString)) ?? []
                expandedServers.append(contentsOf: decrypted)
            } else {
                expandedServers.append(PPVideoServer(
                    id: link.id,
                    name: link.name,
                    language: "LAT",
                    provider: classifyProvider(name: link.name, url: link.url),
                    embedURL: link.url
                ))
            }
        }

        return PPEpisodeContext(
            title: detail.title,
            seriesTitle: detail.title,
            subtitle: detail.year.isEmpty ? "Película HD" : "Película · \(detail.year)",
            season: nil,
            episode: nil,
            episodeEndpoint: nil,
            seriesURL: detail.url,
            posterURL: detail.posterURL,
            prevEpisode: nil,
            nextEpisode: nil,
            servers: sortPlayableServers(expandedServers)
        )
    }

    func fetchEpisodeContext(
        endpoint: URL,
        season: Int,
        episode: Int,
        seriesTitle: String,
        seriesURL: URL,
        posterURL: URL?
    ) async throws -> PPEpisodeContext {
        let activeEndpoint = await canonicalURL(for: endpoint)
        let activeSeriesURL = await canonicalURL(for: seriesURL)
        guard let url = URL(string: "\(activeEndpoint.absoluteString)/\(season)/\(episode)") else {
            throw PPServiceError.invalidURL
        }

        var req = URLRequest(url: url)
        req.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        req.setValue("XMLHttpRequest", forHTTPHeaderField: "X-Requested-With")
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        req.setValue(activeSeriesURL.absoluteString, forHTTPHeaderField: "Referer")

        let (data, resp) = try await session.data(for: req)
        if let http = resp as? HTTPURLResponse, !(200...399).contains(http.statusCode) {
            throw PPServiceError.networkError("No se pudo cargar el episodio T\(season) E\(episode) (HTTP \(http.statusCode)).")
        }

        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let payload = root["data"] as? [String: Any] else {
            throw PPServiceError.noPlayableStreamFound
        }

        let epDict = payload["episode"] as? [String: Any]
        let epTitle = cleanText((epDict?["title"] as? String) ?? "Episodio \(episode)")
        let epImage = (epDict?["image"] as? String).flatMap { URL(string: $0) } ?? posterURL

        let navDict = payload["navigation"] as? [String: Any]
        let prevDict = navDict?["prev"] as? [String: Any]
        let nextDict = navDict?["next"] as? [String: Any]

        let prevTuple: (Int, Int)? = {
            guard let s = prevDict?["season"] as? Int, let e = prevDict?["episode"] as? Int else { return nil }
            return (s, e)
        }()
        let nextTuple: (Int, Int)? = {
            guard let s = nextDict?["season"] as? Int, let e = nextDict?["episode"] as? Int else { return nil }
            return (s, e)
        }()

        var expandedServers: [PPVideoServer] = []
        if let rawServers = payload["servers"] as? [[String: Any]] {
            for (idx, srv) in rawServers.enumerated() {
                guard let urlStr = srv["url"] as? String,
                      let embedURL = URL(string: decodeEntities(urlStr)) else { continue }
                let srvName = (srv["name"] as? String) ?? "Servidor"
                if embedURL.host?.contains("embed69") == true || srvName.lowercased().contains("embed69") {
                    let decrypted = (try? await resolveEmbed69(url: embedURL, referer: seriesURL.absoluteString)) ?? []
                    expandedServers.append(contentsOf: decrypted)
                } else {
                    expandedServers.append(PPVideoServer(
                        id: "ep-srv-\(idx)",
                        name: srvName,
                        language: "LAT",
                        provider: classifyProvider(name: srvName, url: embedURL),
                        embedURL: embedURL
                    ))
                }
            }
        }

        return PPEpisodeContext(
            title: "\(seriesTitle) · T\(season) E\(episode)",
            seriesTitle: seriesTitle,
            subtitle: epTitle,
            season: season,
            episode: episode,
            episodeEndpoint: activeEndpoint,
            seriesURL: activeSeriesURL,
            posterURL: epImage,
            prevEpisode: prevTuple,
            nextEpisode: nextTuple,
            servers: sortPlayableServers(expandedServers)
        )
    }

    // MARK: - Embed69 AES-256-CBC Native Decryptor

    private func resolveEmbed69(url: URL, referer: String) async throws -> [PPVideoServer] {
        let html = try await fetchHTML(url: url, referer: referer)
        guard let challenge = firstMatch(#"LINK_CHALLENGE\s*=\s*['"]([^'"]+)['"]"#, in: html),
              let salt = firstMatch(#"LINK_SALT\s*=\s*['"]([^'"]+)['"]"#, in: html),
              let dataLinkJSON = extractDelimitedJSON(after: "let dataLink =", open: "[", close: "]", in: html)
                ?? extractDelimitedJSON(after: "dataLink =", open: "[", close: "]", in: html),
              let jsonData = dataLinkJSON.data(using: .utf8),
              let groups = try? JSONSerialization.jsonObject(with: jsonData) as? [[String: Any]] else {
            return []
        }

        let keyMaterial = Data((challenge + salt).utf8)
        let shaDigest = SHA256.hash(data: keyMaterial)
        let aesKey = Data(shaDigest)

        var result: [PPVideoServer] = []
        var counter = 0

        for group in groups {
            let lang = cleanText((group["video_language"] as? String) ?? "LAT")
            guard let embeds = group["sortedEmbeds"] as? [[String: Any]] else { continue }
            for embed in embeds {
                guard let serverName = embed["servername"] as? String,
                      let encrypted = embed["link"] as? String,
                      let decryptedStr = decryptAESCBCBase64(encrypted, key: aesKey)?
                        .replacingOccurrences(of: "`", with: "")
                        .trimmingCharacters(in: .whitespacesAndNewlines),
                      let targetURL = URL(string: decryptedStr) else {
                    continue
                }
                counter += 1
                let provider = classifyProvider(name: serverName, url: targetURL)
                result.append(PPVideoServer(
                    id: "e69-\(counter)-\(serverName)-\(lang)",
                    name: serverName.capitalized,
                    language: lang,
                    provider: provider,
                    embedURL: targetURL
                ))
            }
        }
        return result
    }

    private func decryptAESCBCBase64(_ base64String: String, key: Data) -> String? {
        guard let combined = decodeBase64Flexible(base64String), combined.count > 16 else { return nil }
        let iv = combined.prefix(16)
        let ciphertext = combined.dropFirst(16)

        var outLength = 0
        var outBytes = [UInt8](repeating: 0, count: ciphertext.count + kCCBlockSizeAES128)

        let status = key.withUnsafeBytes { keyPtr in
            iv.withUnsafeBytes { ivPtr in
                ciphertext.withUnsafeBytes { ctPtr in
                    CCCrypt(
                        CCOperation(kCCDecrypt),
                        CCAlgorithm(kCCAlgorithmAES),
                        CCOptions(kCCOptionPKCS7Padding),
                        keyPtr.baseAddress, kCCKeySizeAES256,
                        ivPtr.baseAddress,
                        ctPtr.baseAddress, ciphertext.count,
                        &outBytes, outBytes.count,
                        &outLength
                    )
                }
            }
        }

        guard status == kCCSuccess else { return nil }
        return String(bytes: outBytes.prefix(outLength), encoding: .utf8)
    }

    // MARK: - Stream Extraction (Vidhide/Filemoon/Streamwish Packed JS, MediaFire, VOE)

    func resolveBestPlayableStream(
        for context: PPEpisodeContext,
        preferredLanguage: String = "LAT",
        strictLanguage: Bool = false
    ) async throws -> PPPlayableStream {
        let playable = context.servers.filter { $0.provider.isPlayableOnTV }
        guard !playable.isEmpty else {
            throw PPServiceError.noPlayableStreamFound
        }

        let targetLang = preferredLanguage.uppercased()
        let filteredByLang: [PPVideoServer]
        if strictLanguage {
            let matching = playable.filter { $0.language.uppercased().contains(targetLang) }
            filteredByLang = matching.isEmpty ? playable : matching
        } else {
            filteredByLang = playable
        }

        let prioritized = filteredByLang.sorted { lhs, rhs in
            let lhsLang = lhs.language.uppercased().contains(targetLang) ? 0 : 1
            let rhsLang = rhs.language.uppercased().contains(targetLang) ? 0 : 1
            if lhsLang != rhsLang { return lhsLang < rhsLang }
            return priorityRank(lhs.provider) < priorityRank(rhs.provider)
        }

        var errors: [String] = []
        for server in prioritized {
            do {
                return try await resolveStream(for: server, context: context)
            } catch {
                errors.append("\(server.provider.rawValue) (\(server.language)): \(error.localizedDescription)")
            }
        }
        if errors.isEmpty {
            throw PPServiceError.noPlayableStreamFound
        }
        throw PPServiceError.streamUnavailable(errors.joined(separator: " · "))
    }

    func resolveStream(for server: PPVideoServer, context: PPEpisodeContext) async throws -> PPPlayableStream {
        switch server.provider {
        case .voe:
            return try await extractVOE(url: server.embedURL, server: server, context: context)
        case .vidhide, .streamwish, .filemoon:
            return try await extractPackedHLS(url: server.embedURL, server: server, context: context)
        case .mediafire:
            return try await extractMediaFire(url: server.embedURL, server: server, context: context)
        case .other:
            throw PPServiceError.noPlayableStreamFound
        }
    }

    private func extractVOE(url: URL, server: PPVideoServer, context: PPEpisodeContext) async throws -> PPPlayableStream {
        var currentURL = url
        var html = try await fetchHTML(url: currentURL, referer: "https://embed69.org/")

        for _ in 0..<3 {
            if html.contains(#"<script type="application/json">"#) { break }
            if let redirectStr = firstMatch(#"window\.location\.href\s*=\s*['"](https?://[^'"]+)['"]"#, in: html),
               let redirectURL = URL(string: redirectStr) {
                currentURL = redirectURL
                html = try await fetchHTML(url: currentURL, referer: url.absoluteString)
            } else {
                break
            }
        }

        if html.contains("altcha-widget") || html.contains("Confirm you&#039;re human") || html.contains("Confirm you're human") {
            throw PPServiceError.humanVerificationRequired("VOE requiere verificación humana en navegador y no permite reproducción directa.")
        }

        guard let encodedPayload = firstMatch(#"<script type="application/json">\s*\[\s*"([^"]+)"\s*\]\s*</script>"#, in: html),
              let jsonDict = decodeVOEPayload(encodedPayload),
              let streamStr = (jsonDict["source"] as? String) ?? (jsonDict["direct_access_url"] as? String),
              let streamURL = URL(string: streamStr) else {
            throw PPServiceError.streamUnavailable("No se encontró flujo MP4/HLS en VOE.")
        }

        let origin = "\(currentURL.scheme ?? "https")://\(currentURL.host ?? "voe.sx")"
        return PPPlayableStream(
            title: context.title,
            subtitle: "\(context.subtitle) · VOE (\(server.language))",
            streamURL: streamURL,
            headers: [
                "Referer": "\(origin)/",
                "Origin": origin,
                "User-Agent": userAgent
            ],
            providerName: "VOE",
            language: server.language,
            seriesURL: context.seriesURL,
            posterURL: context.posterURL,
            season: context.season,
            episode: context.episode,
            episodeEndpoint: context.episodeEndpoint,
            prevSeason: context.prevEpisode?.season,
            prevEpisode: context.prevEpisode?.episode,
            nextSeason: context.nextEpisode?.season,
            nextEpisode: context.nextEpisode?.episode
        )
    }

    private func decodeVOEPayload(_ encoded: String) -> [String: Any]? {
        let rot13 = String(encoded.unicodeScalars.map { scalar -> Character in
            let v = scalar.value
            if v >= 65 && v <= 90 {
                return Character(UnicodeScalar(((v - 65 + 13) % 26) + 65)!)
            } else if v >= 97 && v <= 122 {
                return Character(UnicodeScalar(((v - 97 + 13) % 26) + 97)!)
            }
            return Character(scalar)
        })

        var cleaned = rot13
        for marker in ["@$", "^^", "~@", "#&", "%?", "!!", "*~", "_"] {
            cleaned = cleaned.replacingOccurrences(of: marker, with: "")
        }

        guard let d1 = decodeBase64Flexible(cleaned),
              let s1 = String(data: d1, encoding: .utf8) else { return nil }

        var shifted: [UnicodeScalar] = []
        shifted.reserveCapacity(s1.unicodeScalars.count)
        for scalar in s1.unicodeScalars {
            guard scalar.value >= 3, let next = UnicodeScalar(scalar.value - 3) else { return nil }
            shifted.append(next)
        }
        let reversed = String(String(String.UnicodeScalarView(shifted)).reversed())
        guard let jsonData = decodeBase64Flexible(reversed),
              let obj = try? JSONSerialization.jsonObject(with: jsonData) as? [String: Any] else { return nil }
        return obj
    }

    private func extractPackedHLS(url: URL, server: PPVideoServer, context: PPEpisodeContext) async throws -> PPPlayableStream {
        let html = try await fetchHTML(url: url, referer: "https://embed69.org/")

        let unpackedBlocks = unpackAllDeanEdwardsJS(in: html)
        let searchable = unpackedBlocks.isEmpty
            ? html
            : (unpackedBlocks.joined(separator: "\n") + "\n" + html)

        // Prefer hls2 / hls4 / master.m3u8 links inside unpacked player script (supporting protocol-relative // URLs)
        let candidateURLStr = firstMatch(#""hls2"\s*:\s*"((?:https?:)?//[^"]+)"#, in: searchable)
            ?? firstMatch(#""hls4"\s*:\s*"((?:https?:)?//[^"]+)"#, in: searchable)
            ?? firstMatch(#"((?:https?:)?//[^\s"'<>\\]+master\.m3u8[^\s"'<>\\]*)"#, in: searchable)
            ?? firstMatch(#"file\s*:\s*['"]((?:https?:)?//[^'"]+\.(?:m3u8|mp4)[^'"]*)['"]"#, in: searchable)
            ?? firstMatch(#"((?:https?:)?//[^\s"'<>\\]+\.(?:m3u8|mp4)[^\s"'<>\\]*)"#, in: searchable)

        guard let rawURLStr = candidateURLStr,
              let finalStreamStr = resolveURL(decodeEntities(rawURLStr), relativeTo: url)?.absoluteString,
              let streamURL = URL(string: finalStreamStr) else {
            if html.contains("main.js") && unpackedBlocks.isEmpty && server.provider == .streamwish {
                throw PPServiceError.streamUnavailable("Streamwish utiliza un cargador JS protegido incompatible con Apple TV.")
            }
            throw PPServiceError.streamUnavailable("No se encontró flujo MP4/HLS en \(server.provider.rawValue).")
        }

        let origin = "\(url.scheme ?? "https")://\(url.host ?? "embed")"
        return PPPlayableStream(
            title: context.title,
            subtitle: "\(context.subtitle) · \(server.provider.rawValue) (\(server.language))",
            streamURL: streamURL,
            headers: [
                "Referer": url.absoluteString,
                "Origin": origin,
                "User-Agent": userAgent
            ],
            providerName: server.provider.rawValue,
            language: server.language,
            seriesURL: context.seriesURL,
            posterURL: context.posterURL,
            season: context.season,
            episode: context.episode,
            episodeEndpoint: context.episodeEndpoint,
            prevSeason: context.prevEpisode?.season,
            prevEpisode: context.prevEpisode?.episode,
            nextSeason: context.nextEpisode?.season,
            nextEpisode: context.nextEpisode?.episode
        )
    }

    /// Linear character scanner for Dean Edwards p,a,c,k,e,d scripts.
    /// Avoids Apple ICU regex backtracking stack overflows on multi-kilobyte payloads.
    private func unpackAllDeanEdwardsJS(in html: String) -> [String] {
        var results: [String] = []
        let chars = Array(html)
        let n = chars.count
        var searchStart = 0

        while let marker = findSubarray("}('", in: chars, from: searchStart) {
            let pStart = marker + 3
            guard let (rawPayload, pEndQuote) = scanSingleQuotedString(in: chars, from: pStart) else {
                searchStart = pStart
                continue
            }
            var idx = skipWhitespace(in: chars, from: pEndQuote + 1)
            guard idx < n, chars[idx] == "," else {
                searchStart = pEndQuote + 1
                continue
            }
            idx = skipWhitespace(in: chars, from: idx + 1)
            guard let (radix, afterRadix) = readInt(in: chars, from: idx), radix >= 2, radix <= 36 else {
                searchStart = pEndQuote + 1
                continue
            }
            idx = skipWhitespace(in: chars, from: afterRadix)
            guard idx < n, chars[idx] == "," else {
                searchStart = afterRadix
                continue
            }
            idx = skipWhitespace(in: chars, from: idx + 1)
            guard let (count, afterCount) = readInt(in: chars, from: idx) else {
                searchStart = afterRadix
                continue
            }
            idx = skipWhitespace(in: chars, from: afterCount)
            guard idx < n, chars[idx] == "," else {
                searchStart = afterCount
                continue
            }
            idx = skipWhitespace(in: chars, from: idx + 1)
            guard idx < n, chars[idx] == "'",
                  let (dictRaw, dictEndQuote) = scanSingleQuotedString(in: chars, from: idx + 1) else {
                searchStart = afterCount
                continue
            }

            let keywords = dictRaw.components(separatedBy: "|")
            var dict: [String: String] = [:]
            dict.reserveCapacity(min(count, keywords.count))
            for kIdx in 0..<min(count, keywords.count) {
                let word = keywords[kIdx]
                if !word.isEmpty {
                    dict[String(kIdx, radix: radix)] = word
                }
            }

            let payload = unescapeJSSingleQuoted(rawPayload)
            results.append(substitutePackedTokens(in: payload, dictionary: dict))
            searchStart = dictEndQuote + 1
        }
        return results
    }

    private func substitutePackedTokens(in payload: String, dictionary: [String: String]) -> String {
        var output = ""
        output.reserveCapacity(payload.count)
        var currentToken = ""

        func flushToken() {
            if !currentToken.isEmpty {
                output += dictionary[currentToken] ?? currentToken
                currentToken.removeAll(keepingCapacity: true)
            }
        }

        for scalar in payload.unicodeScalars {
            let v = scalar.value
            let isAlnum = (v >= 48 && v <= 57) || (v >= 65 && v <= 90) || (v >= 97 && v <= 122)
            if isAlnum {
                currentToken.unicodeScalars.append(scalar)
            } else {
                flushToken()
                output.unicodeScalars.append(scalar)
            }
        }
        flushToken()
        return output
    }

    private func findSubarray(_ needle: String, in haystack: [Character], from start: Int) -> Int? {
        let target = Array(needle)
        guard !target.isEmpty, haystack.count >= target.count, start <= haystack.count - target.count else {
            return nil
        }
        for i in start...(haystack.count - target.count) {
            var matched = true
            for j in 0..<target.count where haystack[i + j] != target[j] {
                matched = false
                break
            }
            if matched { return i }
        }
        return nil
    }

    private func scanSingleQuotedString(in chars: [Character], from start: Int) -> (String, Int)? {
        var idx = start
        var escaped = false
        while idx < chars.count {
            let c = chars[idx]
            if escaped {
                escaped = false
            } else if c == "\\" {
                escaped = true
            } else if c == "'" {
                return (String(chars[start..<idx]), idx)
            }
            idx += 1
        }
        return nil
    }

    private func unescapeJSSingleQuoted(_ text: String) -> String {
        text.replacingOccurrences(of: "\\'", with: "'")
            .replacingOccurrences(of: "\\\"", with: "\"")
            .replacingOccurrences(of: "\\/", with: "/")
            .replacingOccurrences(of: "\\\\", with: "\\")
    }

    private func skipWhitespace(in chars: [Character], from start: Int) -> Int {
        var idx = start
        while idx < chars.count && (chars[idx] == " " || chars[idx] == "\t" || chars[idx] == "\n" || chars[idx] == "\r") {
            idx += 1
        }
        return idx
    }

    private func readInt(in chars: [Character], from start: Int) -> (Int, Int)? {
        var idx = start
        while idx < chars.count && chars[idx].isASCII && chars[idx].isNumber {
            idx += 1
        }
        guard idx > start, let value = Int(String(chars[start..<idx])) else { return nil }
        return (value, idx)
    }

    private func extractMediaFire(url: URL, server: PPVideoServer, context: PPEpisodeContext) async throws -> PPPlayableStream {
        let html = try await fetchHTML(url: url, referer: "https://embed69.org/")
        let directHref = firstMatch(#"id="downloadButton"[^>]*href="([^"]+)""#, in: html)
            ?? firstMatch(#"href="(https?://download[^"]+)"[^>]*id="downloadButton""#, in: html)
            ?? firstMatch(#"aria-label="Download file"[^>]*href="([^"]+)""#, in: html)

        guard let href = directHref, let streamURL = URL(string: decodeEntities(href)) else {
            throw PPServiceError.noPlayableStreamFound
        }

        return PPPlayableStream(
            title: context.title,
            subtitle: "\(context.subtitle) · MediaFire (\(server.language))",
            streamURL: streamURL,
            headers: ["User-Agent": userAgent],
            providerName: "MediaFire",
            language: server.language,
            seriesURL: context.seriesURL,
            posterURL: context.posterURL,
            season: context.season,
            episode: context.episode,
            episodeEndpoint: context.episodeEndpoint,
            prevSeason: context.prevEpisode?.season,
            prevEpisode: context.prevEpisode?.episode,
            nextSeason: context.nextEpisode?.season,
            nextEpisode: context.nextEpisode?.episode
        )
    }

    // MARK: - HTML Card Parsing

    private func parseCards(in html: String, base: URL) -> [PPMediaSummary] {
        let pattern = #"(?s)<a\b[^>]*href=["']([^"']*/(?:pelicula|serie|anime)/[^"']+)["'][^>]*>(.*?)</div>\s*</a>"#
        var cards: [PPMediaSummary] = []
        var seen: Set<String> = []

        for m in allMatches(pattern, in: html) {
            let rawHref = decodeEntities(m[1])
            let body = m[2]
            guard let itemURL = resolveURL(rawHref, relativeTo: base) else { continue }

            var seasonNum: Int?
            var episodeNum: Int?
            if let frag = itemURL.fragment,
               let epMatch = allMatches(#"s(\d+)-e(\d+)"#, in: frag).first {
                seasonNum = Int(epMatch[1])
                episodeNum = Int(epMatch[2])
            }

            let cardID = itemURL.absoluteString
            guard seen.insert(cardID).inserted else { continue }

            let kind = detectKind(for: itemURL)
            let rawTitle = firstMatch(#"(?s)<div class="listing-content">\s*<p[^>]*>(.*?)</p>"#, in: body)
                ?? firstMatch(#"data-title="([^"]+)""#, in: m[0])
                ?? ""
            let cleanedTitle = cleanCardTitle(cleanText(rawTitle))
            guard !cleanedTitle.isEmpty else { continue }

            var displayTitle = cleanedTitle
            var year = ""
            if let yearMatch = allMatches(#"^(.*?)\s*\((\d{4})\)$"#, in: cleanedTitle).first {
                displayTitle = yearMatch[1].trimmingCharacters(in: .whitespacesAndNewlines)
                year = yearMatch[2]
            }

            let ratingRaw = cleanText(firstMatch(#"(?s)<div class="rating[^"]*">\s*<span>(.*?)</span>"#, in: body) ?? "")
            let rating = Self.sanitizeRating(ratingRaw)
            let posterURL = extractBestPosterURL(from: body, base: base)

            // Strip #sX-eY fragment for seriesURL when opening detail, while keeping season/episode metadata
            let cleanSeriesURL: URL = {
                guard var comps = URLComponents(url: itemURL, resolvingAgainstBaseURL: false) else { return itemURL }
                comps.fragment = nil
                return comps.url ?? itemURL
            }()

            cards.append(PPMediaSummary(
                id: cardID,
                title: displayTitle,
                year: year,
                rating: rating,
                kind: kind,
                url: cleanSeriesURL,
                posterURL: posterURL,
                seasonNumber: seasonNum,
                episodeNumber: episodeNum
            ))
        }
        return cards
    }

    private func extractBestPosterURL(from html: String, base: URL) -> URL? {
        func upgradeTMDB(_ raw: String) -> String {
            raw.replacingOccurrences(of: "/t/p/w154/", with: "/t/p/w500/")
               .replacingOccurrences(of: "/t/p/w300/", with: "/t/p/w500/")
        }

        if let srcset = firstMatch(#"data-srcset="([^"]+)""#, in: html) {
            let candidates = srcset.components(separatedBy: ",")
                .compactMap { $0.trimmingCharacters(in: .whitespacesAndNewlines).components(separatedBy: " ").first }
                .filter { !$0.isEmpty && !$0.hasPrefix("data:") }
            if let first = candidates.first {
                return resolveURL(upgradeTMDB(first), relativeTo: base)
            }
        }

        if let dataSrc = firstMatch(#"data-src="([^"]+)""#, in: html), !dataSrc.hasPrefix("data:") {
            return resolveURL(upgradeTMDB(dataSrc), relativeTo: base)
        }

        for m in allMatches(#"src="([^"]+)""#, in: html) {
            let candidate = m[1]
            if candidate.hasPrefix("data:") || candidate.contains("hover.png") { continue }
            return resolveURL(upgradeTMDB(candidate), relativeTo: base)
        }
        return nil
    }

    private func detectKind(for url: URL) -> PPMediaKind {
        let p = url.path.lowercased()
        if p.contains("/pelicula/") { return .movie }
        if p.contains("/anime/") { return .anime }
        return .series
    }

    private func cleanCardTitle(_ text: String) -> String {
        var s = text
        if s.uppercased().hasPrefix("VER ") {
            s = String(s.dropFirst(4))
        }
        if let range = s.range(of: " Online Gratis", options: [.caseInsensitive, .backwards]) {
            s = String(s[..<range.lowerBound])
        }
        return s.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func sanitizeRating(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              trimmed.uppercased() != "N/A",
              !trimmed.hasPrefix("/") else {
            return ""
        }
        return trimmed.range(of: #"^\d"#, options: .regularExpression) != nil ? trimmed : ""
    }

    private func classifyProvider(name: String, url: URL) -> PPVideoProvider {
        let lowerName = name.lowercased()
        let lowerHost = (url.host ?? "").lowercased()
        if lowerName.contains("voe") || lowerHost.contains("voe.") {
            return .voe
        }
        if lowerName.contains("vidhide") || lowerHost.contains("morencius") || lowerHost.contains("vidhide") || lowerHost.contains("dhtpre") {
            return .vidhide
        }
        if lowerName.contains("streamwish") || lowerHost.contains("hglink") || lowerHost.contains("hgcloud") || lowerHost.contains("streamwish") {
            return .streamwish
        }
        if lowerName.contains("filemoon") || lowerHost.contains("filemoon") || lowerHost.contains("byse") {
            return .filemoon
        }
        if lowerName.contains("mediafire") || lowerHost.contains("mediafire") {
            return .mediafire
        }
        return .other
    }

    private func priorityRank(_ provider: PPVideoProvider) -> Int {
        switch provider {
        case .vidhide: return 0
        case .filemoon: return 1
        case .mediafire: return 2
        case .streamwish: return 3
        case .voe: return 4
        case .other: return 99
        }
    }

    private func sortPlayableServers(_ servers: [PPVideoServer]) -> [PPVideoServer] {
        servers.sorted { lhs, rhs in
            if lhs.language != rhs.language {
                if lhs.language == "LAT" { return true }
                if rhs.language == "LAT" { return false }
            }
            return priorityRank(lhs.provider) < priorityRank(rhs.provider)
        }
    }

    // MARK: - Networking & Helpers

    private func fetchHTML(url: URL, referer: String? = nil) async throws -> String {
        let (html, _) = try await fetchHTMLWithResponse(url: url, referer: referer)
        return html
    }

    private func fetchHTMLWithResponse(url: URL, referer: String? = nil) async throws -> (String, URL) {
        var req = URLRequest(url: url)
        req.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        if let referer {
            req.setValue(referer, forHTTPHeaderField: "Referer")
        }
        let (data, resp) = try await session.data(for: req)
        if let http = resp as? HTTPURLResponse, !(200...399).contains(http.statusCode) {
            throw PPServiceError.networkError("Error HTTP \(http.statusCode) al conectar con \(url.host ?? "pelisplushd").")
        }
        let html = String(data: data, encoding: .utf8) ?? String(decoding: data, as: UTF8.self)
        return (html, resp.url ?? url)
    }

    private func extractDelimitedJSON(after marker: String, open: Character, close: Character, in text: String) -> String? {
        guard let markerRange = text.range(of: marker),
              let startIdx = text[markerRange.upperBound...].firstIndex(of: open) else { return nil }

        var depth = 0
        var inString = false
        var escaped = false
        var idx = startIdx

        while idx < text.endIndex {
            let ch = text[idx]
            if escaped {
                escaped = false
            } else if ch == "\\" && inString {
                escaped = true
            } else if ch == "\"" {
                inString.toggle()
            } else if !inString {
                if ch == open {
                    depth += 1
                } else if ch == close {
                    depth -= 1
                    if depth == 0 {
                        return String(text[startIdx...idx])
                    }
                }
            }
            idx = text.index(after: idx)
        }
        return nil
    }

    private func decodeBase64Flexible(_ raw: String) -> Data? {
        let cleaned = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let rem = cleaned.count % 4
        let padded = rem == 0 ? cleaned : cleaned + String(repeating: "=", count: 4 - rem)
        return Data(base64Encoded: padded)
    }

    private func resolveURL(_ raw: String, relativeTo base: URL) -> URL? {
        let cleaned = decodeEntities(raw).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else { return nil }
        if cleaned.hasPrefix("//") { return URL(string: "https:\(cleaned)") }
        if cleaned.hasPrefix("http://") || cleaned.hasPrefix("https://") { return URL(string: cleaned) }
        return URL(string: cleaned, relativeTo: base)?.absoluteURL
    }

    private func firstMatch(_ pattern: String, in text: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: []) else { return nil }
        let range = NSRange(text.startIndex..., in: text)
        guard let m = regex.firstMatch(in: text, options: [], range: range),
              m.numberOfRanges > 1,
              let r = Range(m.range(at: 1), in: text) else {
            return nil
        }
        return String(text[r])
    }

    private func allMatches(_ pattern: String, in text: String) -> [[String]] {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: []) else { return [] }
        let range = NSRange(text.startIndex..., in: text)
        return regex.matches(in: text, options: [], range: range).map { m in
            (0..<m.numberOfRanges).compactMap { idx in
                Range(m.range(at: idx), in: text).map { String(text[$0]) }
            }
        }
    }

    private func cleanText(_ html: String) -> String {
        html.replacingOccurrences(of: #"<[^>]+>"#, with: " ", options: .regularExpression)
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&#039;", with: "'")
            .replacingOccurrences(of: "&apos;", with: "'")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&nbsp;", with: " ")
    }

    private func decodeEntities(_ text: String) -> String {
        text.replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&#039;", with: "'")
            .replacingOccurrences(of: "&apos;", with: "'")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&nbsp;", with: " ")
            .replacingOccurrences(of: "\\/", with: "/")
    }
}
