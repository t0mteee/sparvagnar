import SwiftUI
import UIKit
import XCTest
@testable import Trafiken

final class TrafikenTests: XCTestCase {
    private func dag() throws -> Dag {
        let data = Data("""
        {"dag":"2026-12-12","storlek":[100,100],
         "linjer":[{"namn":"5","farg":"#992233","text":"#ffffff"}],
         "namn":["Brunnsparken","Korsvägen"],"stationer":[[0,0,0],[1,40,40]],
         "hopp":[[0,0,40,40]],"turer":[[0,1,10000,[0],[0,1],[0,0,600,0]]],
         "omraden":[["goteborg","Göteborg"],["goteborg-buss","Göteborg, buss och båt"],["tag","Tåg i Västra Götaland"],["boras","Borås"]]}
        """.utf8)
        return Dag(try JSONDecoder().decode(DagJSON.self, from: data), omrade: "goteborg")
    }

    func testCentralenPaAnnanKarta() throws {
        let karta = try dag()
        for q in [" Göteborg C ", "gbg c", "centralstationen", "goteborg central"] {
            let traff = try XCTUnwrap(KartSok.sok(q, dag: karta).first)
            XCTAssertEqual(traff.namn, "Göteborg Central")
            XCTAssertEqual(traff.omrade.nyckel, "tag")
        }
    }

    func testLinjeOchLokaltStopp() throws {
        let karta = try dag()
        for q in ["5", "Linje 5"] {
            let traff = try XCTUnwrap(KartSok.sok(q, dag: karta).first)
            XCTAssertTrue(traff.linje)
            XCTAssertEqual(traff.omrade.nyckel, "goteborg")
        }
        XCTAssertEqual(KartSok.sok("korsva", dag: karta).first?.namn, "Korsvägen")
        XCTAssertTrue(KartSok.sok("   ", dag: karta).isEmpty)
    }

    @MainActor func testGammalPrognosForsvinnerFranKortOchTavla() throws {
        let app = AppModell()
        app.dag = try dag()
        app.live["vagn"] = LiveVagn(ref: "vagn", linje: "5", mot: nil, tur: 0, nara: nil,
                                    fMal: 180, fVisad: 180, takt: 0)
        app.liveHamtad = Date()
        XCTAssertEqual(app.vagnInfo("vagn")?.f, 180)
        XCTAssertEqual(app.avgangar("Brunnsparken", t: 9900).first?.tid, 10180)
        app.liveHamtad = Date().addingTimeInterval(-35)
        XCTAssertNil(app.vagnInfo("vagn"))
        XCTAssertNil(app.lage(av: "vagn", t: 10200))
        let avg = try XCTUnwrap(app.avgangar("Brunnsparken", t: 9900).first)
        XCTAssertFalse(avg.live)
        XCTAssertEqual(avg.tid, 10000)
    }

    @MainActor func testOmradesByteKrascharInteMedAldreTur() throws {
        let storData = Data("""
        {"dag":"2026-12-13","storlek":[100,100],
         "linjer":[{"namn":"Tåg","farg":"#0066aa","text":"#ffffff","typ":"tag"}],
         "namn":["A","B","C","D","Göteborg Central"],
         "stationer":[[0,0,0],[4,40,40]],
         "hopp":[[0,0,40,40]],"turer":[[0,4,10000,[0],[0,4],[0,0,600,0]]],
         "omraden":[["goteborg","Göteborg"],["goteborg-buss","Göteborg, buss och båt"]]}
        """.utf8)
        let storDag = Dag(try JSONDecoder().decode(DagJSON.self, from: storData), omrade: "goteborg-buss")
        let litenDag = try dag()

        XCTAssertEqual(OmradeVal(nyckel: "goteborg", namn: "Göteborg").visningsnamn, "Göteborg · Spårvagnar")
        XCTAssertEqual(OmradeVal(nyckel: "goteborg-buss", namn: "Göteborg, buss och båt").visningsnamn, "Göteborg · Buss & båt")
        XCTAssertEqual(OmradeVal(nyckel: OmradeVal.express, namn: "Göteborg, expressbussar").visningsnamn, "Göteborg · Expressbussar")

        let app = AppModell()
        app.omrade = "goteborg-buss"
        app.dag = storDag
        let avg = Avgang(id: "t0", tur: 999, linje: storDag.linjer[0], mot: "Göteborg Central", tid: 10000, sen: 0, live: false)
        app.dag = litenDag
        app.valjAvgang(avg, t: 10000)
        XCTAssertNil(app.vagnInfo("t999"))
        XCTAssertNil(app.lage(av: "t999", t: 10000))
    }

