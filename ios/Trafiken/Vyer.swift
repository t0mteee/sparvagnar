import SwiftUI

@main
struct TrafikenApp: App {
    @State private var app = AppModell()
    @State private var resplan = Resplan()

    init() { Telemetri.starta() }

    var body: some Scene {
        WindowGroup {
            Huvudvy().environment(app).environment(resplan)
        }
    }
}

/// Kartan över hela skärmen, med paneler ovanpå och kortet längst ner.
struct Huvudvy: View {
    @Environment(AppModell.self) private var app
    @Environment(Resplan.self) private var resplan
    @Environment(\.scenePhase) private var fas
    @Environment(\.colorScheme) private var systemSchema
    @State private var yta: CGSize = .zero
    @State private var omdome = Omdome()

    var body: some View {
        // Bred skärm: kortet till vänster. Stor skärm: plats för både kortet och
        // dockan. Annars tar kortet dockans plats så länge det är öppet.
        let bred = yta.width >= 700, stor = bred && yta.height >= 700
        // Uppdraget kort fyller hela skärmen (på bred skärm hela vänsterkanten).
        let helskarm = app.valt != nil && app.kortStort
        // Uppdraget kort på en smal skärm får platsen som panelerna uppe tar.
        let utanTopp = helskarm && !bred
        ZStack(alignment: .top) {
            // Panelerna och kortet läses upp före allt som finns på kartan.
            KartVy().ignoresSafeArea()
                .accessibilitySortPriority(-1)
                .accessibilityHidden(utanTopp)
            VStack(spacing: 8) {
                if !utanTopp {
                    HStack(alignment: .top) {
                        VStack(alignment: .leading, spacing: 8) {
                            ToppPanel()
                            if let u = app.uppdrag { UppdragsKort(uppdrag: u).transition(.opacity) }
                        }
                        Spacer(minLength: 8)
                        Knappar()
                    }
                }
                if !utanTopp, let m = app.meddelande ?? app.platsMeddelande {
                    HStack(spacing: 8) {
                        if app.laddar && app.meddelande != nil {
                            ProgressView().controlSize(.small)
                        }
                        Text(m)
                            .font(.subheadline)
                            .foregroundStyle(app.tema.text)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
                    .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(app.tema.rule.opacity(0.6)))
                    .shadow(color: .black.opacity(0.08), radius: 6, y: 2)
                    .onTapGesture { app.platsMeddelande = nil }
                }
                Spacer(minLength: 0)
                if let v = app.valt {
                    let andel: Double = {
                        if stor { return 0.50 }
                        if app.folj != nil { return 0.27 }
                        if case .vagn = v { return 0.31 }
                        return 0.42
                    }()
                    KortPanel(valt: v, maxHojd: bred && !stor ? yta.height : yta.height * andel, fyll: helskarm)
                        .frame(maxWidth: bred ? 420 : 720)
                        .frame(maxWidth: .infinity, alignment: bred ? .leading : .center)
                        .layoutPriority(1)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
                if app.valt == nil || stor {
                    if app.valt == nil {
                        if let linje = app.markerad {
                            Varningar(lista: app.aktuellaStorningar.filter { $0.stor && $0.linjer.contains(linje) })
                                .frame(maxWidth: 430)
                            Button { app.markerad = nil } label: {
                                Label("Linje \(linje)", systemImage: "xmark.circle.fill")
                                    .font(.subheadline.bold()).padding(.horizontal, 16).frame(minHeight: 44)
                                    .background(.regularMaterial, in: Capsule())
                            }
                            .accessibilityLabel("Visa alla linjer")
                            .foregroundStyle(app.tema.text)
                        } else if yta.height > 520 {
                            KartStart()
                        }
                        SokRad()
                    }
                    if app.visaTid || app.visaLinjer { Docka() }
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .onGeometryChange(for: CGSize.self) { $0.size } action: { yta = $0 }
            FirandeVy().ignoresSafeArea()
        }
        .animation(.snappy(duration: 0.3), value: app.valt)
        .animation(.snappy(duration: 0.3), value: utanTopp)
        .animation(.snappy(duration: 0.3), value: app.uppdrag)
        .lasUpp(app.meddelande ?? app.platsMeddelande)
        .preferredColorScheme(app.temaVal.colorScheme)
        .sensoryFeedback(.selection, trigger: app.haptik)
        .sheet(item: Binding(get: { app.visadStorning }, set: { app.visadStorning = $0 })) { StorningsLista(val: $0).environment(app) }
        .onAppear { app.systemNatt = systemSchema == .dark; omdome.registreraDag() }
        .modifier(Betygsfraga(omdome: omdome))
        .onChange(of: systemSchema) { _, ny in app.systemNatt = ny == .dark }
        .onOpenURL { app.oppnaLank($0) }
        .task(id: app.omrade) { await app.ladda() }
        .task(id: app.omrade) { await app.liveLoop() }
        .onChange(of: fas) { _, ny in
            app.bakgrund(ny != .active)
            if ny == .active { omdome.registreraDag() }
            if ny == .background { app.uppdateraWidget() }
        }
    }
}

/// Uppe till vänster: slimmad panel med område, live-status och antal fordon.
/// När man spolar eller pausar i tiden växer den och visar klockan tydligt.
private struct ToppPanel: View {
    @Environment(AppModell.self) private var app

    var body: some View {
        let tema = app.tema
        VStack(alignment: .leading, spacing: 5) {
            if app.omraden.count > 1 { OmradesMeny() }
            TimelineView(.periodic(from: .now, by: app.foljer ? 1 : 0.25)) { tl in
                let t = app.nu(tl.date), ord = app.dag?.ord ?? (ental: "spårvagn", flera: "spårvagnar")
                VStack(alignment: .leading, spacing: 3) {
                    if !app.foljer {
                        Text(Tid.sekundklocka(t))
                            .font(.system(size: 26, weight: .semibold, design: .monospaced))
                            .foregroundStyle(tema.signal)
                    }
                    if app.dag == nil {
                        Text("Laddar tidtabell…")
                            .font(.subheadline)
                            .foregroundStyle(tema.muted)
                    } else {
                        HStack(spacing: 6) {
                            if app.visarLive {
                                Circle().fill(tema.live).frame(width: 8, height: 8)
                            }
                            (Text("\(app.antalUte) ").bold().foregroundColor(tema.signal)
                                + Text("\(app.antalUte == 1 ? ord.ental : ord.flera)"))
                                .font(.subheadline)
                                .foregroundStyle(tema.text)
                            Text("·").foregroundStyle(tema.muted)
                            Text(lage(tl.date))
                                .font(.caption.weight(.semibold))
                                .textCase(.uppercase)
                                .foregroundStyle(app.visarLive ? tema.live : tema.signal)
                        }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(app.upplastAntal + (app.visarLive ? "Live" : lage(tl.date)))
                    }
                    if !app.foljer {
                        HStack(spacing: 8) {
                            Text("Nu \(Tid.klocka(Tid.sekunder(tl.date)))")
                                .font(.footnote)
                                .foregroundStyle(tema.muted)
                            Button("Till live") { app.tillLive() }
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(tema.signal)
                        }
                    } else if !app.harLive, let fel = app.liveFel {
                        Text("\(fel) Kartan visar tidtabellen så länge.").font(.footnote).foregroundStyle(tema.muted)
                    }
                }
            }
            StorningsKnapp()
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 9)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(tema.rule.opacity(0.6)))
        .shadow(color: .black.opacity(0.1), radius: 8, y: 2)
    }

    private func lage(_ d: Date) -> String {
        if !app.foljer { return app.fart == 0 ? "Pausad" : "\(Int(app.fart))×" }
        if app.visarLive, let h = app.liveHamtad {
            let sek = max(0, Int(d.timeIntervalSince(h)))
            return sek > 12 ? "Live (\(sek) s)" : "Live"
        }
        return app.liveHamtad == nil && app.liveFel == nil ? "Söker live" : "Tidtabell"
    }
}

/// Uppe till höger: centrera kartan, min position, filter och inställningar.
private struct Knappar: View {
    @Environment(AppModell.self) private var app
    @State private var installningar = false

    var body: some View {
        VStack(spacing: 8) {
            knapp("scope", "Centrera kartan") {
                app.folj = nil
                app.markerad = nil
                app.haptik += 1
                app.hem()
            }
            knapp("location.fill", "Min position") { app.hittaMig() }
            FilterKnapp()
            UppdragsKnapp()
            knapp("gearshape", "Inställningar") { installningar = true }
        }
        .sheet(isPresented: $installningar) { Installningar().environment(app) }
    }

    private func knapp(_ ikon: String, _ etikett: String, _ gor: @escaping () -> Void) -> some View {
        Button(action: gor) {
            Image(systemName: ikon)
                .font(.system(size: 18, weight: .semibold))
                .frame(width: 44, height: 44)
                .foregroundStyle(app.tema.text)
                .background(.regularMaterial, in: Circle())
                .overlay(Circle().strokeBorder(app.tema.rule.opacity(0.6)))
                .shadow(color: .black.opacity(0.1), radius: 6, y: 2)
        }
        .accessibilityLabel(etikett)
    }
}

/// Längst ner på kartan: snabb ingång till hållplatssök och reseplanering.
private struct SokRad: View {
    @Environment(AppModell.self) private var app
    @Environment(Resplan.self) private var resplan

    var body: some View {
        let tema = app.tema
        HStack(spacing: 8) {
            Button {
                app.valt = .sok
                app.haptik += 1
            } label: {
                HStack(spacing: 9) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(tema.muted)
                    Text("Sök hållplats eller linje…")
                        .font(.body)
                        .foregroundStyle(tema.muted)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                }
                .padding(.leading, 14)
                .padding(.trailing, 6)
                .frame(minHeight: 46)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Sök hållplats eller linje")

            Button {
                app.haptik += 1
                resplan.oppna(app)
            } label: {
                Label("Resa", systemImage: "arrow.triangle.turn.up.right.diamond.fill")
                    .font(.subheadline.weight(.bold))
                    .padding(.horizontal, 13)
                    .frame(minHeight: 36)
                    .foregroundStyle(tema.bg)
                    .background(tema.signal, in: Capsule())
            }
            .buttonStyle(.plain)
            .padding(.trailing, 5)
            .accessibilityLabel("Planera en resa")
        }
        .frame(maxWidth: 720)
        .background(.regularMaterial, in: Capsule())
        .overlay(Capsule().strokeBorder(tema.rule.opacity(0.6)))
        .shadow(color: .black.opacity(0.12), radius: 8, y: 2)
    }
}

/// Längst ner: tiden och linjerna.
private struct Docka: View {
    @Environment(AppModell.self) private var app

    var body: some View {
        let tema = app.tema
        VStack(spacing: 8) {
            if app.visaTid { HStack(spacing: 6) {
                Button("Live") { app.tillLive() }
                    .buttonStyle(Dockknapp(aktiv: app.foljer, farg: tema.live, tema: tema))
                Button { app.spelaPaus() } label: { Image(systemName: app.spelar ? "pause.fill" : "play.fill") }
                    .buttonStyle(Dockknapp(aktiv: false, farg: tema.signal, tema: tema))
                    .accessibilityLabel(app.spelar ? "Pausa" : "Spela")
                Button("\(Int(app.foljer ? 1 : app.spelfart))×") { app.nastaFart() }
                    .buttonStyle(Dockknapp(aktiv: !app.foljer && app.fart > 1, farg: tema.signal, tema: tema))
                    .accessibilityLabel("Byt hastighet")
                TimelineView(.periodic(from: .now, by: 1)) { _ in
                    Slider(value: Binding(get: { app.nu() }, set: { app.stall($0, fart: app.foljer ? 1 : app.fart) }),
                           in: 0...86399)
                        .tint(tema.signal)
                        .accessibilityLabel("Tid på dygnet")
                        .accessibilityValue(Tid.klocka(app.nu()))
                }
            } }
            if app.visaLinjer, let dag = app.dag {
                let storda = app.stordaLinjer
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 5) {
                        ForEach(dag.linjer.filter(app.filter.syns), id: \.namn) { l in
                            Button { app.valjLinje(l.namn) } label: { Bricka(linje: l, storlek: 18) }
                                .opacity(app.markerad == nil || app.markerad == l.namn ? 1 : 0.35)
                                .overlay {
                                    if app.markerad == l.namn {
                                        RoundedRectangle(cornerRadius: 6).strokeBorder(tema.signal, lineWidth: 3).padding(-3)
                                    }
                                }
                                .overlay(alignment: .topTrailing) {
                                    if storda.contains(l.namn) {
                                        Circle().fill(Color(hex: "#ffb547"))
                                            .overlay(Circle().strokeBorder(Color(hex: "#14212c"), lineWidth: 1.5))
                                            .frame(width: 10, height: 10).offset(x: 2, y: -2)
                                    }
                                }
                                .accessibilityLabel("Linje \(l.namn)\(storda.contains(l.namn) ? ", störning" : "")")
                        }
                        let vilande = dag.vilande.filter(app.filter.syns)
                        if !vilande.isEmpty {
                            Rectangle().fill(tema.rule).frame(width: 1, height: 22).padding(.horizontal, 3)
                            ForEach(vilande, id: \.namn) { l in
                                Button { app.tillfalligt("Linje \(l.namn) kör inte idag.") } label: { Bricka(linje: l, storlek: 18) }
                                    .grayscale(1)
                                    .opacity(0.4)
                                    .accessibilityLabel("Linje \(l.namn), kör inte idag")
                            }
                        }
                    }
                    .padding(3)
                }
            }
        }
        .padding(10)
        .frame(maxWidth: 720)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(tema.rule.opacity(0.6)))
        .shadow(color: .black.opacity(0.1), radius: 8, y: 2)
    }
}

