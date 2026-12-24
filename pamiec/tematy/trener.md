# 🏋️ Trener: apka treningowa (Pi 4 `~/trener/`)

Czytaj, gdy: Trener, Garmin, zegarek, plan treningów, jedzenie/kalorie, czat trenera, wygląd apki.
Kod i opis: `trener/README.md`, `SERWER.md`. Stałe ustalenia (reguły planu, wygląd, iOS): [trener-ustalenia.md](trener-ustalenia.md),
czytaj je przed zmianą planowania, promptów albo CSS/JS apki.

## Stan
- Działa od 17.11. Zastąpiła RestOrTrain (stary most usunięty 18.11). Dane Garmina z całej historii, analizy i plany
  Claude, plan w kalendarzu intervals.icu (główny, dwustronnie; rower/bieg na Garmina wysyła intervals, siłkę Trener), push, czat, dziennik kalorii, tło per urządzenie.
- Logowanie: to samo hasło co portal albo parowanie kodem (`python -m trener kod` na Pi). Z internetu przez Funnel.
- Ustalenia osobiste (profil, strefy, wzór tygodnia) są tylko na Pi: `dane/ustawienia.json` → `wymagania`.
- **Po zmianie .py w `trener/` zawsze restart trener-web** (inaczej działa stary kod z pamięci; wpadka 26.11).

## Otwarte
- [ ] **Rolka rowerowa (Antek 24.12):** wgrać na Pi `wiedza/02_rower.md` (md5 → kopia → scp) i dopisać rolkę do `ustawienia.json` → `sprzet`; czekało na zgodę Tailscale. Dopytać: wolne rolki czy z oporem/mocowaniem.
- [ ] **Przebiegi doby sprzed ~07.2026 (~1700 dni) idą po trochu: limit przywracania Garmina (DENIED).** Sprawdzić kv `zdrowie_przywrocone`/`zdrowie_odmowa`, ile dni dziennie przechodzi. Zaproponowany Antkowi oficjalny eksport konta Garmin; gdy go da, napisać import FIT. Podsumowania dni są komplet. Tempo ~31 dni/dobę (23.12) → całość ok. połowy lutego. 22.12 9:20: część dostępna od razu skończona (2008 dni, 2006 na NAS), po ~6,5 h przerwy Garmin nadal odmawia (0 przywróconych), brakuje przebiegów 1721 dni.
- [ ] Historia zdrowia: sprawdzić `zdrowie.stan(db)` (kv `zdrowie_historia_koniec` ustawione = gotowe, `z_uwagami` = dni bez przebiegu mimo podsumowania), rozmiar bazy i kopie na NAS. Przerwana wznawia się sama z timera co godzinę.
- [ ] **Apka siłowa WSTRZYMANA (Antek 9.12: przestała działać, „na razie jej nie robimy”; siłkę zapisuje na zegarku bez apki).** Stan na 9.12: (1) wgrać na zegarek nowy `bin/silka.prg` (`zbuduj.ps1`,
  kopia przez MTP: `Internal Storage\GARMIN\Apps`) — zegarek był odłączony; (2) Antek zgłosił „wywala z symulacji” —
  nie odtworzone (scenariusz w symulatorze bez wyjątków), czekamy na opis kroku albo log z Debug Console; (3) beta
  `.iq` wgrywa Antek na stronie deweloperskiej; (4) obejrzeć Dane → Rekordy na telefonie (nie widziane w przeglądarce).
