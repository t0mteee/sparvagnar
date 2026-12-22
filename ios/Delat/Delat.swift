import Foundation
import SwiftUI

// Det som appen och widgeten har gemensamt. Filen byggs in i båda.

/// Servern som har tidtabellen och Västtrafiks positioner (server/server.py).
/// Adressen kommer från Info.plist, som får den från Konfig/Lokal.xcconfig, så
/// att den inte står i git.
enum Adress {
    static let server: URL = {
        let info = Bundle.main.infoDictionary ?? [:]
        let schema = (info["ServerSchema"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? "https"
        let vard = (info["ServerAdress"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? "localhost:8125"
        return URL(string: "\(schema)://\(vard)/")!
    }()
}

/// En favorithållplats, med det widgeten behöver veta: vilken karta den finns
/// på, och vilka slags fordon och linjer man har gömt där.
struct Favorit: Codable, Hashable, Identifiable {
    let omrade: String
    var omradesnamn: String
    let hallplats: String
    var doldaTyper: [String] = []
    var doldaLinjer: [String] = []

    var id: String { "\(omrade)|\(hallplats)" }

    init(omrade: String, omradesnamn: String, hallplats: String, doldaTyper: [String] = [], doldaLinjer: [String] = []) {
        self.omrade = omrade
        self.omradesnamn = omradesnamn
        self.hallplats = hallplats
        self.doldaTyper = doldaTyper
        self.doldaLinjer = doldaLinjer
    }

    /// En hållplats som widgeten är inställd på men som inte är favorit längre.
    init?(id: String) {
        let delar = id.split(separator: "|", maxSplits: 1).map(String.init)
        guard delar.count == 2 else { return nil }
        self.init(omrade: delar[0], omradesnamn: "", hallplats: delar[1])
    }

    /// Länken när man trycker på widgeten: appen öppnar hållplatsens tavla.
    var lank: URL {
        var u = URLComponents()
        u.scheme = "vagnkollen"
        u.host = "hallplats"
        u.queryItems = [URLQueryItem(name: "omrade", value: omrade), URLQueryItem(name: "namn", value: hallplats)]
        return u.url!
    }

    init?(lank: URL) {
        guard lank.scheme == "vagnkollen", lank.host == "hallplats",
              let q = URLComponents(url: lank, resolvingAgainstBaseURL: false)?.queryItems,
              let omrade = q.first(where: { $0.name == "omrade" })?.value, !omrade.isEmpty,
              let namn = q.first(where: { $0.name == "namn" })?.value, !namn.isEmpty else { return nil }
        self.init(omrade: omrade, omradesnamn: "", hallplats: namn)
    }

    func visar(_ a: WidgetAvgang) -> Bool { !doldaTyper.contains(a.typ) && !doldaLinjer.contains(a.linje) }

    /// Alla områdens favoriter ur appens inställningar. De som fanns förut
    /// behåller sin ordning, och nya kommer först, så att en widget utan egen
    /// inställning inte byter hållplats bara för att man tittar på en annan karta.
    static func alla(ur sparat: [String: Any], forut: [Favorit], namn: (String) -> String?) -> [Favorit] {
        var nu: [Favorit] = []
        for (nyckel, varde) in sparat.sorted(by: { $0.key < $1.key }) where nyckel.hasPrefix("favoriter-") {
            guard let lista = varde as? [String] else { continue }
            let omrade = String(nyckel.dropFirst("favoriter-".count))
            let filter = sparat["filter-\(omrade)"] as? [String: Any] ?? [:]
            for h in lista {
                let gammalt = forut.first { $0.omrade == omrade }?.omradesnamn
                nu.append(Favorit(omrade: omrade, omradesnamn: namn(omrade) ?? gammalt ?? "", hallplats: h,
                                  doldaTyper: (filter["typer"] as? [String] ?? []).sorted(),
                                  doldaLinjer: (filter["linjer"] as? [String] ?? []).sorted()))
            }
        }
        let ordning = Dictionary(forut.enumerated().map { ($1.id, $0) }, uniquingKeysWith: { a, _ in a })
        return nu.filter { ordning[$0.id] == nil }
            + nu.filter { ordning[$0.id] != nil }.sorted { ordning[$0.id]! < ordning[$1.id]! }
    }
}

/// Det appen lämnar till widgeten, i appgruppens gemensamma inställningar.
enum Delat {
    static let lager: UserDefaults? = (Bundle.main.infoDictionary?["AppGrupp"] as? String).flatMap { UserDefaults(suiteName: $0) }

    static var favoriter: [Favorit] {
        get { lager?.data(forKey: "favoriter").flatMap { try? JSONDecoder().decode([Favorit].self, from: $0) } ?? [] }
        set { lager?.set(try? JSONEncoder().encode(newValue), forKey: "favoriter") }
    }
}

// MARK: - Avgångarna i widgeten

/// En avgång från /api/avgangar (server/avgangar.py). tid är sekunder sedan 1970.
struct WidgetAvgang: Codable, Hashable {
    let linje: String
    let farg: String
    let text: String
    let typ: String
    let mot: String
    let tid: Double
    let live: Bool
}

struct Avgangssvar: Codable {
    let tid: Double
    let live: Bool
    let avgangar: [WidgetAvgang]

    static func hamta(_ f: Favorit) async throws -> Avgangssvar {
        var u = URLComponents(url: Adress.server.appendingPathComponent("api/avgangar"), resolvingAgainstBaseURL: false)!
        u.queryItems = [URLQueryItem(name: "omrade", value: f.omrade), URLQueryItem(name: "hallplats", value: f.hallplats)]
        // Ett plus är ett mellanslag i en adress, så det måste skrivas om.
        u.percentEncodedQuery = u.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        let (data, svar) = try await URLSession.shared.data(for: URLRequest(url: u.url!, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20))
        guard (svar as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        return try JSONDecoder().decode(Avgangssvar.self, from: data)
    }
}

/// När widgeten ritas om och hämtar nytt. iOS låter en widget hämta ungefär ett
/// halvhundra gånger per dygn, så däremellan räknar den ned på egen hand.
enum Widgetplan {
    /// Avgångarna som är kvar vid en viss tidpunkt.
    static func kvar(_ lista: [WidgetAvgang], vid d: Date) -> [WidgetAvgang] {
        lista.filter { $0.tid >= d.timeIntervalSince1970 - 20 }
    }

    /// En gång i minuten den första timmen, sedan när varje avgång har gått.
    static func tidpunkter(_ lista: [WidgetAvgang], fran nu: Date) -> [Date] {
        let minuter = lista.isEmpty ? [nu] : (0..<60).map { nu.addingTimeInterval(Double($0) * 60) }
        let senare = lista.map { Date(timeIntervalSince1970: $0.tid + 21) }.filter { $0 > minuter.last! }
        return minuter + Array(Set(senare)).sorted().prefix(20)
    }

    /// Ofta när något går snart, sällan när det är långt till nästa avgång.
    static func nastaHamtning(_ lista: [WidgetAvgang], nu: Date) -> Date {
        guard let forsta = kvar(lista, vid: nu).first else { return nu.addingTimeInterval(3600) }
        let vantan = forsta.tid - nu.timeIntervalSince1970
        return nu.addingTimeInterval(min(4 * 3600, max(25 * 60, vantan - 45 * 60)))
    }

    /// "nu", "4 min" eller "09:42", som på avgångstavlan i appen.
    static func text(_ a: WidgetAvgang, vid d: Date) -> String {
        let om = a.tid - d.timeIntervalSince1970
        if om > 1200 { return klocka(Date(timeIntervalSince1970: a.tid)) }
        let m = Int((om / 60).rounded())
        return m <= 0 ? "nu" : "\(m) min"
    }

    static func klocka(_ d: Date) -> String {
        var k = Calendar(identifier: .gregorian)
        k.timeZone = TimeZone(identifier: "Europe/Stockholm") ?? .current
        let c = k.dateComponents([.hour, .minute], from: d)
        return String(format: "%02d:%02d", c.hour ?? 0, c.minute ?? 0)
    }
}

// MARK: - Färger

extension Color {
    init(hex: String) {
        let v = UInt32(hex.trimmingCharacters(in: CharacterSet(charactersIn: "#")), radix: 16) ?? 0x8a97a6
        self.init(red: Double(v >> 16 & 0xff) / 255, green: Double(v >> 8 & 0xff) / 255, blue: Double(v & 0xff) / 255)
    }

    static func ljushet(hex: String) -> Double {
        let v = UInt32(hex.trimmingCharacters(in: CharacterSet(charactersIn: "#")), radix: 16) ?? 0x8a97a6
        return (0.299 * Double(v >> 16 & 0xff) + 0.587 * Double(v >> 8 & 0xff) + 0.114 * Double(v & 0xff)) / 255
    }
}