private struct Dockknapp: ButtonStyle {
    let aktiv: Bool
    let farg: Color
    let tema: Tema

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 16, weight: .semibold).width(.condensed))
            .padding(.horizontal, 11)
            .frame(minWidth: 40, minHeight: 36)
            .foregroundStyle(aktiv ? tema.bg : tema.text)
            .background(aktiv ? farg : tema.knapp, in: RoundedRectangle(cornerRadius: 7))
            .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(aktiv ? farg : tema.rule))
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

/// Kortet med en vagn, en hållplats avgångar, sök eller reseplanering.
/// Lika högt som innehållet, men högst maxHojd så att kartan syns.
private struct KortPanel: View {
    @Environment(AppModell.self) private var app
    @Environment(Resplan.self) private var resplan
    let valt: Valt
    let maxHojd: Double
    /// Fyll hela höjden, oavsett hur högt innehållet är.
    let fyll: Bool
    @State private var innehall: Double = 200
    @State private var drag: Double = 0

    var body: some View {
        let tema = app.tema, stort = app.kortStort
        let bas = stort ? innehall : min(innehall, maxHojd)
        let hojd = fyll ? .infinity : drag < 0 ? min(innehall, bas - drag) : bas
        VStack(spacing: 0) {
            ZStack {
                Capsule()
                    .fill(tema.rule)
                    .frame(width: 40, height: 5)
                    .frame(maxWidth: .infinity, minHeight: 36)
                    .contentShape(Rectangle())
                    .onTapGesture { withAnimation(.snappy) { app.kortStort.toggle() } }
                    .gesture(greppa)
                    .accessibilityHidden(true)      // knappen bredvid gör samma sak
                HStack(spacing: 6) {
                    Spacer()
                    Button { withAnimation(.snappy) { app.kortStort.toggle() } } label: {
                        Image(systemName: stort ? "chevron.down" : "chevron.up")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(tema.muted)
                            .frame(width: 28, height: 28)
                            .background(tema.knapp, in: Circle())
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .accessibilityLabel(stort ? "Mindre kort" : "Visa i helskärm")
                    Button { app.valt = nil } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(tema.muted)
                            .frame(width: 28, height: 28)
                            .background(tema.knapp, in: Circle())
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .accessibilityLabel("Stäng")
                }
                .padding(.trailing, 10)
            }
            if case .vagn(let id) = valt {
                LiveKort { t in VagnKort(id: id, t: t) }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 10)
                    .frame(maxWidth: .infinity, maxHeight: fyll ? .infinity : (drag < 0 ? maxHojd - drag : maxHojd), alignment: .topLeading)
            } else {
                ScrollView {
                    Kort(valt: valt)
                        .onGeometryChange(for: Double.self) { $0.size.height } action: { innehall = $0 }
                }
                .id(valt.id)
                .scrollBounceBehavior(.basedOnSize)
                .frame(maxHeight: hojd)
            }
        }
        // Kartan ska inte lysa igenom kortet.
        .background(tema.panel, in: RoundedRectangle(cornerRadius: 16))
        .background(tema.bg, in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(tema.rule.opacity(0.6)))
        .shadow(color: .black.opacity(0.16), radius: 12, y: 2)
        .offset(y: max(0, drag))
        .accessibilityElement(children: .contain)
        .accessibilityAction(.escape) { app.valt = nil }
        .onAppear { sattStartHojd() }
        .onChange(of: valt) { sattStartHojd() }
    }