    func testTagetFoljsVidareMenAldrigSomBuss() {
        func linje(_ namn: String, _ typ: Fordonstyp) -> Linje {
            Linje(namn: namn, farg: .blue, text: .white, typ: typ, ljus: false, mork: false)
        }
        func foljer(_ namn: String, _ typ: Fordonstyp) -> Fortsattning {
            Fortsattning(malOmrade: "molndal", ref: nil, linje: namn, typ: typ, mot: "", start: 0, folj: true)
        }
        XCTAssertTrue(foljer("82", .tag).stammer(med: linje("Tåg", .tag)))
        XCTAssertTrue(foljer("Tåg", .tag).stammer(med: linje("82", .tag)))
        XCTAssertFalse(foljer("82", .tag).stammer(med: linje("82", .buss)))
        XCTAssertFalse(foljer("82", .tag).stammer(med: linje("83", .tag)))
        XCTAssertTrue(foljer("82", .buss).stammer(med: linje("82", .buss)))
        XCTAssertFalse(foljer("82", .buss).stammer(med: linje("Tåg", .tag)))
    }

    @MainActor func testUppgraderaTidtabellsValTillLive() throws {
        let app = AppModell()
        app.dag = try dag()
        app.valt = .vagn("t0")
        app.folj = "t0"
        app.live["live42"] = LiveVagn(ref: "live42", linje: "5", mot: "Korsvägen", tur: 0, nara: nil,
                                      fMal: 120, fVisad: 120, takt: 0)
        app.liveHamtad = Date()
        app.uppgraderaTillLive()
        XCTAssertEqual(app.valt, .vagn("live42"))
        XCTAssertEqual(app.folj, "live42")
    }

    @MainActor func testVagnenBehallsNarManSpolar() throws {
        let app = AppModell()
        app.dag = try dag()
        app.live["ab12"] = LiveVagn(ref: "ab12", linje: "5", mot: "Korsvägen", tur: 0, nara: nil,
                                    fMal: 120, fVisad: 120, takt: 0)
        app.liveHamtad = Date()
        app.valt = .vagn("ab12")
        app.folj = "ab12"
        app.stall(10200, fart: 1)
        XCTAssertEqual(app.valt, .vagn("t0"))
        XCTAssertEqual(app.folj, "t0")
        XCTAssertNotNil(app.vagnInfo("t0"))
        app.folj = nil
    }

    func testVitOchSvartLinjeFarKant() {
        func linje(ljus: Bool, mork: Bool) -> Linje {
            Linje(namn: "1", farg: Color(hex: "#ffffff"), text: Color(hex: "#0b1016"), typ: .sparvagn, ljus: ljus, mork: mork)
        }
        XCTAssertNotNil(linje(ljus: true, mork: false).kant(natt: false))
        XCTAssertNil(linje(ljus: true, mork: false).kant(natt: true))
        XCTAssertNotNil(linje(ljus: false, mork: true).kant(natt: true))
        XCTAssertNil(linje(ljus: false, mork: false).kant(natt: false))
    }

    @MainActor func testAkMedSlutarNarTurenArSlut() async throws {
        let app = AppModell()
        app.dag = try dag()
        app.foljTalamod = 0.3
        app.stall(10200, fart: 1)
        app.valt = .vagn("t0")
        app.folj = "t0"
        try await Task.sleep(nanoseconds: 700_000_000)
        XCTAssertEqual(app.folj, "t0")
        XCTAssertTrue(UIApplication.shared.isIdleTimerDisabled)
        app.stall(10700, fart: 1)       // turen är slut 10600
        try await Task.sleep(nanoseconds: 700_000_000)
        XCTAssertNil(app.folj)
        XCTAssertFalse(UIApplication.shared.isIdleTimerDisabled)
        XCTAssertEqual(app.valt, .vagn("t0"))
    }

    @MainActor func testEttMissatSvarStangerInteAvRealtiden() {
        let app = AppModell()
        app.liveHamtad = Date().addingTimeInterval(-10)
        app.liveFel = "Får ingen kontakt just nu."
        XCTAssertTrue(app.harLive)
        app.liveHamtad = Date().addingTimeInterval(-31)
        XCTAssertFalse(app.harLive)
    }

