import Foundation

/// Servern som har tidtabellen och Västtrafiks positioner (server/server.py).
/// Adressen kommer från Info.plist, som får den från Konfig/Lokal.xcconfig, så
/// att den inte står i git.
enum Server {
    static let bas: URL = {
        let info = Bundle.main.infoDictionary ?? [:]
        let schema = (info["ServerSchema"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? "https"
        let vard = (info["ServerAdress"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? "localhost:8125"
        return URL(string: "\(schema)://\(vard)/")!
    }()

    private static let session: URLSession = {
        let c = URLSessionConfiguration.default
        c.requestCachePolicy = .reloadIgnoringLocalCacheData
        c.timeoutIntervalForRequest = 30
        return URLSession(configuration: c)
    }()

    private static let cacheMapp: URL? = {
        guard let dir = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?
            .appendingPathComponent("Vagnkollen", isDirectory: true) else { return nil }
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }()

    private static func cacheFiler(_ vag: String, omrade: String) -> (data: URL, etag: URL)? {
        guard let mapp = cacheMapp else { return nil }
        let nyckel = "\(vag)_\(omrade)".replacingOccurrences(of: "/", with: "_")
        return (mapp.appendingPathComponent("\(nyckel).json"), mapp.appendingPathComponent("\(nyckel).etag"))
    }

    static func lasCache<T: Decodable>(_ typ: T.Type, _ vag: String, omrade: String) -> T? {
        guard let filer = cacheFiler(vag, omrade: omrade), let data = try? Data(contentsOf: filer.data) else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }

    static func hamta<T: Decodable>(_ typ: T.Type, _ vag: String, omrade: String) async throws -> T {
        var u = URLComponents(url: bas.appendingPathComponent(vag), resolvingAgainstBaseURL: false)!
        u.queryItems = [URLQueryItem(name: "omrade", value: omrade)]
        let (data, svar) = try await session.data(from: u.url!)
        let kod = (svar as? HTTPURLResponse)?.statusCode ?? 0
        guard kod == 200 else { throw ServerFel.status(kod) }
        return try JSONDecoder().decode(T.self, from: data)
    }

    /// Hämtar med ETag/If-None-Match och sparar svaret på disk, så att nästa
    /// start går på nolltid och sparar både batteri och bandbredd.
    static func hamtaCachat<T: Decodable>(_ typ: T.Type, _ vag: String, omrade: String,
                                          fragaOmNyare: Bool = true) async throws -> (varde: T, oforandrad: Bool) {
        var u = URLComponents(url: bas.appendingPathComponent(vag), resolvingAgainstBaseURL: false)!
        u.queryItems = [URLQueryItem(name: "omrade", value: omrade)]
        var req = URLRequest(url: u.url!)
        let filer = cacheFiler(vag, omrade: omrade)
        if fragaOmNyare, let filer, FileManager.default.fileExists(atPath: filer.data.path),
           let etag = try? String(contentsOf: filer.etag, encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines),
           !etag.isEmpty {
            req.setValue(etag, forHTTPHeaderField: "If-None-Match")
        }
        let (data, svar) = try await session.data(for: req)
        let http = svar as? HTTPURLResponse
        let kod = http?.statusCode ?? 0
        if kod == 304, fragaOmNyare {
            if let cached = lasCache(typ, vag, omrade: omrade) { return (cached, true) }
            // Den sparade filen går inte att läsa: hämta hela igen.
            return try await hamtaCachat(typ, vag, omrade: omrade, fragaOmNyare: false)
        }
        guard kod == 200 else { throw ServerFel.status(kod) }
        let decoded = try JSONDecoder().decode(T.self, from: data)
        if let filer {
            try? data.write(to: filer.data, options: .atomic)
            if let etag = http?.value(forHTTPHeaderField: "ETag") {
                try? etag.write(to: filer.etag, atomically: true, encoding: .utf8)
            } else {
                try? FileManager.default.removeItem(at: filer.etag)
            }
        }
        return (decoded, false)
    }

    /// Lättviktig sökning efter områden via hållplatsnamn eller koordinater.
    static func hitta(_ fraga: [String: String]) async -> [OmradeVal] {
        var u = URLComponents(url: bas.appendingPathComponent("api/hitta"), resolvingAgainstBaseURL: false)!
        u.queryItems = fraga.sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) }
        guard let url = u.url, let (data, svar) = try? await session.data(from: url),
              (svar as? HTTPURLResponse)?.statusCode == 200,
              let h = try? JSONDecoder().decode(HittaSvar.self, from: data) else { return [] }
        return h.omraden.compactMap { $0.count == 2 ? OmradeVal(nyckel: $0[0], namn: $0[1]) : nil }
    }

    /// Vänliga felmeddelanden på svenska i stället för tekniska felkoder.
    static func feltext(_ error: Error) -> String {
        if let sf = error as? ServerFel, let t = sf.errorDescription { return t }
        if let url = error as? URLError {
            switch url.code {
            case .notConnectedToInternet, .networkConnectionLost, .dataNotAllowed:
                return "Ingen internetanslutning."
            case .timedOut:
                return "Det tog för lång tid att få svar."
            case .cannotConnectToHost, .cannotFindHost, .dnsLookupFailed:
                return "Får ingen kontakt just nu."
            default:
                return "Kunde inte hämta data just nu."
            }
        }
        return "Kunde inte hämta data just nu."
    }
}

enum ServerFel: LocalizedError {
    case status(Int)

    var errorDescription: String? {
        switch self {
        case .status(503): return "Dagens tidtabell görs i ordning."
        case .status(429): return "För många förfrågningar just nu."
        case .status: return "Det gick inte just nu."
        }
    }
}