- [x] Rekordy siłowe zegarek ↔ Trener ↔ Garmin — zrobione 9.12 (patrz dziennik).
- [ ] **Apka siłowa na fenixa (Connect IQ, `zegarek-silka/`).** Ustalone: własna watch-app (nie datafield), plan
  z Trenera przez makeWebRequest (bez slotów Workouts), łączenie/rozłączanie serii, powtórzenia z akcelerometru
  (~25 Hz; maszyny na nogi = ręczne +/−), RIR ze spadku prędkości/szarpania (kalibracja z odpowiedzi „ile jeszcze?”),
  aktywność „trening siłowy” z lapem na serię, log do Trenera, serie do Garmina z Pi.
  Zrobione 8.12: etapy 0–6 (kod). **Dalej (Antek, prawdziwe serie):** wgrać na zegarek (USB), siłka z „Debug raw
  data: On” → `strojenie.py` na nagraniach → parametry do `Powtorzenia.mc`; odpowiadać na „Reps left?”, żeby RIR się
  skalibrował; po pierwszej siłce z apki sprawdzić `zegarek_wyniki.garmin_stan` (czy PUT serii przeszedł na aktywności
  z CIQ) i zakładkę „Serie” w Garmin Connect.
  Wydanie: testy przez kabel (`.prg` do `GARMIN/APPS/`; ustawienia z telefonu nie działają → token z pliku spoza repo
  albo parowanie kodem), potem sklep Connect IQ jako **beta** (tylko konto Antka, `.iq` z `monkeyc -e`, instalacja
  i aktualizacje z apki Connect IQ, ustawienia w telefonie). Publicznie nie wydajemy.
- [ ] Antek: po synchronizacji Edge 1050 sprawdzić Trening → Treningi (10.12, 12.12), czy fenix ich już nie ma; przy pierwszym trenażerze sprawdzić import .zwo w Zwift/MyWhoosh.
- [ ] Antek: przejrzeć na fēniksie 7 trening „Test – tylne barki” (ćwiczenia A–G), które mają własną nazwę i animację.
  Potem zmienić mapowanie „odwodzenie ramion w opadzie” w `cwiczenia_antka.json` (teraz BENT_OVER_LATERAL_RAISE)
  i usunąć test (id w `~/trener/kopie/test-tylne-barki.id`).
- [ ] Antek: zakończyć stary plan Garmin Coach w Garmin Connect (53 treningi blokują limit; API ich nie usunie).
- [ ] Antek: czy zegarek po synchronizacji pobrał wszystkie treningi i czy usunięte z Connect schodzą z zegarka.
- [ ] Antek: mapowanie „Rozpiętki” (hantle vs maszyna); karta „Oceń nowe ćwiczenia” po siłce.
- [ ] Antek: przybliżanie przebiegu dwoma palcami na iPhonie (gdy nie działa, zostają przyciski − + ‹ › „cały”).
- [ ] Sprawdzić, czy `trener-historia` skończył: `kv.historia_postep == "gotowe"`.
- [ ] Antek: terminy ferii/egzaminów/zawodów (do periodyzacji).
- [ ] Ok. 6–13.12: czy spadek masy (średnia 7 dni) mieści się w 0,5–0,7%/tydz. i czy cel kcal ma sens.
- [x] Archiwum treningów kompletne (14.12): 1915/1915 szczegóły, FIT i NAS, 0 błędów; Pi 127 MB, NAS 149 MB. Nowe treningi dochodzą w cyklu.
- [ ] Antek: sprawdzić strzałkę ↓ i czy czat nadal czasem otwiera się na górze (nie odtworzone w teście).
- [ ] MyWhoosh → Garmin (`mywhoosh.py`): sprawdzić na pierwszej jeździe, czy `source` w intervals pasuje do `jest_mywhoosh`, czy upload i DELETE w intervals przeszły (`kv.mywhoosh`, `journalctl -u trener-cykl`).
- [ ] Po kilku przeplanowaniach sprawdzić w `journalctl -u trener-web` linie `claude …` i `przeplanowanie:` — ile trwa plan vs zegarek i czy kontrola nadal wymusza 2. rundę.
- [ ] Sprawdzić za kilka dni: czy intervals nie wysyła siłki od nowa po usunięciu (wtedy `usun_kopie_intervals` kasuje ją co cykl — log „puste siłki od intervals”), czy rowery 24.12+ doszły do Garmina (intervals wysyła ~7 dni naprzód) i czy Edge pobrał treningi z kalendarza.
- Pomysły: plan vs wykonanie w analizach, power curve, FTP z testu, pływanie.

