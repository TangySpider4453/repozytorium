# Trener — własny RestOrTrain (webapka na Pi 4)

Dane z Garmin Connect (nieoficjalne API, `garminconnect`) → SQLite → analizy i plany od Claude → treningi
(rower, bieg, siłka) automatycznie na zegarek/Edge → powiadomienia (push w webapce + Linphone) → czat z trenerem.

## Gdzie co jest (Pi 4, `~/trener/`)
| Część | Plik |
|---|---|
| synchronizacja (dni: sen, HRV, podsumowanie, gotowość, status; aktywności + serie siłowe) | `trener/sync.py`, wartości dnia `trener/dane.py` |
| kontekst dla Claude (14 dni, aktywności 28 dni, tygodnie, miesiące z całej historii, plan, pamięć) | `trener/kontekst.py` |
| Claude CLI (`--json-schema`, bez narzędzi, pusty katalog) | `trener/ai.py` |
| **baza wiedzy** (metodyka ze źródeł: periodyzacja, rozkład intensywności, strefy Coggana, biblioteka jednostek,
siłownia dla kolarza, bieg, HRV/sen, młody sportowiec — z linkami do badań) | `trener/wiedza/*.md` |
| **ankieta startowa** (7 kroków: cele, terminy, dni, sprzęt, siłka/bieg, jak ma wyglądać plan, zdrowie) → Claude dopytuje (0–4 pytania z opcjami) → dopiero wtedy makrocykl i plan (`start_gotowy`) | `trener/start.py`, `#start` w apce |
| **badania pod cel** (Claude ocenia, czy baza pasuje do celu, co brakuje/budzi wątpliwości; ZAWSZE szuka źródeł w internecie: WebSearch/WebFetch, 2–5 tematów → `dane/wiedza_cel/*.md`; linki sprawdzane kodem, plik bez działającego źródła odrzucany). Uruchamiane przy każdej zmianie celu przed makrocyklem; ekran „📚 Źródła trenera” (`#wiedza`) | `trener/badania.py` |
| **makrocykl** (fazy do celu: godziny, intensywność, sesje kluczowe, testy FTP; przebudowa przy zmianie celów) | `trener/cel.py` |
| analizy: rano (po śnie), po treningu, tydzień (pon.) | `trener/analiza.py` |
| plan na 7 dni wg fazy makrocyklu i bazy wiedzy + **kontrola kodem** (skok objętości > 30%, > 3 akcenty, akcenty dzień po dniu, < 48 h po ciężkich nogach, widełki fazy) → jedna poprawka przez Claude | `trener/plan.py` |
| plan → JSON treningu Garmin (strefy tętna, moc, tempo, kadencja; siłka z listą ćwiczeń) | `trener/budowa.py`, `trener/zasoby/` |
| wysyłanie / usuwanie (TYLKO ze znacznikiem `auto: trener` w opisie) | `trener/zegarek.py` |
| czat (akcje: przeplanuj, zapamiętaj, ustawienia, dane z dowolnego okresu) | `trener/czat.py` |
| push (VAPID w `dane/vapid.json`) + kolejka bota | `trener/powiadom.py` |
| cykl co 15 min + szybki co 1 min | `trener/cykl.py`, `systemd/trener-cykl.*` |
| webapka (Flask 127.0.0.1:8095) + PWA | `trener/web.py`, `static/` |

## Uruchamianie
- `trener-web.service` (Flask) i `trener-cykl.timer` (co 15 min), `trener-szybki.timer` (co minutę; nowy trening → cykl), oba z `EnvironmentFile=/etc/serwerek-bot/claude.env`.
- Na zewnątrz tylko w tailnecie: `sudo tailscale serve --bg --https=443 http://127.0.0.1:8095` (certyfikat Let's Encrypt
  od Tailscale). Adres apki: `https://<nazwa Pi w tailnecie>/` (zapisany też w bazie, `kv.adres_apki`; nie w repo).
- Ręcznie: `.venv/bin/python -m trener sync | historia | zdrowie | zdrowie-historia | dzien RRRR-MM-DD | cykl | analiza rano | plan "prośba"`.
  Polecenia z Claude potrzebują tokenu: `sudo systemd-run --uid=tonyg -p EnvironmentFile=/etc/serwerek-bot/claude.env
  -E HOME=/home/tonyg --wait --pipe ...`.
