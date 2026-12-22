import SwiftUI

/// En trafikstörning som gäller nu, från /api/storningar (server/storning.py).
struct Storning: Decodable, Identifiable, Equatable {
    let id: String
    let allvar: String
    let rubrik: String
    let text: String
    let till: Double?
    let linjer: [String]
    let hpl: [String]
    /// Hållplatserna som märks ut på kartan; tom när störningen gäller en hel linje.
    let karta: [String]

    var stor: Bool { allvar == "stor" }
}

struct StorningSvar: Decodable {
    let id: String
    let lista: [Storning]
}

/// Det listan med störningar öppnas vid: en viss störning, eller början.
struct StorningsVal: Identifiable, Equatable {
    var id = ""
}

extension AppModell {
    /// Störningarna som gäller det man ser. Listan gäller just nu, så den syns bara
    /// när klockan gör det, och linjer man har gömt räknas inte.
    var aktuellaStorningar: [Storning] {
        guard foljer, let dag else { return [] }
        return storningar.filter { s in
            s.linjer.isEmpty ? s.hpl.contains { !filter.gomd(hallplats: $0, i: dag) }
                : s.linjer.contains { filter.syns($0, i: dag) }
        }
    }

    /// Störningarna på en hållplats. En störning utan hållplatser gäller hela linjen.
    func storningar(vid namn: String) -> [Storning] {
        let linjer = dag?.hplLinjer[namn] ?? []
        return aktuellaStorningar.filter { s in
            s.hpl.contains(namn) || (s.hpl.isEmpty && s.linjer.contains(where: linjer.contains))
        }
    }

    /// Störningarna för en vagn, vid de hållplatser den har kvar.
    func storningar(for vi: VagnInfo, t: Double) -> [Storning] {
        guard let dag, let linje = vi.linje?.namn else { return [] }
        let kvar: Set<String>? = vi.tur.map { tur in
            let i = tur.ank.firstIndex { $0 + vi.f >= t } ?? 0
            return Set(tur.stopp[i...].map { dag.namn[$0] })
        }
        return aktuellaStorningar.filter { s in
            s.linjer.contains(linje) && (s.hpl.isEmpty || (kvar.map { k in s.hpl.contains(where: k.contains) } ?? true))
        }
    }

    /// Linjerna med en stor störning, som får en prick i linjeraden.
    var stordaLinjer: Set<String> { Set(aktuellaStorningar.filter(\.stor).flatMap(\.linjer)) }

    /// Trianglarna på kartan.
    var storningsmarken: [(station: Station, stor: Bool)] {
        guard let dag else { return [] }
        var vid: [String: Bool] = [:]
        for s in aktuellaStorningar { for n in s.karta { vid[n] = (vid[n] ?? false) || s.stor } }
        guard !vid.isEmpty else { return [] }
        return dag.stationer.compactMap { st in
            guard let stor = vid[st.namn], !filter.gomd(hallplats: st.namn, i: dag) else { return nil }
            return (st, stor)
        }
    }

    /// Triangelns mitt på skärmen, snett ovanför hållplatsen, och hur stor den är.
    func marke(_ p: CGPoint, vy: Vy) -> (mitt: CGPoint, h: Double) {
        let av = 5 + (dag?.linjebredd ?? 4.4) * vy.k * 0.7
        return (CGPoint(x: (p.x - vy.x) * vy.k + av, y: (p.y - vy.y) * vy.k - av), max(7, min(12, 5.5 * vy.k + 3)))
    }

    /// Den del av kartan störningen gäller: dess hållplatser, annars hela linjen.
    func ruta(for s: Storning) -> CGRect? {
        guard let dag else { return nil }
        let hpl = dag.stationer.filter { s.karta.contains($0.namn) }.map { CGRect(x: $0.p.x - 40, y: $0.p.y - 40, width: 80, height: 80) }
        let rutor = hpl.isEmpty ? s.linjer.compactMap { dag.linjeRuta[$0] } : hpl
        guard let forsta = rutor.first else { return nil }
        return rutor.dropFirst().reduce(forsta) { $0.union($1) }
    }

    func visaPaKartan(_ s: Storning) {
        guard let r = ruta(for: s) else { return }
        visadStorning = nil
        valt = nil
        markerad = s.karta.isEmpty && s.linjer.count == 1 ? s.linjer.first : nil
        haptik += 1
        flygTill(r, maxK: 2.5)
    }