## Dziennik (najnowsze na górze; starsze: `archiwum/sesje-*.md`)
- 2026-12-22: **Każda dana zdrowia w bazie (jak treningi).** Nowy `zdrowie.py`: 16 źródeł dziennych (tętno co 2 min, stres/Body Battery co 3 min, oddech, SpO2, HRV, kroki, piętra, ruch, cała noc, nawyki…), 20 okresowych (FTP, W/kg, próg, Endurance/Hill Score, predykcje, VO2max, kalorie, waga…), stan bieżący (strefy, rekordy, 1RM; zapis tylko przy zmianie). Surowe w `surowe`, spłaszczone w `dni_pelne`, postęp `zdrowie_stan`, kopia dnia na NAS `Trener/zdrowie/RRRR/`. `trener-zdrowie.timer` co godzinę (:07), po nim zaległa historia do 45 min. Czat: `dane_dni`, `porownaj_okresy`, `stan_biezacy`, zestawienia po dowolnym kluczu `typ.pole`, wykres „doba” (`/api/doba/<d>`). Analiza poranna dostaje całą noc, tygodniowa porównanie z 4 tygodniami. Pobieranie historii (od 24.06.2021, ~1900 dni) puszczone jako `trener-zdrowie-hist`. Kopia (z bazą) ~/kopie/2026-12-22-zdrowie.
- 2026-12-19: **Czas przed ekranem iPhone'a: domena Pi 7 h/dzień.** Z logów trener-web: apka widoczna ~10 min (zapytania `/api/wersja` co minutę tylko na ekranie). Pod tą samą domeną jest też portal (Funnel :8443) i odpytuje Pi całą dobę (~865 zapytań/h: minecraft 15 s, alarmy, automaty, todo; brak pauzy w tle; najpewniej otwarta karta na PC). iOS znany z liczenia web-apek z ekranu początkowego w tle/po zablokowaniu. `app.js`: timery `sprawdzDane` i `sprawdzWersje` stoją, gdy apka w tle. Portal: pauza w tle do zrobienia za zgodą (restart home-portal). Kopia ~/kopie/2026-12-19-tlo.
- 2026-12-18: Na prośbę Antka RAMPA na sob 19.12, long ride 3:00 Z2 na ndz 20.12 — zamienione przez przesunięcie zdarzeń w intervals (pierwszy prawdziwy test `kalendarz.synchronizuj`: plan, Garmin (przez intervals) i pusta siłka z intervals usunięta — OK). Góra B 18.12 zrobiona w całości (73 min).
- 2026-12-17 (4): **intervals.icu = główny kalendarz planu (dwustronnie).** Nowy `kalendarz.py`: `pobierz_zmiany` (intervals → plan:
  przeciągnięty kafelek = zmiana dnia, nazwa, opis, kroki z edytora intervals (`workout_doc`) albo z linii „• …” siłki,
  usunięcie, nowy trening Antka → wiersz planu `zrodlo` „intervals: Antek …”, oryginał w intervals zastąpiony przez
  `trener-<id>`), `po_zmianie` (plan → intervals + siłka → Garmin), `synchronizuj` (oba). Wzorzec „jak intervals to
  ma” w kv `mywhoosh_plan` (h, id, d, n, o, w; z odpowiedzi bulk upsert). Odpalane: `szybki` co 5 min, cykl na
  starcie (0c) i po przeplanowaniu/czacie/przycisku. Plan: treningi z polem `antek` planowanie zostawia. Garmin:
  Trener wysyła już TYLKO siłkę (`zegarek.synchronizuj_plan`; przeniesiona siłka = stara definicja usunięta, nowa
  wysłana), rower i bieg ma wysyłać intervals (bieg dostaje kroki w składni intervals, % HR max). Odczyt z Garmina
  zostaje (decyzja Antka: readiness, Body Battery, serie). `ustaw_ftp`: FTP roweru w intervals = FTP Trenera
  (było 253 z badań → 231). Most MyWhoosh → Garmin bez zmian. Test na żywo: przeniesienie roweru i siłki tam i z
  powrotem OK. Kopia ~/kopie/2026-12-17-intervals-centrum (z bazą).
  **Potem:** „Upload planned workouts” w intervals był już włączony → w Garminie dublowały się jazdy (sobota: nasza +
  od intervals). Usunięte wszystkie 25 jazd/biegów Trenera z Garmina (ze znacznikiem), wiersze rower/bieg → `w_apce`
  (przeszłe `zdjety`). intervals wysyła też siłkę — PUSTĄ (sam opis, krok „other”, `consumerName` „Intervals.icu
  Training”): `zegarek.usun_kopie_intervals` ją kasuje (cykl/sprzątanie i po zmianie planu; obejrzane w kv
  `garmin_nie_intervals`). Apka: rower/bieg „📅 w intervals.icu → Garmin i MyWhoosh”. Antek: odczyt danych zostaje
  z obu stron (Garmin + intervals), planowanie tylko w intervals.- 2026-12-17 (2): **Maks. progres rowerowy + test rampowy.** `rampa.py`: test jak na badaniach (3 min, od 100 W co +25 W, do odmowy; LAP przy odmowie), po jeździe (cykl krok 0c, rozpoznaje po nazwie albo tytule w planie „RAMPA”) okrążenia z `/activity-service/activity/{id}/splits` → Wmax (ostatni pełny + ułamek), FTP ≈ 0,80×Wmax → kv `rampa` + ustawienie `ftp_reczne` (`cel.ftp` bierze je, gdy nowsze niż Garmin; `cel.progi` pokazuje stopnie z tętnem do LT1/LT2). Ustawienia: `rower_tyg` [10,12] (kontrola: rower ≥90%), `gora_min_max` [45,55], `nogi_tyg_daty` [[2027-03-01,1]], `objetosc_tyg` [13,16], `minima.sob_rower_min` 210. Makrocykl od nowa: F1 17.12–10.01, F2 11.01–7.02, F3 8–28.02 (narty), F4 marzec (2. rampa), F5 taper, F6. Plan 4–17.01 trenera: lżejszy tydz., potem pon Z2 1:45, śr tempo, czw SST 3×15 (2 h), sob 3:45 h. Na prośbę Antka (sprzątanie przed świętami): sob 19.12 long ride 3:00 Z2 (bez tempa), RAMPA w ndz 20.12 zamiast Nóg B + roweru; test FTP 26.12 zastąpiony long ride 3:00 + 2×20 SST. FTP 231 (Garmin) do czasu rampy. Kopia ~/kopie/2026-12-17-rampa (z bazą). **Potem: rampa DOKŁADNIE jak na badaniach** — badania wydolnościowe 10.07.2026 (aktywność 23544746700, „Kolarstwo w pomieszczeniu”, dzień po „Otwieracze przed badaniem”; PDF-a nie ma na Pi/NAS): z przebiegu zegarka protokół 5 min ~70 W, potem stopnie 2 min (nie 3) +30 W od 75 W, ostatni pełny 315 W, odmowa na starcie 345 W, HRmax 209 (tętno na stopniach: 75→124, 135→151, 195→175, 255→193, 315→207). `rampa.py`: START 75, KROK 30, 2 min, FTP ≈ 0,75×Wmax, `BADANIA` do porównania, opisy na stopniach 315/345 W. Ndz 20.12 „RAMPA jak na badaniach (10.07)” ~46 min.