- Token Garmina w `dane/garmin_tokens/` (700/600, poza gitem; nowe logowanie: Antek w terminalu `python -m trener login`) (logowanie z blokadą `dane/garmin.lock`).

## Dostęp z internetu (bez Tailscale w telefonie)
- Włączone 17.11: `sudo tailscale funnel --bg --https=443 http://127.0.0.1:8095` (UWAGA: samo `--bg 443` kieruje na
  port 443, nie na apkę). Tailscale Funnel, darmowy, ten sam adres ts.net → PWA i push bez zmian. Wyłączenie: `sudo tailscale funnel --https=443 off`
  (zostaje `serve` tylko w tailnecie). Jeśli Funnel wymaga zgody w tailnecie, komenda poda link do panelu.
- Ochrona: żądania z Funnel (nagłówek `Tailscale-Funnel-Request`) do `/api/*` tylko z zapamiętanym urządzeniem
  (ciasteczko `trener_klucz`, 400 dni, w bazie sha256 w tabeli `urzadzenia`). Urządzenie zapamiętuje się samo przy
  otwarciu apki przez tailnet. ⚙️ → „Wyloguj inne urządzenia”.
- Parowanie bez Tailscale: `python -m trener kod` na Pi → 8 znaków, jednorazowy, 15 min, 5 prób → wpisać na ekranie
  „Zapamiętaj to urządzenie”. (iPhone z włączonym Tailscale i tak łączył się przez Funnel, więc auto-zapamiętanie nie działało.)
- **Hasło (od 22.11):** ekran logowania ma zakładki „Trener” i „Zaloguj do panelu”; hasło to samo co do portalu
  (skrót tylko w `~/portal/dane/dostep.json`, zmiana: `portal-haslo`, w repo go nie ma). `POST /api/logowanie` daje
  `trener_klucz` i `portal_sesja` (5 złych = 5 min blokady na adres z `X-Forwarded-For`). Trener przyjmuje też samo
  `portal_sesja`, a portal samo `trener_klucz` (ten sam host ts.net, ciasteczka nie zależą od portu) → przełączanie
  bez logowania: ⚙️ „Przejdź do panelu” → `:8443`, w portalu link „🏋️ Trener” (`/trener`). Kod parowania nadal działa
  (ukryty pod „Mam kod parowania”).
- Push działa bez Tailscale (idzie przez serwery Apple); Tailscale/Funnel potrzebny tylko do otwarcia apki.

## iPhone
Safari → adres apki → Share → **Add to Home Screen** → otwórz z ekranu głównego → ⚙️ → **Włącz powiadomienia**.
(Push w webapkach iOS działa tylko z ekranu głównego, iOS 16.4+.)

## Dane (`dane/`, poza gitem)
`trener.db` (surowe odpowiedzi skompresowane zlib, aktywności, dni, analizy, plan, czat, push), `ustawienia.json`,
`vapid.json`.

### Pełne archiwum zdrowia (`zdrowie.py`)
Każda dana Garmina z każdego dnia: `surowe` (pełne odpowiedzi) → `dni_pelne` (płasko `typ.pole` + statystyki doby) →
czat (`dane_dni`, `porownaj_okresy`, `stan_biezacy`, zestawienia po dowolnym kluczu, wykres „doba”). Co godzinę
`trener-zdrowie.timer`: ostatnie dni, bieżący miesiąc, stan bieżący, NAS, potem zaległa historia (wznawialna).

## Apka siłowa na zegarek (Connect IQ, `zegarek-silka/` w repo, w budowie)
Własna watch-app na fēnix 7 Pro (id urządzenia `fenix7pro`, SDK 9.3.0) tylko do siłowni. Cel: plan siłki prosto
z Trenera (bez slotów Garmin Workouts), serie/ciężar/powtórzenia, przerwy, superserie, powtórzenia z akcelerometru,
szacunek RIR, nagrywanie aktywności „trening siłowy” (lap = seria), log do Trenera, a Trener wpisuje serie do Garmina.
- **Stan (8.12):** plan z Trenera (offline: plan dnia zapamiętany), ekran serii (ćwiczenie, seria x/y, powt. × kg,
  czas serii, tętno), przerwa z odliczaniem, superserie, łącz/rozłącz w trakcie, nagrywanie `SPORT_TRAINING`/
  `STRENGTH_TRAINING` z lapem na serię i przerwę, pola FIT reps/weight/exercise/rir_est, log do Trenera (kolejka, gdy
  brak telefonu). Napisy po polsku.
