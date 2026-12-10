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
- Google na iPhonie po „Rozwiń URL” daje stronę zgody (consent) bez współrzędnych; strona Google z ciasteczkiem też
  ich nie ma (sama aplikacja JS). Zostaje adres z linku → Nominatim. Etykiety bez adresu („Dom”) nie zadziałają.
- ntfy.sh: limit ~1 zapytanie / 5 s → odpytywanie co 6 s; 429 ignorowany.
- Tło (temporal event + `requestApplicationWake`) wyłączone na prośbę Antka (przeszkadzało); glance zostaje.
- Dotyk CIQ: tap → najpierw `onSelect`; `onTap` (współrzędne względem widoku) dopiero gdy `onSelect` zwróci false.
  START/ENTER przez `onKey`. Sprawdzone klikaniem w symulatorze Edge 1050 (`klik2.ps1` w scratchpadzie).

- Edge 1050: klawiatura Connect IQ (TextPicker) nie przyjmuje liter → kanał wbudowany przy buildzie z
  `Documents\Garmin\klucz
awiguj.json` (poza repo), `demo/Konfig.mc` pusty w repo.

## Otwarte
- [ ] Wgrać nową wersję (nowy wygląd, tło, glance) na fēniksa: `bin/nawiguj.prg` przez MTP. Connect IQ Store odpada
  (bez konta dewelopera w sklepie), więc instalacja tylko kablem, a ustawienia na zegarku.
- [ ] Sprawdzić na zegarku: pytanie z tła „Otworzyć?” (w symulatorze nie testowane), glance, Google z adresem
  (np. sklep), trasę z Apple Maps.
- [ ] Sprawdzić na urządzeniu „Zmień nazwę” i „Usuń” (popView po TextPicker / Confirmation: czy wraca do listy,
  a nie wychodzi z apki). W symulatorze nie dało się kliknąć.

## Dziennik
- 2026-12-10 (3): Edge: karty 2×3, przyciski Opcje/NAWIGUJ, dotyk naprawiony (tap szedł jako onSelect = zawsze
  pierwszy kafelek). Tło wyłączone. Wgrane na Edge 1050; fēnix na końcu.
- 2026-12-10 (2): Google „Dom” = ten sam link co raz → apka go pomijała jako powtórkę. Skrót dopisuje `#[Bieżąca data]`,
  apka ignoruje `#…`. Etykiety bez adresu brane z listy na zegarku (po nazwie). Zegarki: siatka 6 ikon zamiast
  przewijanej listy, osobne listy Zapisane / Ostatnie. Edge bez zmian (nietestowany na żywo).
- 2026-12-10: Skrót na iPhonie zrobiony; Apple Maps (miejsce) działa na zegarku. Poprawki: rozpakowanie linku consent
  Google, adres zamiast nazwy firmy, trasa Apple (cel zamiast startu). Nowy wygląd (4 układy, kompas, NOWY CEL),
  odbiór co 6 s, tło co 5 min z pytaniem „Otworzyć?”, glance, Venu X1. Testy 6/6.
- 2026-12-09: Start projektu. Parser (Google/Apple/Waze/geohash/tekst, testy 4/4 na fenix i edge530), lista miejsc,
  ulubione, „Zapisz to miejsce”, odbiór ntfy, geokodowanie OSM, start nawigacji Garmina (w symulatorze „Launch Waypoint?”
  na fēniksie, Edge 1040 i Edge 530). Build `.iq` na 10 modeli.