- 2026-12-17 (3): **Protokół rampy z PDF-ów badań** (Gmail, wątek „Badania” z 10.07, 4 PDF z laboratorium; nie trzymać w repo): „Protokół obciążenia 80-30” = start **80 W, +30 W co 2 min** (2 min potwierdza zegarek; Antek pamiętał 3 min — błędnie). Wmax 350 W = wejście na 350 i odmowa, ostatni pełny 320 W (moc zegarka ~5 W niżej niż ergometr). `rampa.py`: START 80, stopnie do 440 W; wyniki badań (ostatni pełny, Wmax, HRmax, VT1/VT2) tylko w `ustawienia.json` na Pi → `badania` (już nie w kodzie). Ndz 20.12 przegenerowana (opisy na 320/350 W), zegarek + intervals zsynchronizowane. Kopia ~/kopie/2026-12-17-rampa-80.
- 2026-12-17: **Rowery z powrotem w kalendarzu Garmin Connect** (Antek: „ma być w kalendarzu”, cofa ustalenie z 6.12). `zegarek.wyslij`: rower = push na Edge + schedule w kalendarzu (ustawienie `rower_kalendarz`, domyślnie tak; idzie też na zegarek). 18 przyszłych jazd (17.12–10.01) dopisanych do kalendarza skryptem (nazwy zostały z datą na początku). Kopia ~/kopie/2026-12-17-rower-kalendarz. **Potem: „jak 2 trenerów, którzy się kłócą”** (analiza po treningu: „Za mocno na F0, jutro twarde wolne”). `kontekst.pelny` ma teraz `plan._styl` + blok „JEDEN TRENER, JEDNO ZDANIE” (plan, także ręczny, jest wzorcem; zmęczenie/niskie HRV/gotowość w bloku są zamierzone; przy gorszych danych modyfikacja, nie „odpocznij”), więc plan, analizy i czat mówią to samo (z promptu planu `_styl` usunięty, bo jest w kontekście). `analiza`: wzorcem jest zaplanowany trening z PLANU, faza to tło. Makrocykl: F0 do 16.12, F1 od 17.12. Analiza z 17.12 przeliczona na nowo („Tempo zrobione, ale tętno wysoko — sobotę dopasuj”), stara usunięta. Kopia ~/kopie/2026-12-17-jeden-trener (z bazą). Antek: sob 19.12 pełne 3 h bez skracania, Góra B przeniesiona na pt 18.12 (zamiast wolnego).
- 2026-12-16 (2): **Trener sam planuje jak junior (nie tylko plan ręczny).** `plan._styl` w prompcie (minimum jazdy, sob najdłuższa ≥2:30, ndz rower po nogach, pon/czw długie, śr/pt krótko-mocno albo wolne, 2 jakości, gorsze dane = zamiana intensywności, nie cięcie do zera, przełożenie = ta sama treść). `_minima` w kontroli (ustawienia `minima` {rower_min 45, sob_rower_min 150, ndz_rower_min 60, jakosci_tyg 2}, `objetosc_tyg` [10,15] jako DOLNA granica; tydzień lżejszy: sob ≥90 min, ≥60% dolnej granicy, 1 jakość; fazy taper/narty/luz/regeneracja zwolnione), `_jakosc` (≥12 min Z3+ albo intensywna). `_spadek`: zmiana z czatu (szybko) nie może obciąć objętości >15% bez prośby o mniej/choroby. Reguła 48 h po nogach przy `kontrola_objetosci: false` tylko dla jednostek >90 min. Stary punkt ZASAD o Push/Pull/Full Upper usunięty (wymagania mają pierwszeństwo). `cel.zbuduj`: widełki `objetosc_tyg` w prompcie + klamra w fazach budowy. Test na żywo: tydzień 4–10.01 trener sam dał tydzień lżejszy 8–8:30 h (po 10/13/14 h), sob 1:45, ndz siłka + rower 1 h, czw sweet spot. Kopia ~/kopie/2026-12-16-styl.