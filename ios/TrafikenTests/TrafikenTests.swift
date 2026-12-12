import XCTest
@testable import Trafiken

final class TrafikenTests: XCTestCase {
    private func dag() throws -> Dag {
        let data = Data("""
        {"dag":"2026-12-12","storlek":[100,100],
         "linjer":[{"namn":"5","farg":"#992233","text":"#ffffff"}],
         "namn":["Brunnsparken","Korsvägen"],"stationer":[[0,0,0],[1,40,40]],
         "hopp":[[0,0,40,40]],"turer":[[0,1,10000,[0],[0,1],[0,0,600,0]]],
         "omraden":[["goteborg","Göteborg"],["goteborg-buss","Göteborg, bussar och båtar"],["boras","Borås"]]}
        """.utf8)
        return Dag(try JSONDecoder().decode(DagJSON.self, from: data), omrade: "goteborg")
    }

    func testCentralenPaAnnanKarta() throws {
        let karta = try dag()
        for q in [" Göteborg C ", "gbg c", "centralstationen", "goteborg central"] {
            let traff = try XCTUnwrap(KartSok.sok(q, dag: karta).first)
            XCTAssertEqual(traff.namn, "Göteborg Central")
            XCTAssertEqual(traff.omrade.nyckel, "goteborg-buss")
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
}