    private func storning(_ id: String, allvar: String = "vanlig", linjer: String = "", hpl: String = "", karta: String? = nil) throws -> Storning {
        let lista = { (s: String) in "[" + s.split(separator: ",").map { "\"\($0)\"" }.joined(separator: ",") + "]" }
        return try JSONDecoder().decode(Storning.self, from: Data("""
        {"id":"\(id)","allvar":"\(allvar)","rubrik":"R\(id)","text":"","fran":1,"till":null,
         "linjer":\(lista(linjer)),"hpl":\(lista(hpl)),"karta":\(lista(karta ?? hpl))}
        """.utf8))
    }

    @MainActor func testStorningarVidHallplatsOchVagn() throws {
        let app = AppModell()
        app.dag = try dag()
        app.storningar = [try storning("hela", allvar: "stor", linjer: "5"), try storning("start", linjer: "5", hpl: "Brunnsparken"),
                          try storning("slut", linjer: "5", hpl: "Korsvägen"), try storning("hiss", hpl: "Korsvägen"), try storning("annan", linjer: "9", hpl: "Korsvägen")]
        XCTAssertEqual(app.storningar(vid: "Brunnsparken").map(\.id), ["hela", "start"])
        XCTAssertEqual(app.storningar(vid: "Korsvägen").map(\.id), ["hela", "slut", "hiss", "annan"])
        // Vagnen har lämnat Brunnsparken: det som gäller där är inte längre viktigt för den.
        let vi = try XCTUnwrap(app.vagnInfo("t0"))
        XCTAssertEqual(app.storningar(for: vi, t: 9990).map(\.id), ["hela", "start", "slut"])
        XCTAssertEqual(app.storningar(for: vi, t: 10200).map(\.id), ["hela", "slut"])
        XCTAssertEqual(app.stordaLinjer, ["5"])
        // Spolar man gäller listan inte längre det man ser.
        app.stall(10000, fart: 1)
        XCTAssertTrue(app.aktuellaStorningar.isEmpty)
        XCTAssertTrue(app.storningsmarken.isEmpty)
    }

    @MainActor func testTryckPaTriangelnOppnarHallplatsen() throws {
        let app = AppModell()
        app.dag = try dag()
        app.storlek = CGSize(width: 390, height: 800)
        app.vy = Vy(x: 0, y: 0, k: 5)
        app.storningar = [try storning("slut", linjer: "5", hpl: "Korsvägen")]
        let m = try XCTUnwrap(app.storningsmarken.first)
        XCTAssertEqual(m.station.namn, "Korsvägen")
        app.synliga = [Fordon(id: "t0", linje: 0, xy: m.station.p, sen: 0, tur: nil, lage: nil, los: false)]
        XCTAssertTrue(app.tryck(app.marke(m.station.p, vy: app.vy).mitt))
        XCTAssertEqual(app.valt, .hallplats("Korsvägen"))
        XCTAssertTrue(app.tryck(CGPoint(x: 200, y: 200)))
        XCTAssertEqual(app.valt, .vagn("t0"))
    }

    @MainActor func testNarStorningenSlutar() {
        let nu = Date(timeIntervalSince1970: 1_797_930_000)      // 22 december 2026, 10:00 i Sverige
        XCTAssertEqual(AppModell.slutText(nil, nu: nu), "Tills vidare")
        XCTAssertEqual(AppModell.slutText(1_797_930_000 + 8 * 3600, nu: nu), "Till klockan 18:00")
        XCTAssertEqual(AppModell.slutText(1_797_930_000 + 15 * 3600, nu: nu), "Till 23 december")
    }

    func testResansKlockaArSvenskOchHar24Timmar() {
        XCTAssertEqual(ResTid.klocka("2026-12-22T22:05:00+01:00"), "22:05")
        XCTAssertEqual(ResTid.klocka("2026-07-01T20:05:00Z"), "22:05")
        XCTAssertEqual(ResTid.klocka(nil), "–")
    }

