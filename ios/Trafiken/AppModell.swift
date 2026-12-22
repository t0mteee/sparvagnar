import CoreLocation
import Observation
import SwiftUI

/// Kartans utsnitt: övre vänstra hörnet i kartenheter och skalan i punkter per kartenhet.
struct Vy: Equatable {
    var x: Double = 0
    var y: Double = 0
    var k: Double = 1
}

/// Tema: följ telefonens utseende, eller lås till dag eller natt.
enum TemaVal: String, CaseIterable {
    case auto, dag, natt

    var namn: String {
        switch self {
        case .auto: return "Automatiskt"
        case .dag: return "Dag"
        case .natt: return "Natt"
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .auto: return nil
        case .dag: return .light
        case .natt: return .dark
        }
    }
}

/// Det som är valt på kartan och visas i kortet längst ner.
enum Valt: Identifiable, Equatable {
    case vagn(String)
    case hallplats(String)
    /// Reseplaneringen (Resa.swift).
    case resa
    /// Sök hållplats eller planera resa.
    case sok

    var id: String {
        switch self {
        case .vagn(let i): return "v" + i
        case .hallplats(let n): return "h" + n
        case .resa: return "resa"
        case .sok: return "sok"
        }
    }
}

/// En vagn på kartan just nu.
struct Fordon {
    let id: String
    let linje: Int          // -1 om linjen inte finns i dagens tidtabell
    let xy: CGPoint
    let sen: Double
    let tur: Tur?
    let lage: Lage?
    /// Västtrafik ser vagnen, men den gick inte att koppla till en tur.
    let los: Bool
}

/// En vagn från Västtrafik. Den visade förseningen följer den rapporterade
/// mjukt: vagnen kan stanna, men aldrig backa (samma som sidan).
struct LiveVagn {
    let ref: String
    let linje: String
    let mot: String?
    let tur: Int
    let nara: String?
    var fMal: Double
    var fVisad: Double
    var takt: Double
}

struct Avgang: Identifiable {
    let id: String
    let tur: Int
    let linje: Linje
    let mot: String
    let tid: Double
    let sen: Double
    let live: Bool
}

/// Ett fordon som följs vidare när man byter till en grannkarta (t.ex. tåg
/// mellan Kungsbacka, Mölndal och Göteborg).
struct Fortsattning {
    let malOmrade: String
    let ref: String?
    let linje: String
    let typ: Fordonstyp
    let mot: String
    let start: Double
    let folj: Bool

    /// Kartor med både buss och tåg kallar alla tåg "Tåg" eller "Öresund", för
    /// att tågens nummer också är bussars. På tågkartan har de sina nummer.
    func stammer(med l: Linje) -> Bool {
        let samling = ["Tåg", "Öresund"]
        return l.typ == typ && (l.namn == linje
            || typ == .tag && (samling.contains(l.namn) || samling.contains(linje)))
    }
}

@MainActor @Observable
final class AppModell {
    var omrade: String {
        didSet {
            guard omrade != oldValue else { return }
            if vantandeTraff?.omrade.nyckel != omrade { vantandeTraff = nil }
            if vantandeFortsattning?.malOmrade != omrade { vantandeFortsattning = nil }
            if vantandeHallplats?.omrade != omrade { vantandeHallplats = nil }
            live = [:]
            liveHamtad = nil
            liveFel = nil
            storningar = []
            storningId = ""
            visadStorning = nil
            avslutaUppdrag()
            firande = nil
            dag = nil
            karta = nil
            synliga = []
            antalUte = 0
            valt = nil
            UserDefaults.standard.set(omrade, forKey: "omrade")
            Telemetri.signal("Omrade.valt", ["omrade": omrade])
        }
    }
    var dag: Dag?
    var karta: Karta?
    var meddelande: String? = "Laddar kartan"
    var laddar = false

    var temaVal: TemaVal {
        didSet {
            UserDefaults.standard.set(temaVal.rawValue, forKey: "temaVal")
            Telemetri.signal("Installning.tema", ["val": temaVal.rawValue])
        }
    }
    var systemNatt = false
    var natt: Bool { temaVal == .natt || (temaVal == .auto && systemNatt) }

    var ljud: Bool {
        didSet {
            Ljud.pa = ljud
            UserDefaults.standard.set(ljud, forKey: "ljud")
            Telemetri.signal("Installning.ljud", ["pa": "\(ljud)"])
        }
    }
    /// Raden med linjer längst ner. Från början bara på iPad, där det finns plats.
    var visaLinjer: Bool { didSet { UserDefaults.standard.set(visaLinjer, forKey: "visaLinjer"); Telemetri.signal("Installning.linjer", ["pa": "\(visaLinjer)"]) } }
    /// "Visste du?" längst ner, med fakta ur dagens tidtabell.
    var visaFakta: Bool { didSet { UserDefaults.standard.set(visaFakta, forKey: "visaFakta"); Telemetri.signal("Installning.fakta", ["pa": "\(visaFakta)"]) } }
    /// Klockreglaget längst ner: spola, pausa, snabbare. Dolt tills man väljer det.
    var visaTid: Bool { didSet { UserDefaults.standard.set(visaTid, forKey: "visaTid"); Telemetri.signal("Installning.tid", ["pa": "\(visaTid)"]); if !visaTid && !foljer { tillLive() } } }

    /// Om appen är i förgrunden; styr om animering och realtidsanrop ska vara aktiva.
    var aktiv = true
    /// Favorithållplatser i aktuellt område.
    var favoriter: [String] = []
    /// Räknare för haptisk återkoppling vid val.
    var haptik = 0

    var vy = Vy()
    var storlek: CGSize = .zero
    /// Det som visas i kortet. Väljs något annat än vagnen man åker med slutar man åka med.
    var valt: Valt? {
        didSet {
            if case .vagn(let id) = valt, id == folj {} else if folj != nil { folj = nil }
            guard valt != oldValue else { return }
            if valt != nil { UserDefaults.standard.set(true, forKey: "karttipsStangt") }
            switch valt {
            case .vagn: Telemetri.signal("Vagn.vald", ["omrade": omrade])
            case .hallplats: Telemetri.signal("Hallplats.vald", ["omrade": omrade])
            case .resa: Telemetri.signal("Resa.oppnad")
            case .sok: Telemetri.signal("Sok.oppnad", ["omrade": omrade])
            case nil: break
            }
        }
    }
    /// Vagnen man åker med (dess id, som i valt): kartan följer den.
    var folj: String? {
        didSet {
            guard folj != oldValue else { return }
            borjaFolja()
            UIApplication.shared.isIdleTimerDisabled = folj != nil     // skärmen släcks inte medan man åker med
            if folj != nil { Telemetri.signal("AkMed.startad", ["omrade": omrade]) }
        }
    }
    /// Fingret drar eller nyper i kartan; då följer kartan inte vagnen.
    var pekar = false
    /// Kortet uppdraget: så högt innehållet behöver, och reseplaneringen över hela skärmen.
    var kortStort = false
    var markerad: String?
    var tystaStreck = Set<Int>()
    let filter = Filter()