    private func sattStartHojd() {
        app.kortStort = valt == .sok || (valt == .resa && resplan.valt == nil)
    }

    private var greppa: some Gesture {
        DragGesture()
            .onChanged { drag = $0.translation.height }
            .onEnded { v in
                let dy = v.predictedEndTranslation.height
                withAnimation(.snappy) {
                    if dy < -40 { app.kortStort = true } else if dy > 80 { if app.kortStort { app.kortStort = false } else { app.valt = nil } }
                    drag = 0
                }
            }
    }
}

/// Innehållet i kortet. Bara vagn och avgångstavla tickar varje sekund, så
/// sök- och resefälten inte ritas om medan man skriver eller väljer tid.
struct Kort: View {
    let valt: Valt

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            switch valt {
            case .vagn(let id):
                LiveKort { t in VagnKort(id: id, t: t) }
            case .hallplats(let namn):
                LiveKort { t in Tavla(namn: namn, t: t) }
            case .resa:
                ResKort()
            case .sok:
                SokKort()
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16)
        .padding(.bottom, 16)
    }
}

private struct LiveKort<Content: View>: View {
    @Environment(AppModell.self) private var app
    @ViewBuilder let innehall: (Double) -> Content

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { tl in
            VStack(alignment: .leading, spacing: 12) {
                innehall(app.nu(tl.date))
            }
        }
    }
}