- **Ekran startu:** `GET /api/zegarek/silka` bez parametrów = `silka_zegarek.stan_dnia`: pierwsza niezrobiona siłka
  dnia albo `{brak, pow: zrobiony|inny|wolne, t, nast}` — zegarek pokazuje „Dziś zrobione” / „Dziś nie siłownia”
  (tytuł innego treningu) / „Dziś wolne” + następną siłkę i nie pozwala zacząć (START = odśwież). Zrobione = log
  z zegarka z `plan_id` albo aktywność Garmina tej kategorii tego dnia (kolejne zaliczają kolejne plany); offline
  zegarek pamięta plan zapisany na nim dziś (Storage `zrobione`). Swipe z dołu do góry (albo DOWN) = **kalendarz**
  7 dni (`GET /api/zegarek/kalendarz`, `KalendarzView`, kopia w Storage `kal` na offline); swipe w dół na górze listy
  albo BACK = powrót.
- **Kalendarz → szczegóły:** tap na treningu w kalendarzu = `KalTreningView` (`GET /api/zegarek/trening?id=`):
  siłka = ćwiczenia (serie×powt., kg, przerwa / do tętna, MS) + **ZRÓB DZIŚ** (plan na ekran startu z dopiskiem
  „z kalendarza”, START zaczyna, Trener zalicza ten plan); rower/bieg = opis i kroki (czas, strefy, waty, tempo).
- **Rekordy:** szacowany 1RM (Epley: kg × (1 + powt./30), powt. do 15) na ćwiczenie. Trener (`trener/rekordy.py`)
  liczy je z całej historii serii w Garminie (`aktywnosci.szczegoly` → exerciseSets) i z logów zegarka (bez testów
  z `plan_id` 0): najlepszy 1RM i najcięższa seria, z datą i treningiem; nazwy po polsku z `cwiczenia_antka.json`.
  Oficjalne rekordy Garmina (`get_personal_record`, typy 28–32 = maks. ciężar: wyciskanie leżąc, nad głowę, przysiad,
  martwy, wiosłowanie; wartość w g, bez nazwy ćwiczenia) pobiera krok 8 `cykl` raz dziennie / po nowej siłce do kv
  `garmin_rekordy_silowe`. Webapka: Dane → **Rekordy** (`/api/rekordy`; sort najmocniejsze / najnowsze, stuknięcie =
  trening). Zegarek: `GET /api/zegarek/rekordy` przy starcie (nazwy z planów −90…+21 dni i listy Antka → [1RM, kg,
  powt., data, trening]), `Rekordy.polacz` bierze lepszy; własne rekordy zapisuje przy zapisie treningu (Storage
  `rekordy`). W serii pod ciężarem „rekord +2.5” / „rek. -1.3”, po lepszej serii „REKORD 1RM ~X kg” + wibracja; swipe
  w dół na starcie = lista rekordów z datą i treningiem; szczegóły ćwiczenia (strona serii) = „rekord: 70 kg × 8 · data”.
- **Talerze:** w szczegółach ćwiczenia ze sztangą (nazwa „sztang…”, martwy bez hantli) strona 4: talerze na stronę
  gryfu 20 kg (25/20/15/10/5/2,5/1,25, kolory jak na siłowni). **Przerwa:** tap na czasie = +30 s.
- **Historia w planie (Trener → zegarek, `rekordy.dla_planu`):** każde ćwiczenie dostaje `o` (ostatnia sesja
  [[kg, powt.]…]) + `od` (data) i `h` (1RM z ostatnich 8 sesji), plan `pt` = poprzedni podobny trening (≥ połowa
  ćwiczeń: data, tonaż, serie, min). Zegarek: pod nazwą „ost. 26.11: 65×8 65×8 65×7”, w szczegółach strona
  **PROGRES** (wykres 1RM + dziś, najlepszy na zielono).