    // Min position: hållplatsen närmast mig, och ett meddelande medan den letas fram.
    var minPosition: String?
    var platsMeddelande: String?

    // Klockan: följer verkligheten (live), eller spelar upp tidtabellen.
    var foljer = true
    var bas: Double = 0
    var ankare = Date()
    var fart: Double = 1
    var spelfart: Double = 1

    // Uppdraget man har, och firandet när man har klarat det (Uppdrag.swift).
    var uppdrag: Uppdrag?
    var firande: Firande?
    @ObservationIgnored var nastaUppdrag: Task<Void, Never>?

    // Trafikstörningarna (Storning.swift), och den lista över dem som är öppen.
    var storningar: [Storning] = []
    var visadStorning: StorningsVal?
    @ObservationIgnored private var storningId = ""

    // Realtiden
    var liveFel: String?
    var liveHamtad: Date?
    @ObservationIgnored var live: [String: LiveVagn] = [:]
    @ObservationIgnored var senastRuta = Date()
    @ObservationIgnored var synliga: [Fordon] = []
    @ObservationIgnored var antalUte = 0
    @ObservationIgnored private var flygning: Task<Void, Never>?
    @ObservationIgnored private var flygerTill = Date.distantPast
    @ObservationIgnored private var foljning: Task<Void, Never>?
    /// Så många sekunder man åker med efter att turen är slut eller vagnen är borta.
    @ObservationIgnored var foljTalamod = 60.0
    @ObservationIgnored private var vantandePosition: CLLocation?
    @ObservationIgnored private var vantandeHallplats: (omrade: String, namn: String)?
    @ObservationIgnored private var vantandeTraff: KartTraff?
    @ObservationIgnored private var vantandeFortsattning: Fortsattning?
    @ObservationIgnored private var plats = Plats()
    @ObservationIgnored private var doldSedan: Date?
    @ObservationIgnored private var hittaCache: [String: [OmradeVal]] = [:]

    init() {
        omrade = UserDefaults.standard.string(forKey: "omrade") ?? "goteborg"
        visaLinjer = UserDefaults.standard.object(forKey: "visaLinjer") as? Bool ?? (UIDevice.current.userInterfaceIdiom == .pad)
        visaTid = UserDefaults.standard.bool(forKey: "visaTid")
        visaFakta = UserDefaults.standard.object(forKey: "visaFakta") as? Bool ?? true
        ljud = UserDefaults.standard.object(forKey: "ljud") as? Bool ?? true
        if let sparat = UserDefaults.standard.string(forKey: "temaVal"), let v = TemaVal(rawValue: sparat) {
            temaVal = v
        } else if UserDefaults.standard.object(forKey: "natt") != nil {
            temaVal = UserDefaults.standard.bool(forKey: "natt") ? .natt : .dag
        } else {
            temaVal = .auto
        }
        favoriter = UserDefaults.standard.stringArray(forKey: "favoriter-\(omrade)") ?? []
        Ljud.pa = ljud
        filter.andrat = { [weak self] in
            self?.delaFavoriter()
            self?.kollaUppdrag()
        }
    }

    /// Senast kända områdeslista från servern, så att meny och områdesnamn inte
    /// faller tillbaka på rå nyckel (t.ex. "MOLNDAL") medan nästa karta laddar.
    private var kandaOmraden: [OmradeVal] = [
        OmradeVal(nyckel: "goteborg", namn: "Göteborg, spårvagnar"),
        OmradeVal(nyckel: "goteborg-buss", namn: "Göteborg, buss och båt"),
        OmradeVal(nyckel: OmradeVal.express, namn: "Göteborg, expressbussar"),
        OmradeVal(nyckel: "tag", namn: "Tåg i Västra Götaland"),
        OmradeVal(nyckel: "kungsbacka", namn: "Kungsbacka"),
    ]

    var omraden: [OmradeVal] {
        dag?.omraden ?? kandaOmraden
    }

    // MARK: Favoriter

    func arFavorit(_ namn: String) -> Bool { favoriter.contains(namn) }

    func vaxlaFavorit(_ namn: String) {
        if let i = favoriter.firstIndex(of: namn) {
            favoriter.remove(at: i)
        } else {
            favoriter.insert(namn, at: 0)
            Telemetri.signal("Favorit.sparad")
        }
        UserDefaults.standard.set(favoriter, forKey: "favoriter-\(omrade)")
        delaFavoriter()
        haptik += 1
    }

    private func lasFavoriter(_ omr: String) {
        favoriter = UserDefaults.standard.stringArray(forKey: "favoriter-\(omr)") ?? []
    }

    // MARK: Klockan

    func nu(_ d: Date = Date()) -> Double {
        if foljer { return Tid.sekunder(d) }
        let v = bas + d.timeIntervalSince(ankare) * fart
        return (v.truncatingRemainder(dividingBy: 86400) + 86400).truncatingRemainder(dividingBy: 86400)
    }

    func stall(_ b: Double, fart f: Double) {
        behallVagnen()
        if f > 0 { spelfart = f }
        bas = b
        ankare = Date()
        fart = f
        foljer = false
    }

    func tillLive() {
        foljer = true
        haptik += 1
        Task { await hamtaLive() }
    }

    var spelar: Bool { foljer || fart > 0 }
    func spelaPaus() { stall(nu(), fart: spelar ? 0 : spelfart); haptik += 1 }

    /// 1× → 10× → 60× → 1×, och uppspelningen startar i den farten.
    func nastaFart() {
        let farter: [Double] = [1, 10, 60]
        let i = farter.firstIndex(of: foljer ? 1 : spelfart) ?? 0
        stall(nu(), fart: farter[(i + 1) % farter.count])
        haptik += 1
    }

    /// Ett enstaka missat svar gör inget: positionerna räcker en halv minut.
    var harLive: Bool { liveHamtad.map { Date().timeIntervalSince($0) < 30 } ?? false }
    var visarLive: Bool { foljer && harLive }

    // MARK: Hämta

