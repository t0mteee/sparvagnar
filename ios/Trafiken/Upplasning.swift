import Accessibility
import SwiftUI

/// Kartan för den som inte ser den: vagnarna och hållplatserna på skärmen med
/// ord och plats, så att VoiceOver och andra hjälpmedel kan läsa upp dem och
/// öppna deras kort.
struct Kartrost: Equatable {
    struct Punkt: Identifiable, Equatable {
        let valt: Valt
        let text: String
        let p: CGPoint
        var id: String { valt.id }
    }

    /// "Karta över Göteborgs spårvagnar"
    var namn = "Karta"
    /// "12 spårvagnar och 8 hållplatser syns"
    var sammanfattning = ""
    var punkter: [Punkt] = []
}

extension Linje {
    /// Linjer med nummer eller bokstav, som 5 och X. Tåg och båtar har ofta ett namn.
    var numrerad: Bool { Linje.numrerad(namn) }
    static func numrerad(_ namn: String) -> Bool { namn.count < 3 || namn.contains(where: \.isNumber) }

    /// "Linje 5", eller bara namnet.
    var upplast: String { numrerad ? "Linje \(namn)" : namn }
}

extension Avgang {
    /// "Linje 5 mot Torp, om 4 min, 3 min sen"
    func upplast(_ t: Double) -> String {
        var delar = ["\(linje.upplast) mot \(mot)", Tid.upplast(tid, fran: t)]
        if sen > 120 { delar.append("\(Int((sen / 60).rounded())) min sen") }
        if !live { delar.append("enligt tidtabellen") }
        return delar.joined(separator: ", ")
    }
}

extension Tid {
    /// "nu", "om 3 min", "klockan 14:32"
    static func upplast(_ s: Double, fran t: Double) -> String {
        if s - t > 1200 { return "klockan \(klocka(s))" }
        let om = om(s, fran: t)
        return om == "nu" ? om : "om \(om)"
    }
}

extension ResForslag {
    /// "14:32 till 14:58, 26 min. Linje 5, gå 3 min, linje 16. 1 byte."
    var upplast: String {
        if installd { return "Inställd. \(ResTid.klocka(avgangPlan ?? avgang)) till \(ResTid.klocka(ankomstPlan ?? ankomst))." }
        let vag = delar.map { d in d.gang ? "gå \(d.minuter ?? 0) min" : d.bricka.numrerad ? "linje \(d.bricka.namn)" : d.bricka.namn }.joined(separator: ", ")
        let bytena = farder.isEmpty ? "" : byten == 0 ? " Inga byten." : byten == 1 ? " 1 byte." : " \(byten) byten."
        let sen = ResTid.sen(avgang, avgangPlan).map { " \($0) min sen." } ?? ""
        return "\(ResTid.klocka(avgang)) till \(ResTid.klocka(ankomst)), \(ResTid.restid(minuter)).\(sen) \(vag.prefix(1).uppercased() + vag.dropFirst()).\(bytena)"
    }
}

extension AppModell {
    /// "Spårvagn 5 mot Torp"
    func upplast(_ vi: VagnInfo) -> String {
        guard let l = vi.linje else { return "Fordon mot \(vi.mot)" }
        let vad = l.numrerad ? "\(typnamn(l)) \(l.namn)" : l.typ == .bat ? l.namn : typnamn(l)
        return vi.mot.isEmpty ? vad : "\(vad) mot \(vi.mot)"
    }

    /// "Du åker med. Spårvagn 5 mot Torp. I tid. Framme 14:32"
    func upplastRubrik(_ id: String, _ vi: VagnInfo) -> String {
        var delar = [upplast(vi)]
        if folj == id { delar.insert("Du åker med", at: 0) }
        if vi.live { delar.append(upplastForsening(vi.f) ?? "I tid") }
        if let tur = vi.tur { delar.append("Framme \(Tid.klocka(tur.slut + vi.f))") }
        return delar.joined(separator: ". ")
    }

    /// "84 spårvagnar är ute. "
    var upplastAntal: String {
        let ord = dag?.ord ?? (ental: "spårvagn", flera: "spårvagnar")
        return "\(antalUte) \(antalUte == 1 ? ord.ental : ord.flera) är ute. "
    }

    /// "3 min sen", eller nil när den går ungefär som den ska.
    func upplastForsening(_ f: Double) -> String? {
        guard abs(f) >= 60 else { return nil }
        return "\(Int((abs(f) / 60).rounded())) min \(f > 0 ? "sen" : "tidig")"
    }

