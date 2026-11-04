import SwiftUI

/// Visste du? Fakta ur dagens tidtabell, som på sidan (web/index.html, byggFakta).
/// Fet stil skrivs med ** som i Markdown.
enum Fakta {
    static func lista(_ dag: Dag, ute: Int) -> [String] {
        let turer = dag.turer
        guard !turer.isEmpty else { return [] }
        let tal = { (n: Int) in n.formatted(.number.locale(Locale(identifier: "sv_SE"))) }
        let namn = { (t: Tur) in dag.namn[t.stopp[0]] }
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
        if ute > 0 {
            ut.append("Just nu är **\(ute) \(ute == 1 ? dag.ord.ental : dag.ord.flera)** ute.")
        }
        return ut
    }
}

/// Raden längst ner med ett nytt "Visste du?" var femtonde sekund, eller när man trycker.
struct FaktaRad: View {
    @Environment(AppModell.self) private var app
    @State private var nr = Int.random(in: 0..<100)

    var body: some View {
        let tema = app.tema
        if let dag = app.dag {
            let lista = Fakta.lista(dag, ute: app.antalUte)
            if !lista.isEmpty {
                Button { withAnimation(.snappy) { nr += 1 } } label: {
                    (Text("Visste du? ").bold().foregroundColor(tema.signal)
                        + Text(.init(lista[nr % lista.count])).foregroundColor(tema.text))
                        .font(.subheadline)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 9)
                        .background(tema.panel, in: RoundedRectangle(cornerRadius: 12))
                        .contentTransition(.opacity)
                }
                .buttonStyle(.plain)
                .frame(maxWidth: 720)
                .accessibilityHint("Visar nästa")
                .task(id: nr) {
                    try? await Task.sleep(for: .seconds(15))
                    withAnimation(.snappy) { nr += 1 }
                }
            }
        }
    }
}
