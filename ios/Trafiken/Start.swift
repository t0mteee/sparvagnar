import SwiftUI

/// Inställningar: utseende, ljud, vad som syns längst ner på kartan och information om appen.
struct Installningar: View {
    @Environment(AppModell.self) private var app
    @Environment(\.dismiss) private var stang

    private var version: String {
        let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        let b = Bundle.main.infoDictionary?["CFBundleVersion"] as? String
        return b.map { "\(v) (\($0))" } ?? v
    }

    var body: some View {
        let tema = app.tema
        NavigationStack {
            SwiftUI.Form {
                Section("Utseende & ljud") {
                    Picker("Tema", selection: Binding(get: { app.temaVal }, set: { app.temaVal = $0 })) {
                        ForEach(TemaVal.allCases, id: \.self) { v in
                            Text(v.namn).tag(v)
                        }
                    }
                    Toggle("Spårvagnsklocka och tuta", isOn: Binding(get: { app.ljud }, set: { app.ljud = $0 }))
                }
                Section("Längst ner på kartan") {
                    Toggle("Visste du?", isOn: Binding(get: { app.visaFakta }, set: { app.visaFakta = $0 }))
                    Toggle("Linjerna att välja bland", isOn: Binding(get: { app.visaLinjer }, set: { app.visaLinjer = $0 }))
                    Toggle("Klockan, för att spola i tiden", isOn: Binding(get: { app.visaTid }, set: { app.visaTid = $0 }))
                }
                Section("Om Vagnkollen") {
                    Text("Vagnkollen är en oberoende app och har inget samarbete med Västtrafik. Tidtabeller och realtid kommer från Västtrafiks och Trafiklabs öppna data (CC0).")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    if let url = URL(string: "https://github.com/t0mteee/sparvagnar/blob/main/ios/AppStore/integritet.md") {
                        Link("Integritetspolicy", destination: url)
                    }
                    if let url = URL(string: "https://github.com/t0mteee/sparvagnar/issues") {
                        Link("Frågor och förslag", destination: url)
                    }
                    HStack {
                        Text("Version")
                        Spacer()
                        Text(version).foregroundStyle(.secondary)
                    }
                }
            }
            .tint(tema.signal)
            .navigationTitle("Inställningar")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Klar") { stang() } } }
        }
        .presentationDetents([.medium, .large])
        .preferredColorScheme(app.temaVal.colorScheme)
    }
}
