# Vagnkollen (Trafiken) för iOS

En riktig app för kartan, skriven i Swift och SwiftUI (iOS 17 och senare).
Den ritar linjekartan och vagnarna själv och hämtar allt från samma server som
sidan (`server/`): `/api/dag`, `/api/live`, `/api/karta` (cachade lokalt med
`ETag`), `/api/hitta`, `/api/storningar`, `/api/avgangar` (widgeten), samt `/api/platser` och
`/api/resa` för reseplaneringen.
Nycklarna till Västtrafik och Trafiklab stannar på servern.

## Bygga

Kräver Xcode och [XcodeGen](https://github.com/yonaskolb/XcodeGen), som gör
Xcode-projektet av `project.yml`.

```
brew install xcodegen          # en gång
cd ios
cp Konfig/Lokal.exempel.xcconfig Konfig/Lokal.xcconfig   # fyll i server, bundle-id och team
xcodegen generate
open Trafiken.xcodeproj
```

`Konfig/Lokal.xcconfig` checkas inte in: där står serverns adress, appens
bundle-id, utvecklarteam och eventuellt `TELEMETRYDECK_APP_ID`. Utan den pratar
appen med en server på `localhost:8125`.

Appen och widgeten delar favoriterna genom en appgrupp, `group.` följt av
bundle-id:t (`Konfig/AppGrupp.entitlements`). Xcode skapar den åt
utvecklarteamet första gången man bygger, om *Automatically manage signing* är
på. Med `xcodebuild` behövs `-allowProvisioningUpdates` den gången. Versionen
står på ett ställe i `project.yml`, för båda måste ha samma.

Kör `python3 bygg_sokindex.py` när filerna i `layout/` har ändrats. Det
genererar `Trafiken/Sokindex.json` med hållplatser och linjer på de övriga
kartorna. Den aktiva kartan söker alltid i den laddade tidtabellen.

Kör enhetstesterna med Product → Test i schemat Trafiken på en iPhone-simulator.

## Filerna

- `Modell.swift`: serverns JSON (inkl. `omradeRutor` och `/api/hitta`) och dagens tidtabell.
- `Delat/Delat.swift`: det som appen och widgeten har gemensamt: serverns adress, favoriterna, avgångarna i widgeten och när den ritas om.
- `Widget/AvgangsWidget.swift`: widgeten med nästa avgångar, på hemskärmen (liten och mellan) och låsskärmen. Man väljer favorit genom att hålla på den. Den hämtar ungefär var 25:e minut, räknar ned däremellan, och har en knapp för att uppdatera direkt.
- `Widgetdelning.swift`: lämnar favoriterna och filtret till widgeten när de ändras.
- `Server.swift`: nätverksanrop, lokal `ETag`-diskcache för karta/tidtabell och vänliga svenska feltexter.
- `Lage.swift`: var en tur är vid en viss tid, samma räkning som sidan.
- `AppModell.swift`: område, klocka, realtid (ett missat svar gör inget, och den valda vagnen behålls när man spolar eller realtiden tystnar), kartutsnitt med begränsad panorering och glidtröghet, val, favoriter, Åk med (inkl. automatisk överlämning över kartgränser) och snabb platsmatchning.
- `KartStart.swift`: introduktion, svepbara favoriter med avgångar, tidtabellsmarkering och StoreKit-fråga efter fem användningsdagar och visad resa.
- `KartSok.swift`: lokalt sökindex för hållplatser och linjer i alla områden, med alternativa namn för Göteborg Central.
- `KartVy.swift`: kartan och vagnarna i SwiftUI Canvas, med pausad animering i bakgrunden och tydlig förseningskapsel.
- `Vyer.swift`: huvudvyn som öppnar direkt på livekartan, slimmad toppanel, sök-/rese-pill, hållplatssök med favoriter/knutpunkter, kompakt vagnkort med Åk med till höger, expanderbart helskärmskort och avgångstavla.
- `Tema.swift`: dag och natt, samt linjeskylten.
- `Resa.swift`: reseplaneringen med snabblista för favoritresmål, senaste platser, senare avgångar, resedetaljer och resan ritad på kartan.
- `Filter.swift`: vilka slags fordon och linjer som syns, samt områdesmenyn (inkl. "Där jag är").
- `Uppdrag.swift`: uppdragen (flaggan uppe till höger), samma som på sidan: hitta en vagn på en viss linje eller på väg till ett visst ställe. Konfetti, tre ringningar och ett nytt uppdrag när man har hittat rätt.
- `Upplasning.swift`: kartan för VoiceOver och andra hjälpmedel. Vagnarna och hållplatserna på skärmen läses upp och går att öppna, och medan man åker med hörs varje ny hållplats. Räknas bara när ett hjälpmedel är på.
- `Storning.swift`: trafikstörningarna (`/api/storningar`, hämtas bara när `/api/live` säger att de är nya): knappen med antalet, listan, trianglarna på kartan och raderna på tavlan och vagnens kort.
- `Ljud.swift`: spårvagnsklockan och tutan när man åker med (av/på i Inställningar).
- `Start.swift`: inställningarna (Automatiskt/Dag/Natt-tema, ljud, kartreglage och Om Vagnkollen).
- `Telemetri.swift`: anonym användningsstatistik via TelemetryDeck (EU, ingen spårning), bara om `TELEMETRYDECK_APP_ID` står i `Lokal.xcconfig`.
- `Fakta.swift`: Visste du?, fakta ur dagens tidtabell med stängningsknapp.

## App Store

Se `AppStore/texter.md` för svenska och engelska texter, integritetsdeklaration
(App Privacy / TelemetryDeck), granskningsanteckningar och uppladdningschecklista,
samt `AppStore/integritet.md` för integritetspolicyn.
