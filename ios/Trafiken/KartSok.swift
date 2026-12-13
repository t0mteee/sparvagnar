import Foundation

struct KartTraff: Identifiable {
    let omrade: OmradeVal
    let namn: String
    let linje: Bool
    var id: String { "\(omrade.nyckel):\(linje):\(namn)" }
    var rubrik: String { linje ? "Linje \(namn)" : namn }
}

/// Endast namn och linjer, så att sökningen fungerar utan att ladda 13 tidtabeller.
/// Den aktiva kartans innehåll kommer alltid från den laddade tidtabellen.
enum KartSok {
    private struct Katalog: Decodable {
        let stopp: [String]
        let linjer: [String]
    }

    private static let katalog: [String: Katalog] = {
        guard let fil = Bundle.main.url(forResource: "Sokindex", withExtension: "json"),
              let data = try? Data(contentsOf: fil),
              let index = try? JSONDecoder().decode([String: Katalog].self, from: data) else { return [:] }
        return index
    }()

    private static func normalisera(_ s: String) -> String {
        s.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "sv_SE"))
    }

    private static let namnIndex = katalog.mapValues { $0.stopp.map { ($0, normalisera($0)) } }

    static func sok(_ text: String, dag: Dag) -> [KartTraff] {
        let q = normalisera(text.trimmingCharacters(in: .whitespacesAndNewlines))
        guard !q.isEmpty else { return [] }
        let linje = q.hasPrefix("linje ") ? String(q.dropFirst(6)) : q
        let alias = ["centralstationen", "goteborg centralstation", "gbg c", "gbg central", "goteborg c"].contains(q)
        var resultat: [(rang: Int, traff: KartTraff)] = []
        for omr in dag.omraden {
            let lokal = omr.nyckel == dag.omrade
            let linjer = lokal ? dag.linjer.map(\.namn) : katalog[omr.nyckel]?.linjer ?? []
            for n in linjer where normalisera(n) == linje {
                resultat.append((lokal ? 0 : 1, KartTraff(omrade: omr, namn: n, linje: true)))
            }
            guard lokal || q.count >= 2 else { continue }
            let stopp: [(String, String)]
            if lokal {
                stopp = Set(dag.stationer.map(\.namn)).filter { !$0.contains("Vändslinga") }.map { ($0, normalisera($0)) }
            } else {
                stopp = namnIndex[omr.nyckel] ?? []
            }
            for (n, nyckel) in stopp {
                let exakt = nyckel == q || (alias && (n == "Göteborg Central" || (omr.nyckel == "goteborg" && n == "Drottningtorget")))
                guard exakt || nyckel.contains(q) else { continue }
                let rang = exakt ? 2 : nyckel.hasPrefix(q) ? 4 : 6
                resultat.append((rang + (lokal ? 0 : 1), KartTraff(omrade: omr, namn: n, linje: false)))
            }
        }
        return resultat.sorted { a, b in
            if a.rang != b.rang { return a.rang < b.rang }
            if a.traff.namn == b.traff.namn { return a.traff.omrade.namn < b.traff.omrade.namn }
            return a.traff.namn.localizedStandardCompare(b.traff.namn) == .orderedAscending
        }.prefix(24).map(\.traff)
    }
}