    /// Hämtar områdets tidtabell och karta. Visar lokal cache direkt om den
    /// finns och uppdaterar i bakgrunden via ETag.
    func ladda(anvandCache: Bool = true) async {
        let omr = omrade
        lasFavoriter(omr)
        filter.las(omr)
        var visadeCache = false
        if anvandCache,
           let cd = Server.lasCache(DagJSON.self, "api/dag", omrade: omr),
           let ck = Server.lasCache(KartaJSON.self, "api/karta", omrade: omr) {
            tillampa(cd, ck, omr: omr)
            visadeCache = true
            tillampaVantandeLokalt()
        } else {
            laddar = true
            meddelande = "Laddar kartan"
        }

        while !Task.isCancelled {
            do {
                async let d = Server.hamtaCachat(DagJSON.self, "api/dag", omrade: omr)
                async let k = Server.hamtaCachat(KartaJSON.self, "api/karta", omrade: omr)
                let (dr, kr) = try await (d, k)
                guard !Task.isCancelled, omr == omrade else { return }
                if !visadeCache || !dr.oforandrad || !kr.oforandrad {
                    tillampa(dr.varde, kr.varde, omr: omr)
                }
                laddar = false
                meddelande = nil
                await efterLaddning()
                return
            } catch {
                guard !Task.isCancelled, omr == omrade else { return }
                laddar = false
                if visadeCache {
                    tillfalligt("Visar sparad karta — \(Server.feltext(error).lowercased())")
                    await efterLaddning()
                    return
                }
                meddelande = "Kunde inte hämta kartan. \(Server.feltext(error)) Försöker igen."
                try? await Task.sleep(nanoseconds: 5_000_000_000)
            }
        }
    }

    /// Öppnar en sökträff eller väntande hållplats direkt på lokal cache så att
    /// områdesbyte känns omedelbart även på långsamt nät.
    private func tillampaVantandeLokalt() {
        if let traff = vantandeTraff {
            vantandeTraff = nil
            oppnaTraff(traff)
        }
        if let h = vantandeHallplats {
            vantandeHallplats = nil
            oppnaHallplats(h.namn)
        }
    }

    private func tillampa(_ dj: DagJSON, _ kj: KartaJSON, omr: String) {
        let nyDag = Dag(dj, omrade: omr)
        // Samma karta med nya turer (en ny dag): det man tittar på får vara kvar.
        let sammaKarta = karta != nil && karta?.version == kj.version && dag?.omrade == nyDag.omrade
        if !nyDag.omraden.isEmpty { kandaOmraden = nyDag.omraden }
        dag = nyDag
        karta = Karta(kj)
        live = [:]
        liveHamtad = nil
        liveFel = nil
        // En vagn pekas ut med turens nummer, som inte gäller i de nya turerna.
        if case .vagn = valt, vantandeFortsattning == nil { valt = nil }
        rakaTysta()
        delaFavoriter()
        if sammaKarta {
            if let m = markerad, nyDag.linje(m) == nil { markerad = nil }
        } else {
            markerad = nil
            minPosition = nil
            hem(animerat: false)
        }
    }

    private func efterLaddning() async {
        // Startargumentet -oppnaHallplats <namn> öppnar en hållplats, för skärmbilder.
        if let h = UserDefaults.standard.string(forKey: "oppnaHallplats"), dag?.stannar.contains(h) == true {
            valt = .hallplats(h)
        }
        if let traff = vantandeTraff {
            vantandeTraff = nil
            oppnaTraff(traff)
        }
        if let h = vantandeHallplats {
            vantandeHallplats = nil
            oppnaHallplats(h.namn)
        }
        if vantandeFortsattning != nil {
            await hamtaLive()
            avslutaFortsattning()
        }
        if let p = vantandePosition {
            vantandePosition = nil
            await hittad(p)
        }
    }

    /// Realtiden var femte sekund, bara när appen är aktiv och i live-läge.
    func liveLoop() async {
        while !Task.isCancelled {
            if aktiv && foljer && dag != nil {
                await hamtaLive()
                try? await Task.sleep(for: .seconds(harLive || liveFel != nil ? 5 : 2))
            } else {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
            }
        }
    }

    private func hamtaLive() async {
        guard let dag, dag.omrade == omrade else { return }
        let omr = omrade
        do {
            let j = try await Server.hamta(LiveJSON.self, "api/live", omrade: omr)
            guard !Task.isCancelled, omr == omrade, self.dag === dag else { return }
            liveFel = j.fel == nil ? nil : "Västtrafik svarar inte just nu."
            if let ny = j.storningar, ny != storningId { Task { await hamtaStorningar(ny, omr) } }
            // Vid första anropet efter vila kan servern svara med gamla positioner.
            let farska = (j.tid ?? 0) > 0 && (j.alder ?? 0) < 30
            // Turindex får aldrig användas med en annan lista med turer: en annan
            // dags, eller samma dags ur en nyare tidtabell.
            func skiljer(_ lista: String?) -> Bool { lista != nil && dag.id != nil && lista != dag.id }
            let nyLista = j.aktuell != nil ? skiljer(j.aktuell) : farska && (j.dag.map { $0 != dag.datum } ?? false)
            if nyLista || (j.layout.map { $0 != dag.layout } ?? false) {
                liveHamtad = nil
                await ladda(anvandCache: false)
                return
            }
            // Har servern nyss bytt lista kan positionerna höra till den gamla. Vänta på nästa svar.
            guard farska, !skiljer(j.dagid) else {
                if !harLive { behallVagnen() }
                return
            }
            var nya: [String: LiveVagn] = [:]
            for v in j.vagnar {
                let g = live[v.ref], f = v.f ?? 0, samma = g?.tur == v.tur
                nya[v.ref] = LiveVagn(ref: v.ref, linje: v.l, mot: v.m, tur: v.tur, nara: v.nara, fMal: f,
                                      fVisad: samma ? g!.fVisad : f, takt: samma ? g!.takt : 0)
            }
            live = nya
            liveHamtad = Date().addingTimeInterval(-(j.alder ?? 0))
            uppgraderaTillLive()
            if vantandeFortsattning != nil { avslutaFortsattning() }
        } catch {
            guard !Task.isCancelled, omr == omrade, self.dag === dag else { return }
            liveFel = "Får ingen kontakt just nu."
            if !harLive { behallVagnen() }
        }
    }

    /// Går det inte att hämta försöker nästa svar från /api/live igen.
    private func hamtaStorningar(_ ny: String, _ omr: String) async {
        let svar = ny.isEmpty ? StorningSvar(id: "", lista: [])
            : try? await Server.hamta(StorningSvar.self, "api/storningar", omrade: omr)
        guard let svar, omr == omrade else { return }
        storningId = svar.id
        if storningar != svar.lista { storningar = svar.lista }
    }

    /// Pausar uppdatering i bakgrunden och hämtar nytt läge direkt när man kommer tillbaka.
    func bakgrund(_ dold: Bool) {
        aktiv = !dold
        if dold { doldSedan = Date(); return }
        if let d = doldSedan, Date().timeIntervalSince(d) > 30 * 60 {
            doldSedan = nil
            Task { await ladda() }
        } else if foljer && (liveHamtad == nil || Date().timeIntervalSince(liveHamtad!) > 4) {
            Task { await hamtaLive() }
        }
    }

