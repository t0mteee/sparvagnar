import SwiftUI

/// Startsidan: planera en resa, eller välj var kartan ska visa trafiken.
struct Startsida: View {
    @Environment(AppModell.self) private var app
    @Environment(Resplan.self) private var resplan
    @State private var valjOmrade = false

    var body: some View {
        let tema = app.tema
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Vagnkollen").font(.system(size: 40, weight: .bold).width(.condensed))
                    Text("Se spårvagnar, bussar, tåg och båtar röra sig, och planera din resa.")
                        .font(.body)
                        .foregroundStyle(tema.muted)
                }
                .padding(.top, 40)
                .padding(.bottom, 10)

                stor("Planera en resa", "Vart vill du åka?", ikon: "point.topleft.down.to.point.bottomright.curvepath.fill") {
                    Telemetri.signal("Start.planera")
                    app.start = false
                    resplan.oppna(app)
                }
                stor("Livekarta", "Se var alla är just nu", ikon: "map.fill", vald: valjOmrade) {
                    if !valjOmrade { Telemetri.signal("Start.livekarta") }
                    withAnimation(.snappy) { valjOmrade.toggle() }
                }

                if valjOmrade {
                    VStack(spacing: 0) {
                        rad("Där jag är", ikon: "location.fill", farg: Color(red: 0.16, green: 0.52, blue: 1)) {
                            app.valt = nil
                            app.start = false
                            app.hittaMig()
                        }
                        ForEach(app.omraden, id: \.self) { o in
                            Divider().overlay(tema.rule)
                            rad(o.namn, ikon: o.nyckel == app.omrade ? "checkmark" : nil, farg: tema.signal) {
                                app.valt = nil
                                app.start = false
                                if app.omrade == o.nyckel { app.hem() } else { app.omrade = o.nyckel }
                            }
                        }
                    }
                    .background(tema.panel, in: RoundedRectangle(cornerRadius: 14))
                    .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(tema.rule))
                    .transition(.opacity.combined(with: .move(edge: .top)))
                }
            }
            .frame(maxWidth: 520, alignment: .leading)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 20)
            .padding(.bottom, 30)
        }
        .foregroundStyle(tema.text)
        .background(tema.bg.ignoresSafeArea())
    }

    private func stor(_ titel: String, _ under: String, ikon: String, vald: Bool = false, _ gor: @escaping () -> Void) -> some View {
        let tema = app.tema
        return Button(action: gor) {
            HStack(spacing: 16) {
                Image(systemName: ikon)
                    .font(.system(size: 26, weight: .semibold))
                    .frame(width: 56, height: 56)
                    .foregroundStyle(Color.black)
                    .background(tema.signal, in: RoundedRectangle(cornerRadius: 14))
                VStack(alignment: .leading, spacing: 2) {
                    Text(titel).font(.title2.weight(.bold))
                    Text(under).font(.subheadline).foregroundStyle(tema.muted)
                }
                Spacer()
                Image(systemName: vald ? "chevron.up" : "chevron.right")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(tema.muted)
            }
            .padding(14)
            .foregroundStyle(tema.text)
            .background(tema.panel, in: RoundedRectangle(cornerRadius: 18))
            .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(vald ? tema.signal : tema.rule, lineWidth: vald ? 2 : 1))
            .contentShape(RoundedRectangle(cornerRadius: 18))
        }
        .buttonStyle(.plain)
    }

    private func rad(_ text: String, ikon: String?, farg: Color, _ gor: @escaping () -> Void) -> some View {
        Button(action: gor) {
            HStack {
                Text(text).font(.body.weight(.semibold)).foregroundStyle(app.tema.text)
                Spacer()
                if let ikon { Image(systemName: ikon).foregroundStyle(farg).font(.system(size: 16, weight: .bold)) }
            }
            .padding(.horizontal, 16)
            .frame(minHeight: 50)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// Inställningar: dag eller natt, och vad som syns längst ner på kartan.
struct Installningar: View {
    @Environment(AppModell.self) private var app
    @Environment(\.dismiss) private var stang

    var body: some View {
        let tema = app.tema
        NavigationStack {
            SwiftUI.Form {
                Section {
                    Toggle("Nattläge", isOn: Binding(get: { app.natt }, set: { app.natt = $0 }))
                }
                Section("Längst ner på kartan") {
                    Toggle("Visste du?", isOn: Binding(get: { app.visaFakta }, set: { app.visaFakta = $0 }))
                    Toggle("Linjerna att välja bland", isOn: Binding(get: { app.visaLinjer }, set: { app.visaLinjer = $0 }))
                    Toggle("Klockan, för att spola i tiden", isOn: Binding(get: { app.visaTid }, set: { app.visaTid = $0 }))
                }
            }
            .tint(tema.signal)
            .navigationTitle("Inställningar")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Klar") { stang() } } }
        }
        .presentationDetents([.medium, .large])
        .preferredColorScheme(app.natt ? .dark : .light)
    }
}
