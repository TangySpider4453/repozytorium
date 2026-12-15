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
- [x] Archiwum treningów kompletne (14.12): 1915/1915 szczegóły, FIT i NAS, 0 błędów; Pi 127 MB, NAS 149 MB. Nowe treningi dochodzą w cyklu.
- [ ] Antek: sprawdzić strzałkę ↓ i czy czat nadal czasem otwiera się na górze (nie odtworzone w teście).
- [ ] MyWhoosh → Garmin (`mywhoosh.py`): sprawdzić na pierwszej jeździe, czy `source` w intervals pasuje do `jest_mywhoosh`, czy upload i DELETE w intervals przeszły (`kv.mywhoosh`, `journalctl -u trener-cykl`).
- [ ] Po kilku przeplanowaniach sprawdzić w `journalctl -u trener-web` linie `claude …` i `przeplanowanie:` — ile trwa plan vs zegarek i czy kontrola nadal wymusza 2. rundę.
- Pomysły: plan vs wykonanie w analizach, power curve, FTP z testu, pływanie.

## Dziennik (najnowsze na górze; starsze: `archiwum/sesje-*.md`)
- 2026-12-15 (2): **Cały plan do kalendarza intervals.icu + plan na 14 dni.** `mywhoosh.wyslij_plan(dni=28)`: wszystkie jednostki (rower WORKOUT z .zwo → MyWhoosh; bieg Run i siłka WeightTraining z krokami/ćwiczeniami w opisie, moving_time; wolne jako NOTE 😴), fazy makrocyklu jako wielodniowe NOTE (`trener-faza-<od>`), start RACE_A (`trener-start`), szkic tygodni za planem do dziś+4 tyg. (`trener-szkic-<dzień>`); skróty w kv `mywhoosh_plan`, usuwa zniknięte. Na Garmina dalej wysyła Trener (w intervals „Upload planned workouts to Garmin” WYŁĄCZONE). `plan_dni` 7→14 (config + ustawienia.json); `plan.kontrola` liczy każdy tydzień pon–ndz osobno (`_kontrola_tydzien`, przyjmuje makrocykl `m`, faza na początek tygodnia). Przeplanowanie 14 dni: ~90 s/rundę, 2 rundy. Test FTP sob 26.12. Apple Watch: intervals nie wysyła sam, tylko apki pośrednie (Watchletic, HealthFit), siłka ćwiczenie po ćwiczeniu niepotwierdzona. Kopia ~/kopie/2026-12-15-intervals-plan, restart trener-web.
- 2026-12-15: **Cel: wyścig Bruki & Szutry by Ślężański Mnich (Sobótka, szosa, junior), zakładany 11.04.2027 (wariant 18.04).** `ustawienia.json` (kopia `.bak-1214-wyscig`): `cele` z zawodami; `wymagania` + „ZMIANA 2026-12-14”: rower na maksa (długa jazda + 2 jakości, krótkie wejścia w Z5–Z6 bez strachu), nogi 2× dobrane pod rower niezależnie od tierlisty, góra 2× V-taper, bieg tylko rozruch, wolne śr i/lub pt, obciążać śmiało; PRZERWA narty 19–28.02.2027 (druga połowa ferii). Nowy makrocykl (badania 5 tematów + zbuduj, ~7 min sonnet high): F0 luz po overreachingu do 20.12 → F1 baza + test FTP 16.01 → F2 sweet spot/próg + max siła nóg → F3 blok przed nartami + 10 dni nart → F4 test FTP 6.03 + specyfika → F5 taper → F6 po wyścigu. Bieżący tydzień bez zmian (ostre 546 vs przewlekłe 262, HRV 27 — trener celowo trzyma luz). Odpalane ręcznie `systemd-run` z claude.env+intervals.env. **Potem tego dnia (Antek: „za późno, trzeba zapierdalać”):** ZMIANA 2026-12-15 w `wymagania` — luz tylko do pt 18.12, od sob 19.12 mocno, test FTP w grudniu, fazy wcześniej. Makrocykl v2: F0 15–18.12 luz → F1 19.12–3.01 pełny układ + test FTP 20′ sob 26.12 → F2 4.01–7.02 sweet spot→próg, siła nóg, zrywy → F3 8–28.02 blok VO2/30-15 + narty 19–28.02 → F4 marzec specyfika → F5 taper 1–11.04 → F6. Zegarek: 9 zmian (sob trenażer 1 h + Góra B, ndz Nogi B, pon Góra A + rower).
- 2026-12-14: **Płynność apki + szybsze przeplanowanie.** Lag zakładek: każda karta/kafel/przycisk miała backdrop-filter nad ruchomym tłem → teraz `body.ruch` na czas animacji (app.js `animuj`) wyłącza rozmycie w #widok/.duch i zatrzymuje tło; tło `plyn` w `steps(64)` (4 kroki/s); duch tylko z widocznych dzieci (`duch(pelny)`; pełny przy zmianie zakresu); bez animowanego `filter: blur` przy otwieraniu; `lb` z cache Intl.NumberFormat. Plan: prawie każde układanie szło 2 rundy Claude, bo kontrola pilnowała starych wymagań (góra 3× Push/Pull/Full Upper, pon jedna sesja), a w czacie 13.12 ustalono góra 2× (Góra A/B) + nogi 2×, pon i czw dwie sesje → poprawione `ustawienia.json` (gora_tyg 2, dni_jedna_sesja [1,2,4], wymagania; kopia `ustawienia.json.bak-1214`), obecny plan przechodzi kontrolę. Czat może teraz sam zmieniać gora_tyg/nogi_tyg/dni_jedna_sesja/dni_tylko_nogi/wymagania_zmiana. Szybka zmiana z czatu bez katalogu Garmina (~35 tys. zn.), chyba że prośba o nowe ćwiczenie. Log czasu: `claude <model>/<effort>: N s …` i `przeplanowanie: plan N s, zegarek N s`. Nocne 2 h czekania 13/14.12 = limit sesji Claude, nie kod. Kopia ~/kopie/2026-12-14-plynnosc, restart trener-web.
- 2026-12-13 (2): **Most MyWhoosh → Garmin.** MyWhoosh nie wysyła do Garmina, ale jest podpięty do intervals.icu. `trener/mywhoosh.py` (cykl krok 0b, `python -m trener mywhoosh`): jazdy MyWhoosh z intervals (10 dni) → jeśli Garmin nie ma aktywności ±15 min, pobiera oryginalny FIT, `fit_urzadzenie.podmien` na Edge 1050 (1/4440, CRC przeliczone), wgrywa do Garmina z nazwą „MyWhoosh: …”, usuwa kopię z intervals (wróci z Garmina). Klucz intervals: drop-in `trener-cykl.service.d/intervals.conf` (EnvironmentFile), `ai.py` nie przekazuje `INTERVALS_*` do Claude. Hasło/login MyWhoosh niepotrzebne (Antek wysłał hasło w czacie — nieużyte, kazano zmienić). Kopia ~/kopie/2026-12-14-mywhoosh, restart trener-web. Potem w drugą stronę: `wyslij_plan` (cykl krok 8b) — rowery z planu (dziś+14 dni) jako WORKOUT z .zwo do kalendarza intervals.icu (external_id `trener-<id>`, upsert; usunięte z planu kasuje), intervals wysyła je do MyWhoosh; kv `mywhoosh_plan`. Pierwszy wysłany: 19.12 Z2 30 min — Antek potwierdził, że jest w intervals i w MyWhoosh. Upload planned workouts intervals→Garmin musi zostać WYŁĄCZONY.
- 2026-12-13: **Zestawienia + pełne archiwum + czat na dół.** `trener/zestawienia.py`: dowolny parametr z treningów (przyjazne nazwy, siłka z serii: objętość/max ciężar/e1RM/powt. dla ćwiczenia, dni: HRV, sen…, albo surowy klucz Garmina) na treningach lub w tygodniach/miesiącach/latach (średnia/suma/max/min/liczba/mediana) + trend. Czat: pole `zestawienia` → druga runda z liczbami, wykres `rodzaj: zestawienie` (linia+trend albo słupki, kafle, tabela z paskami i ▲▼, 🏆) policzony przy zapisie (`wykresy[].dane`); katalog parametrów w prompcie. `trener/archiwum.py`: dla każdej aktywności pełne `get_activity` (tabela `archiwum`), przebieg (`przebiegi`), oryginalny FIT (`dane/archiwum/RRRR/<dzień>_<id>.fit.zip`) i kopia na NAS `/mnt/nas/Raspberry/Trener/treningi/RRRR/` (.fit.zip + .json); cykl krok 9, 25/cykl od najnowszych (1915 aktywności ≈ 19 h). Czat: trzymanie dołu 6 s + po animacji zakładek, strzałka ↓ `#na-dol`. Wcześniej tego dnia (9.12): usunięta 8,7-min siłka z apki zegarka (Garmin + baza, kopia FIT `~/kopie/2026-12-09-usun-silka/`). Kopia ~/kopie/2026-12-13-zestawienia, restart trener-web.
- 2026-12-09 (4): **Apka siłowa: ostatnio, rozgrzewka, progresja, tętno regeneracji, ETA, podsumowanie, wykres.**
  Zegarek: `Trening.rozgrzewka/progresja/eta/tonaz/hrrSrednio`, `PodsumowanieView`, strona PROGRES w szczegółach,
  „ost.” pod nazwą, ETA na starcie i w panelu bocznym, bez obwódki kg na ekranie serii (strefa dotyku niewidoczna).
  Trener (Pi, kopia ~/kopie/2026-12-09-funkcje, md5 zgodne, restart): `rekordy.historia/dla_planu/tekst_dla_trenera`,
  plan dla zegarka z `o/od/h/pt` (~1,7 kB), kontekst „SIŁKA Z APKI NA ZEGARKU”, ZASADY planu (rozgrzewka robi
  zegarek, kg co 0,25, progresja z zegarka). Testy 14/14, scenariusz w symulatorze bez wyjątków. Zegarek nie
  podłączony — `bin/silka.prg` do wgrania.