    /// "Till klockan 18:00", "Till 24 december" eller "Tills vidare".
    static func slutText(_ till: Double?, nu: Date = Date()) -> String {
        guard let till else { return "Tills vidare" }
        let d = Date(timeIntervalSince1970: till)
        var kal = Calendar(identifier: .gregorian)
        kal.timeZone = TimeZone(identifier: "Europe/Stockholm") ?? .current
        let f = DateFormatter()
        f.locale = Locale(identifier: "sv_SE")
        f.timeZone = kal.timeZone
        let idag = kal.isDate(d, inSameDayAs: nu)
        f.dateFormat = idag ? "HH:mm" : "d MMMM"
        return (idag ? "Till klockan " : "Till ") + f.string(from: d)
    }
}

// MARK: - Vyer

/// Knappen med antalet i panelen uppe till vänster.
struct StorningsKnapp: View {
    @Environment(AppModell.self) private var app

    var body: some View {
        let lista = app.aktuellaStorningar, stor = lista.contains(where: \.stor), tema = app.tema
        if !lista.isEmpty {
            Button { app.visadStorning = StorningsVal() } label: {
                Label(lista.count == 1 ? "1 störning" : "\(lista.count) störningar", systemImage: "exclamationmark.triangle.fill")
                    .font(.footnote.weight(.semibold))
                    .padding(.horizontal, 10)
                    .frame(minHeight: 32)
                    .foregroundStyle(stor ? tema.bg : tema.text)
                    .background(stor ? tema.signal : tema.knapp, in: Capsule())
                    .overlay(Capsule().strokeBorder(stor ? .clear : tema.rule))
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.vertical, -4)
            .accessibilityHint("Visar vad som är annorlunda i trafiken")
        }
    }
}

/// Raderna på hållplatsens tavla och vagnens kort: högst två, resten finns i listan.
struct Varningar: View {
    @Environment(AppModell.self) private var app
    let lista: [Storning]

    var body: some View {
        if !lista.isEmpty {
            VStack(spacing: 6) {
                ForEach(lista.count > 2 ? Array(lista.prefix(1)) : lista) { s in rad(s, s.rubrik) }
                if lista.count > 2 { rad(lista[1], "\(lista.count - 1) störningar till") }
            }
        }
    }

    private func rad(_ s: Storning, _ text: String) -> some View {
        let tema = app.tema
        return Button { app.visadStorning = StorningsVal(id: s.id) } label: {
            HStack(spacing: 8) {
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(tema.signal)
                Text(text).font(.footnote.weight(.semibold)).foregroundStyle(tema.text)
                    .multilineTextAlignment(.leading).lineLimit(2)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.caption2.weight(.bold)).foregroundStyle(tema.muted)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .frame(minHeight: 36)
            .background(tema.knapp, in: RoundedRectangle(cornerRadius: 9))
            .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(tema.rule))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Störning: \(text)")
    }
}

/// Alla störningar som gäller nu, med Västtrafiks egen text.
struct StorningsLista: View {
    @Environment(AppModell.self) private var app
    @Environment(\.dismiss) private var stang
    let val: StorningsVal

    var body: some View {
        let tema = app.tema, lista = app.aktuellaStorningar
        NavigationStack {
            ScrollViewReader { proxy in
                List(lista) { s in
                    VStack(alignment: .leading, spacing: 7) {
                        if !s.linjer.isEmpty, let dag = app.dag { brickor(s, dag) }
                        Label {
                            Text(s.rubrik).font(.headline)
                        } icon: {
                            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(s.stor ? tema.signal : tema.muted)
                        }
                        if !s.text.isEmpty { Text(s.text).font(.subheadline) }
                        Text(AppModell.slutText(s.till)).font(.caption).foregroundStyle(.secondary)
                        if app.ruta(for: s) != nil {
                            Button("Visa på kartan") { app.visaPaKartan(s) }
                                .font(.subheadline.weight(.semibold))
                                .buttonStyle(.bordered)
                        }
                    }
                    .padding(.vertical, 4)
                    .id(s.id)
                }
                .onAppear { if !val.id.isEmpty { proxy.scrollTo(val.id, anchor: .top) } }
            }
            .overlay { if lista.isEmpty { ContentUnavailableView("Inga störningar just nu", systemImage: "checkmark.circle") } }
            .tint(tema.signal)
            .navigationTitle("Störningar just nu")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Klar") { stang() } } }
        }
        .presentationDetents([.medium, .large])
        .preferredColorScheme(app.temaVal.colorScheme)
    }

    private func brickor(_ s: Storning, _ dag: Dag) -> some View {
        let linjer = s.linjer.compactMap { n in dag.linje(n) ?? dag.vilande.first { $0.namn == n } }
        return LazyVGrid(columns: [GridItem(.adaptive(minimum: 38), spacing: 4, alignment: .leading)], alignment: .leading, spacing: 4) {
            ForEach(linjer, id: \.namn) { Bricka(linje: $0, storlek: 14) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Linje \(linjer.map(\.namn).joined(separator: ", "))")
    }
}
