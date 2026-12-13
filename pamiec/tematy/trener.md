# 🏋️ Trener: apka treningowa (Pi 4 `~/trener/`)

Czytaj, gdy: Trener, Garmin, zegarek, plan treningów, jedzenie/kalorie, czat trenera, wygląd apki.
Kod i opis: `trener/README.md`, `SERWER.md`. Stałe ustalenia (reguły planu, wygląd, iOS): [trener-ustalenia.md](trener-ustalenia.md),
czytaj je przed zmianą planowania, promptów albo CSS/JS apki.

## Stan
- Działa od 17.11. Zastąpiła RestOrTrain (stary most usunięty 18.11). Dane Garmina z całej historii, analizy i plany
  Claude, treningi same idą na zegarek, push, czat, dziennik kalorii, tło per urządzenie.
- Logowanie: to samo hasło co portal albo parowanie kodem (`python -m trener kod` na Pi). Z internetu przez Funnel.
- Ustalenia osobiste (profil, strefy, wzór tygodnia) są tylko na Pi: `dane/ustawienia.json` → `wymagania`.
- **Po zmianie .py w `trener/` zawsze restart trener-web** (inaczej działa stary kod z pamięci; wpadka 26.11).

## Otwarte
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
- [ ] Archiwum treningów: sprawdzić, czy doszło do końca (`archiwum.stan`: fit/nas = 1915+), i błędy w `archiwum.blad`.
- [ ] Antek: sprawdzić strzałkę ↓ i czy czat nadal czasem otwiera się na górze (nie odtworzone w teście).
- Pomysły: plan vs wykonanie w analizach, power curve, FTP z testu, pływanie.

## Dziennik (najnowsze na górze; starsze: `archiwum/sesje-*.md`)
- 2026-12-13: **Zestawienia + pełne archiwum + czat na dół.** `trener/zestawienia.py`: dowolny parametr z treningów (przyjazne nazwy, siłka z serii: objętość/max ciężar/e1RM/powt. dla ćwiczenia, dni: HRV, sen…, albo surowy klucz Garmina) na treningach lub w tygodniach/miesiącach/latach (średnia/suma/max/min/liczba/mediana) + trend. Czat: pole `zestawienia` → druga runda z liczbami, wykres `rodzaj: zestawienie` (linia+trend albo słupki, kafle, tabela z paskami i ▲▼, 🏆) policzony przy zapisie (`wykresy[].dane`); katalog parametrów w prompcie. `trener/archiwum.py`: dla każdej aktywności pełne `get_activity` (tabela `archiwum`), przebieg (`przebiegi`), oryginalny FIT (`dane/archiwum/RRRR/<dzień>_<id>.fit.zip`) i kopia na NAS `/mnt/nas/Raspberry/Trener/treningi/RRRR/` (.fit.zip + .json); cykl krok 9, 25/cykl od najnowszych (1915 aktywności ≈ 19 h). Czat: trzymanie dołu 6 s + po animacji zakładek, strzałka ↓ `#na-dol`. Wcześniej tego dnia (9.12): usunięta 8,7-min siłka z apki zegarka (Garmin + baza, kopia FIT `~/kopie/2026-12-09-usun-silka/`). Kopia ~/kopie/2026-12-13-zestawienia, restart trener-web.
- 2026-12-09 (4): **Apka siłowa: ostatnio, rozgrzewka, progresja, tętno regeneracji, ETA, podsumowanie, wykres.**
  Zegarek: `Trening.rozgrzewka/progresja/eta/tonaz/hrrSrednio`, `PodsumowanieView`, strona PROGRES w szczegółach,
  „ost.” pod nazwą, ETA na starcie i w panelu bocznym, bez obwódki kg na ekranie serii (strefa dotyku niewidoczna).
  Trener (Pi, kopia ~/kopie/2026-12-09-funkcje, md5 zgodne, restart): `rekordy.historia/dla_planu/tekst_dla_trenera`,
  plan dla zegarka z `o/od/h/pt` (~1,7 kB), kontekst „SIŁKA Z APKI NA ZEGARKU”, ZASADY planu (rozgrzewka robi
  zegarek, kg co 0,25, progresja z zegarka). Testy 14/14, scenariusz w symulatorze bez wyjątków. Zegarek nie
  podłączony — `bin/silka.prg` do wgrania.