- **Serie rozgrzewkowe:** przed pierwszą serią boju ze sztangą ≥ 40 kg (nie w multiserii) zegarek sam daje ~40/60/80%
  × 8/5/3 (co 2,5 kg, min. 20), przerwy 45 s, po ostatniej 90 s; osobny log `rozg` (nie do Garmina, nie do rekordów
  ani RIR). MENU: „Pomiń rozgrzewkę”, „Rozgrzewka auto: Wł./Wył.”.
- **Tętno regeneracji:** spadek tętna w 60 s przerwy po serii → `hrr` w logu serii; średnia w podsumowaniu i w
  kontekście Trenera.
- **Progresja:** ćwiczenie ze wszystkimi seriami na celu i RIR ≥ 2 (odpowiedź albo szacunek) → `pp` w logu: +2,5 kg
  (poniżej 20 kg +1 kg), bez ciężaru +1 powt. Trener widzi to w kontekście („SIŁKA Z APKI NA ZEGARKU”) i ZASADACH planu.
- **ETA:** start: widełki całego treningu (min–max; serie × (czas serii + przerwa), rozgrzewki, −10%/+15%); panel
  boczny na dole: „~27 min · 11:33” (z dotychczasowych czasów serii).
- **Podsumowanie po zapisie (`PodsumowanieView`):** czas, serie (+ rozgrzewkowe), tonaż z % względem poprzedniego
  podobnego treningu, poprzedni trening, pobite rekordy, średnie tętno regeneracji, propozycje progresji, stan wysyłki.
- **Przyciski:** **START** pauza + Wznów/Zapisz/Odrzuć; **BACK/LAP** koniec serii / start serii — tylko fizyczny
  przycisk na ekranie treningu (fenix wywołuje „Back”/„Select” też ze swipe'a i tapnięcia; apka rozróżnia je przez
  `onKeyPressed`, `source/Przyciski.mc`); w panelach, szczegółach i edytorze LAP tylko zamyka/zapisuje, nigdy seria.
  **UP/DOWN** powtórzenia (w przerwie poprawka ostatniej serii); **przytrzymaj UP (MENU)** = menu ćwiczenia.
- **Dotyk (wszystko klikalne):** nazwa ćwiczenia / karta „DALEJ” = szczegóły; liczba powt. i ramka kg = edytor;
  tętno = wykres 30 min (najwyższe/najniższe, `TetnoView`, historia zegarka + próbki z treningu co 5 s); w przerwie
  „8 × 60 kg” i „RIR” każdej serii = edytor na tym polu; na końcu statystyki = przebieg, pastylka = zapis.
- **Gesty:** swipe w lewo = **panel boczny** (cały trening, wyjście swipe w prawo), swipe w dół = **panel górny**
  (bieżąca seria/multiseria, wyjście swipe w górę); zawsze też BACK. Muzyki apka nie otwiera (brak API, `System.exitTo`
  zakończyłby nagrywanie) — jest w systemowym menu sterowania (przytrzymaj LIGHT). Panele: tap / START na wierszu = szczegóły, UP/DOWN = wybór, przeciąganie
  pionowe = przewijanie. Przeciągnięcie wiersza w **lewo**: w panelu bocznym trochę (18–55% szer.) = dołącz do
  multiserii z **bieżącym** ćwiczeniem (staje za jego grupą; nie do multiserii od Trenera), dalej = na koniec
  treningu; w panelu górnym = usuń z multiserii. Multiseria od Trenera (`g` z planu, `gt`): nic się do niej nie
  dołącza, a ćwiczenie można z niej usunąć tylko przed jej pierwszą serią; własne multiserie — zawsze.
- **Szczegóły ćwiczenia (`CwiczenieView`):** 3 strony (swipe/UP/DOWN): animowany schemat ruchu (własny ludzik, 14
  wzorców: wyciskanie, nad głowę, rozpiętki, przysiad, martwy/biodra, podciąganie, wiosłowanie, uginanie,
  prostowanie, wznosy, łydki, deska, brzuch, cardio), mapa mięśni przód/tył (główne pomarańczowe, pomocnicze ciemniejsze;
  `source/Cwiczenia.mc`, z kategorii Garmina `k` albo słów w nazwie — najdłuższe pasujące słowo), zrobione serie
  i akcje **Zrób teraz** / **Na koniec** / **Usuń z multiserii** / **Połącz z poprz.** (tap albo START = menu).
  Rysunki są własne (animacji i grafik Garmina apka nie może użyć).
