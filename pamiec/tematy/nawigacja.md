# 🧭 Nawiguj do: cel z Map na Garmina (`zegarek-nawigacja/`)

Czytaj, gdy: nawigacja na zegarku/Edge, przesyłanie celu z Google/Apple Maps/Waze, Skrót iPhone, ntfy.
Pełny opis i instrukcja Skrótu: `zegarek-nawigacja/README.md`.

## Stan
- Apka Connect IQ (watch-app) na fēnix 7 Pro + Edge 530/830/1030/1030+/540/840/850/1040/1050, minApi 3.2.
- Bez serwera i bez Pi (Antek tak chciał). Cel: pole „Cel” w ustawieniach Connect IQ albo kanał ntfy (Skrót iPhone /
  apka ntfy na Androidzie) → parser `Cel.mc` → lista miejsc w Storage → `PersistedContent.saveWaypoint` +
  `System.exitTo(waypoint.toIntent())` = natywna nawigacja Garmina (Garmin pyta „Launch Waypoint?”, potem o aktywność).

## Ustalenia
- Czytanie nawigacji Google/Waze z powiadomień odpada: iOS nie pozwala, a Antek nie ma Maca. Garmin prowadzi sam.
- Nazwa kanału ntfy = sekret (tylko w ustawieniach apki / na zegarku, nigdy w repo).
- Garmin przycina nazwy waypointów (fēnix 15 znaków) → porównanie po początku nazwy (`Miejsca.taSama`).
- API 3.3 (Edge 530/830/1030): bez `substring(x, null)` i `slice(x, null)`, bo wywala w runtime.
- Wersja z kabla nie dostaje ustawień z telefonu → kanał można wpisać na zegarku (menu „Kanał ntfy”).

## Otwarte
- [ ] Wgrać `bin/nawiguj.prg` na fēniksa (MTP) albo betę `bin/nawiguj.iq` do Connect IQ Store, a Edge'a z tej samej bety.
- [ ] Antek: zbudować Skrót „Na Garmina” (README) i sprawdzić na żywo z Google, Apple i Waze, bo ntfy był testowany
  tylko na pustym kanale (200, text/plain), a odbiór na zegarku nie był sprawdzony na prawdziwym telefonie.
- [ ] Sprawdzić na urządzeniu „Zmień nazwę” i „Usuń” (popView po TextPicker / Confirmation: czy wraca do listy,
  a nie wychodzi z apki). W symulatorze nie dało się kliknąć.

## Dziennik
- 2026-12-09: Start projektu. Parser (Google/Apple/Waze/geohash/tekst, testy 4/4 na fenix i edge530), lista miejsc,
  ulubione, „Zapisz to miejsce”, odbiór ntfy, geokodowanie OSM, start nawigacji Garmina (w symulatorze „Launch Waypoint?”
  na fēniksie, Edge 1040 i Edge 530). Build `.iq` na 10 modeli.
