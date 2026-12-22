import SwiftUI

/// Visste du? Fakta ur dagens tidtabell, som på sidan (web/index.html, byggFakta).
/// Fet stil skrivs med ** som i Markdown, men tolkas säkert utan att brytas av
/// specialtecken i hållplatsnamn.
enum Fakta {
    static func statiska(_ dag: Dag) -> [String] {
        let turer = dag.turer
        guard !turer.isEmpty else { return [] }
        let tal = { (n: Int) in n.formatted(.number.locale(Locale(identifier: "sv_SE"))) }
        let namn = { (t: Tur) in t.stopp.first.map { dag.namn[$0] } ?? "" }
        var ut: [String] = []
        ut.append("Idag gör alla \(dag.ord.flera) **\(tal(turer.count)) turer** här.")
        if let (hpl, lista) = dag.avgangar.max(by: { $0.value.count < $1.value.count }) {
            ut.append("Flest avgångar idag har **\(hpl)**: \(tal(lista.count)) stycken.")
        }
        if let lang = turer.max(by: { $0.slut - $0.start < $1.slut - $1.start }) {
            ut.append("Längsta turen idag är linje **\(dag.linjer[lang.linje].namn)** från \(namn(lang)) till \(dag.namn[lang.mot]). "
                + "Den tar **\(Int(((lang.slut - lang.start) / 60).rounded())) minuter**.")
        }
        if let forsta = turer.filter({ $0.start >= 3 * 3600 }).min(by: { $0.start < $1.start }) {
            ut.append("Första turen idag går **\(Tid.klocka(forsta.start))** från \(namn(forsta)).")
        }
        if let sista = turer.filter({ $0.start < 86400 }).max(by: { $0.start < $1.start }) {
            ut.append("Sista turen ikväll går **\(Tid.klocka(sista.start))** från \(namn(sista)).")
        }
        var perLinje: [Int: Int] = [:]
        for t in turer { perLinje[t.linje, default: 0] += 1 }
        if let (topp, n) = perLinje.max(by: { $0.value < $1.value }) {
            ut.append("Linje **\(dag.linjer[topp].namn)** kör flest turer idag: \(tal(n)) stycken.")
        }
        ut.append("Kartan har **\(Set(dag.stationer.map(\.namn)).count) hållplatser**. Kan du hitta din?")
        if let forsta = dag.tysta.first {
            let n = dag.tysta.count
            ut.append("Idag stannar inga \(dag.ord.flera) vid **\(n) \(n == 1 ? "hållplats" : "hållplatser")**, "
                + "till exempel **\(forsta)**. De är gråa på kartan.")
        }
        return ut
    }

    static func text(_ rad: String, farg: Color) -> Text {
        let delar = rad.components(separatedBy: "**")
        return delar.enumerated().reduce(Text("")) { acc, item in
            let bit = Text(item.element).foregroundColor(farg)
            return acc + (item.offset.isMultiple(of: 2) ? bit : bit.bold())
        }
    }
}

/// Raden längst ner med ett nytt "Visste du?" var femtonde sekund, eller när man trycker.
struct FaktaRad: View {
    @Environment(AppModell.self) private var app
    @State private var nr = Int.random(in: 0..<100)
    @State private var lista: [String] = []

    var body: some View {
        let tema = app.tema
        if let dag = app.dag {
            let alla = app.antalUte > 0
                ? lista + ["Just nu är **\(app.antalUte) \(app.antalUte == 1 ? dag.ord.ental : dag.ord.flera)** ute."]
                : lista
            Group {
                if !alla.isEmpty {
                    HStack(alignment: .center, spacing: 8) {
                        Button { withAnimation(.snappy) { nr += 1 } } label: {
                            (Text("Visste du? ").bold().foregroundColor(tema.signal)
                                + Fakta.text(alla[nr % alla.count], farg: tema.text))
                                .font(.subheadline)
                                .multilineTextAlignment(.leading)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .contentTransition(.opacity)
                        }
                        .buttonStyle(.plain)
                        .accessibilityHint("Visar nästa")
                        Button { withAnimation(.snappy) { app.visaFakta = false } } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(tema.muted)
                                .frame(width: 24, height: 24)
                                .background(tema.knapp, in: Circle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Dölj Visste du?")
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14))
                    .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(tema.rule.opacity(0.6)))
                    .shadow(color: .black.opacity(0.08), radius: 6, y: 2)
                    .frame(maxWidth: 720)
                    .task(id: nr) {
                        // Ett tryck byter nr och avbryter väntan; då har raden redan bytts.
                        do { try await Task.sleep(for: .seconds(15)) } catch { return }
                        withAnimation(.snappy) { nr += 1 }
                    }
                }
            }
            .onAppear { lista = Fakta.statiska(dag) }
            .onChange(of: dag.omrade + dag.datum) { lista = Fakta.statiska(dag) }
        }
    }
}