- **Edytor serii (`EdycjaView`, własny ekran zamiast menu Garmina):** jedno pole na ekranie, po kolei: powtórzenia →
  kg setki → dziesiątki → jedności → po przecinku (co 0,25; .75 → .0 przenosi +1 kg) → RIR (z „uczę się x/6”).
  UP/DOWN / swipe góra-dół / tap górna-dolna połowa = zmiana, START / swipe w lewo / tap na skrócie na dole = następne
  pole (w kółko), BACK / LAP / swipe w prawo / „OK” = zapis. Tap na kg na ekranie serii zaczyna od dziesiątek. Nowy
  ciężar przechodzi na dalsze serie ćwiczenia; gdy przerwa skończy się w trakcie, zapisuje się sam (RIR tylko, gdy ruszony).
- **Przerwa:** 15 s przed końcem krótka wibracja + bip, 10 s dwie krótkie + bip bip, ostatnie 5 s na zielono, na 0 mocna
  wibracja i seria startuje sama — ale tylko, gdy na wierzchu jest ekran treningu albo edytor; w panelach, szczegółach
  i na wykresie tylko sygnał, seria rusza po powrocie. Superseria: po ćwiczeniu A **przejście 20 s** (`PRZEJSCIE`) na
  B z poprawką serii A i pytaniem o RIR, pełna przerwa po rundzie. **Przerwa do tętna:** gdy plan ma `ph` (Trener:
  `przerwa_tetno` przy ciężkich wielostawowych / obwodach), przerwa trwa aż tętno spadnie do `ph` (min. 30 s,
  2 odczyty), `p` = maksimum.
- **Dokładność:** `t`/`dt`/`pr` (start serii od startu nagrywania, czas serii, faktyczna przerwa przed serią) w sekundach
  z ms, `hr`/`hrx` średnie i max tętno serii; Trener wpisuje do Garmina starty z dokładnością 0,1 s.
- **Wygląd (8.12):** cienki pierścień na krawędzi = postęp (seria: segmenty serii ćwiczenia, przerwa: upływ czasu),
  tekst zawsze w kole; za długi tekst stoi 2 s, potem powoli przewija się do końca (`Rys.napis`). Przebieg treningu
  przewija się płynnie. Jeden wspólny timer animacji (`Rys.dalej`, ~20 kl./s tylko gdy coś się rusza) + timer
  treningu co 0,5 s. Bateria: ekran treningu odświeża się tylko, gdy jest na wierzchu, napis stojący nie budzi
  ekranu, czujniki ruchu tylko w serii, animacja ludzika 10 kl./s tylko na jego stronie. Podgląd: `zegarek-silka/docs/ekrany.png`. MIP: bez szarości ciemniejszych niż 0x555555.
- **Adres i token na zegarku:** apka z USB nie ma ustawień w Garmin Connect, więc `zbuduj.ps1` wstrzykuje je przy
  buildzie z lokalnego `silka.json` obok klucza (`{"url", "token"}`) do `bin/konfig/Konfig.mc` (poza gitem). Nowy token
  na Pi = nowy `silka.json` + build + wgranie. Testy logiki: `.\zbuduj.ps1 -Testy`.
- **Beta w sklepie Connect IQ (bez sekretów w paczce):** adres i token są też ustawieniami apki
  (`resources/settings/`, `Siec.url()`/`token()`: ustawienie z telefonu ma pierwszeństwo, puste = `Konfig`). Paczka:
  `monkeyc -e -r -f monkey.jungle -o bin\silka.iq -y <klucz>` (bierze pusty `demo/Konfig.mc`). Wgranie: strona
  deweloperska Connect IQ → Upload an App → zaznacz Beta (widoczna tylko dla konta Antka; beta nie zmienia się w
  publiczną). Po instalacji z telefonu: aplikacja Connect IQ → Siłka → Ustawienia → „Adres Trenera” i „Token zegarka”
  (zmiana w trakcie ekranu startu od razu pobiera plan). Nowa wersja = ta sama komenda + „Upload new version”.
- **Klikanie w symulatorze (F5):** w VS Code workspace `Documents\Garmin\Garmin.code-workspace` (folder
  `zegarek-silka`), otwórz dowolny `.mc` z niego, F5 → `fenix7pro`. Build z F5 bierze `demo/Konfig.mc` (pusty adres),
  więc start pokazuje plan demo („demo · bez Trenera”) i nic nie idzie do Trenera. `zbuduj.ps1` podmienia `demo/`
  na `bin/konfig/` z prawdziwym adresem.