- 2026-12-09 (3): **Rekordy siłowe + wdrożenie na Pi.** Tailscale SSH wymagał potwierdzenia (Antek zatwierdził link).
  Pi: `silka_zegarek.py` + `web.py` (szczegóły treningu dla kalendarza; kopia ~/kopie/2026-12-09-zegarek-trening),
  potem nowy `rekordy.py`, `web.py` (`/api/rekordy`, `/api/zegarek/rekordy`), `cykl.py` (krok 8: rekordy Garmina),
  `static/app.js` (Dane → Rekordy); kopia ~/kopie/2026-12-09-rekordy, md5 zgodne, restart trener-web. Garmin ma
  rekordy siłowe tylko jako „maks. ciężar” 5 bojów (typy 28–32, bez nazwy ćwiczenia): u Antka wyciskanie 30, przysiad
  40, martwy 80, wiosłowanie 40 kg. Z historii serii Trener liczy 26 ćwiczeń (np. martwy 80×6 → 1RM 96, 06.11).
  Zegarek: synchronizacja przy starcie, rekord w szczegółach ćwiczenia, data + trening w liście. Testy 13/13.
- 2026-12-09 (2): **Apka siłowa: edytor pole po polu, kg co 0,25.** `EdycjaView`: jeden ekran na pole — powt. →
  kg setki → dziesiątki → jedności → po przecinku (.0/.25/.5/.75, z przeniesieniem) → RIR; skrót całości na dole,
  START / swipe w lewo / tap na skrócie = następne pole. `TreningView.kg` pokazuje 22.25; ramka kg na ekranie serii
  zmniejsza czcionkę dla „102.25”. Testy 12/12. Nie wgrane (zegarek odłączony, Pi czeka na Tailscale).
- 2026-12-09: **Apka siłowa: klikalny kalendarz, rekordy, talerze, +30 s.** `KalTreningView` (+ „ZRÓB DZIŚ”),
  `Rekordy.mc` (e1RM, różnica do rekordu w serii, lista rekordów swipe w dół na starcie), talerze w szczegółach,
  tap na czasie przerwy +30 s. Trener: `silka_zegarek.trening` + `/api/zegarek/trening`, `id` i „zrobione” dla
  wszystkich dni w kalendarzu — **jeszcze nie na Pi** (Tailscale SSH chciał dodatkowego potwierdzenia logowania).
  Scenariusz w symulatorze (start z czujnikami, lapy, panele, szczegóły, edytor, kalendarz, zapis) bez wyjątków.
  Testy 11/11.
- 2026-12-08 (12): **Apka siłowa: dzień bez siłki + kalendarz.** Pi: `silka_zegarek.stan_dnia`/`kalendarz`
  + `/api/zegarek/kalendarz` w `web.py` (md5 751fe866… i 83dbeb60…, kopia ~/kopie/2026-12-08-zegarek-kalendarz,
  restart trener-web, sprawdzone curl-em: dziś „zrobiony” Siłka Pull — aktywność 25328580749 z rana). Zegarek: ekran
  „Dziś zrobione / nie siłownia / wolne” bez startu, kalendarz 7 dni swipe w górę. Wgrane przez MTP (203 KB). Testy 10/10.
- 2026-12-08 (11): **Apka siłowa na zegarku + beta Connect IQ.** Wgrana przez MTP (fenix 7 Pro bez litery dysku:
  Shell.Application → Internal Storage\GARMIN\Apps\silka.prg), działa. Adres/token jako ustawienia apki (properties +
  settings, `Siec.url()`/`token()`, `onSettingsChanged` pobiera plan), paczka `bin/silka.iq` bez sekretów (sprawdzone na
  `.prg` z tej samej konfiguracji; `.iq` to 7z). Do wgrania na stronę deweloperską jako Beta robi Antek. Testy 10/10.
