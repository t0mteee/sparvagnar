import AppIntents
import SwiftUI
import WidgetKit

/// Widgeten med nästa avgångar från en favorithållplats, på hemskärmen och på
/// låsskärmen. Favoriterna kommer från appen (Delat.swift), tiderna från servern.
@main
struct AvgangsWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "avgangar", intent: ValjHallplats.self, provider: Leverantor()) { post in
            AvgangsVy(post: post)
        }
        .configurationDisplayName("Nästa avgång")
        .description("Avgångarna från din favorithållplats.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular, .accessoryInline])
    }
}

// MARK: - Valet av hållplats

/// Man väljer bland favoriterna när man håller på widgeten. Utan val visas den första.
struct ValjHallplats: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "Välj hållplats"
    static var description = IntentDescription("Välj bland dina favorithållplatser i Vagnkollen.")

    @Parameter(title: "Hållplats")
    var favorit: FavoritVal?
}

struct FavoritVal: AppEntity {
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Favorithållplats"
    static var defaultQuery = FavoritFraga()

    let id: String
    let hallplats: String
    let omradesnamn: String

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(hallplats)", subtitle: "\(omradesnamn)")
    }

    init(_ f: Favorit) {
        id = f.id
        hallplats = f.hallplats
        omradesnamn = f.omradesnamn
    }
}

struct FavoritFraga: EntityQuery {
    func entities(for identifiers: [String]) async throws -> [FavoritVal] {
        identifiers.compactMap(favorit).map(FavoritVal.init)
    }

    func suggestedEntities() async throws -> [FavoritVal] { Delat.favoriter.map(FavoritVal.init) }
}

private func favorit(_ id: String) -> Favorit? { Delat.favoriter.first { $0.id == id } ?? Favorit(id: id) }

/// Knappen i widgeten. När den har körts hämtar iOS nya tider.
struct Uppdatera: AppIntent {
    static var title: LocalizedStringResource = "Uppdatera avgångarna"
    static var isDiscoverable = false

    func perform() async throws -> some IntentResult { .result() }
}

// MARK: - Innehållet över tid

struct Post: TimelineEntry {
    let date: Date
    let favorit: Favorit?
    let avgangar: [WidgetAvgang]
    /// När tiderna hämtades, eller nil om det aldrig har gått.
    let hamtad: Date?
    let live: Bool

    /// Realtiden hinner ändras, så efter en stund är den inte grön längre.
    func arLive(_ a: WidgetAvgang) -> Bool { live && a.live && (hamtad.map { date.timeIntervalSince($0) < 300 } ?? false) }

    static func exempel(_ d: Date) -> Post {
        func a(_ linje: String, _ farg: String, _ text: String, _ mot: String, _ minuter: Double) -> WidgetAvgang {
            WidgetAvgang(linje: linje, farg: farg, text: text, typ: "sparvagn", mot: mot, tid: d.timeIntervalSince1970 + minuter * 60, live: true)
        }
        return Post(date: d, favorit: Favorit(omrade: "goteborg", omradesnamn: "", hallplats: "Brunnsparken"),
                    avgangar: [a("5", "#d3403c", "#ffffff", "Östra Sjukhuset", 2), a("9", "#a5cde9", "#0b1016", "Angered", 4),
                               a("3", "#027bc4", "#ffffff", "Marklandsgatan", 7), a("4", "#027446", "#ffffff", "Mölndal", 9)],
                    hamtad: d, live: true)
    }
}

struct Leverantor: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> Post { .exempel(Date()) }

    func snapshot(for configuration: ValjHallplats, in context: Context) async -> Post {
        if context.isPreview && Delat.favoriter.isEmpty { return .exempel(Date()) }
        return await bygg(configuration).poster[0]
    }

    func timeline(for configuration: ValjHallplats, in context: Context) async -> Timeline<Post> {
        let plan = await bygg(configuration)
        return Timeline(entries: plan.poster, policy: .after(plan.nasta))
    }

    private func bygg(_ val: ValjHallplats) async -> (poster: [Post], nasta: Date) {
        let nu = Date()
        guard let f = val.favorit.flatMap({ favorit($0.id) }) ?? Delat.favoriter.first else {
            // Appen ritar om widgeten när man sparar en favorit.
            return ([Post(date: nu, favorit: nil, avgangar: [], hamtad: nil, live: false)], nu.addingTimeInterval(6 * 3600))
        }
        let nyckel = "svar-\(f.id)"
        if let svar = try? await Avgangssvar.hamta(f) {
            Delat.lager?.set(try? JSONEncoder().encode(svar), forKey: nyckel)
            return (poster(f, svar, live: svar.live, nu), Widgetplan.nastaHamtning(svar.avgangar.filter(f.visar), nu: nu))
        }
        // Ingen kontakt: visa det senaste svaret så länge det räcker, och försök snart igen.
        let gammalt = Delat.lager?.data(forKey: nyckel).flatMap { try? JSONDecoder().decode(Avgangssvar.self, from: $0) }
        return (poster(f, gammalt, live: false, nu), nu.addingTimeInterval(15 * 60))
    }

    private func poster(_ f: Favorit, _ svar: Avgangssvar?, live: Bool, _ nu: Date) -> [Post] {
        let lista = Widgetplan.kvar((svar?.avgangar ?? []).filter(f.visar), vid: nu)
        return Widgetplan.tidpunkter(lista, fran: nu).map { d in
            Post(date: d, favorit: f, avgangar: Array(Widgetplan.kvar(lista, vid: d).prefix(4)),
                 hamtad: svar.map { Date(timeIntervalSince1970: $0.tid) }, live: live)
        }
    }
}

// MARK: - Utseendet

