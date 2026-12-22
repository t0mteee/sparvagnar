import Accessibility
import SwiftUI

/// Ett uppdrag: hitta en vagn på en viss linje, eller en som är på väg till ett
/// visst ställe. Samma uppdrag som på sidan (web/index.html, nyttUppdrag).
struct Uppdrag: Equatable {
    let linje: String
    let typ: Fordonstyp
    /// Vart vagnen ska, om det är det man letar efter. Annars gäller det linjen.
    let mot: String?
    /// Det man hittade, när uppdraget är klart.
    var hittad: Hittad?

    struct Hittad: Equatable { let linje: String; let mot: String }

    /// "Hitta en spårvagn på linje 5 och tryck på den." Det mellan ** är fetstil.
    var text: String {
        let ett = typ == .tag, slag = linje == "Öresund" ? "Öresundståg" : typ.ordEntal
        if let mot { return "Hitta \(ett ? "ett" : "en") \(slag) som är på väg till **\(mot)**." }
        let slut = "och tryck på \(ett ? "det" : "den")."
        if Linje.numrerad(linje) { return "Hitta \(ett ? "ett" : "en") \(slag) på linje **\(linje)** \(slut)" }
        // Tåg och båtar med namn i stället för nummer.
        return ett ? "Hitta ett **\(slag)** \(slut)" : "Hitta **\(linje)** \(slut)"
    }
}

extension Fordonstyp {
    var ordEntal: String {
        switch self {
        case .sparvagn: return "spårvagn"
        case .buss: return "buss"
        case .tag: return "tåg"
        case .bat: return "båt"
        }
    }
}

/// Konfettin och ordet "Hittad!" när ett uppdrag är klart.
struct Firande: Equatable {
    let id = UUID()
    let start = Date()
    let punkt: CGPoint
    let hittad: Uppdrag.Hittad
}

extension AppModell {
    func vaxlaUppdrag() {
        haptik += 1
        if uppdrag != nil { avslutaUppdrag(); return }
        Telemetri.signal("Uppdrag.startat", ["omrade": omrade])
        valt = nil
        markerad = nil
        nyttUppdrag()
    }

    func avslutaUppdrag() {
        nastaUppdrag?.cancel()
        uppdrag = nil
    }

    /// Uppdragen väljs bland vagnarna som är ute just nu, helst de som syns på
    /// skärmen, så de går alltid att klara. Inte samma uppdrag två gånger i rad.
    func nyttUppdrag() {
        nastaUppdrag?.cancel()
        guard let dag else { uppdrag = nil; return }
        var ute = synliga.filter { $0.tur != nil && !$0.los }
        if ute.isEmpty { ute = fordon(nu(), nu: senastRuta).filter { $0.tur != nil && !$0.los } }
        let alla = ute.flatMap { f -> [Uppdrag] in
            let l = dag.linjer[f.linje], u = { (mot: String?) in Uppdrag(linje: l.namn, typ: l.typ, mot: mot) }
            return [u(nil), u(mot(f.tur, live: live[f.id]))]
        }
        let andra = alla.filter { $0.linje != uppdrag?.linje && ($0.mot == nil || $0.mot != uppdrag?.mot) }
        let bland = andra.isEmpty ? alla : andra
        // Sex av tio gäller linjen, resten vart vagnen är på väg.
        let slag = bland.filter { ($0.mot == nil) == (Double.random(in: 0..<1) < 0.6) }
        uppdrag = (slag.isEmpty ? bland : slag).randomElement()
        if uppdrag == nil { tillfalligt("Inga \(dag.ord.flera.replacingOccurrences(of: " och ", with: " eller ")) är ute just nu. Prova igen lite senare.") }
    }

    /// Provar om vagnen man tryckte på är den man letar efter.
    func provaUppdrag(_ id: String, vid p: CGPoint) {
        guard var u = uppdrag, u.hittad == nil, let dag, let vi = vagnInfo(id), let tur = vi.tur, let l = vi.linje else { return }
        guard u.mot.map({ $0 == vi.mot || $0 == dag.namn[tur.mot] }) ?? (u.linje == l.namn) else { return }
        let hittad = Uppdrag.Hittad(linje: l.namn, mot: vi.mot)
        u.hittad = hittad
        uppdrag = u
        firande = Firande(punkt: p, hittad: hittad)
        Ljud.fira()
        Telemetri.signal("Uppdrag.klarat")
        nastaUppdrag = Task { @MainActor in
            try? await Task.sleep(for: .seconds(4.5))
            guard !Task.isCancelled, uppdrag?.hittad != nil else { return }
            nyttUppdrag()
        }
    }

    /// Gömmer man linjen man letar efter får man ett nytt uppdrag.
    func kollaUppdrag() {
        if let u = uppdrag, u.hittad == nil, let dag, !filter.syns(u.linje, i: dag) { nyttUppdrag() }
    }
}

// MARK: - Vyer

/// Flaggan uppe till höger. Lyser medan man har ett uppdrag.
struct UppdragsKnapp: View {
    @Environment(AppModell.self) private var app