/// Hållplatssök + snabbgenväg till reseplanering, favoriter och stora knutpunkter.
private struct SokKort: View {
    @Environment(AppModell.self) private var app
    @Environment(Resplan.self) private var resplan
    @State private var fraga = ""
    @FocusState private var fokus: Bool

    var body: some View {
        let tema = app.tema
        let q = fraga.trimmingCharacters(in: .whitespacesAndNewlines)
        let lista = app.dag.map { KartSok.sok(q, dag: $0) } ?? []
        VStack(alignment: .leading, spacing: 12) {
            Text("Sök i alla områden")
                .font(.title3.weight(.semibold))

            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundStyle(tema.muted)
                TextField("Hållplats, linje eller adress", text: $fraga)
                    .focused($fokus)
                    .submitLabel(.search)
                    .autocorrectionDisabled()
                    .onSubmit {
                        if let forsta = lista.first { app.oppnaTraff(forsta) }
                        else if q.count >= 2 { resplan.sokResmal(q, app) }
                    }
                if !fraga.isEmpty {
                    Button { fraga = "" } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(tema.muted)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Rensa")
                }
            }
            .padding(.horizontal, 12)
            .frame(minHeight: 42)
            .background(tema.knapp, in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(fokus ? tema.signal : tema.rule))

            Button {
                app.haptik += 1
                if q.count >= 2 { resplan.sokResmal(q, app) } else { resplan.oppna(app) }
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: "arrow.triangle.turn.up.right.diamond.fill")
                        .font(.system(size: 18, weight: .semibold))
                        .frame(width: 36, height: 36)
                        .foregroundStyle(tema.bg)
                        .background(tema.signal, in: RoundedRectangle(cornerRadius: 9))
                    VStack(alignment: .leading, spacing: 1) {
                        Text(q.count >= 2 ? "Sök ”\(q)” som resmål" : "Planera en resa").font(.body.weight(.semibold)).lineLimit(2).foregroundStyle(tema.text)
                        Text("Sök mellan valfria hållplatser och adresser").font(.caption).foregroundStyle(tema.muted)
                    }
                    Spacer()
                    Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(tema.muted)
                }
                .padding(10)
                .background(tema.knapp, in: RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(tema.rule))
            }
            .buttonStyle(.plain)

            if !q.isEmpty {
                if lista.isEmpty {
                    Text("Ingen hållplats eller linje matchar sökningen.")
                        .font(.subheadline)
                        .foregroundStyle(tema.muted)
                } else {
                    VStack(spacing: 0) {
                        ForEach(lista) { traff in
                            Button { app.oppnaTraff(traff) } label: {
                                HStack(spacing: 12) {
                                    if traff.linje, traff.omrade.nyckel == app.omrade, let l = app.dag?.linje(traff.namn) {
                                        Bricka(linje: l)
                                    } else {
                                        Image(systemName: traff.linje ? "point.topleft.down.to.point.bottomright.curvepath" : "mappin.circle.fill")
                                            .foregroundStyle(tema.signal).frame(width: 32)
                                    }
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(traff.rubrik).font(.body.weight(.medium)).foregroundStyle(tema.text)
                                        Text(traff.omrade.visningsnamn)
                                            .font(.caption).foregroundStyle(tema.muted)
                                    }
                                    Spacer()
                                    Image(systemName: "chevron.right").foregroundStyle(tema.muted).font(.caption)
                                }.padding(.vertical, 9).contentShape(Rectangle())
                            }.buttonStyle(.plain)
                        }
                    }
                }
            } else {
                if !resplan.favoriter.isEmpty {
                    Text("Snabblista · resor")
                        .font(.footnote.weight(.semibold))
                        .textCase(.uppercase)
                        .foregroundStyle(tema.muted)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 7) {
                            ForEach(resplan.favoriter) { p in
                                Button {
                                    app.haptik += 1
                                    resplan.resTill(p, app)
                                } label: {
                                    Label(p.kort, systemImage: "star.fill")
                                        .font(.subheadline.weight(.semibold))
                                        .padding(.horizontal, 12)
                                        .frame(minHeight: 36)
                                        .foregroundStyle(tema.text)
                                        .background(tema.knapp, in: Capsule())
                                        .overlay(Capsule().strokeBorder(tema.rule))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
                let fav = app.favoriter.filter { n in app.dag?.stationer.contains { $0.namn == n } ?? false }
                if !fav.isEmpty {
                    Text("Favorithållplatser")
                        .font(.footnote.weight(.semibold))
                        .textCase(.uppercase)
                        .foregroundStyle(tema.muted)
                    VStack(spacing: 0) {
                        ForEach(fav, id: \.self) { namn in
                            hallplatsRad(namn, tema: tema, stjarna: true)
                        }
                    }
                }
                let stora = knutpunkter
                if !stora.isEmpty {
                    Text("Stora bytespunkter")
                        .font(.footnote.weight(.semibold))
                        .textCase(.uppercase)
                        .foregroundStyle(tema.muted)
                    VStack(spacing: 0) {
                        ForEach(stora, id: \.self) { namn in
                            hallplatsRad(namn, tema: tema)
                        }
                    }
                }
            }
        }
        .onAppear { fokus = true }
    }

    private var knutpunkter: [String] {
        guard let dag = app.dag else { return [] }
        return dag.avgangar
            .filter { par in !par.key.contains("Vändslinga") && dag.stationer.contains { $0.namn == par.key } }
            .sorted { $0.value.count > $1.value.count }
            .prefix(6)
            .map(\.key)
    }

    private func hallplatsRad(_ namn: String, tema: Tema, stjarna: Bool = false) -> some View {
        let linjer: [Linje] = {
            guard let dag = app.dag, let set = dag.hplLinjer[namn] else { return [] }
            return dag.linjer.filter { set.contains($0.namn) }
        }()
        return Button { app.oppnaHallplats(namn) } label: {
            HStack(spacing: 10) {
                Image(systemName: stjarna ? "star.fill" : "mappin.circle.fill")
                    .foregroundStyle(stjarna ? tema.signal : tema.muted)
                    .frame(width: 22)
                VStack(alignment: .leading, spacing: 3) {
                    Text(namn).font(.body.weight(.medium)).foregroundStyle(tema.text).lineLimit(1)
                    if !linjer.isEmpty {
                        HStack(spacing: 4) {
                            ForEach(linjer.prefix(7), id: \.namn) { l in
                                Bricka(linje: l, storlek: 12)
                            }
                            if linjer.count > 7 {
                                Text("+\(linjer.count - 7)").font(.caption2).foregroundStyle(tema.muted)
                            }
                        }
                    }
                }
                Spacer()
                Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(tema.muted)
            }
            .padding(.vertical, 8)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

private struct VagnKort: View {
    @Environment(AppModell.self) private var app
    let id: String
    let t: Double
    @State private var vidareOmraden: [OmradeVal] = []

    var body: some View {
        let tema = app.tema
        if let vi = app.vagnInfo(id), let dag = app.dag {
            let typ = vi.linje?.typ ?? vi.tur.map { dag.linjer[$0.linje].typ }
            let utanfor = vi.tur.flatMap { app.nastaUtanfor($0, t: t, f: vi.f) }
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .center, spacing: 8) {
                    if let l = vi.linje { Bricka(linje: l, storlek: 19).accessibilityHidden(true) }
                    VStack(alignment: .leading, spacing: 1) {
                        Text(vi.mot)
                            .font(.headline.weight(.semibold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.78)
                        HStack(spacing: 5) {
                            if app.folj == id {
                                Text("Åker med").bold().foregroundStyle(tema.signal)
                                Text("·").foregroundStyle(tema.muted)
                            }
                            if vi.live {
                                forsening(vi.f, tema)
                                if vi.tur != nil { Text("·").foregroundStyle(tema.muted) }
                            }
                            if let tur = vi.tur {
                                Text("Framme \(Tid.klocka(tur.slut + vi.f))").foregroundStyle(tema.muted)
                            }
                        }
                        .font(.caption)
                        .lineLimit(1)
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(app.upplastRubrik(id, vi))
                    .kortrubrik(id)
                    Spacer(minLength: 4)
                    if vi.tur != nil {
                        AkMedKnapp(id: id, typ: typ ?? .sparvagn)
                    }
                }
                Varningar(lista: app.storningar(for: vi, t: t))
                if let tur = vi.tur {
                    if let nastaOmrade = vidareOmraden.first {
                        Button {
                            app.bytaOchFolj(till: nastaOmrade.nyckel, vagnId: id, akMed: app.folj == id)
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: "map.fill").foregroundStyle(tema.signal)
                                Text("Fortsätt se i \(nastaOmrade.visningsnamn)")
                                    .font(.footnote.weight(.semibold))
                                    .foregroundStyle(tema.text)
                                Spacer()
                                Image(systemName: "arrow.right").font(.caption2.weight(.bold)).foregroundStyle(tema.muted)
                            }
                            .padding(.horizontal, 10)
                            .frame(minHeight: 34)
                            .background(tema.knapp, in: RoundedRectangle(cornerRadius: 9))
                            .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(tema.rule))
                        }
                        .buttonStyle(.plain)
                    }
                    Hallplatslista(vagnId: id, dag: dag, tur: tur, typ: typ ?? .sparvagn, farg: vi.linje?.farg ?? tema.muted, kant: vi.linje?.kant(natt: app.natt), f: vi.f, t: t, vidare: vi.vidare)
                        .task(id: "\(id)|\(utanfor ?? "")") {
                            if let u = utanfor {
                                vidareOmraden = await app.sokOmrade(for: u, slag: typ, linje: vi.linje?.namn)
                            } else {
                                vidareOmraden = []
                            }
                        }
                } else {
                    Text("Västtrafik ser vagnen nära \(vi.nara ?? "?"), men den gick inte att koppla till en tur i tidtabellen.")
                        .font(.subheadline)
                        .foregroundStyle(tema.muted)
                }
            }
        } else {
            Text(app.visarLive ? "Vagnen är inte ute längre." : "Ser inte vagnen just nu. Kartan visar tidtabellen.").foregroundStyle(app.tema.muted)
        }
    }

    private func forsening(_ f: Double, _ tema: Tema) -> Text {
        if abs(f) < 60 { return Text("I tid").bold().foregroundColor(tema.live) }
        return f > 0 ? Text("\(Int((f / 60).rounded())) min sen").bold().foregroundColor(tema.signal)
            : Text("\(Int((-f / 60).rounded())) min tidig").bold().foregroundColor(tema.live)
    }
}