    /// Linjebitar som ingen av dagens turer kör över, till exempel ett avstängt spår.
    private func rakaTysta() {
        guard let dag, let karta else { tystaStreck = []; return }
        var s = Set<Int>()
        for (i, st) in karta.streck.enumerated() where !st.strackor.isEmpty {
            let kors = st.strackor.contains { $0 < dag.strackor.count && dag.korda.contains(dag.strackor[$0]) }
            if !kors { s.insert(i) }
        }
        tystaStreck = s
    }

    // MARK: Kartans utsnitt

    var minK: Double {
        guard let karta, storlek.width > 0 else { return 0.05 }
        return min(storlek.width / karta.storlek.width, storlek.height / karta.storlek.height) * 0.92
    }

    func begransa(_ v: Vy) -> Vy {
        var v = v
        v.k = max(minK, min(minK * 40, v.k))
        guard let karta, storlek.width > 0 else { return v }
        let minX = -storlek.width * 0.65 / v.k
        let maxX = karta.storlek.width - storlek.width * 0.35 / v.k
        if minX <= maxX { v.x = min(maxX, max(minX, v.x)) }
        let minY = -storlek.height * 0.65 / v.k
        let maxY = karta.storlek.height - storlek.height * 0.35 / v.k
        if minY <= maxY { v.y = min(maxY, max(minY, v.y)) }
        return v
    }

    func satStorlek(_ s: CGSize) {
        let forra = storlek
        storlek = s
        if forra == .zero { hem(animerat: false) } else {
            vy = begransa(Vy(x: vy.x + (forra.width - s.width) / 2 / vy.k,
                             y: vy.y + (forra.height - s.height) / 2 / vy.k, k: vy.k))
        }
    }

    func skarm(_ p: CGPoint) -> CGPoint { CGPoint(x: (p.x - vy.x) * vy.k, y: (p.y - vy.y) * vy.k) }

    /// Tillbaka till områdets mitt, som när appen startar.
    /// Kartan börjar så nära att hållplatsernas namn är lättlästa kring navet.
    func hem(animerat: Bool = true) {
        guard let karta, storlek.width > 0 else { return }
        let storlekar = karta.namn.map(\.storlek).sorted()
        let typisk = storlekar.isEmpty ? 0 : storlekar[storlekar.count / 2]
        let k = typisk > 0 ? max(minK, min(minK * 40, 9.5 / typisk))
            : max(minK, min(storlek.width, storlek.height) / (karta.storlek.width * 0.5))
        let navet = dag?.avgangar.max { $0.value.count < $1.value.count }?.key
        let m = dag?.stationer.first { $0.namn == navet }?.p ?? karta.mitt
        let mal = begransa(Vy(x: m.x - storlek.width / 2 / k, y: m.y - storlek.height / 2 / k, k: k))
        if animerat { animera(till: mal) } else { vy = mal }
    }

    /// Zoomar faktor gånger kring punkten p på skärmen, räknat från utsnittet start.
    func zooma(_ faktor: Double, kring p: CGPoint, fran start: Vy) -> Vy {
        let k2 = max(minK, min(minK * 40, start.k * faktor))
        return begransa(Vy(x: start.x + p.x / start.k - p.x / k2, y: start.y + p.y / start.k - p.y / k2, k: k2))
    }

    /// Mjuk tröghet efter att fingret släpper ett svep.
    func glid(hastighet: CGSize) {
        var vx = hastighet.width / 60, vy_ = hastighet.height / 60
        guard hypot(vx, vy_) > 1.2 else { return }
        flygning?.cancel()
        flygerTill = Date().addingTimeInterval(0.7)
        flygning = Task { @MainActor in
            while !Task.isCancelled && hypot(vx, vy_) > 0.35 {
                let ny = begransa(Vy(x: vy.x - vx / vy.k, y: vy.y - vy_ / vy.k, k: vy.k))
                if ny == vy { break }
                vy = ny
                vx *= 0.90
                vy_ *= 0.90
                try? await Task.sleep(nanoseconds: 16_000_000)
            }
        }
    }

    /// Flyger till en ruta på kartan, med plats för panelerna.
    func flygTill(_ ruta: CGRect, maxK: Double = 3) {
        guard storlek.width > 0 else { return }
        let w = max(ruta.width, 1), h = max(ruta.height, 1)
        let k = max(minK, min(maxK, min((storlek.width - 80) / w, (storlek.height - 320) / h)))
        animera(till: begransa(Vy(x: ruta.midX - storlek.width / 2 / k, y: ruta.midY - storlek.height * 0.45 / k, k: k)))
    }

    func oppnaTraff(_ traff: KartTraff) {
        if traff.omrade.nyckel != omrade {
            vantandeTraff = traff
            omrade = traff.omrade.nyckel
            return
        }
        guard let dag else { return }
        valt = nil
        markerad = nil
        if traff.linje {
            guard let l = dag.linje(traff.namn) else {
                tillfalligt("Linje \(traff.namn) finns inte i dagens tidtabell.")
                return
            }
            if !filter.syns(l) {
                tillfalligt("Linje \(l.namn) är dold. Visa den i filtret.")
                return
            }
            valjLinje(l.namn)
        } else if dag.stationer.contains(where: { $0.namn == traff.namn }) {
            oppnaHallplats(traff.namn)
        } else {
            tillfalligt("Hållplatsen finns inte längre på kartan.")
        }
    }

    func oppnaHallplats(_ namn: String) {
        guard let dag else { return }
        valt = .hallplats(namn)
        haptik += 1
        if let s = dag.stationer.first(where: { $0.namn == namn }) {
            let k = max(vy.k, 1.8)
            animera(till: begransa(Vy(x: s.p.x - storlek.width / 2 / k, y: s.p.y - storlek.height * 0.35 / k, k: k)))
        }
    }

    /// Ett tryck på widgeten öppnar hållplatsens tavla, på kartan där den finns.
    func oppnaLank(_ lank: URL) {
        guard let f = Favorit(lank: lank) else { return }
        visadStorning = nil
        if f.omrade == omrade && dag != nil { oppnaHallplats(f.hallplats); return }
        vantandeHallplats = (omrade: f.omrade, namn: f.hallplats)
        if f.omrade != omrade { omrade = f.omrade }
    }

    func animera(till mal: Vy) {
        let mal = begransa(mal)
        flygning?.cancel()
        flygerTill = Date().addingTimeInterval(0.55)
        let start = vy, t0 = Date(), w = storlek.width, h = storlek.height
        flygning = Task { @MainActor in
            while !Task.isCancelled {
                let f = min(1, Date().timeIntervalSince(t0) / 0.55), e = f * f * (3 - 2 * f)
                let k = exp(log(start.k) + (log(mal.k) - log(start.k)) * e)
                let cx0 = start.x + w / 2 / start.k, cy0 = start.y + h / 2 / start.k
                let cx1 = mal.x + w / 2 / mal.k, cy1 = mal.y + h / 2 / mal.k
                vy = Vy(x: cx0 + (cx1 - cx0) * e - w / 2 / k, y: cy0 + (cy1 - cy0) * e - h / 2 / k, k: k)
                if f >= 1 { break }
                try? await Task.sleep(nanoseconds: 16_000_000)
            }
        }
    }