- 2026-12-08 (10): **Apka siłowa: gesty paneli.** Wyjście z paneli odwrotnym gestem (boczny: w prawo, górny: w górę;
  wcześniej pionowy drag blokował swipe), przeciąganie wierszy w lewo, jedno zamknięcie na gest (`Akcje.zamknieto`).
  Muzyka: brak API do sterowania muzyką z watch-appa — podpowiedź usunięta, swipe w górę nic nie robi.
  Multiseria: przeciągnięte ćwiczenie dołącza do bieżącego (`dolaczDoBiezacego`), nie do grup od Trenera (`gt`);
  z grupy od Trenera usuwanie tylko przed jej startem (`moznaUsunac`, `grupaRuszyla`).
- 2026-12-08 (9): **Apka siłowa: panele, szczegóły ćwiczeń, przerwa do tętna, nauka powtórzeń.** `Przyciski.mc`:
  tap/swipe nie udają już START/LAP (naprawia „dotyk w przerwie otwiera pauzę”). Edytor: START = następna kolumna
  w kółko, BACK = zapis (przy pytaniu o RIR da się zmienić powt./kg). Panel boczny (swipe w lewo) i górny (swipe w dół):
  wybór, tap = szczegóły, przeciąganie w prawo = multiseria / na koniec / usuń z multiserii (`zrobTeraz`, `naKoniec`,
  `dolaczDoPoprzedniego`, `usunZGrupy`, ćwiczenia mają `id`, log `x` = id). `CwiczenieView` + `Cwiczenia.mc`: własny
  animowany ludzik (14 wzorców) i mapa mięśni. `TetnoView`: wykres 30 min z min/max (uprawnienie SensorHistory).
  Przerwa do tętna `ph`; auto-start serii tylko z ekranu treningu/edytora. Powtórzenia: 6 kanałów (akcel. + żyroskop),
  nauka kanału/progu po poprawce. Segmenty serii cieńsze (4 px), nagłówek „MULTISERIA x/y”, w edytorze ciężar z przecinkiem mniejszą czcionką (nie nachodzi na kolumny). Spotify: nie da się
  uruchomić z apki (exitTo kończy nagrywanie) → podpowiedź LIGHT. Testy 9/9. Pi: `plan.py` (pole `przerwa_tetno`
  + zasada w prompcie, md5 870a499c…) i `silka_zegarek.py` (`ph`, `k` = kategoria Garmina, md5 e2a040fe…), kopia
  ~/kopie/2026-12-08-przerwa-tetno, restart trener-web.