/// Åk med: kompakt knapp bredvid fordonets rubrik så att kortet tar mindre plats.
private struct AkMedKnapp: View {
    @Environment(AppModell.self) private var app
    let id: String
    let typ: Fordonstyp

    var body: some View {
        let tema = app.tema, med = app.folj == id
        let ikon = switch typ {
        case .sparvagn: "tram.fill"
        case .buss: "bus.fill"
        case .tag: "train.side.front.car"
        case .bat: "ferry.fill"
        }
        Button { app.akMed(med ? nil : id) } label: {
            Label(med ? "Sluta" : "Åk med", systemImage: med ? "stop.fill" : ikon)
                .font(.footnote.weight(.bold))
                .padding(.horizontal, 11)
                .frame(minHeight: 34)
                .foregroundStyle(med ? tema.text : tema.bg)
                .background(med ? tema.knapp : tema.signal, in: Capsule())
                .overlay(Capsule().strokeBorder(med ? tema.rule : .clear))
        }
        .buttonStyle(.plain)
        .fixedSize()
        .accessibilityLabel(med ? "Sluta åka med" : "Åk med")
    }
}

/// Turens alla hållplatser med tider, längs en linje i linjens färg.
/// Börjar inscrollad vid fordonets nuvarande hållplats; scrolla uppåt för att
/// se tidigare hållplatser.
private struct Hallplatslista: View {
    @Environment(AppModell.self) private var app
    let vagnId: String
    /// Turens egen Dag, så att ett pågående områdesbyte aldrig kan blanda gamla
    /// hållplatsindex med en ny, mindre kartas namnlista under bortanimeringen.
    let dag: Dag
    let tur: Tur
    let typ: Fordonstyp
    let farg: Color
    let kant: Color?
    let f: Double
    let t: Double
    let vidare: String?