    func avbrytFlygning() {
        flygning?.cancel()
        flygerTill = .distantPast
    }

    // MARK: Byta karta & följa över gränser (t.ex. tåg Kungsbacka ↔ Göteborg)

    /// Med linje bara de kartor som har den, för den som följer ett fordon dit.
    func sokOmrade(for hallplats: String, slag: Fordonstyp?, linje: String? = nil) async -> [OmradeVal] {
        let nyckel = "\(hallplats)|\(omrade)|\(slag?.rawValue ?? "")|\(linje ?? "")"
        if let c = hittaCache[nyckel] { return c }
        var fraga = ["hallplats": hallplats, "exkl": omrade]
        if let slag { fraga["slag"] = slag.rawValue }
        if let linje { fraga["linje"] = linje }
        let svar = await Server.hitta(fraga)
        hittaCache[nyckel] = svar
        return svar
    }

    /// Om expressbussarna, som har en egen karta, stannar vid hållplatsen.
    /// Servern jämför numret, så att en hållplats med samma namn på en annan ort inte räknas.
    func harExpress(_ namn: String) async -> Bool {
        guard omrade != OmradeVal.express else { return false }
        let nyckel = "\(namn)|\(omrade)|samma"
        if let c = hittaCache[nyckel] { return c.contains { $0.nyckel == OmradeVal.express } }
        let svar = await Server.hitta(["hallplats": namn, "exkl": omrade, "samma": "1"])
        // Ett tomt svar kan vara ett avbrott i nätet och sparas inte.
        if !svar.isEmpty { hittaCache[nyckel] = svar }
        return svar.contains { $0.nyckel == OmradeVal.express }
    }

    func bytTillExpress(_ namn: String) {
        vantandeHallplats = (omrade: OmradeVal.express, namn: namn)
        omrade = OmradeVal.express
    }

    func bytaTillHallplats(_ namn: String, slag: Fordonstyp?) async {
        let kandidater = await sokOmrade(for: namn, slag: slag)
        guard let forsta = kandidater.first else {
            tillfalligt("\(namn) finns inte på någon annan karta.")
            return
        }
        vantandeHallplats = (omrade: forsta.nyckel, namn: namn)
        omrade = forsta.nyckel
        tillfalligt("Byter till \(forsta.visningsnamn)")
    }

    /// Byter till ett annat område och väljer/följer samma vagn eller tåg där.
    func bytaOchFolj(till nyttOmrade: String, vagnId: String, akMed: Bool) {
        guard let vi = vagnInfo(vagnId), let tur = vi.tur, let dag else {
            omrade = nyttOmrade
            return
        }
        let linje = vi.linje ?? dag.linjer[tur.linje]
        let ref: String? = vagnId.hasPrefix("t") ? nil : vagnId
        vantandeFortsattning = Fortsattning(malOmrade: nyttOmrade, ref: ref, linje: linje.namn, typ: linje.typ, mot: vi.mot, start: tur.start, folj: akMed)
        folj = nil
        omrade = nyttOmrade
    }

    /// Uppgraderar ett valt/följt tidtabellsfordon ("t123") till dess riktiga
    /// live-ref så snart realtiden för området har vaknat.
    func uppgraderaTillLive() {
        guard visarLive, case .vagn(let id) = valt, id.hasPrefix("t"),
              let ti = Int(id.dropFirst()),
              let lv = live.values.first(where: { $0.tur == ti }) else { return }
        let foljde = folj == id
        valt = .vagn(lv.ref)
        if foljde { folj = lv.ref }
    }

    /// Tvärtom: när man spolar, eller när realtiden tystnar, är det fortfarande
    /// samma vagn man har valt eller åker med, nu enligt tidtabellen.
    func behallVagnen() {
        guard case .vagn(let id) = valt, let v = live[id], let dag, v.tur >= 0, v.tur < dag.turer.count else { return }
        let foljde = folj == id, ny = "t\(v.tur)"
        valt = .vagn(ny)
        if foljde { folj = ny }
    }

    private func avslutaFortsattning() {
        guard let f = vantandeFortsattning, let dag else { return }
        // 1. Försök hitta exakt samma fordon via Västtrafiks ref i realtid.
        if visarLive, let ref = f.ref, let lv = live[ref] {
            if lv.tur >= 0, lv.tur < dag.turer.count {
                let l = dag.linjer[dag.turer[lv.tur].linje]
                if !filter.syns(l) { tillfalligt("\(l.namn) är dold i filtret.") }
            }
            vantandeFortsattning = nil
            valt = .vagn(ref)
            if f.folj { akMed(ref) } else if let lg = lage(av: ref, t: nu()) {
                flygTill(CGRect(x: lg.xy.x - 80, y: lg.xy.y - 80, width: 160, height: 160), maxK: 1.8)
            }
            return
        }
        // 2. Matcha på linje, destination (riktning) och starttid i tidtabellen.
        let t = nu(), mal = f.mot.lowercased()
        let kandidater = dag.turer.filter { tur in
            return f.stammer(med: dag.linjer[tur.linje])
                && abs(tur.start - f.start) < 120
                && t >= tur.start - 60 && t <= tur.slut + 300
        }
        let bast = kandidater.min { a, b in
            let am = dag.namn[a.mot].lowercased(), bm = dag.namn[b.mot].lowercased()
            let aRatt = !mal.isEmpty && (am.hasPrefix(mal) || mal.hasPrefix(am))
            let bRatt = !mal.isEmpty && (bm.hasPrefix(mal) || mal.hasPrefix(bm))
            if aRatt != bRatt { return aRatt }
            return abs(a.start - f.start) < abs(b.start - f.start)
        }
        if let tur = bast {
            let l = dag.linjer[tur.linje]
            if !filter.syns(l) { tillfalligt("\(l.namn) är dold i filtret.") }
            let liveId = visarLive ? live.values.first { $0.tur == tur.index }?.ref : nil
            let id = liveId ?? "t\(tur.index)"
            vantandeFortsattning = nil
            valt = .vagn(id)
            if f.folj { akMed(id) } else if let lg = lage(av: id, t: t) {
                flygTill(CGRect(x: lg.xy.x - 80, y: lg.xy.y - 80, width: 160, height: 160), maxK: 1.8)
            }
        } else if liveHamtad != nil {
            vantandeFortsattning = nil
        }
    }

