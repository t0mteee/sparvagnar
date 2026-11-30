# Vagnkollen i App Store — uppladdningsguide & texter

Allt nedan går att klistra in direkt i App Store Connect (både på **Svenska** och **English (U.S.) / English (U.K.)**).

---

## 1. Grunduppgifter i App Store Connect

| Fält | Värde |
|---|---|
| Namn | Vagnkollen |
| Primärt språk | Svenska |
| Sekundärt språk (valfritt) | English (U.S.) |
| Kategori (primär) | Navigering (*Navigation*) |
| Kategori (sekundär) | Resor (*Travel*) |
| Pris | Gratis (*Free*) |
| Åldersgräns | 4+ (svara Nej på alla frågor; välj **inte** *Made for Kids*) |
| Bundle ID | Det i `Konfig/Lokal.xcconfig` |
| Version / Build | 1.0 (Build 2) |
| Upphovsrätt | `2026 <ditt namn>` |
| Integritetspolicy (URL) | `https://github.com/t0mteee/sparvagnar/blob/main/ios/AppStore/integritet.md` |
| Support-URL | `https://github.com/t0mteee/sparvagnar/issues` |
| Export Compliance (Kryptering) | Hanteras automatiskt via `ITSAppUsesNonExemptEncryption = false` i `Info.plist` (bara standard-HTTPS). |
| Innehållsrättigheter | Innehåller öppen data under CC0 1.0 (Västtrafik & Trafiklab). Kartlayouten är egenproducerad. |

---

## 2. Texter på Svenska (sv)

### Underrubrik (27 / 30 tecken)
```
Livekarta och reseplanerare
```

### Kampanjtext (161 / 170 tecken)
```
Se spårvagnar, bussar, tåg och båtar röra sig live på en tydlig linjekarta. Åk med en vagn, se avgångar, spara favoriter och planera din resa i Västra Götaland.
```

### Beskrivning
```
Vagnkollen visar kollektivtrafiken i Göteborg och Västra Götaland på en tydlig linjekarta där spårvagnar, bussar, tåg och båtar rör sig i realtid.

LIVEKARTA I REALTID
• Följ spårvagnar, bussar, tåg och båtar på väg i tretton områden — från Göteborg och Kungsbacka till Borås, Trollhättan, Uddevalla, Lidköping och Skövde.
• Tryck på en hållplats för att se avgångstavlan i realtid och stjärnmarkera dina favorithållplatser.
• Sök direkt efter hållplatser på kartan eller hitta hållplatsen närmast dig.
• Tryck på ett fordon för att se destination, försening och kommande hållplatser.
• Åk med en vagn eller ett tåg så följer kartan med — även automatiskt vidare till nästa områdeskarta över kommungränsen — och klockan ringer vid avgång.
• Filtrera vilka fordonsslag och linjer som syns på kartan.

PLANERA EN RESA
• Sök från din position, en hållplats, adress eller plats.
• Spara dina vanligaste resmål i en snabblista för snabb sökning med ett tryck.
• Välj avgångs- eller ankomsttid, se byten, gångsträckor, förseningar och bläddra till senare avgångar.
• Följ den valda resan direkt utritad på linjekartan.

KUL OCH ANPASSNINGSBART
• "Visste du?" med rolig fakta ur dagens tidtabell.
• Slå på tidsspolning i inställningarna för att se hela dagens trafik i upp till 60× fart.
• Följer automatiskt dag- och nattläge (eller lås till ljust/mörkt tema) samt möjlighet att stänga av ljudet.

Vagnkollen är en oberoende app gjord av en privatperson och är inte ansluten till Västtrafik. Tidtabeller och realtidsdata kommer från Västtrafiks och Trafiklabs öppna data (CC0).
```

### Nyckelord (96 / 100 tecken)
```
spårvagn,buss,tåg,båt,göteborg,kollektivtrafik,avgångar,tidtabell,realtid,karta,resa,hållplats
```
*(Använd inte varumärken som "Västtrafik" bland nyckelorden.)*

### Nyheter / TestFlight-notering (sv)
```
Första versionen av Vagnkollen: livekarta för tretton områden i Västra Götaland, hållplatssök, favoriter, snabblista för resmål, Åk med (även över kartgränser) och reseplanerare.
```

---

## 3. Texter på Engelska (en-US / en-GB)

### Subtitle (26 / 30 chars)
```
Live Transit Map & Planner
```

### Promotional Text (165 / 170 chars)
```
Watch trams, buses, trains and ferries move live on a crisp transit map. Ride along with any vehicle, check departures, save favorites and plan trips in West Sweden.
```

### Description
```
Vagnkollen brings public transit in Gothenburg and West Sweden (Västra Götaland) to life on a clean schematic map where trams, buses, trains and ferries glide between stops in real time.

LIVE TRANSIT MAP
• Watch trams, buses, trains and ferries moving across thirteen areas — from Gothenburg and Kungsbacka to Borås, Trollhättan, Uddevalla, Lidköping and Skövde.
• Tap any stop to view live departures and star your favorite stops.
• Search directly for stops on the map or jump to the stop closest to you.
• Tap any vehicle to see its destination, delay and upcoming stops.
• Tap "Ride along" (Åk med) to follow a tram, bus or train on the map — even automatically handing off across neighboring area maps — with a gentle tram bell on departure.
• Filter by transport mode or individual lines.

TRIP PLANNER
• Plan trips from your current location, any stop, address or place.
• Star frequent destinations to build a one-tap quick list.
• Choose departure or arrival time, inspect transfers, walking segments and delays, and load later departures.
• View your selected route drawn directly on the transit map.

PLAYFUL & CUSTOMIZABLE
• Daily transit fun facts ("Visste du?") computed from today's schedule.
• Optional time-scrubbing controls in Settings to watch the whole day's traffic at up to 60× speed.
• Automatic system light/dark theme (or manual Day/Night) and sound toggle.

Vagnkollen is an independent app made by an individual developer and is not affiliated with or endorsed by Västtrafik. Schedules and realtime data come from Västtrafik's and Trafiklab's open APIs (CC0).
```