    @MainActor func testResansTagRitasLangsTagetsLinjeInteBussens() throws {
        let data = Data("""
        {"dag":"2026-12-22","storlek":[100,100],
         "linjer":[{"namn":"82","farg":"#992233","text":"#ffffff","typ":"buss"},{"namn":"Tåg","farg":"#0066aa","text":"#ffffff","typ":"tag"}],
         "namn":["A","B"],"stationer":[[0,0,0],[1,40,40]],
         "hopp":[[0,0,40,40],[0,0,0,40,40,40]],
         "turer":[[0,1,10000,[0],[0,1],[0,0,600,0]],[1,1,10000,[1],[0,1],[0,0,600,0]]]}
        """.utf8)
        let karta = Dag(try JSONDecoder().decode(DagJSON.self, from: data), omrade: "molndal")
        func fard(_ slag: String) throws -> ResDel {
            try JSONDecoder().decode(ResDel.self, from: Data("""
            {"typ":"fard","linje":"82","slag":"\(slag)","fran":"A","till":"B"}
            """.utf8))
        }
        XCTAssertEqual(ResLinje.vag(try fard("tag"), "A", "B", dag: karta)?.count, 3)
        XCTAssertEqual(ResLinje.vag(try fard("buss"), "A", "B", dag: karta)?.count, 2)
        XCTAssertNil(ResLinje.vag(try fard("sparvagn"), "A", "B", dag: karta))
    }

    // MARK: Uppdragen

    private func stad() throws -> Dag {
        let data = Data("""
        {"dag":"2026-12-22","storlek":[100,100],
         "linjer":[{"namn":"5","farg":"#992233","text":"#ffffff"},{"namn":"Öresund","farg":"#0066aa","text":"#ffffff","typ":"tag"}],
         "namn":["A","B"],"stationer":[[0,0,0],[1,40,40]],"hopp":[[0,0,40,40]],
         "turer":[[0,1,10000,[0],[0,1],[0,0,600,0]],[1,0,10000,[0],[0,1],[0,0,600,0]]]}
        """.utf8)
        return Dag(try JSONDecoder().decode(DagJSON.self, from: data), omrade: "molndal")
    }

    @MainActor func testUppdragenGarAttKlara() throws {
        let app = AppModell()
        app.dag = try stad()
        app.storlek = CGSize(width: 390, height: 800)
        app.stall(10300, fart: 0)
        app.vaxlaUppdrag()
        for _ in 0..<40 {
            let u = try XCTUnwrap(app.uppdrag)
            let ratt = u.linje == "5" ? "t0" : "t1", fel = u.linje == "5" ? "t1" : "t0"
            app.provaUppdrag(fel, vid: .zero)
            XCTAssertNil(app.uppdrag?.hittad)
            app.provaUppdrag(ratt, vid: .zero)
            XCTAssertEqual(app.uppdrag?.hittad, Uppdrag.Hittad(linje: u.linje, mot: u.linje == "5" ? "B" : "A"))
            XCTAssertNotNil(app.firande)
            app.nyttUppdrag()
            XCTAssertNotEqual(app.uppdrag?.linje, u.linje)      // inte samma två gånger i rad
        }
        app.vaxlaUppdrag()
        XCTAssertNil(app.uppdrag)
    }

    @MainActor func testUppdragUtanVagnarOchMedGomdLinje() throws {
        let app = AppModell()
        app.dag = try stad()
        app.stall(50000, fart: 0)
        app.vaxlaUppdrag()
        XCTAssertNil(app.uppdrag)
        XCTAssertEqual(app.platsMeddelande, "Inga spårvagnar eller tåg är ute just nu. Prova igen lite senare.")
        app.stall(10300, fart: 0)
        app.vaxlaUppdrag()
        let forsta = try XCTUnwrap(app.uppdrag), dag = try XCTUnwrap(app.dag)
        app.filter.vaxla(try XCTUnwrap(dag.linje(forsta.linje)))
        XCTAssertNotNil(app.uppdrag)
        XCTAssertNotEqual(app.uppdrag?.linje, forsta.linje)
        app.filter.visaAlla()
        app.omrade = app.omrade == "boras" ? "lerum" : "boras"
        XCTAssertNil(app.uppdrag)
    }

    func testUppdragetsText() {
        func text(_ linje: String, _ typ: Fordonstyp, _ mot: String? = nil) -> String { Uppdrag(linje: linje, typ: typ, mot: mot).text }
        XCTAssertEqual(text("5", .sparvagn), "Hitta en spårvagn på linje **5** och tryck på den.")
        XCTAssertEqual(text("X", .sparvagn), "Hitta en spårvagn på linje **X** och tryck på den.")
        XCTAssertEqual(text("82", .tag), "Hitta ett tåg på linje **82** och tryck på det.")
        XCTAssertEqual(text("Tåg", .tag), "Hitta ett **tåg** och tryck på det.")
        XCTAssertEqual(text("Öresund", .tag, "Malmö"), "Hitta ett Öresundståg som är på väg till **Malmö**.")
        XCTAssertEqual(text("Hönöfärjan", .bat), "Hitta **Hönöfärjan** och tryck på den.")
    }

