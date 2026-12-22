# Integritetspolicy för Vagnkollen

Senast ändrad 22 december 2026.

Vagnkollen visar kollektivtrafiken i Västsverige på en karta och hjälper
dig att planera resor. Appen har ingen reklam och ingen spårning mellan appar.

## Vad appen skickar

- **Din position**, bara om du ber appen hitta dig och har gett den lov.
  Positionen används för att hitta hållplatsen närmast dig. När du planerar
  en resa från där du är skickas positionen till appens server, som frågar
  Västtrafiks reseplanerare efter närmaste hållplats. Vid sökning efter
  närmaste hållplats avrundas koordinaterna innan servern frågar Västtrafik.
  Appen bygger inte upp någon positionshistorik.
- **Det du söker på** i reseplaneringen, som hållplatser och tider. Det går
  samma väg, till Västtrafiks reseplanerare.
- **Hållplatsen i widgeten**, om du lägger en widget på hemskärmen eller
  låsskärmen. Widgeten frågar appens server efter nästa avgångar därifrån, och
  servern frågar Västtrafik.

Servern mellanlagrar sökord, platser, resesvar och avgångar i ett gemensamt arbetsminne
för att kunna återanvända resultaten och minska antalet anrop till
Västtrafik. Mellanlagringen kopplas inte till något användarkonto eller
TelemetryDeck-id. Resultaten kan finnas kvar i minnet tills cachen rensas,
ersätts eller servern startas om. Appens server för ingen HTTP-anropslogg.

IP-adresser används tillfälligt i serverns arbetsminne för att begränsa
antalet sökningar och skydda tjänsten mot överbelastning.

## Anonym statistik

Appen skickar anonym statistik till TelemetryDeck, en tjänst i EU, för att vi
ska se vilka delar av appen som används. Det är saker som att appen startades,
vilket område som valdes och att någon öppnade en hållplats eller sökte en
resa. Statistiken innehåller aldrig din position, vad du söker på eller vilka
hållplatser du tittar på. Telefonen får ett slumpat id som hashas innan det
skickas. Identifieraren kopplas inte till namn eller kontaktuppgifter. Läs mer på
https://telemetrydeck.com/privacy/.

## Vad appen sparar på telefonen

Dina val, som område, filter, tema, ljud, favorithållplatser, din snabblista
med favoritresmål, senaste sökta platser, samt en lokal kopia av kartan och
dagens tidtabell så att appen startar snabbt. Allt utom det som står under
"Vad appen skickar" stannar på telefonen, och det försvinner om du tar bort
appen.

## Vad appen inte gör

Appen ber inte om namn, e-post eller kontakter. Den har ingen reklam.
Trafik- och reseuppgifter hämtas från Västtrafiks öppna API:er och Trafiklab,
och användningsstatistiken hanteras av TelemetryDeck. Anslutningen till
appens server går genom Cloudflare, som behandlar anslutningsuppgifter för
att leverera och skydda tjänsten.

## Trafikdata

Tidtabeller och realtid kommer från Västtrafiks och Trafiklabs öppna data
(CC0).

## Frågor

Skriv ett ärende på https://github.com/t0mteee/sparvagnar/issues.