### Keywords (99 / 100 chars)
```
tram,bus,train,ferry,gothenburg,sweden,transit,departures,timetable,realtime,map,trip,planner,stops
```

### What's New / TestFlight Notes (en)
```
Initial release of Vagnkollen: live schematic transit map across 13 areas in West Sweden, stop search, favorites, quick destination list, Ride along across map borders, and trip planner.
```

---

## 4. App Privacy (Integritet & TelemetryDeck) — viktigt vid uppladdning!

Appen använder **TelemetryDeck** (`TELEMETRYDECK_APP_ID` i `Lokal.xcconfig`) för anonym användningsstatistik (EU-servrar). Det är **inte** reklam- eller korsappsspårning (*Tracking*), så **ingen App Tracking Transparency (ATT)-dialog krävs** och `NSPrivacyTracking` är `false` i `PrivacyInfo.xcprivacy`.

**Vad TelemetryDeck faktiskt skickar:**
- Enbart anonyma händelsenamn (t.ex. `Omrade.valt`, `Vagn.vald`, `Hallplats.vald`, `AkMed.startad`, `Resa.oppnad`, `Resa.sokt`, `Sok.oppnad`, `Plats.hitta`, inställningsval) samt en app-specifik slumpad/hashad enhetsidentifierare.
- Skickar **aldrig** GPS-koordinater, sökord, favoriter, hållplatsnamn eller personuppgifter.

**Exakt vad du väljer under App Privacy i App Store Connect:**
1. *Do you or your third-party partners collect data from this app?* → **Yes**
2. Lägg till följande tre datatyper (stämmer 1:1 med `ios/Trafiken/PrivacyInfo.xcprivacy`):
   - **Location → Precise Location**
     - Purpose: **App Functionality**
     - Linked to user's identity: **No**
     - Used for tracking: **No**
   - **Identifiers → Device ID** *(TelemetryDeck)*
     - Purpose: **Analytics**
     - Linked to user's identity: **No**
     - Used for tracking: **No**
   - **Usage Data → Product Interaction** *(TelemetryDeck)*
     - Purpose: **Analytics**
     - Linked to user's identity: **No**
     - Used for tracking: **No**
3. Inget annat kryssas i.

---

## 5. App Review Information (Anteckningar till granskningen)

* **Sign-in required:** Avbockad (ingen inloggning).
* **Notes:**

```
Vagnkollen is an independent app, not made by or affiliated with Västtrafik.
Timetables and realtime positions come from Västtrafik's open APIs and
Trafiklab's GTFS data, both published under CC0 1.0. The schematic transit map
layouts are our own original designs generated from open GTFS data. No login is needed.

Location is only used when the user taps the location button, chooses "Där jag är"
in the area menu, or plans a trip from their current position, to find the nearest stop.

Analytics: Anonymous, non-tracking usage analytics are collected via TelemetryDeck
(EU) with hashed random identifiers and no personal data, search queries, or location.

How to test:
1. The app opens directly on the live schematic map for Göteborg.
2. Tap any moving tram to see its destination, delay, and stops; tap "Åk med" to follow it.
3. Tap any stop name (or use the search bar at the bottom) to view live departures,
   star favorite stops, or plan a trip with quick-list favorite destinations.
4. Note on time zone: vehicles move in real time according to Swedish time (CET/CEST).
   If reviewing late at night in Sweden when fewer trams are running, open Settings
   (gear icon) and enable "Klockan, för att spola i tiden" to scrub to daytime.
```

---

## 6. Checklista för skärmbilder & uppladdning

* **Krav i App Store Connect:**
  * **iPhone 6.9"** (`1320 × 2868` eller `1290 × 2796`) — obligatoriskt.
  * **iPad 13"** (`2064 × 2752` eller `2048 × 2732`) — obligatoriskt eftersom `TARGETED_DEVICE_FAMILY: "1,2"` (Universal).
* **Rekommenderade 5 skärmbilder (utan systemnotiser!):**
  1. **Livekarta Göteborg (dagläge)** — översikt med rörliga spårvagnar, toppanel och sök-/rese-pill.
  2. **Vagnkort + Åk med (inzoomad / gärna nattläge)** — ledad spårvagn på spåret, kompakt kort med destination och *Åk med*-knapp.
  3. **Avgångstavla + favoritstjärna** — t.ex. Brunnsparken eller Korsvägen med kommande avgångar.
  4. **Reseplanering med resan ritad på kartan** — valt reseförslag med hållplatser, byten och blå/färgad linje på kartan.
  5. **Sök & Snabblista eller Filter/Områden** — visar favoriter, snabblista för resmål och de 13 områdena.
* **Ladda upp arkivet:**
  Öppna `ios/build/Vagnkollen.xcarchive` i Xcode Organizer (`open ios/build/Vagnkollen.xcarchive`) → **Distribute App** → **App Store Connect** → **Upload** (eller använd `xcodebuild -exportArchive` med `ios/build/export.plist`).