    // MARK: Uppläsningen

    func testOrdenSomLasesUpp() throws {
        func linje(_ namn: String, _ typ: Fordonstyp) -> Linje { Linje(namn: namn, farg: .blue, text: .white, typ: typ, ljus: false, mork: false) }
        XCTAssertEqual(linje("5", .sparvagn).upplast, "Linje 5")
        XCTAssertEqual(linje("X", .sparvagn).upplast, "Linje X")
        XCTAssertEqual(linje("Öresund", .tag).upplast, "Öresund")
        let sen = Avgang(id: "a", tur: 0, linje: linje("5", .sparvagn), mot: "Torp", tid: 1240, sen: 180, live: true)
        XCTAssertEqual(sen.upplast(1000), "Linje 5 mot Torp, om 4 min, 3 min sen")
        XCTAssertEqual(sen.upplast(1230), "Linje 5 mot Torp, nu, 3 min sen")
        let senare = Avgang(id: "b", tur: 0, linje: linje("Tåg", .tag), mot: "Malmö", tid: 52_320, sen: 0, live: false)
        XCTAssertEqual(senare.upplast(1000), "Tåg mot Malmö, klockan 14:32, enligt tidtabellen")
    }

    @MainActor func testKartanLasesUpp() throws {
        let app = AppModell()
        let dag = try stad()
        app.dag = dag
        XCTAssertEqual(app.kartrost(), Kartrost())          // ingen karta än
        app.karta = Karta(try JSONDecoder().decode(KartaJSON.self, from: Data("""
        {"storlek":[100,100],"streck":[],"band":[],"prickar":[],"knutar":[],"kapslar":[],
         "namn":[[["A"],0,0,4,"start",false,"A"],[["B"],40,40,2,"start",false,"B"]]}
        """.utf8)))
        app.storlek = CGSize(width: 400, height: 800)
        app.vy = Vy(x: -10, y: -10, k: 2)
        app.stall(10300, fart: 0)
        // Två vagnar mitt på sträckan. Bara A har ett namn som är stort nog att läsa.
        let rost = app.kartrost()
        XCTAssertEqual(rost.sammanfattning, "2 spårvagnar och tåg och 1 hållplats syns")
        XCTAssertEqual(rost.punkter.map(\.text).sorted(), ["Hållplats A", "Spårvagn 5 mot B. Nästa hållplats B", "Öresundståg mot A. Nästa hållplats B"])
        XCTAssertTrue(rost.punkter.allSatisfy { CGRect(x: 0, y: 0, width: 400, height: 800).contains($0.p) })
        // Zoomar man in hörs fler hållplatser, och med en linje vald bara dess vagnar.
        app.vy = Vy(x: -10, y: -10, k: 4)
        app.markerad = "5"
        XCTAssertEqual(app.kartrost().punkter.map(\.text).sorted(), ["Hållplats A", "Hållplats B", "Spårvagn 5 mot B. Nästa hållplats B"])
        // Kortet öppnas som vid ett tryck, och uppdraget går att klara.
        app.markerad = nil
        app.uppdrag = Uppdrag(linje: "5", typ: .sparvagn, mot: nil)
        app.valj(try XCTUnwrap(app.kartrost().punkter.first { $0.valt == .vagn("t0") }))
        XCTAssertEqual(app.valt, .vagn("t0"))
        XCTAssertNotNil(app.uppdrag?.hittad)
        XCTAssertEqual(app.upplastRubrik("t0", try XCTUnwrap(app.vagnInfo("t0"))), "Spårvagn 5 mot B. Framme 02:56")
        XCTAssertEqual(app.upplastAntal, "2 spårvagnar och tåg är ute. ")
        app.valj(try XCTUnwrap(app.kartrost().punkter.first { $0.valt == .hallplats("A") }))
        XCTAssertEqual(app.valt, .hallplats("A"))
        // Utanför skärmen finns inget att läsa upp.
        app.vy = Vy(x: 5000, y: 5000, k: 4)
        XCTAssertEqual(app.kartrost().punkter, [])
        XCTAssertEqual(app.kartrost().sammanfattning, "Inga spårvagnar och tåg och inga hållplatser syns")
    }