    private let radhojd = 30.0

    var body: some View {
        let tema = app.tema, n = tur.stopp.count, tt = t - f
        let nasta = tt < tur.start ? 0 : (0..<n).first { tt <= tur.avg[$0] } ?? n
        let star = nasta < n && tt >= tur.ank[nasta] && tt >= tur.start
        let startRad = max(0, min(nasta, n) - 1)
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(0..<n, id: \.self) { i in
                        rad(i, dag: dag, tema: tema, nasta: nasta, star: star)
                            .id(i)
                            .zIndex(i == nasta - 1 ? 1 : 0)
                            .overlay(alignment: .topLeading) {
                                if i == nasta - 1, !star, tt >= tur.start, nasta < n {
                                    let andel = min(1, max(0, (tt - tur.avg[i]) / max(1, tur.ank[nasta] - tur.avg[i])))
                                    Capsule().fill(farg).overlay(Capsule().strokeBorder(tema.signal, lineWidth: 2))
                                        .frame(width: 12, height: 20)
                                        .offset(x: 5, y: radhojd / 2 + andel * radhojd - 10)
                                }
                            }
                    }
                    if let vidare {
                        Text("Fortsätter mot \(vidare)")
                            .font(.footnote)
                            .foregroundStyle(tema.muted)
                            .padding(.leading, 32)
                            .padding(.top, 4)
                    }
                }
                .padding(.bottom, 6)
            }
            .scrollBounceBehavior(.basedOnSize)
            .onAppear { proxy.scrollTo(startRad, anchor: .top) }
            .task(id: vagnId) {
                try? await Task.sleep(for: .milliseconds(40))
                proxy.scrollTo(startRad, anchor: .top)
            }
        }
    }

    private func rad(_ i: Int, dag: Dag, tema: Tema, nasta: Int, star: Bool) -> some View {
        let n = tur.stopp.count
        let idx = tur.stopp[i]
        let namn = idx >= 0 && idx < dag.namn.count ? dag.namn[idx] : ""
        let passerad = i < nasta, harNu = i == nasta && star
        let paKartan = dag.stationer.contains { $0.namn == namn }
        let tid = i == 0 ? tur.avg[i] + f : tur.ank[i] + f
        let tidText = passerad ? Tid.klocka(tid) : harNu ? "avgår \(Tid.klocka(tur.avg[i] + f))"
            : tid - t > 1200 ? Tid.klocka(tid) : Tid.om(tid, fran: t)
        let upplast: String
        if passerad { upplast = "\(namn), passerad \(Tid.klocka(tid))" }
        else if harNu { upplast = "Står vid \(namn), \(tidText)" }
        else { upplast = (i == nasta ? "Nästa hållplats " : "") + namn + ", " + Tid.upplast(tid, fran: t) }
        return Button {
            if paKartan && dag.avgangar[namn] != nil {
                app.oppnaHallplats(namn)
            } else if !paKartan {
                Task { await app.bytaTillHallplats(namn, slag: typ) }
            }
        } label: {
            HStack(spacing: 10) {
                ZStack {
                    VStack(spacing: 0) {
                        let fore = i < nasta || harNu, efter = i + 1 < nasta || (i + 1 == nasta && star)
                        Linjestreck(farg: fore ? tema.rule : farg, kant: fore ? nil : kant).opacity(i == 0 ? 0 : 1)
                        Linjestreck(farg: efter ? tema.rule : farg, kant: efter ? nil : kant).opacity(i == n - 1 ? 0 : 1)
                    }
                    Circle()
                        .fill(harNu ? farg : tema.panel)
                        .overlay(Circle().strokeBorder(harNu ? tema.signal : passerad ? tema.rule : kant ?? farg, lineWidth: harNu ? 3 : 2.5))
                        .frame(width: harNu ? 16 : 12, height: harNu ? 16 : 12)
                }
                .frame(width: 22, height: radhojd)
                Text(namn)
                    .font(.subheadline.weight(i == nasta ? .bold : .regular))
                    .foregroundStyle(passerad ? tema.muted : tema.text)
                    .lineLimit(1)
                if !paKartan {
                    Image(systemName: "arrow.up.right.square")
                        .font(.caption2)
                        .foregroundStyle(tema.muted)
                }
                Spacer(minLength: 8)
                Text(tidText)
                    .font(.system(.subheadline, design: .monospaced).weight(i == nasta ? .bold : .regular))
                    .foregroundStyle(passerad ? tema.muted : i == nasta ? tema.signal : tema.text)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(upplast)
    }
}

/// Till kartan med expressbussarna, när de stannar vid hållplatsen.
private struct ExpressKnapp: View {
    @Environment(AppModell.self) private var app
    let namn: String
    @State private var finns = false

    var body: some View {
        let tema = app.tema
        Group {
            if finns {
                Button { app.bytTillExpress(namn) } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "bus.fill").foregroundStyle(tema.signal)
                        Text("Se expressbussarna härifrån")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(tema.text)
                        Spacer()
                        Image(systemName: "arrow.right").font(.caption2.weight(.bold)).foregroundStyle(tema.muted)
                    }
                    .padding(.horizontal, 10)
                    .frame(minHeight: 34)
                    .background(tema.knapp, in: RoundedRectangle(cornerRadius: 9))
                    .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(tema.rule))
                }
                .buttonStyle(.plain)
                .accessibilityHint("Byter till kartan med expressbussar")
            }
        }
        .task(id: "\(namn)|\(app.omrade)") {
            finns = false
            let svar = await app.harExpress(namn)
            if !Task.isCancelled { finns = svar }
        }
    }
}

