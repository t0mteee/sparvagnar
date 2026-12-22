# Privacy Policy for Vagnkollen

Last updated 22 December 2026.

Vagnkollen displays public transport in West Sweden on a live map and helps
you plan journeys. The app has no ads and no cross-app tracking.

## What the app sends

- **Your location**, only when you ask the app to find your nearest stop and
  have granted location permission. When you plan a journey from your current
  location, your position is sent to the app's server, which queries
  Västtrafik's journey planner for the nearest stop. Coordinates are rounded
  before querying Västtrafik. The app does not build a location history.
- **Your journey searches**, such as stops, places, and times. These are sent
  the same way to Västtrafik's journey planner.
- **The stop shown in the widget**, if you add one to your Home Screen or Lock
  Screen. The widget asks the app's server for the next departures from that
  stop, and the server asks Västtrafik.

The server temporarily caches search queries, places, journey results, and departures in
shared memory to reuse results and reduce requests to Västtrafik. This cache
is not linked to any user account or TelemetryDeck ID. Results remain in memory
until cleared, evicted, or the server restarts. The app's server does not keep
HTTP request logs.

IP addresses are used temporarily in server memory for rate limiting to protect
the service against abuse.

## Anonymous analytics

The app sends anonymous usage statistics to TelemetryDeck, a service hosted in
the EU, so we can understand which features are used (for example app launches,
selected map area, opening a stop, or searching a journey). Analytics never
include your location, search queries, or which stops you view. The device
receives a random identifier that is hashed before being sent and is never
linked to a name or contact details. Learn more at
https://telemetrydeck.com/privacy/.

## What the app stores on your device

Your preferences, such as map area, filters, theme, sound, favourite stops,
quick-list favourite destinations, recent places, and a local cache of the map
and today's timetable so the app starts quickly. Apart from what is listed
under "What the app sends", everything stays on your device, and it is removed
if you delete the app.

## What the app does not do

The app does not ask for your name, email address, or contacts. It contains no
advertising. Transit and journey data is retrieved from Västtrafik's open APIs
and Trafiklab, and anonymous usage statistics are handled by TelemetryDeck.
Connections to the app's server pass through Cloudflare, which processes
connection metadata to deliver and protect the service.

## Transit data

Timetables and real-time data come from Västtrafik and Trafiklab open data
(CC0).

## Questions

Open an issue at https://github.com/t0mteee/sparvagnar/issues.