    /// Nästa hållplats längs turen som ligger utanför nuvarande karta (om någon).
    func nastaUtanfor(_ tur: Tur, t: Double, f: Double) -> String? {
        guard let dag else { return nil }
        let tt = t - f, n = tur.stopp.count
        let nasta = tt < tur.start ? 0 : (0..<n).first { tt <= tur.avg[$0] } ?? (n - 1)
        for i in nasta..<n {
            let namn = dag.namn[tur.stopp[i]]
            if !dag.stationer.contains(where: { $0.namn == namn }) { return namn }
        }
        return nil
    }

    // MARK: Åk med

    /// Var vagnen med id är vid tiden t: en tur ur tidtabellen ("t" och dess
    /// nummer) eller en vagn från realtiden.
    func lage(av id: String, t: Double) -> Lage? {
        guard let dag else { return nil }
        if id.hasPrefix("t"), let i = Int(id.dropFirst()), i >= 0, i < dag.turer.count { return dag.lage(dag.turer[i], t) }
        guard visarLive, let v = live[id], v.tur >= 0, v.tur < dag.turer.count else { return nil }
        let tur = dag.turer[v.tur]
        return dag.lage(tur, min(tur.slut, max(tur.start, t - v.fVisad)))
    }

    /// Åk med vagnen (eller sluta, med nil): kartan flyger dit och följer den sedan.
    func akMed(_ id: String?) {
        folj = id
        haptik += 1
        guard let id, let lg = lage(av: id, t: nu()) else { return }
        Ljud.signal(sparvagn: fordonstyp(id) == .sparvagn)
        flygTill(CGRect(x: lg.xy.x - 60, y: lg.xy.y - 60, width: 120, height: 120), maxK: 2.2)
    }

    private func fordonstyp(_ id: String) -> Fordonstyp? {
        guard let dag else { return nil }
        guard let i = id.hasPrefix("t") ? Int(id.dropFirst()) : live[id]?.tur, i >= 0, i < dag.turer.count else { return nil }
        return dag.linjer[dag.turer[i].linje].typ
    }

    /// Kartan glider efter vagnen, och klockan ringer när den lämnar en hållplats.
    /// Lämnar vagnen kartan (t.ex. ett tåg över kommungränsen) hoppar appen
    /// automatiskt vidare till nästa karta och fortsätter följa. När turen är
    /// slut, eller vagnen har varit borta en stund, slutar man åka med, så att
    /// skärmen får släckas.
    private func borjaFolja() {
        foljning?.cancel()
        guard let id = folj else { return }
        let sparvagn = fordonstyp(id) == .sparvagn
        foljning = Task { @MainActor in
            var stod: Bool?
            var sokteByte = false
            var senastIgang = Date()
            while !Task.isCancelled, folj == id {
                let t = nu()
                if let vi = vagnInfo(id), vi.tur.map({ t - vi.f <= $0.slut }) ?? true {
                    senastIgang = Date()
                } else if Date().timeIntervalSince(senastIgang) > foljTalamod {
                    folj = nil
                    return
                }
                if let lg = lage(av: id, t: t) {
                    sokteByte = false
                    let star = lg.star != nil
                    if stod == true && !star { Ljud.signal(sparvagn: sparvagn) }
                    stod = star
                    if !pekar && Date() > flygerTill && storlek.width > 0 {
                        let w = storlek.width, h = storlek.height, bred = w >= 700, kort = valt != nil
                        let mal = CGPoint(x: bred && kort ? (440 + w) / 2 : w / 2, y: kort && !bred ? h * 0.42 : h / 2)
                        var ny = vy
                        ny.x += (lg.xy.x - mal.x / vy.k - vy.x) * 0.06
                        ny.y += (lg.xy.y - mal.y / vy.k - vy.y) * 0.06
                        vy = begransa(ny)
                    }
                } else if !sokteByte, let vi = vagnInfo(id), let tur = vi.tur,
                          t - vi.f >= tur.start && t - vi.f < tur.slut - 15,
                          let nasta = nastaUtanfor(tur, t: t, f: vi.f) {
                    sokteByte = true
                    let kandidater = await sokOmrade(for: nasta, slag: vi.linje?.typ, linje: vi.linje?.namn)
                    if let nytt = kandidater.first, folj == id {
                        tillfalligt("Följer vidare i \(nytt.visningsnamn)")
                        bytaOchFolj(till: nytt.nyckel, vagnId: id, akMed: true)
                        return
                    }
                }
                try? await Task.sleep(nanoseconds: 16_000_000)
            }
        }
    }

    // MARK: Vagnarna

    /// Vagnarna på kartan vid tiden t. Anropas för varje bild som ritas.
    func fordon(_ t: Double, nu d: Date) -> [Fordon] {
        guard let dag else { return [] }
        let dt = min(1, max(0, d.timeIntervalSince(senastRuta)))
        senastRuta = d
        var lista: [Fordon] = []
        if visarLive {
            for (ref, var v) in live where filter.syns(v.linje, i: dag) {
                if v.tur >= 0, v.tur < dag.turer.count {
                    // takt är hur fort den visade förseningen ändras: 1 = vagnen står still,
                    // -2 = tre gånger fortare. Den ändras gradvis, så att vagnen bromsar mjukt.
                    let diff = v.fMal - v.fVisad
                    if abs(diff) > 300 { v.fVisad = v.fMal; v.takt = 0 } else {
                        let mal = max(-2, min(1, diff / 4))
                        v.takt += max(-0.8 * dt, min(0.8 * dt, mal - v.takt))
                        v.fVisad += v.takt * dt
                    }
                    live[ref] = v
                    let tur = dag.turer[v.tur]
                    if let lg = dag.lage(tur, min(tur.slut, max(tur.start, t - v.fVisad))) {
                        lista.append(Fordon(id: ref, linje: tur.linje, xy: lg.xy, sen: v.fMal, tur: tur, lage: lg, los: false))
                    }
                } else if let n = v.nara, let s = dag.stationer.first(where: { $0.namn == n }) {
                    let li = dag.linjer.firstIndex { $0.namn == v.linje } ?? -1
                    lista.append(Fordon(id: ref, linje: li, xy: s.p, sen: 0, tur: nil, lage: nil, los: true))
                }
            }
        } else {
            for tur in dag.turer where t >= tur.start && t <= tur.slut && filter.syns(dag.linjer[tur.linje]) {
                if let lg = dag.lage(tur, t) {
                    lista.append(Fordon(id: "t\(tur.index)", linje: tur.linje, xy: lg.xy, sen: 0, tur: tur, lage: lg, los: false))
                }
            }
        }
        antalUte = lista.count
        return lista
    }

    struct VagnInfo {
        let linje: Linje?
        let tur: Tur?
        let f: Double
        let mot: String
        /// Tåg som går längre än tidtabellen räcker: dit det egentligen ska.
        let vidare: String?
        let live: Bool
        let nara: String?
    }

