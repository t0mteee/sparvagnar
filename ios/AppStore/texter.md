# Vagnkollen i App Store — uppladdningsguide & texter

Butiksnamnet gäller endast App Store. På hemskärmen heter appen Vagnkollen. Användningen av Västtrafik i namnet kräver godkännande enligt [Apples regel 4.1(c)](https://developer.apple.com/app-store/review/guidelines/#copycats). Reservnamn om det saknas är **Vagnkollen – Spårvagn & buss** med undertiteln **Göteborg – livekarta & tider**.

---

## 1. Grunduppgifter i App Store Connect

| Fält | Värde |
|---|---|
| Namn | Vagnkollen för Västtrafik |
| Primärt språk | Svenska |
| Sekundärt språk (rekommenderat för Sverige-ASO) | English (U.K.) *(indexeras tillsammans med svenska i svenska App Store)* |
| Kategori (primär) | Resor (*Travel*) |
| Kategori (sekundär) | Navigering (*Navigation*) |
| Pris | Gratis (*Free*) |
| Åldersgräns | Låt Apple beräkna åldern (förväntat 4+). Välj No för funktioner som saknas, None för innehållstyper som saknas och Not Applicable under Age Categories and Override. |
| Bundle ID | `se.rahbari.trafiken` (matchar `Konfig/Lokal.xcconfig`) |
| SKU | `vagnkollen-ios` (förslag; använd det som redan valdes när apposten skapades) |
| Version / Build | 1.3 (Build 6) |
| Upphovsrätt | `2026 Saman Rahbari` |
| Integritetspolicy (URL) | `https://raw.githubusercontent.com/t0mteee/sparvagnar/main/ios/AppStore/integritet.md` |
| Support-URL | `https://github.com/t0mteee/sparvagnar/issues` |
| Export Compliance (Kryptering) | Hanteras automatiskt via `ITSAppUsesNonExemptEncryption = false` i `Info.plist` (bara standard-HTTPS). |
| Innehållsrättigheter | Innehåller öppen data under CC0 1.0 (Västtrafik & Trafiklab). Kartlayouten är egenproducerad. |

---

## 2. Svenska

### Namn i App Store
```
Vagnkollen för Västtrafik
```

### Undertitel
```
Spårvagn, buss & tåg Göteborg
```

### Sökord
```
realtid,live,karta,avgångar,tidtabell,hållplats,reseplanerare,kollektivtrafik,pendeltåg,båt,gbg,resa
```

### Kampanjtext
```
Var är spårvagnen eller tåget? Följ trafiken live på kartan, se nästa avgång från din favorit och planera resor i Göteborg och Västra Götaland.
```

### Beskrivning
```
Står du på Brunnsparken och väntar på femman? Sök på linjen eller tryck på en spårvagn på kartan. Se vart den är på väg, om den är försenad och vilka hållplatser den har kvar.

Vagnkollen visar Västtrafiks spårvagnar, bussar, tåg och båtar på linjekartor över Göteborg, expressbussarna, hela Västra Götalands tågnät, Kungsbacka, Borås och fler orter i Västsverige.

NÄSTA AVGÅNG
• Stjärnmärk din hållplats så ser du nästa avgångar direkt på kartan.
• Svep mellan dina favoriter eller tryck för att öppna hela avgångstavlan.
• Lägg widgeten på hemskärmen eller låsskärmen och se nästa avgång utan att öppna appen.
• Hitta hållplatsen närmast dig med hjälp av din position.

FÖLJ TRAFIKEN
• Sök efter hållplatser och linjer i alla trafikområden.
• Välj Åk med så följer kartan fordonet längs färden.
• Se trafikstörningar på kartan, vid hållplatsen och på linjen.
• Ta ett uppdrag och hitta rätt vagn på kartan.
• Filtrera vilka linjer och fordon som syns. Välj ljust eller mörkt tema.

PLANERA RESAN
• Sök mellan hållplatser, adresser och platser.
• Välj när du vill åka eller vara framme.
• Jämför restider, byten och gångsträckor. Se den valda resan på kartan.
• Spara vanliga resmål i en snabblista.

Kartorna visar beräknade lägen längs linjerna. När realtidsuppgifter saknas används tidtabellen. Trafikuppgifterna kommer från Västtrafiks och Trafiklabs öppna data.
```

### Nyheter i 1.3
```
• Ny karta med Göteborgs expressbussar, X1 till X90 och flygbussen. Hållplatser där de stannar har en knapp dit.
• Trafikstörningar: se på kartan och tavlan när något är annorlunda i trafiken.
• Widget: nästa avgång från din favorithållplats på hemskärmen och låsskärmen.
• Uppdrag: tryck på flaggan och hitta rätt vagn på kartan. Konfetti ingår!
• Kartan fungerar med VoiceOver: vagnar och hållplatser läses upp, och medan du åker med hör du varje ny hållplats.
```

### Nyheter i 1.2
```
• Ny tågkarta för hela Västra Götaland! Följ 16 pendel- och regiontåglinjer samt 106 stationer i realtid på en egen samlad karta.
• Följ tåg sömlöst över kommungränser – "Fortsätt se" tar dig nu direkt till den nya tågkartan.
• Tydligare kartnamn i Göteborg (Spårvagnar respektive Buss, båt & tåg) och bättre sökning: sök på "Centralstationen" eller "Göteborg C" för både spårvagn och tåg.
• Åtgärdad krasch vid snabbt byte mellan kartområden, smidigare uppgradering till realtid och lägre batteriförbrukning när kort är uppfällda.
```

### Nyheter i 1.1
```
• Se nästa avgångar från din favorithållplats direkt på kartan. Svep för att byta favorit.
• Sök på ett linjenummer eller en hållplats i ett annat område utan att först byta karta.
• Se vilka avgångar som bygger på tidtabellen när realtidsuppgifter saknas.
• Hitta senare avgångar även efter längre uppehåll i trafiken.
• Vi har också förbättrat reseplaneringen när uppkopplingen är svag.
```

## 3. English (U.K.) — cross-lokalisering för svenska App Store

> **Tips:** Lägg till **English (U.K.)** (inte English U.S.) samtidigt som **Primary Language** behålls på **Swedish**. Apple indexerar både `Swedish` och `English (U.K.)` i svenska App Store, vilket ger dubbel nyckelordsyta och fångar engelsktalande användare i Sverige.

### Name
```
Vagnkollen för Västtrafik
```

### Subtitle
```
Gothenburg tram, bus & train
```

### Keywords
```
live,map,ferry,transit,departures,timetable,realtime,planner,stops,sweden,rail,commute,delays,trip
```

### Promotional Text
```
Where’s your tram or train? Follow live transit maps for Gothenburg and Västra Götaland, check favourite stops and plan journeys. Interface in Swedish.
```

### Description
```
Waiting for the number 5 at Brunnsparken? Search for the line or tap a tram, bus or train on the map to see its destination, delays and upcoming stops.

Vagnkollen shows Västtrafik trams, buses, trains and ferries on schematic live maps of Gothenburg, its express buses, the Västra Götaland regional rail network, Kungsbacka, Borås and other parts of West Sweden. The interface is in Swedish.

NEXT DEPARTURES
• Star a stop to see departures on the map as soon as you open the app.
• Swipe between favourites or tap to see the full departure board.
• Add the widget to your Home Screen or Lock Screen to see the next departure without opening the app.
• Find the nearest stop using your location.

FOLLOW A VEHICLE
• Search for stops and lines across all map areas.
• Follow regional and commuter trains across Västra Götaland on the dedicated train map.
• Tap Åk med to follow a vehicle along its route.
• See service disruptions on the map, at the stop and on the line.
• Take on a mission and find the right vehicle on the map.
• Filter lines and transport modes and choose a light or dark theme.

PLAN YOUR JOURNEY
• Search for stops, addresses and places.
• Set a departure or arrival time and compare travel times, transfers and walking distances.
• View the route on the map and save frequent destinations.

Vehicle positions are estimates along schematic routes. When live data is unavailable, the app uses scheduled times. Transit data comes from Västtrafik and Trafiklab.
```

### What's New in 1.3
```
• New map of Gothenburg's express buses, X1 to X90 and the airport bus. Stops they serve have a button to open it.
• Service disruptions: see on the map and the departure board when traffic is affected.
• Widget: the next departure from your favourite stop, on your Home Screen and Lock Screen.
• Missions: tap the flag and find the right vehicle on the map. Confetti included!
• The map works with VoiceOver: vehicles and stops are read aloud, and while you ride along you hear every new stop.
```

### What's New in 1.2
```
• New regional train map for Västra Götaland with 16 commuter and regional rail lines and 106 stations in real time.
• Seamless cross-border train tracking: "Fortsätt se" now switches directly to the dedicated regional train map.
• Clearer Gothenburg map names and improved search for Centralstationen / Göteborg C across trams and trains.
• Fixed a crash when switching map areas quickly, improved live tracking handoff, and reduced battery usage when cards are expanded.
```

### What's New in 1.1
```
• See departures from your favorite stop on the map and swipe between favorites.
• Search for lines and stops across map areas.
• See when departure times are based on the timetable.
• Find later departures after longer gaps in service.
• Improved trip planning on unreliable connections.
```

## 4. App Privacy (Integritet & TelemetryDeck) — viktigt vid uppladdning!

Appen använder **TelemetryDeck** (`TELEMETRYDECK_APP_ID` i `Lokal.xcconfig`) för anonym användningsstatistik (EU-servrar). Appen använder inte reklam- eller korsappsspårning (*Tracking*), och `NSPrivacyTracking` är `false` i `PrivacyInfo.xcprivacy`.

**Vad TelemetryDeck faktiskt skickar:**
- Enbart anonyma händelsenamn (t.ex. `Omrade.valt`, `Vagn.vald`, `Hallplats.vald`, `AkMed.startad`, `Resa.oppnad`, `Resa.sokt`, `Sok.oppnad`, `Plats.hitta`, `Favorit.sparad`, `Uppdrag.startat`, `Uppdrag.klarat`, inställningsval) samt en app-specifik slumpad/hashad enhetsidentifierare.
- Skickar **aldrig** GPS-koordinater, sökord, favoriter, hållplatsnamn eller personuppgifter.

**Förslag till App Privacy utifrån appen och serverns nuvarande kod:**
1. *Do you or your third-party partners collect data from this app?* → **Yes**
2. Lägg till följande datatyper. App Store-deklarationen ska även täcka serverns
   mellanlagring och behöver därför inte ha exakt samma lista som appens manifest.
   - **Location → Precise Location**
     - Purpose: **App Functionality**
     - Linked to user's identity: **No**
     - Used for tracking: **No**
   - **Search History** *(reseplanerarens sökord, platser och resesvar, och widgetens avgångar, mellanlagras på servern)*
     - Purpose: **App Functionality**
     - Linked to user's identity: **No**
     - Used for tracking: **No**
   - **Identifiers → Device ID** *(TelemetryDeck)*
     - Purpose: **Analytics**, samt **App Functionality** för serverns IP-baserade taktbegränsning
     - Linked to user's identity: **No**
     - Used for tracking: **No**
   - **Usage Data → Product Interaction** *(TelemetryDeck)*
     - Purpose: **Analytics**
     - Linked to user's identity: **No**
     - Used for tracking: **No**
3. Inget annat kryssas i. Version 1.3 lägger inte till någon ny datatyp.

Underlaget förutsätter att driftsmiljön inte sparar ytterligare personuppgifter
eller begärandehistorik. Serverkoden har ingen HTTP-anropslogg men har en
gemensam minnescache för reseplaneringen och en IP-baserad taktbegränsning.
Kontrollera särskilt att Product Interaction har Analytics som syfte och publicera ändringen i App Privacy.
Apple definierar insamling utifrån om data finns kvar längre än vad som behövs
för att betjäna ett enskilt anrop i realtid:
https://developer.apple.com/app-store/app-privacy-details/.
TelemetryDecks inställningar:
https://docs.telemetrydeck.com/articles/apple-app-privacy/.

---

## 5. App Review Information (Anteckningar till granskningen)

* **Sign-in required:** Avbockad (ingen inloggning).
* **Notes:**

```
Timetables and realtime positions come from Västtrafik's open APIs and
Trafiklab's GTFS data, both published under CC0 1.0. The schematic transit map
layouts are our own original designs generated from open GTFS data.

Location is only used when the user taps the location button, chooses "Där jag är"
in the area menu, or plans a trip from their current position, to find the nearest stop.

Analytics: Anonymous, non-tracking usage analytics are collected via TelemetryDeck
(EU) with hashed random identifiers and no personal data, search queries, or location.

How to test:
1. The app opens directly on the live schematic map for Göteborg.
2. Tap any moving tram to see its destination, delay, and stops; tap "Åk med" to follow it.
3. Tap any stop name (or use the search bar at the bottom) to view live departures,
   star favorite stops, or plan a trip with quick-list favorite destinations.
4. Search for "Göteborg C" to switch maps or "5" to highlight a line.
5. Tap "Resa" to plan a trip, for example from Brunnsparken to Korsvägen.
   Select a result to see the trip on the map.
6. New in 1.3: star a stop, then add the "Nästa avgång" widget to the Home Screen or
   Lock Screen. It shows departures from that stop.
7. New in 1.3: tap the flag button for a small game: find a certain vehicle on the map.
8. New in 1.3: service disruptions from Västtrafik appear as a button at the top of the
   map. The button is hidden when there are no current disruptions.
9. New in 1.3: tap the area name at the top left and choose "Göteborg · Expressbussar".

Vehicle activity follows local Swedish time (CET/CEST). Fewer vehicles operate late at night.
```

---

## 6. Checklista för skärmbilder & uppladdning

* **Krav i App Store Connect:**
  * **iPhone med Dynamic Island, medium** (`1206 × 2622` eller `1179 × 2556`).
    Apples aktuella tabell anger denna som obligatorisk storlek. Större
    iPhone-bilder kan också användas enligt App Store Connects skalningsregler.
  * **Stor iPhone** (`1320 × 2868` eller `1290 × 2796`) kan läggas till separat.
  * **iPad 13"** (`2064 × 2752` eller `2048 × 2732`) — obligatoriskt eftersom `TARGETED_DEVICE_FAMILY: "1,2"` (Universal).
  * Minst en och högst tio bilder per storlek. PNG/JPEG utan alfakanal.
    Kontrollera fälten i App Store Connect mot Apples aktuella tabell:
    https://developer.apple.com/help/app-store-connect/reference/app-information/screenshot-specifications/.
* **Skärmbilder 1.1**
  Under `Skarmdumpar-1.1/` finns mapparna `iphone/`, `iphone-stor/` och `ipad/`. Ladda upp i nummerordning inom respektive storlek.
  1. Var är min spårvagn? — följ ett fordon på kartan.
  2. När går nästa vagn? — avgångstavlan vid Brunnsparken.
  3. Vilken väg tar jag? — vald resa till Korsvägen eller Linnéplatsen.
  4. Dina favoriter direkt på kartan — favoritpanelen.
  5. Planera din resa — reseförslag och snabblista.
  6. En sökning för alla kartor — linje 5.
* **Skärmbilder 1.3 (klara och uppladdade)**
  Under `Skarmdumpar-1.3/` finns mapparna `iphone/` (`1206 × 2622`), `iphone-stor/` (`1320 × 2868`) och `ipad/` (`2064 × 2752`), samt förhandsvisning i `Vagnkollen-1.3.html` och zip-paket i `Vagnkollen-1.3-skarmdumpar.zip`. Uppladdade i nummerordning 1–8:
  1. Var är min spårvagn? — följ en spårvagn live i nattläge.
  2. Tåg i hela Västra Götaland — nya regionala tågkartan med live-tåg och störningar.
  3. Följ alla expressbussar — nya expressbusskartan (`X1`–`X90`, `FLYG`).
  4. Nästa avgång på hemskärmen — låsskärms- och hemskärmswidgets med live-tider.
  5. När går nästa vagn? — avgångstavlan vid Brunnsparken.
  6. Dina favoriter direkt på kartan — svepbara favoriter på kartan.
  7. Planera din resa — vald resa utritad på kartan.
  8. Hitta vagnen på kartan — nya uppdragsflaggan med aktivt uppdrag.
* **Skärmbilder 1.3.1 (att göra)**
  Ta om tre av bilderna i alla storlekar, när 1.3.1 är byggd:
  - 3, expressbussarna på iPad: ta om när servern är uppdaterad, så att X5 följer linjerna.
  - 4, widgeten: en riktig skärmbild av hemskärmen. Den nuvarande visar texter
    som inte finns i widgeten.
  - 7, resan på kartan: välj en resa med en färgstark linje, till exempel linje 6.

  Ta dem en vardag på dagen, när det är många fordon ute. `$BID` är appens
  bundle-id. Startargumenten väljer karta, hållplats och tema:

  ```
  xcrun simctl status_bar booted override --batteryState charged --batteryLevel 100
  xcrun simctl launch booted $BID -omrade goteborg-express -oppnaHallplats "Korsvägen" -temaVal dag
  xcrun simctl io booted screenshot 03-expressbussar.png
  ```

  Låt klockan vara den riktiga, så att den stämmer med avgångarna i bilden.

  iPhone Duo är en ny storlek som enligt Apple krävs från april 2027 för appar
  byggda med iOS 27.1 SDK eller senare; kontrollera i tabellen ovan.
* **Bygga och ladda upp 1.3** (på en Mac med Xcode 26 eller senare, inloggad med
  utvecklarkontot under Xcode → Settings → Accounts, och med `Konfig/Lokal.xcconfig`):

  ```
  git pull && cd ios && xcodegen generate
  xcodebuild test -project Trafiken.xcodeproj -scheme Trafiken -destination 'platform=iOS Simulator,name=<iPhone>'
  xcodebuild archive -project Trafiken.xcodeproj -scheme Trafiken -destination 'generic/platform=iOS' \
      -archivePath build/Vagnkollen-1.3.xcarchive -allowProvisioningUpdates
  xcodebuild -exportArchive -archivePath build/Vagnkollen-1.3.xcarchive \
      -exportOptionsPlist AppStore/ladda-upp.plist -exportPath build/upp -allowProvisioningUpdates
  ```

  Den sista raden laddar upp till App Store Connect. Det går också att öppna
  arkivet i Xcode Organizer: **Distribute App** → **App Store Connect** → **Upload**.
  Widgeten är ny och behöver ett eget app-id och en appgrupp; Xcode skapar dem
  vid första bygget.
* **Prova på en riktig telefon före uppladdning** (har aldrig körts i Xcode):
  widgeten på hemskärmen och låsskärmen och att ett tryck på den öppnar
  hållplatsen, störningsknappen, uppdragen, knappen till expressbussarna vid
  Korsvägen, VoiceOver på kartan, och att favoriter från den gamla versionen är
  kvar efter uppdateringen.
* **I App Store Connect:** skapa version 1.3, klistra in Nyheter, Beskrivning och
  Notes på svenska och engelska, välj bygge 6, byt bilder och skicka in.