    /// "Står vid Brunnsparken", "Nästa hållplats Brunnsparken"
    func upplastLage(_ tur: Tur, _ lg: Lage) -> String? {
        guard let dag, let i = lg.star ?? lg.mot, i < tur.stopp.count else { return nil }
        return (lg.star != nil ? "Står vid " : "Nästa hållplats ") + dag.namn[tur.stopp[i]]
    }

    /// Det som syns på kartan just nu: högst trettio vagnar och trettio
    /// hållplatser, de närmast skärmens mitt först. Hållplatserna är de som har
    /// sitt namn utskrivet, så zoomar man in får man höra fler.
    func kartrost(_ d: Date = Date()) -> Kartrost {
        guard let dag, let karta, storlek.width > 0 else { return Kartrost() }
        let ruta = CGRect(origin: .zero, size: storlek), mitt = CGPoint(x: ruta.midX, y: ruta.midY)
        func narmast(_ p: [Kartrost.Punkt]) -> [Kartrost.Punkt] {
            Array(p.sorted { hypot($0.p.x - mitt.x, $0.p.y - mitt.y) < hypot($1.p.x - mitt.x, $1.p.y - mitt.y) }.prefix(30))
        }

        // Med en linje vald bleknar de andra på kartan, och då läses de inte upp.
        let ute = fordon(nu(d), nu: d).compactMap { f -> (Fordon, CGPoint)? in
            let p = skarm(f.xy)
            guard ruta.contains(p) else { return nil }
            if let m = markerad, f.linje < 0 || dag.linjer[f.linje].namn != m { return nil }
            return (f, p)
        }
        let vagnar = ute.compactMap { f, p -> Kartrost.Punkt? in
            guard let vi = vagnInfo(f.id) else { return nil }
            let lage = f.tur.flatMap { tur in f.lage.flatMap { upplastLage(tur, $0) } } ?? vi.nara.map { "Nära \($0)" }
            return Kartrost.Punkt(valt: .vagn(f.id), text: [upplast(vi), lage, upplastForsening(vi.f)].compactMap { $0 }.joined(separator: ". "), p: p)
        }

        let lasbara = Set(karta.namn.filter { $0.storlek * vy.k >= 6 && !$0.namn.contains("Vändslinga") }.map(\.namn))
        let storda = Set(storningsmarken.map(\.station.namn))
        var sedda = Set<String>()
        let hallplatser = dag.stationer.compactMap { s -> Kartrost.Punkt? in
            let p = skarm(s.p)
            guard ruta.contains(p), lasbara.contains(s.namn), !filter.gomd(hallplats: s.namn, i: dag),
                  markerad.map({ dag.hplLinjer[s.namn]?.contains($0) ?? false }) ?? true, sedda.insert(s.namn).inserted else { return nil }
            return Kartrost.Punkt(valt: .hallplats(s.namn), text: "Hållplats \(s.namn)\(storda.contains(s.namn) ? ", störning" : "")", p: p)
        }

        let omr = omraden.first { $0.nyckel == omrade }?.visningsnamn ?? omrade
        let antal = { (n: Int, en: String, flera: String) in "\(n == 0 ? "Inga" : String(n)) \(n == 1 ? en : flera)" }
        return Kartrost(namn: "Karta över \(omr)",
                        sammanfattning: "\(antal(vagnar.count, dag.ord.ental, dag.ord.flera)) och \(hallplatser.isEmpty ? "inga" : String(hallplatser.count)) \(hallplatser.count == 1 ? "hållplats" : "hållplatser") syns",
                        punkter: narmast(vagnar) + narmast(hallplatser))
    }

    /// Öppnar kortet för det som lästes upp, som ett tryck på kartan. Vagnen kan
    /// ha hunnit en bit sedan dess.
    func valj(_ punkt: Kartrost.Punkt) {
        switch punkt.valt {
        case .vagn(let id):
            let f = fordon(nu(), nu: senastRuta).first { $0.id == id }
            valjVagn(id, vid: f.map { skarm($0.xy) } ?? punkt.p)
        default:
            valt = punkt.valt
            haptik += 1
            ovanKortet(punkt.p)
        }
    }