    func vagnInfo(_ id: String) -> VagnInfo? {
        guard let dag else { return nil }
        if id.hasPrefix("t"), let i = Int(id.dropFirst()), i >= 0, i < dag.turer.count {
            let tur = dag.turer[i]
            return VagnInfo(linje: dag.linjer[tur.linje], tur: tur, f: 0, mot: dag.namn[tur.mot], vidare: nil, live: false, nara: nil)
        }
        guard visarLive, let v = live[id] else { return nil }
        let tur = v.tur >= 0 && v.tur < dag.turer.count ? dag.turer[v.tur] : nil
        let mot = mot(tur, live: v), sista = tur.map { dag.namn[$0.mot] } ?? mot
        return VagnInfo(linje: tur.map { dag.linjer[$0.linje] } ?? dag.linje(v.linje), tur: tur, f: v.fMal, mot: mot,
                        vidare: sista.hasPrefix(mot) || mot.hasPrefix(sista) ? nil : mot, live: true, nara: v.nara)
    }

    /// Vart en tur går. Tågen går ofta längre än Västtrafiks tidtabell räcker,
    /// som Öresundståget till Malmö, så för dem gäller skylten från realtiden.
    func mot(_ tur: Tur?, live v: LiveVagn?) -> String {
        let skylt = v?.mot.map(Self.rensa) ?? ""
        guard let dag, let tur else { return skylt }
        return dag.linjer[tur.linje].typ == .tag && !skylt.isEmpty ? skylt : dag.namn[tur.mot]
    }

    /// Bussarnas skylt i realtiden har ofta ", Påstigning fram" efter målet.
    static func rensa(_ skylt: String) -> String {
        skylt.components(separatedBy: ", ").filter { !$0.hasPrefix("Påstigning") }.joined(separator: ", ")
    }

    /// Vad fordonet är, i ord.
    func typnamn(_ l: Linje) -> String {
        switch l.typ {
        case .sparvagn: return "Spårvagn"
        case .buss: return "Buss"
        case .tag: return l.namn == "Öresund" ? "Öresundståg" : "Tåg"
        case .bat: return "Båt"
        }
    }

    /// Avgångarna från en hållplats de närmaste fonster sekunderna, med
    /// förseningar när realtiden är igång.
    func avgangar(_ namn: String, t: Double, fonster: Double = 3600) -> [Avgang] {
        guard let dag else { return [] }
        let live_ = visarLive
        var perTur: [Int: LiveVagn] = [:]
        if live_ { for v in live.values where v.tur >= 0 { perTur[v.tur] = v } }
        var lista: [Avgang] = []
        for (ti, i) in dag.avgangar[namn] ?? [] {
            let tur = dag.turer[ti]
            if !filter.syns(dag.linjer[tur.linje]) { continue }
            var f = 0.0, id = "t\(ti)", arLive = false, v: LiveVagn?
            if live_ {
                if let lv = perTur[ti] { f = lv.fMal; id = lv.ref; arLive = true; v = lv }
                // Ej ute i realtid: turer som inte har startat än, och turer som är
                // utanför kartan, där inga positioner hämtas (tåg på väg in i området).
                else if tur.avg[i] < t - 120 || (tur.start < t && dag.lage(tur, t) != nil) { continue }
            }
            let avg = tur.avg[i] + f
            if avg < t - 20 || avg > t + fonster { continue }
            lista.append(Avgang(id: id, tur: ti, linje: dag.linjer[tur.linje], mot: mot(tur, live: v), tid: avg, sen: f, live: arLive))
        }
        return lista.sorted { $0.tid < $1.tid }
    }

    /// En avgång på tavlan: visa vagnen och flyg dit, om den syns på kartan.
    func valjAvgang(_ a: Avgang, t: Double) {
        valt = .vagn(a.id)
        haptik += 1
        guard let dag, a.tur >= 0, a.tur < dag.turer.count else { return }
        let tur = dag.turer[a.tur]
        if let lg = dag.lage(tur, min(tur.slut, max(tur.start, t - a.sen))) {
            flygTill(CGRect(x: lg.xy.x - 80, y: lg.xy.y - 80, width: 160, height: 160), maxK: 1.2)
        }
    }

    // MARK: Tryck

    /// En vagn mitt under fingret går först, sedan ett hållplatsnamn, sedan en
    /// vagn en bit bort och sist den närmaste hållplatsen. Returnerar true om
    /// något träffades.
    @discardableResult
    func tryck(_ p: CGPoint) -> Bool {
        // Triangeln vid en störning hör till hållplatsen, även när en vagn står där.
        for m in storningsmarken {
            let q = marke(m.station.p, vy: vy).mitt
            if hypot(q.x - p.x, q.y - p.y) < 15 { valt = .hallplats(m.station.namn); haptik += 1; ovanKortet(p); return true }
        }
        var bast: Fordon?, bd = 26.0
        for f in synliga {
            let d = avstand(f, till: p)
            if d < bd { bd = d; bast = f }
        }
        if let b = bast, bd < 16 { valjVagn(b.id, vid: p); return true }
        if let namn = namnVid(p) { valt = .hallplats(namn); haptik += 1; ovanKortet(p); return true }
        if let b = bast { valjVagn(b.id, vid: p); return true }
        if let dag {
            var namn: String?, bd2 = max(22, 9 * vy.k)
            for s in dag.stationer where !s.namn.contains("Vändslinga") && !filter.gomd(hallplats: s.namn, i: dag) {
                let q = skarm(s.p), d = hypot(q.x - p.x, q.y - p.y)
                if d < bd2 { bd2 = d; namn = s.namn }
            }
            if let namn { valt = .hallplats(namn); haptik += 1; ovanKortet(p); return true }
        }
        valt = nil
        return false
    }

    func valjVagn(_ id: String, vid p: CGPoint) {
        valt = .vagn(id)
        haptik += 1
        ovanKortet(p)
        provaUppdrag(id, vid: p)
    }

    /// Hur långt från punkten p på skärmen fordonet är. Inzoomat ritas det som ett
    /// riktigt fordon bakom fronten, och ett tåg är långt, så då räknas hela kroppen.
    private func avstand(_ f: Fordon, till p: CGPoint) -> Double {
        let s = skarm(f.xy), front = hypot(s.x - p.x, s.y - p.y)
        guard let dag, let tur = f.tur, let lg = f.lage, !f.los, f.linje >= 0, f.linje < dag.linjer.count else { return front }
        let l = dag.linjer[f.linje]
        guard vy.k >= 0.9 || markerad == l.namn else { return front }
        let form = Form.av(l.typ), langd = max(form.min, form.skala * vy.k) / vy.k
        var bast = front
        for i in 1...8 {
            let q = skarm(dag.bakom(tur, k: lg.k, s: lg.s, d: langd * Double(i) / 8))
            bast = min(bast, hypot(q.x - p.x, q.y - p.y))
        }
        return bast
    }

