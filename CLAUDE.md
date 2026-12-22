# sparvagnar

Göteborgs spårvagnar i rörelse på en schematisk linjekarta. Plan, faser och
hur rörelserna räknas står i README.md. Det här dokumentet ger sammanhang till
en Claude-session som kör i den här mappen på servern.

## Läge

- Fas 0–3 körs på servern. Fas 4 (kul och informativ för barn) är byggd:
  dag/natt, Åk med, avgångstavla, uppdrag, Visste du?, spårvagnsklocka.
  Efter git pull: docker compose restart sparvagnar (layouten läses vid start).
- Områdena väljs i en meny på sidan och i appen: Göteborgs spårvagnar,
  Göteborgs bussar och båtar, Göteborgs expressbussar, tåg i Västra Götaland, och bussar och tåg
  i Kungsbacka, Mölndal och Härryda, Partille, Lerum, Kungälv, Alingsås,
  Borås, Trollhättan och Vänersborg, Uddevalla, Lidköping och Skövde. Se
  `server/omraden.py` och tabellen i README.md. Spårvagnarnas layout ligger i
  `layout/`, de andras i `layout/<område>/`. Ett filter väljer slag av fordon
  och linjer.
- Varje område bygger sin egen dagliga tidtabell ur samma GTFS-fil, ett i
  taget, ungefär en halv minut var.
- iOS-appen (**Vagnkollen**) ligger i `ios/` (Swift, SwiftUI, XcodeGen) och
  byggs på en Mac med Xcode, inte på servern. Den öppnar direkt på livekartan,
  cachar karta/tidtabell med `ETag`, stöder hållplatssök, favoriter, snabblista
  för resmål och överlämning av tåg/fordon mellan områdeskartor via `/api/hitta`.
  Serverns adress står i `ios/Konfig/Lokal.xcconfig`, som inte checkas in.
  Widgeten med nästa avgång ligger i `ios/Widget/` och delar kod med appen i
  `ios/Delat/`. Den frågar servern på `/api/avgangar` (`server/avgangar.py`).
  App Store-texter (sv/en) och integritetspolicy finns i `ios/AppStore/`.
- Trafikstörningar: `server/storning.py` (Västtrafiks Störning v1), delas upp
  på områdena efter numren på linjer och hållplatser. Kräver att applikationen
  i Västtrafiks utvecklarportal har Störning v1; annars visas inga.
- Reseplanering på sidan och i appen: `server/resa.py` går vidare till
  Västtrafiks Planera Resa v4 (`/api/platser`, `/api/resa`), `web/resa.js`
  och `ios/Trafiken/Resa.swift`. Kräver bara `git pull` och omstart på servern.
- Sidan är till för ett barn: tydlig, rolig, inga tekniska ord i gränssnittet.
- Västtrafiks officiella spårvagnskarta har ingen öppen licens; använd den inte,
  länka till den.
- `poc/` är den första prototypen, publicerad som en fristående sida.

## Servern

- Gammal Intel-MacBook, macOS 15, 16 GB RAM. Delas med Spelkompisen
  (LaunchAgents `com.saman.*`) och Home Assistant-stacken i repot `rahbari`.
  Rör inte dem. Det här projektet har egen mapp, egen `docker compose` och
  egen `.env`.
- Upptagna portar: 8002, 5175, 3100, 3000, 8123 och 8124. Kartan använder
  8125 (`PORT` i `.env`). Ändras porten, uppdatera listan i rahbaris CLAUDE.md
  också.
- Ingen Homebrew, ingen sudo och ingen Python på Macen. Allt körs i Docker.

## Kommandon

- Kontroll av port, nycklar och tidtabell: `./scripts/check.sh`
- Starta: `docker compose up -d`. Efter `git pull`: `docker compose restart sparvagnar`
- Utifrån via Cloudflare Tunnel: `docker compose --profile natet up -d`, token i
  `.env` (`TUNNEL_TOKEN`). Adressen ställs in i Cloudflare, inte i repot.
- Logg: `docker compose logs -f sparvagnar`
- Läge: `curl -s localhost:8125/api/status`
- LOOM för layouten: LOOM:s egen Dockerfile bygger inte längre; bygg med
  Dockerfilen i README.md (`docker build -t loom .`), sedan
  `docker run --rm -i loom <verktyg>`. Kedjan per område står i README.md.

## Regler

- Inga hemligheter i git: `.env` och `data/`. Får du en nyckel i chatten,
  använd den men skriv den aldrig till en fil i repot.
- Repot är publikt. Inget om hemmet eller familjen här. Domänen och adressen
  till sidan står bara i Cloudflare, inte i repot.
  Områden beskrivs på kommunnivå; peka inte ut enskilda orter eller hållplatser.
- Kontona hos Västtrafik och Trafiklab skapar användaren själv.
- Layouten är vår egen. Rita inte av Västtrafiks linjenätskarta.
- Servern skrivs i Python med bara standardbiblioteket, som familjesidan i
  rahbari. Nycklarna stannar i containern.
- Hushåll med anropen: Trafiklab tillåter 60 hämtningar av tidtabellen på
  30 dagar. Västtrafiks positioner hämtas bara medan någon har sidan öppen.
- Committa och pusha efter varje avklarad fas.