struct AvgangsVy: View {
    @Environment(\.widgetFamily) private var storlek
    let post: Post

    var body: some View {
        Group {
            if let f = post.favorit {
                switch storlek {
                case .accessoryInline: Rad(post: post)
                case .accessoryRectangular: Lasskarm(post: post, namn: f.hallplats)
                default: Hemskarm(post: post, namn: f.hallplats, bred: storlek == .systemMedium)
                }
            } else if storlek == .accessoryInline {
                Text("Spara en favorit i Vagnkollen")
            } else {
                VStack(spacing: 6) {
                    Image(systemName: "star").font(.title3)
                    Text("Tryck på stjärnan vid en hållplats i Vagnkollen, så syns den här.")
                        .font(storlek == .accessoryRectangular ? .caption2 : .footnote)
                        .multilineTextAlignment(.center)
                        .minimumScaleFactor(0.8)
                }
            }
        }
        .widgetURL(post.favorit?.lank)
        .containerBackground(for: .widget) { Bakgrund() }
    }
}

/// Samma bakgrund som appens kort, på dagen och på natten.
private struct Bakgrund: View {
    @Environment(\.colorScheme) private var schema
    var body: some View { schema == .dark ? Color(hex: "#101720") : Color.white }
}

private struct Hemskarm: View {
    @Environment(\.colorScheme) private var schema
    let post: Post
    let namn: String
    let bred: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 5) {
                Text(namn).font(.headline).lineLimit(1).minimumScaleFactor(0.75)
                Spacer(minLength: 0)
                Button(intent: Uppdatera()) {
                    Image(systemName: "arrow.clockwise").font(.caption.weight(.bold)).frame(width: 28, height: 28).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .accessibilityLabel("Uppdatera")
            }
            if post.avgangar.isEmpty {
                Text(post.hamtad == nil ? "Får ingen kontakt just nu." : "Inga avgångar det närmaste dygnet.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            ForEach(Array(post.avgangar.prefix(3).enumerated()), id: \.offset) { _, a in
                HStack(spacing: 7) {
                    Skylt(a: a)
                    Text(a.mot).font(bred ? .subheadline : .caption).lineLimit(1)
                    Spacer(minLength: 2)
                    Text(Widgetplan.text(a, vid: post.date))
                        .font(bred ? .subheadline.weight(.bold) : .caption.weight(.bold))
                        .monospacedDigit()
                        .fixedSize()
                        .foregroundStyle(post.arLive(a) ? Color(hex: schema == .dark ? "#5fd38d" : "#14874a") : Color.primary)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(a.upplast(vid: post.date))
            }
            Spacer(minLength: 0)
            if bred, let h = post.hamtad {
                Text(post.live ? "Uppdaterad \(Widgetplan.klocka(h))" : "Enligt tidtabellen")
                    .font(.caption2).foregroundStyle(.secondary)
            }
        }
    }
}

/// Linjens skylt. När iOS färgar om widgeten går färgerna förlorade; då får den en kant.
private struct Skylt: View {
    @Environment(\.widgetRenderingMode) private var lage
    let a: WidgetAvgang

    var body: some View {
        let farg = lage == .fullColor, ljushet = Color.ljushet(hex: a.farg)
        Text(a.linje)
            .font(.system(size: 14, weight: .bold).width(.condensed))
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .foregroundStyle(farg ? Color(hex: a.text) : Color.primary)
            .padding(.horizontal, 4)
            .frame(minWidth: 26, maxWidth: 44, minHeight: 19)
            .fixedSize(horizontal: true, vertical: false)
            .background(farg ? Color(hex: a.farg) : Color.clear, in: RoundedRectangle(cornerRadius: 4))
            .overlay {
                if !farg || ljushet > 0.9 || ljushet < 0.25 {
                    RoundedRectangle(cornerRadius: 4).strokeBorder(farg ? Color(hex: "#7b8a99") : Color.primary, lineWidth: 1)
                }
            }
    }
}

private struct Lasskarm: View {
    let post: Post
    let namn: String

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(namn).font(.headline).lineLimit(1).minimumScaleFactor(0.7).widgetAccentable()
            if post.avgangar.isEmpty { Text(post.hamtad == nil ? "Ingen kontakt" : "Inga avgångar").font(.caption) }
            ForEach(Array(post.avgangar.prefix(2).enumerated()), id: \.offset) { _, a in
                HStack(spacing: 4) {
                    Text(a.linje).bold()
                    Text(a.mot).lineLimit(1)
                    Spacer(minLength: 2)
                    Text(Widgetplan.text(a, vid: post.date)).bold().monospacedDigit().fixedSize()
                }
                .font(.caption)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(a.upplast(vid: post.date))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Raden ovanför klockan på låsskärmen.
private struct Rad: View {
    let post: Post

    var body: some View {
        if let a = post.avgangar.first {
            Label("\(a.linje) \(a.mot) \(Widgetplan.text(a, vid: post.date))", systemImage: a.ikon)
        } else {
            Label("Inga avgångar", systemImage: "tram.fill")
        }
    }
}

private extension WidgetAvgang {
    var ikon: String {
        switch typ {
        case "buss": return "bus.fill"
        case "bat": return "ferry.fill"
        default: return "tram.fill"
        }
    }

    func upplast(vid d: Date) -> String {
        let nar = Widgetplan.text(self, vid: d)
        let ord = nar == "nu" ? "går nu" : nar.contains(":") ? "går \(nar)" : "går om \(nar.replacingOccurrences(of: "min", with: "minuter"))"
        // "Linje 5" och "Linje X", men bara "Tåg" och "Hönöfärjan".
        return "\(linje.count < 3 || linje.contains(where: \.isNumber) ? "Linje " : "")\(linje) mot \(mot) \(ord)"
    }
}