    /// Bläddrar kartan två tredjedels skärm åt ett håll.
    func bladdra(_ kant: Edge) {
        folj = nil
        let dx = kant == .leading ? -1.0 : kant == .trailing ? 1 : 0, dy = kant == .top ? -1.0 : kant == .bottom ? 1 : 0
        animera(till: begransa(Vy(x: vy.x + dx * storlek.width * 0.66 / vy.k, y: vy.y + dy * storlek.height * 0.66 / vy.k, k: vy.k)))
    }

    func zoomaMitt(in inat: Bool) {
        animera(till: zooma(inat ? 1.6 : 1 / 1.6, kring: CGPoint(x: storlek.width / 2, y: storlek.height / 2), fran: vy))
    }

    /// Vad som hörs när man åker med och vagnen kommer till eller lämnar en hållplats.
    func upplastFard(_ d: Date = Date()) -> String? {
        guard let id = folj, let vi = vagnInfo(id), let tur = vi.tur, let lg = lage(av: id, t: nu(d)) else { return nil }
        return upplastLage(tur, lg)
    }
}

// MARK: - Vyer

/// Lägger det som läses upp ovanpå kartan. Finns bara när ett hjälpmedel som
/// VoiceOver eller reglagestyrning är på, så att det inte kostar något annars.
struct Upplasningslager: View {
    @Environment(\.accessibilityEnabled) private var hjalpmedel

    var body: some View {
        if hjalpmedel { Kartelement() }
    }
}

private struct Kartelement: View {
    @Environment(AppModell.self) private var app
    @State private var rost = Kartrost()

    var body: some View {
        let valt = app.valt
        Canvas { _, _ in }
            .accessibilityChildren {
                ZStack {
                    // Själva kartan: svep upp eller ner för att zooma, tre fingrar för att flytta.
                    Color.clear
                        .accessibilityElement()
                        .accessibilityLabel(rost.namn)
                        .accessibilityValue(rost.sammanfattning)
                        .accessibilityHint("Svep upp eller ner med ett finger för att zooma. Svep med tre fingrar för att flytta kartan.")
                        .accessibilityAdjustableAction { app.zoomaMitt(in: $0 == .increment); beratta() }
                        .accessibilityScrollAction { app.bladdra($0); beratta() }
                    ForEach(rost.punkter) { p in
                        Color.clear
                            .frame(width: 44, height: 44)
                            .accessibilityElement()
                            .accessibilityLabel(p.text)
                            .accessibilityAddTraits(p.valt == valt ? [.isButton, .isSelected] : .isButton)
                            .accessibilityAction { app.valj(p) }
                            .position(p.p)
                    }
                }
            }
            .task { await folj() }
    }

    /// Räknar om var tredje sekund, och så fort kartan har stannat efter en
    /// flytt. Medan man åker med hörs varje ny hållplats.
    private func folj() async {
        var raknad = Date.distantPast, raknadVy: Vy?, forra: Vy?, sagt: String?
        while !Task.isCancelled {
            let nu = Date(), vy = app.vy
            if nu.timeIntervalSince(raknad) > 3 || (vy != raknadVy && vy == forra) {
                rost = app.kartrost(nu)
                raknad = nu
                raknadVy = vy
            }
            forra = vy
            let fard = app.upplastFard(nu)
            if let fard, fard != sagt { AccessibilityNotification.Announcement(fard).post() }
            sagt = fard
            try? await Task.sleep(for: .milliseconds(400))
        }
    }

    /// Säger vad som syns när kartan har flyttats klart.
    private func beratta() {
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(700))
            rost = app.kartrost()
            AccessibilityNotification.PageScrolled(rost.sammanfattning).post()
        }
    }
}

/// Rubriken i ett kort. VoiceOver hoppar hit när kortet öppnas eller byter innehåll.
private struct Kortrubrik: ViewModifier {
    let id: String
    @AccessibilityFocusState private var fokus: Bool

    func body(content: Content) -> some View {
        content
            .accessibilityAddTraits(.isHeader)
            .accessibilityFocused($fokus)
            .task(id: id) {
                try? await Task.sleep(for: .milliseconds(400))
                if !Task.isCancelled { fokus = true }
            }
    }
}

extension View {
    func kortrubrik(_ id: String) -> some View { modifier(Kortrubrik(id: id)) }

    /// Läser upp en text när den dyker upp eller ändras.
    func lasUpp(_ text: String?) -> some View {
        onChange(of: text, initial: true) { _, ny in
            if let ny, !ny.isEmpty { AccessibilityNotification.Announcement(ny).post() }
        }
    }
}
