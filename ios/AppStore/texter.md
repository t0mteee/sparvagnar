# Vagnkollen i App Store

Det här fylls i i App Store Connect. Texterna går att klistra in som de är.

## Appen

| Fält | Värde |
|---|---|
| Namn | Vagnkollen |
| Underrubrik (högst 30 tecken) | Live-karta och reseplanerare |
| Språk | Svenska |
| Kategori | Navigering, och Resor som andra kategori |
| Pris | Gratis |
| Åldersgräns | 4+ (svara Nej på alla frågor) |
| Bundle-id | Det i `Konfig/Lokal.xcconfig` |
| Version | 1.0 |
| Upphovsrätt | 2026 och ditt namn |
| Integritetspolicy (webbadress) | https://github.com/t0mteee/sparvagnar/blob/main/ios/AppStore/integritet.md |
| Supportadress | https://github.com/t0mteee/sparvagnar/issues |

Lägg inte appen i kategorin Barn. Den kräver mer granskning och passar inte
en app som är till för alla.

## Kampanjtext (högst 170 tecken)

Se spårvagnar, bussar, tåg och båtar röra sig på kartan, live. Åk med en vagn,
titta på avgångarna och planera din resa.

## Beskrivning

Vagnkollen visar kollektivtrafiken i Göteborg och Västra Götaland på en
tydlig karta där fordonen rör sig i realtid.

LIVEKARTA
• Spårvagnar, bussar, tåg och båtar på väg i tretton områden: från Göteborg
  till Borås, Trollhättan, Uddevalla, Skövde och fler.
• Tryck på en hållplats för att se avgångarna, eller stjärnmarkera dina
  favoriter.
• Sök direkt efter hållplatser på kartan.
• Tryck på en vagn för att se vart den är på väg och vilka hållplatser den
  stannar vid.
• Åk med en vagn eller ett tåg så följer kartan med — även vidare till nästa
  områdeskarta — och klockan ringer när den går.
• Välj vilka slags fordon och linjer som syns.

PLANERA EN RESA
• Sök från en hållplats, från senaste sökningar eller från där du är.
• Välj när du vill åka eller när du vill vara framme, och bläddra till senare
  avgångar.
• Se byten, gångvägar och förseningar, och följ resan på kartan.

KUL ATT TITTA PÅ
• Visste du? Fakta om dagens trafik.
• Spola i tiden och se hur trafiken rör sig under dagen.
• Dag- och nattläge.

Vagnkollen är gjord av en privatperson och är inte en app från Västtrafik.
Tidtabeller och realtid kommer från Västtrafiks och Trafiklabs öppna data.

## Nyckelord (högst 100 tecken)

spårvagn,buss,tåg,båt,göteborg,kollektivtrafik,avgångar,tidtabell,realtid,karta,resa,hållplats,borås

Ord som Västtrafik är varumärken och ska inte stå bland nyckelorden.

## Appens integritet (frågorna i App Store Connect)

- Samlar appen in data? Ja.
- Plats, Exakt plats. Används för appens funktion. Kopplas inte till
  användaren. Används inte för spårning.
- Identifierare, Enhets-id (TelemetryDeck). Används för analys. Kopplas inte
  till användaren. Används inte för spårning.
- Användningsdata, Produktinteraktion (TelemetryDeck). Används för analys.
  Kopplas inte till användaren. Används inte för spårning.
- Inget annat.

Svaret stämmer med `Trafiken/PrivacyInfo.xcprivacy`.

## Anteckningar till granskningen

Vagnkollen is an independent app, not made by or affiliated with Västtrafik.
Timetables and realtime positions come from Västtrafik's open APIs and
Trafiklab's GTFS data, both published under CC0 1.0. No login is needed.

Location is only used when the user taps the location button, selects "Där jag är"
in the area menu, or plans a trip from their position, to find the nearest stop.

To try it: the app opens directly on the live map for Göteborg. Tap a tram to see
where it is going, and tap "Åk med" to follow it. Tap a stop name or use the search
bar at the bottom to see departures, star favorites, or plan a trip.

Note on time zone: vehicles move in real time according to Swedish time (CET/CEST).
If testing late at night in Sweden when fewer trams are running, open Settings
(gear icon) and enable "Klockan, för att spola i tiden" to scrub to daytime.

## Skärmbilder

Skärmbilder för iPhone 6,9 tum och iPad 13 tum tas från simulatorn. De ligger i
`ios/build/appstore/` (checkas inte in).
