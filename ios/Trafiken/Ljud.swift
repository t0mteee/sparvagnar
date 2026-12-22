import AVFoundation

/// Spårvagnsklockan, ding-ding, och en tuta för bussar, tåg och båtar. Samma
/// ljud som sidan (web/index.html, ding), räknat fram i appen. Ljudet blandas
/// med annat och tystnar när telefonen står på ljudlöst.
@MainActor
enum Ljud {
    private static let takt = 44100.0
    private static var spelare: AVAudioPlayer?
    private static let klocka = wav(ding(antal: 2))
    private static let fanfar = wav(ding(antal: 3))
    private static let tuta = wav(tut(antal: 2))
    static var pa = true

    static func signal(sparvagn: Bool) { spela(sparvagn ? klocka : tuta) }

    /// Tre ringningar när man har klarat ett uppdrag.
    static func fira() { spela(fanfar) }

    private static func spela(_ ljud: Data) {
        guard pa else { return }
        try? AVAudioSession.sharedInstance().setCategory(.ambient)
        spelare = try? AVAudioPlayer(data: ljud)
        spelare?.play()
    }

    /// Klockan: deltoner som klingar av olika fort, 0,26 sekunder isär.
    private static func ding(antal: Int) -> [Double] {
        let toner: [(f: Double, g: Double, d: Double)] = [(1568, 0.16, 0.9), (3136, 0.05, 0.45), (4704, 0.03, 0.25), (784, 0.05, 1.1)]
        var ut = [Double](repeating: 0, count: Int(takt * (Double(antal - 1) * 0.26 + 1.2)))
        for n in 0..<antal {
            let s0 = Int(Double(n) * 0.26 * takt)
            for ton in toner {
                for i in 0..<Int(ton.d * takt) where s0 + i < ut.count {
                    let t = Double(i) / takt
                    let v = t < 0.004 ? ton.g * t / 0.004 : ton.g * pow(0.0001 / ton.g, (t - 0.004) / (ton.d - 0.004))
                    ut[s0 + i] += v * sin(2 * .pi * ton.f * t)
                }
            }
        }
        return ut
    }

    /// Tutan: två sågtandstoner samtidigt, dämpade över 1400 Hz, 0,3 sekunder isär.
    private static func tut(antal: Int) -> [Double] {
        var ut = [Double](repeating: 0, count: Int(takt * (Double(antal - 1) * 0.3 + 0.3)))
        for n in 0..<antal {
            let s0 = Int(Double(n) * 0.3 * takt)
            for f in [349.0, 440] {
                for i in 0..<Int(0.24 * takt) where s0 + i < ut.count {
                    let t = Double(i) / takt
                    let g = t < 0.02 ? 0.07 * t / 0.02 : t < 0.18 ? 0.07 : 0.07 * pow(0.0001 / 0.07, (t - 0.18) / 0.06)
                    var v = 0.0
                    for k in 1...Int(1400 / f) { v += (k % 2 == 1 ? 1 : -1) * sin(2 * .pi * Double(k) * f * t) / Double(k) }
                    ut[s0 + i] += g * v * 2 / .pi
                }
            }
        }
        return ut
    }

    /// Proven som en WAV-fil, 16 bitar mono, så starkt det går utan att slå i taket.
    private static func wav(_ prov: [Double]) -> Data {
        let topp = max(prov.map(abs).max() ?? 1, 0.0001)
        let pcm = prov.map { Int16(($0 / topp * 0.8 * 32767).rounded()) }
        var d = Data()
        func u32(_ v: UInt32) { withUnsafeBytes(of: v.littleEndian) { d.append(contentsOf: $0) } }
        func u16(_ v: UInt16) { withUnsafeBytes(of: v.littleEndian) { d.append(contentsOf: $0) } }
        let storlek = UInt32(pcm.count * 2)
        d.append(contentsOf: Array("RIFF".utf8)); u32(36 + storlek)
        d.append(contentsOf: Array("WAVEfmt ".utf8)); u32(16); u16(1); u16(1)
        u32(UInt32(takt)); u32(UInt32(takt) * 2); u16(2); u16(16)
        d.append(contentsOf: Array("data".utf8)); u32(storlek)
        pcm.withUnsafeBytes { d.append(contentsOf: $0) }
        return d
    }
}