    func testResanLasesUpp() throws {
        let f = try JSONDecoder().decode(ResForslag.self, from: Data("""
        {"avgang":"2026-12-22T13:35:00Z","avgangPlan":"2026-12-22T13:32:00Z","ankomst":"2026-12-22T13:58:00Z","ankomstPlan":"2026-12-22T13:58:00Z",
         "minuter":23,"byten":1,"installd":false,"delar":[]}
        """.utf8))
        XCTAssertEqual(f.upplast.hasPrefix("14:35 till 14:58, 23 min. 3 min sen."), true, f.upplast)
    }

    // MARK: Widgeten

    func testFavoriternaTillWidgetenBehallerOrdningen() {
        let namn = ["goteborg": "Göteborg", "boras": "Borås"]
        var sparat: [String: Any] = ["favoriter-goteborg": ["Korsvägen", "Brunnsparken"], "annat": 1]
        var lista = Favorit.alla(ur: sparat, forut: []) { namn[$0] }
        XCTAssertEqual(lista.map(\.id), ["goteborg|Korsvägen", "goteborg|Brunnsparken"])
        // En ny favorit på en karta som kommer före i alfabetet hamnar först; de andra ligger kvar.
        lista = [lista[1], lista[0]]
        sparat["favoriter-boras"] = ["Södra torget"]
        sparat["filter-goteborg"] = ["typer": ["buss"], "linjer": ["6", "11"]]
        let ny = Favorit.alla(ur: sparat, forut: lista) { _ in nil }
        XCTAssertEqual(ny.map(\.hallplats), ["Södra torget", "Brunnsparken", "Korsvägen"])
        XCTAssertEqual(ny.map(\.omradesnamn), ["", "Göteborg", "Göteborg"])      // namnet finns kvar utan karta
        XCTAssertEqual(ny[1].doldaLinjer, ["11", "6"])
        XCTAssertFalse(ny[1].visar(avgang("6", 0)))
        XCTAssertTrue(ny[0].visar(avgang("6", 0)))
    }

    func testLankenFranWidgeten() throws {
        let f = Favorit(omrade: "goteborg-buss", omradesnamn: "", hallplats: "Åkareplatsen, läge A+B & C")
        XCTAssertEqual(Favorit(lank: f.lank)?.id, f.id)
        XCTAssertEqual(Favorit(id: f.id)?.hallplats, f.hallplats)
        XCTAssertNil(Favorit(lank: try XCTUnwrap(URL(string: "vagnkollen://annat?omrade=x&namn=y"))))
        XCTAssertNil(Favorit(lank: try XCTUnwrap(URL(string: "https://example.se/hallplats?omrade=x&namn=y"))))
    }

    private func avgang(_ linje: String, _ tid: Double) -> WidgetAvgang {
        WidgetAvgang(linje: linje, farg: "#111111", text: "#ffffff", typ: "sparvagn", mot: "X", tid: tid, live: true)
    }

    func testWidgetenRaknarNed() {
        let nu = Date(timeIntervalSince1970: 1_797_930_000)          // 10:00
        let lista = [30, 240, 1300, 7200].map { avgang("5", nu.timeIntervalSince1970 + $0) }
        XCTAssertEqual(lista.map { Widgetplan.text($0, vid: nu) }, ["1 min", "4 min", "10:21", "12:00"])
        XCTAssertEqual(Widgetplan.text(lista[0], vid: nu.addingTimeInterval(20)), "nu")
        let tider = Widgetplan.tidpunkter(lista, fran: nu)
        XCTAssertEqual(tider.first, nu)
        XCTAssertEqual(tider, tider.sorted())
        XCTAssertEqual(tider.count, 61)                              // en timme, och när 12:00 har gått
        XCTAssertEqual(Widgetplan.kvar(lista, vid: tider[2]).count, 3)
        XCTAssertTrue(Widgetplan.kvar(lista, vid: tider[60]).isEmpty)
        XCTAssertEqual(Widgetplan.tidpunkter([], fran: nu), [nu])
        // Ofta när något går snart, sällan på natten.
        XCTAssertEqual(Widgetplan.nastaHamtning(lista, nu: nu).timeIntervalSince(nu), 25 * 60)
        XCTAssertEqual(Widgetplan.nastaHamtning([lista[3]], nu: nu).timeIntervalSince(nu), 75 * 60)
        XCTAssertEqual(Widgetplan.nastaHamtning([], nu: nu).timeIntervalSince(nu), 3600)
    }
}