- 2026-12-08 (8): **Apka siłowa: edytor serii, sygnały przerwy, superserie, dokładne czasy.** Własny `EdycjaView`
  (powt./kg/RIR) zamiast `CiezarView` i menu RIR; w przerwie dotyk na „8 × 60 kg” / „RIR” każdej serii (po rundzie
  superserii wszystkie). LAP tylko z fizycznego przycisku (`onKeyPressed`; fenix daje „Back” też ze swipe'a). Przerwa:
  15 s bip+wibracja, 10 s podwójne, 0 mocna wibracja + auto-start serii (timer w `Trening`, 0,5 s). Superseria: przejście
  20 s z poprawką i RIR po każdym ćwiczeniu. RIR: nauczony po 6 odpowiedziach (błąd ≤ 0,8) → pyta tylko po ostatniej
  serii. Przewijany długi tekst (2 s stoi, potem jedzie), płynne przewijanie przebiegu, wspólny timer animacji. Log:
  `t`/`dt`/`pr` z ms, `hr`/`hrx`. Pi: `silka_zegarek.py` — start serii float, Garmin z 0,1 s (md5 92d2f29f…,
  kopia ~/kopie/2026-12-08-zegarek-czasy, restart trener-web). Testy 7/7.
- 2026-12-08 (7): **Apka siłowa: cieńszy pierścień (4 px), tekst w kole.** `Rys.tekst` mierzy cięciwę koła wewnątrz
  pierścienia na wysokości tekstu i w razie potrzeby zmniejsza czcionkę / ucina wielokropkiem; przebieg liczy lewą
  krawędź wierszy z cięciwy. Testy 6/6.
- 2026-12-08 (6): **Apka siłowa po polsku + F5.** Wszystkie napisy i menu po polsku (polskie znaki działają w
  czcionkach fenixa), bez podpowiedzi „LAP set done”. `monkey.jungle` ma `demo/Konfig.mc` (pusty adres) → F5 w VS Code
  buduje bez skryptu i pokazuje plan demo; `zbuduj.ps1` nadpisuje sourcePath na `source;bin/konfig`. Folder dodany
  do `Documents\Garmin\Garmin.code-workspace`, `.vscode/launch.json` w `zegarek-silka`. Testy 6/6. Bez zmian na Pi.
- 2026-12-08 (5): **Apka siłowa, nowa grafika + przebieg treningu.** `Rys.mc` (pierścień postępu, segmenty serii,
  serce+tętno, hantel, ptaszek, strzałki, pastylki), przerysowane wszystkie ekrany (start, seria, przerwa, koniec,
  ciężar, zapisano). Nowy `PrzebiegView.mc`: swipe w lewo / MENU → „Workout overview” = lista ćwiczeń z postępem;
  swipe w prawo na ekranie treningu celowo nic nie robi (domyślnie byłby BACK = LAP). Podgląd z symulatora
  `zegarek-silka/docs/ekrany.png`. Testy 6/6. Bez zmian na Pi.
- 2026-12-08 (4): **Apka siłowa, etapy 4–6.** Zegarek: `Powtorzenia.mc` (akcelerometr 25 Hz tylko w serii; grawitacja
  EMA, średnia 4 próbek, detektor pół-cykli z histerezą ±max(35 mg, 0,55·SD) na każdej osi, wynik = oś o największej
  wariancji; < 2 wykryte = cel z planu, „Auto reps” Off per ćwiczenie dla maszyn). `Rir.mc`: cechy vl (spadek
  „prędkości” ostatnie 2 vs pierwsze 2), dr, jr; RIR = a + b·vl (start 5,5 − 13·vl), od 4 odpowiedzi dopasowanie per
  ćwiczenie (waga n/(n+4)). Po serii (w superserii po rundzie) menu „Reps left?” 0–5+ z podświetlonym szacunkiem.
  Pole FIT `rir_est`. Debug: surowe x/y/z serii → `POST /api/zegarek/surowe` → `dane/zegarek_surowe/`;
  `zegarek-silka/narzedzia/strojenie.py` (kopia algorytmu, `--szukaj`). Testy zegarka 6/6. Pi: `silka_zegarek.wpisz_serie`
  w `cykl` (krok 7): log → aktywność siłowa ±5 min po `startTimeGMT` → kopia `dane/kopie_serii/<id>.json` → PUT serii
  (ACTIVE + REST, waga w g, ćwiczenie przez `budowa.dopasuj`) → sprawdzenie GET → `garmin_stan` ok / czeka:N / blad /
  brak_aktywnosci (2 dni). Test na sucho na siłce 8.12 poprawny. `cykl.py` w gicie = wersja z Pi + krok 7.
  Kopia ~/kopie/2026-12-08-zegarek-etap4-6.
- 2026-12-08 (3): **Apka siłowa, etap 3 (MVP).** `zegarek-silka/source/`: `Trening.mc` (fazy przerwa/seria/koniec,
  kolejność z superseriami: po A od razu B, przerwa po rundzie = `p` ostatniego; łącz/rozłącz w trakcie, pomiń,
  +seria, poprawki powt./kg, log dla Trenera, lap na serię i na przerwę, pola FIT reps/weight/exercise + total_reps),
  `Siec.mc` (GET planu, plan dnia w Storage = działa offline, log do kolejki max 5, wysyłka przy zapisie i przy starcie),
  widoki Start/Trening/Ciężar/Koniec. Przyciski: START pauza+menu (Resume/Save/Discard z potwierdzeniem), BACK/LAP
  seria/start serii, UP/DOWN powt., przytrzymaj UP = menu ćwiczenia, tap/swipe. Adres i token: lokalnie
  `Documents\Garmin\klucz\silka.json` → `zbuduj.ps1` generuje `bin/konfig/Konfig.mc` (ustawienia z Garmin Connect
  nie działają dla apek z USB). Testy jednostkowe `.\zbuduj.ps1 -Testy` (3/3). W symulatorze plan przyszedł z Trenera.
  Ograniczenie: poprawka powt. po LAP nie zmienia już pola FIT tego lapa (log do Trenera ma poprawne).
- 2026-12-08 (2): **Apka siłowa, etap 2.** `trener/silka_zegarek.py` + w `web.py`: `GET /api/zegarek/silka`
  (`?dzien=`, `?id=`; dzisiejsza siłka w zwartym JSON ~0,6 kB: `c` = ćwiczenia `{i,n,s,r|cs,kg,p,g,j}` + kroki na czas
  `{i,n,min}`; superseria = wspólne `g`, przerwa po rundzie = `p` ostatniego; brak siłki → `{brak, nast}`) i
  `POST /api/zegarek/wynik` (log → tabela `zegarek_wyniki`, `u` unikalne, powtórka nie dubluje, max 256 kB). Dostęp
  ZAWSZE tokenem `Authorization: Bearer` (też z tailnetu), bez ciasteczek urządzenia; 5 złych w 5 min = 429 (`PROBY`).
  Token: `python -m trener token-zegarka` (w bazie sha256 w kv `zegarek_token`; jawny tylko w `dane/zegarek_token.txt`,
  600). Testy na kopii bazy + na żywo. Kopia ~/kopie/2026-12-08-zegarek-api. Uwaga: `cykl.py` na Pi różni się od gita
  tylko komentarzem (nie ruszany).
- 2026-12-08: **Apka siłowa, etap 0 i 1.** Etap 0: `GET /activity-service/activity/<id>/exerciseSets` (ostatnia siłka
  25328580749: 61 serii, 27 ACTIVE) — `weight` w **gramach** (47500 = 47,5 kg; inaczej niż w treningach, tam kg),
  `wktStepIndex` = krok treningu, są pola VBT (prędkość/moc/ROM fazy koncentrycznej, u nas null). Zapis:
  `garminconnect.set_activity_exercise_sets` = `PUT` tego samego kształtu, podmienia całą tablicę; nieznane `name` → 400,
  `name: null` przy znanej kategorii przechodzi. Test za zgodą Antka: PUT oryginału, zmiana 47,5→50 kg (widoczna w GET),
  przywrócenie — wszystko zgodne; kopia oryginału `~/kopie/2026-12-08-exercisesets/`. Etap 1: SDK 9.3.0 + `fenix7pro`
  na PC Antka, klucz dewelopera poza repo (`Documents\Garmin\klucz\`), projekt `zegarek-silka/` (START start/pauza +
  menu Resume/Save/Discard, BACK/LAP = nowa seria/lap, tętno, SPORT_TRAINING/STRENGTH_TRAINING), `zbuduj.ps1`
  (build / `-Symulator` / `-Zegarek E:`). Działa w symulatorze.
- 2026-12-06: **Rower tylko na Edge 1050**: `zegarek.wyslij` dla sportu rower robi upload + `push_workout_to_device` (deviceId z ustawienia `rower_urzadzenie`, domyślnie „Edge 1050”, cache w kv `rower_urzadzenie_id`), bez kalendarza (`kalendarz_id` NULL), więc fenix go nie dostaje; nazwa z datą „dd.mm …”. Bieg i siłka jak dotąd przez kalendarz. Gdy Edge nie znaleziony → zapas: kalendarz. Treningi 10.12 i 12.12 przeniesione. Nowe: `trener/zwo.py` + `GET /api/plan/<id>/zwo` (plik Zwift/MyWhoosh, moc = ułamek FTP z `cel.ftp`), przycisk „⬇️ Pobierz do Zwift / MyWhoosh” w szczegółach treningu rowerowego. Kopia ~/kopie/2026-12-06-rower-edge.
- 2026-11-30: „Zdjęcie posiłku”: do 6 zdjęć (Aparat / Galeria z wyborem wielu; przepis, składniki, opakowania, garnek),
  pole „Ile z tego zjadłem” (całość…⅛). Przy części AI liczy cały przepis, `dieta.szacuj_posilek` skaluje kodem
  (`czesc`), apka pokazuje sumę całości. `web._jpgi` (pole `zdjecie` powtórzone, max 20 MB). CSS apki = `styl.css`.