- **Build (PC Windows):** `zegarek-silka\zbuduj.ps1` → `bin\silka.prg`; `-Symulator` uruchamia w symulatorze,
  `-Zegarek E:` kopiuje do `E:\GARMIN\APPS` (zegarek przez USB). Klucz dewelopera **poza repo** (domyślnie
  `Documents\Garmin\klucz\developer_key.der`, albo `-Klucz` / zmienna `GARMIN_KLUCZ`); `.gitignore` blokuje `*.der`, `bin/`.
- **Serie w Garmin Connect:** `GET/PUT /activity-service/activity/<id>/exerciseSets` (`garminconnect`:
  `get_/set_activity_exercise_sets`). PUT podmienia całą tablicę; `weight` w gramach; `exercises[].category/name`
  z enumu FIT (nieznane `name` → 400, `null` przechodzi). Przed PUT zawsze kopia oryginału.
- **Endpointy (etap 2, `trener/silka_zegarek.py`):** `GET /api/zegarek/silka` (dzisiejsza siłka, zwarty JSON; `?dzien=`,
  `?id=`) i `POST /api/zegarek/wynik` (log treningu → tabela `zegarek_wyniki`, idempotentnie po `u`). Zawsze token
  `Authorization: Bearer …` (też z tailnetu), bez ciasteczek; 5 złych prób = 5 min blokady. Nowy token (stary przestaje
  działać): `python -m trener token-zegarka`; w bazie tylko sha256, jawnie tylko w `dane/zegarek_token.txt` na Pi.
- **Powtórzenia (etap 4 + nauka):** akcelerometr i żyroskop 25 Hz tylko w trakcie serii (6 kanałów), detektor
  pół-cykli (`source/Powtorzenia.mc`). Bez nauki liczy oś dominującą akcelerometru. Gdy poprawisz liczbę (UP/DOWN albo
  edytor), zegarek w tle przelicza ostatnie serie tego ćwiczenia na każdym kanale i progach (`PowtNauka`, po jednym
  kandydacie na tik) i zapamiętuje najlepszy kanał/próg dla ćwiczenia (Storage `powt`). Mniej niż 2 wykryte = cel
  z planu; MENU → „Auto powtórzenia: Wył.” wyłącza liczenie dla ćwiczenia. Tętno serii (`hr`/`hrx`) jest w logu,
  ale model RIR na razie używa tylko ruchu.
- **RIR (etap 5):** spadek „prędkości” powtórzeń (ostatnie 2 vs pierwsze 2) → szacunek 0–5 (`source/Rir.mc`). Po serii
  edytor **Ile jeszcze?** z szacunkiem (niebieski = zgaduje zegarek); odpowiedzi kalibrują model osobno dla każdego
  ćwiczenia. Nauczony = ≥ 6 odpowiedzi i średni błąd ≤ 0,8 (zwykle ~2 treningi z danym ćwiczeniem): wtedy pyta tylko
  kontrolnie po ostatniej serii ćwiczenia, w pozostałych pokazuje „~RIR n” (tap = poprawka). Edytor pokazuje
  „uczę się x/6”. Wyłączenie pytań: MENU → „Pytaj o RIR”. W logu: `ra` (licznik), `f` (cechy vl/dr/jr/v1/n), `re` (szacunek), `rir` (odpowiedź).
- **Strojenie:** MENU → „Surowe dane: Wł.” → surowe x/y/z każdej serii do `POST /api/zegarek/surowe`
  (`dane/zegarek_surowe/`), potem `python zegarek-silka/narzedzia/strojenie.py <katalog> [--szukaj]`.
- **Serie do Garmin Connect (etap 6, `silka_zegarek.wpisz_serie`, krok 7 w `cykl`):** log z zegarka → siłka w Garminie
  ze startem ±5 min → kopia oryginału `dane/kopie_serii/<id>.json` → PUT serii (ACTIVE/REST, waga w g) → sprawdzenie.
  Stan w `zegarek_wyniki.garmin_stan`. Ruszane są tylko aktywności, do których przyszedł log z apki.
  powtórzenia → 5 RIR → 6 serie do Garmina z Pi.