    /// På en smal skärm täcker kortet nedre halvan; det man tryckt på där
    /// flyttas upp så att det syns ovanför kortet.
    func ovanKortet(_ p: CGPoint) {
        guard storlek.width < 700, p.y > storlek.height * 0.48 else { return }
        animera(till: Vy(x: vy.x, y: vy.y + (p.y - storlek.height * 0.36) / vy.k, k: vy.k))
    }

    /// Hållplatsnamnet under punkten p på skärmen, bland de namn som syns.
    private func namnVid(_ p: CGPoint) -> String? {
        guard let karta else { return nil }
        let q = CGPoint(x: vy.x + p.x / vy.k, y: vy.y + p.y / vy.k), marginal = 8 / vy.k
        return karta.namn.first { n in
            n.storlek * vy.k >= 6 && !n.namn.isEmpty && !n.namn.contains("Vändslinga") && !(dag.map { filter.gomd(hallplats: n.namn, i: $0) } ?? false)
                && n.ruta.insetBy(dx: -marginal, dy: -marginal).contains(q)
        }?.namn
    }

    func valjLinje(_ namn: String) {
        markerad = markerad == namn ? nil : namn
        haptik += 1
        if let m = markerad, let r = dag?.linjeRuta[m] { folj = nil; flygTill(r, maxK: 2.5) }
    }

    // MARK: Min position

    /// Ett meddelande överst som försvinner av sig självt efter några sekunder.
    func tillfalligt(_ text: String) {
        platsMeddelande = text
        Task {
            try? await Task.sleep(for: .seconds(3.5))
            if platsMeddelande == text { platsMeddelande = nil }
        }
    }

    func hittaMig() {
        Telemetri.signal("Plats.hitta")
        platsMeddelande = "Letar efter dig"
        plats.hamta { [weak self] svar in
            Task { @MainActor in
                guard let self else { return }
                switch svar {
                case .failure:
                    self.platsMeddelande = "Appen får inte veta var du är. Det går att ändra under Inställningar, Vagnkollen, Plats."
                case .success(let p):
                    await self.hittad(p)
                }
            }
        }
    }

    private func narmast(_ p: CLLocation, i dag: Dag) -> (namn: String, avstand: Double)? {
        dag.geo.map { g in (namn: g.namn, avstand: p.distance(from: CLLocation(latitude: g.lat, longitude: g.lon))) }
            .min { $0.avstand < $1.avstand }
    }

    /// Avstånd i meter från en koordinat till en områdesruta [syd, väst, nord, öst].
    private static func avstand(_ p: CLLocation, till ruta: [Double]) -> Double {
        guard ruta.count == 4 else { return .infinity }
        let lat = min(max(p.coordinate.latitude, ruta[0]), ruta[2])
        let lon = min(max(p.coordinate.longitude, ruta[1]), ruta[3])
        return p.distance(from: CLLocation(latitude: lat, longitude: lon))
    }

    /// Är man långt från hållplatserna i området kollas områdenas rutor direkt
    /// lokalt (eller via /api/hitta) utan att ladda ner några andra tidtabeller.
    private func hittad(_ p: CLLocation) async {
        guard let dag else { vantandePosition = p; return }
        let har = narmast(p, i: dag)
        if (har?.avstand ?? .infinity) > 3000 {
            if !dag.omradeRutor.isEmpty {
                var bastNyckel: String?
                var bastAvstand = Double.infinity
                var bastMitt = Double.infinity
                for (nyckel, r) in dag.omradeRutor where nyckel != omrade && nyckel != "tag" && r.count == 4 {
                    let avst = Self.avstand(p, till: r)
                    guard avst < 5000 else { continue }
                    let mitt = p.distance(from: CLLocation(latitude: (r[0] + r[2]) / 2, longitude: (r[1] + r[3]) / 2))
                    if avst < bastAvstand || (avst == bastAvstand && mitt < bastMitt) {
                        bastNyckel = nyckel
                        bastAvstand = avst
                        bastMitt = mitt
                    }
                }
                if let nyckel = bastNyckel, bastAvstand < (har?.avstand ?? .infinity) {
                    vantandePosition = p
                    omrade = nyckel
                    return
                }
            } else {
                let nara = await Server.hitta([
                    "lat": String(format: "%.5f", p.coordinate.latitude),
                    "lon": String(format: "%.5f", p.coordinate.longitude),
                ])
                if let forsta = nara.first, forsta.nyckel != omrade {
                    vantandePosition = p
                    omrade = forsta.nyckel
                    return
                }
            }
        }
        visaPosition(p)
    }

    private func visaPosition(_ p: CLLocation) {
        guard let dag, let n = narmast(p, i: dag), let s = dag.stationer.first(where: { $0.namn == n.namn }) else {
            platsMeddelande = "Hittade ingen hållplats."
            return
        }
        minPosition = n.namn
        if n.avstand > 3000 {
            let km = Int((n.avstand / 1000).rounded()).formatted(.number.locale(Locale(identifier: "sv_SE")))
            platsMeddelande = "Närmast är \(n.namn), \(km) km bort."
        } else {
            platsMeddelande = nil
        }
        let k = max(vy.k, 2.2)
        animera(till: begransa(Vy(x: s.p.x - storlek.width / 2 / k, y: s.p.y - storlek.height * 0.35 / k, k: k)))
        valt = .hallplats(n.namn)
    }
}

/// Telefonens position, en gång när den behövs.
final class Plats: NSObject, CLLocationManagerDelegate {
    private let hanterare = CLLocationManager()
    private var svar: ((Result<CLLocation, Error>) -> Void)?

    enum Fel: Error { case nekad }

    override init() {
        super.init()
        hanterare.delegate = self
        hanterare.desiredAccuracy = kCLLocationAccuracyHundredMeters
    }

    func hamta(_ klar: @escaping (Result<CLLocation, Error>) -> Void) {
        svar = klar
        switch hanterare.authorizationStatus {
        case .notDetermined: hanterare.requestWhenInUseAuthorization()
        case .denied, .restricted: svara(.failure(Fel.nekad))
        default: hanterare.requestLocation()
        }
    }

    private func svara(_ r: Result<CLLocation, Error>) {
        let s = svar
        svar = nil
        s?(r)
    }

    func locationManagerDidChangeAuthorization(_ m: CLLocationManager) {
        guard svar != nil else { return }
        switch m.authorizationStatus {
        case .authorizedWhenInUse, .authorizedAlways: m.requestLocation()
        case .denied, .restricted: svara(.failure(Fel.nekad))
        default: break
        }
    }

    func locationManager(_ m: CLLocationManager, didUpdateLocations platser: [CLLocation]) {
        if let p = platser.last { svara(.success(p)) }
    }

    func locationManager(_ m: CLLocationManager, didFailWithError error: Error) {
        svara(.failure(error))
    }
}