    var body: some View {
        let tema = app.tema, pa = app.uppdrag != nil
        Button { withAnimation(.snappy) { app.vaxlaUppdrag() } } label: {
            Image(systemName: "flag.fill")
                .font(.system(size: 18, weight: .semibold))
                .frame(width: 44, height: 44)
                .foregroundStyle(pa ? tema.bg : tema.text)
                .background {
                    if pa { Circle().fill(tema.signal) } else { Circle().fill(.regularMaterial) }
                }
                .overlay(Circle().strokeBorder(pa ? .clear : tema.rule.opacity(0.6)))
                .shadow(color: .black.opacity(0.1), radius: 6, y: 2)
        }
        .accessibilityLabel(pa ? "Avsluta uppdragen" : "Starta ett uppdrag")
    }
}

/// Uppdraget, överst på kartan. Ett tryck ger ett annat.
struct UppdragsKort: View {
    @Environment(AppModell.self) private var app
    let uppdrag: Uppdrag

    var body: some View {
        let tema = app.tema, klart = uppdrag.hittad
        let text = uppdrag.text.replacingOccurrences(of: "**", with: "")
        Button { if klart == nil { withAnimation(.snappy) { app.nyttUppdrag() } } } label: {
            HStack(spacing: 10) {
                Image(systemName: klart == nil ? "flag.fill" : "star.fill")
                    .font(.title3)
                    .foregroundStyle(klart == nil ? tema.signal : tema.live)
                Fakta.text(klart.map { "**Hittad!** \($0.linje) mot \($0.mot). Bra jobbat!" } ?? uppdrag.text, farg: tema.text)
                    .font(.callout)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if uppdrag.mot == nil, let l = app.dag?.linje(uppdrag.linje) { Bricka(linje: l, storlek: 22) }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(klart == nil ? tema.signal : tema.live, lineWidth: 2))
            .shadow(color: .black.opacity(0.1), radius: 8, y: 2)
        }
        .buttonStyle(.plain)
        .frame(maxWidth: 480)
        .accessibilityLabel(klart.map { "Hittad! \($0.linje) mot \($0.mot). Bra jobbat!" } ?? text)
        .accessibilityHint(klart == nil ? "Ger ett annat uppdrag" : "")
        .lasUpp(klart == nil ? "Uppdrag: \(text)" : nil)
    }
}

/// Konfetti där man tryckte, och "Hittad!" i stora bokstäver. Den som har
/// stängt av rörelser i telefonen får bara orden.
struct FirandeVy: View {
    @Environment(AppModell.self) private var app
    @Environment(\.accessibilityReduceMotion) private var stilla

    var body: some View {
        ZStack {
            if let f = app.firande, let l = app.dag?.linje(f.hittad.linje) {
                if !stilla { Konfetti(fran: f, farger: [l.farg, app.tema.signal, .white, l.text]) }
                VStack(spacing: 6) {
                    Text("Hittad!").font(.system(size: 34, weight: .heavy)).foregroundStyle(app.tema.live)
                    HStack(spacing: 8) {
                        Bricka(linje: l, storlek: 20)
                        Text("mot \(f.hittad.mot)").font(.title3.weight(.semibold)).foregroundStyle(app.tema.text)
                    }
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 16)
                .background(app.tema.panel, in: RoundedRectangle(cornerRadius: 18))
                .shadow(color: .black.opacity(0.2), radius: 16, y: 4)
                .padding(.bottom, 80)
                .transition(stilla ? .opacity : .scale(scale: 0.6).combined(with: .opacity))
                .accessibilityHidden(true)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(.bouncy(duration: 0.4), value: app.firande)
        .allowsHitTesting(false)
        .sensoryFeedback(.success, trigger: app.firande) { _, ny in ny != nil }
        .task(id: app.firande) {
            guard let f = app.firande else { return }
            AccessibilityNotification.Announcement("Hittad! \(f.hittad.linje) mot \(f.hittad.mot). Bra jobbat!").post()
            do { try await Task.sleep(for: .seconds(2.8)) } catch { return }
            app.firande = nil
        }
    }
}

private struct Konfetti: View {
    let fran: Firande
    let farger: [Color]
    @State private var bitar = (0..<70).map { i -> (vx: Double, vy: Double, liv: Double, vrid: Double, farg: Int) in
        let a = Double.random(in: 0..<(2 * .pi)), fart = Double.random(in: 120..<380)
        return (cos(a) * fart, sin(a) * fart - 180, Double.random(in: 1.6..<2.4), Double.random(in: 0..<6), i % 4)
    }

    var body: some View {
        TimelineView(.animation) { tl in
            Canvas { ctx, _ in
                let t = tl.date.timeIntervalSince(fran.start)
                for b in bitar where t < b.liv {
                    var c = ctx
                    c.opacity = min(1, b.liv - t)
                    c.translateBy(x: fran.punkt.x + b.vx * (1 - exp(-0.6 * t)) / 0.6, y: fran.punkt.y + b.vy * t + 260 * t * t)
                    c.rotate(by: .radians((b.liv - t) * 6 + b.vrid))
                    c.fill(Path(CGRect(x: -4, y: -2.5, width: 8, height: 5)), with: .color(farger[b.farg]))
                }
            }
        }
    }
}
