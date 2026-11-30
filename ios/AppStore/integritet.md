# Integritetspolicy för Vagnkollen

Senast ändrad 30 november 2026.

Vagnkollen visar kollektivtrafiken i Västra Götaland på en karta och hjälper
dig att planera resor. Appen har inga konton, ingen reklam och ingen
spårning mellan appar.

## Vad appen skickar

- **Din position**, bara om du ber appen hitta dig och har gett den lov.
  Positionen används för att hitta hållplatsen närmast dig. När du planerar
  en resa från där du är skickas positionen till appens server, som frågar
  Västtrafiks reseplanerare efter närmaste hållplats. Servern sparar inte
  positionen och för ingen logg över anropen.
- **Det du söker på** i reseplaneringen, som hållplatser och tider. Det går
  samma väg, till Västtrafiks reseplanerare, och sparas inte heller.

## Anonym statistik

Appen skickar anonym statistik till TelemetryDeck, en tjänst i EU, för att vi
ska se vilka delar av appen som används. Det är saker som att appen startades,
vilket område som valdes och att någon öppnade en hållplats eller sökte en
resa. Statistiken innehåller aldrig din position, vad du söker på eller vilka
hållplatser du tittar på. Telefonen får ett slumpat id som hashas innan det
skickas, så det går inte att koppla till dig. Läs mer på
https://telemetrydeck.com/privacy/.

## Vad appen sparar på telefonen

Dina val, som område, filter, tema, ljud, favorithållplatser, din snabblista
med favoritresmål, senaste sökta platser, samt en lokal kopia av kartan och
dagens tidtabell så att appen startar snabbt. Allt stannar på telefonen och
försvinner om du tar bort appen.

## Vad appen inte gör

Appen samlar inte in namn, e-post, kontakter eller annat som kan kopplas till
dig. Den har ingen reklam och använder inga tjänster från tredje part utöver
Västtrafiks öppna API:er och TelemetryDecks anonyma statistik.

## Trafikdata

Tidtabeller och realtid kommer från Västtrafiks och Trafiklabs öppna data
(CC0). Vagnkollen är inte gjord av Västtrafik och har inget samarbete med
Västtrafik.

## Frågor

Skriv ett ärende på https://github.com/t0mteee/sparvagnar/issues.