/// Avgångstavlan: allt som går från hållplatsen den närmaste timmen, och
/// senare avgångar en timme i taget.
private struct Tavla: View {
    @Environment(AppModell.self) private var app
    let namn: String
    let t: Double
    @State private var timmar = 1

    var body: some View {
        let tema = app.tema, lista = app.avgangar(namn, t: t, fonster: Double(timmar) * 3600)
        let senare = timmar < 6 ? app.avgangar(namn, t: t, fonster: 6 * 3600).dropFirst(lista.count).first : nil
        let tid = timmar == 1 ? "närmaste timmen" : "närmaste \(timmar) timmarna"
        let fav = app.arFavorit(namn)
        HStack(alignment: .top, spacing: 8) {
            VStack(alignment: .leading, spacing: 1) {
                Text(namn).font(.title3.weight(.semibold)).kortrubrik(namn)
                Text(app.minPosition == namn ? "Närmast dig" : app.visarLive ? "Avgångar \(tid)" : "Avgångar \(tid) enligt tidtabellen")
                    .font(.footnote)
                    .foregroundStyle(app.minPosition == namn ? Color(red: 0.16, green: 0.52, blue: 1) : tema.muted)
            }
            Spacer(minLength: 4)
            Button { app.vaxlaFavorit(namn) } label: {
                Image(systemName: fav ? "star.fill" : "star")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(fav ? tema.signal : tema.muted)
                    .frame(width: 34, height: 34)
                    .background(tema.knapp, in: Circle())
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(fav ? "Ta bort favorit" : "Spara som favorit")
        }
        ResKnappar(namn: namn)
        ExpressKnapp(namn: namn)
        Varningar(lista: app.storningar(vid: namn))
        if lista.isEmpty {
            Text(app.dag?.tysta.contains(namn) == true
                 ? "Inga \(app.dag?.ord.flera ?? "vagnar") stannar här idag. Därför är hållplatsen grå på kartan."
                 : "Inga avgångar den \(tid).")
                .foregroundStyle(tema.muted)
        }
        VStack(spacing: 0) {
            ForEach(lista) { a in
                Button { app.valjAvgang(a, t: t) } label: {
                    HStack(spacing: 10) {
                        Bricka(linje: a.linje)
                        Text(a.mot).lineLimit(1).foregroundStyle(tema.text)
                        Spacer()
                        if !a.live { TidtabellsMarke() }
                        if a.sen > 120 { Text("+\(Int((a.sen / 60).rounded()))").bold().foregroundStyle(tema.signal) }
                        Text(a.tid - t > 1200 ? Tid.klocka(a.tid) : Tid.om(a.tid, fran: t))
                            .font(.system(.body, design: .monospaced).weight(.semibold))
                            .foregroundStyle(a.tid - t < 60 ? tema.live : tema.text)
                    }
                    .padding(.vertical, 5)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(a.upplast(t))
                .accessibilityHint("Visar var den är")
            }
        }
        if let senare {
            Button("Visa senare avgångar") {
                timmar = min(6, max(timmar + 1, Int(ceil((senare.tid - t) / 3600))))
            }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(tema.signal)
        }
    }
}
