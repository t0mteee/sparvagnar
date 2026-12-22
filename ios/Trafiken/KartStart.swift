import SwiftUI
import StoreKit

struct TidtabellsMarke: View {
    @Environment(AppModell.self) private var app
    var body: some View {
        Label("Tidtabell", systemImage: "clock")
            .font(.caption2.weight(.medium))
            .foregroundStyle(app.tema.muted)
            .fixedSize()
    }
}

struct KartStart: View {
    @Environment(AppModell.self) private var app
    @AppStorage("karttipsStangt") private var stangt = false
    @State private var vald: String?
    @State private var kompakt = false

    var body: some View {
        if let dag = app.dag {
            let namn = app.favoriter.filter { n in dag.stationer.contains { $0.namn == n } }
            if let forsta = namn.first {
                let aktuell = vald.flatMap { namn.contains($0) ? $0 : nil } ?? forsta
                VStack(spacing: 0) {
                    HStack(spacing: 4) {
                        Button { app.oppnaHallplats(aktuell) } label: {
                            HStack(spacing: 8) {
                                Image(systemName: "star.fill").foregroundStyle(app.tema.signal)
                                Text(aktuell).font(.headline).lineLimit(1)
                                Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(app.tema.muted)
                            }.frame(minHeight: 44)
                        }
                        Spacer(minLength: 0)
                        if namn.count > 1 {
                            Button { flytta(1, aktuell, namn) } label: {
                                Text("\((namn.firstIndex(of: aktuell) ?? 0) + 1) / \(namn.count)")
                                    .font(.caption.monospacedDigit()).frame(minWidth: 44, minHeight: 44)
                            }.accessibilityLabel("Nästa favorit")
                        }
                        Button { withAnimation { kompakt.toggle() } } label: {
                            Image(systemName: kompakt ? "chevron.up" : "chevron.down")
                                .font(.subheadline.bold()).frame(width: 44, height: 44).contentShape(Rectangle())
                        }.accessibilityLabel(kompakt ? "Visa avgångar" : "Minimera avgångar")
                    }
                    if !kompakt {
                        TimelineView(.periodic(from: .now, by: 5)) { tl in
                            let t = app.nu(tl.date)
                            let lista = app.avgangar(aktuell, t: t, fonster: 6 * 3600)
                            if lista.isEmpty {
                                Text(app.filter.gomd(hallplats: aktuell, i: dag) ? "Hållplatsen är dold av filtret." : "Inga fler avgångar inom sex timmar.")
                                    .font(.subheadline).foregroundStyle(app.tema.muted).padding(.bottom, 10)
                            } else {
                                Button { app.oppnaHallplats(aktuell) } label: {
                                    VStack(spacing: 6) {
                                        ForEach(lista.prefix(2)) { a in
                                            HStack(spacing: 8) {
                                                Bricka(linje: a.linje, storlek: 14)
                                                Text(a.mot).lineLimit(1)
                                                Spacer(minLength: 2)
                                                if !a.live { TidtabellsMarke() }
                                                Text(a.tid - t > 1200 ? Tid.klocka(a.tid) : Tid.om(a.tid, fran: t))
                                                    .monospacedDigit().bold().fixedSize()
                                                    .foregroundStyle(a.live ? app.tema.live : app.tema.text)
                                            }
                                            .accessibilityElement(children: .ignore)
                                            .accessibilityLabel(a.upplast(t))
                                        }
                                    }.font(.subheadline).padding(.bottom, 12).contentShape(Rectangle())
                                }
                            }
                        }
                    }
                }
                .buttonStyle(.plain)
                .foregroundStyle(app.tema.text)
                .padding(.leading, 14).padding(.trailing, 10)
                .frame(maxWidth: 430)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 19))
                .shadow(color: .black.opacity(0.12), radius: 8, y: 2)
                .simultaneousGesture(DragGesture(minimumDistance: 24).onEnded { v in
                    let d = v.translation
                    if abs(d.width) > abs(d.height) { flytta(d.width < 0 ? 1 : -1, aktuell, namn) }
                })
                .accessibilityAdjustableAction { riktning in flytta(riktning == .increment ? 1 : -1, aktuell, namn) }
                .onAppear { stangt = true }
            } else if !stangt {
                HStack {
                    Image(systemName: "hand.tap.fill").foregroundStyle(app.tema.signal)
                    Text("Tryck på ett fordon eller en hållplats på kartan.").font(.subheadline)
                    Spacer(minLength: 0)
                    Button { stangt = true } label: {
                        Image(systemName: "xmark").frame(width: 44, height: 44)
                    }.accessibilityLabel("Stäng tips")
                }
                .padding(.leading, 14).padding(.vertical, 4)
                .foregroundStyle(app.tema.text).frame(maxWidth: 430)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
            } else if app.visaFakta {
                FaktaRad()
            }
        }
    }

    private func flytta(_ steg: Int, _ aktuell: String, _ namn: [String]) {
        guard namn.count > 1, let i = namn.firstIndex(of: aktuell) else { return }
        vald = namn[(i + steg + namn.count) % namn.count]
        app.haptik += 1
    }
}

/// Fråga högst en gång per version, efter att en resplan har öppnats och stängts.
@MainActor final class Omdome {
    private let defaults = UserDefaults.standard
    private var dagar: Int { defaults.integer(forKey: "aktivaDagar") }
    private var version: String { Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "" }

    func registreraDag() {
        let idag = Calendar.current.startOfDay(for: Date())
        guard defaults.object(forKey: "senasteAktivaDag") as? Date != idag else { return }
        defaults.set(idag, forKey: "senasteAktivaDag")
        defaults.set(dagar + 1, forKey: "aktivaDagar")
    }

    func kanFraga() -> Bool {
        guard dagar >= 5, defaults.string(forKey: "betygVersion") != version else { return false }
        defaults.set(version, forKey: "betygVersion")
        return true
    }
}

struct Betygsfraga: ViewModifier {
    @Environment(AppModell.self) private var app
    @Environment(Resplan.self) private var plan
    @Environment(\.requestReview) private var beOmBetyg
    @Environment(\.scenePhase) private var fas
    let omdome: Omdome
    @State private var visatResa = false

    func body(content: Content) -> some View {
        content
            .onChange(of: plan.valt?.id) { _, id in
                if id != nil && app.valt == .resa { visatResa = true }
            }
            .task(id: app.valt) {
                guard app.valt == nil, visatResa else { return }
                visatResa = false
                try? await Task.sleep(for: .seconds(2))
                guard !Task.isCancelled, fas == .active, !app.pekar, omdome.kanFraga() else { return }
                beOmBetyg()
            }
    }
}
