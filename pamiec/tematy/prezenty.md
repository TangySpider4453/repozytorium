# Prezenty (apka dla dziewczyny)

Pełna dokumentacja: `SERWER.md` → „Prezenty”. Kod: `prezenty/`.

## Ustalenia
- Osobny adres: Funnel na porcie 10000 → `127.0.0.1:8097`. Nie ruszać Funneli 443 i 8443.
- Treść prezentów, klucze, VAPID i pliki tylko na Pi (`~/prezenty/dane/`). Linki z kluczami tylko na czacie.
- Ekran główny = lista prezentów (karty); kolejne prezenty dodaje się jako nowe karty/widoki.
- Kalendarz: dziś na górze (pełna szerokość), potem „Wkrótce”, na końcu „Minione”. Telefon i iPad.
- Push jak w Trenerze (pywebpush + VAPID) + `setAppBadge`. iOS: push działa tylko z apki dodanej do ekranu początkowego.
- Nikomu nic nie wysyłać bez zgody: linki Antek wysyła sam.
- Kilka plików w okienku = pole `plik` z `|` → galeria do przesuwania (kropki).
- „Zobacz jak u niej” = `/?ona=1` (admin widzi jej widok, przyszłe dni zamknięte, nic się nie liczy).
- Jej otwarcia: `stan.json` → `otwarcia` (nr → lista czasów; ponowne pobranie <20 s = to samo otwarcie).
  Push do urządzeń admina przy każdym otwarciu, o kolejnych tego samego dnia najwyżej co 5 min.

- Każde jej otwarcie zapisane z godziną (`stan.otwarcia`, podwójne stuknięcie w 3 s = jedno); panel: lista per dzień.
- Dzień odblokowuje się o 00:00 czasu Warszawy (klient ustawia budzik na północ, odliczanie na jutrzejszym kafelku). Push do niej nadal 8:00.
- Pierwsze otwarcie dnia = animacja rozpakowania prezentu (stuknięcie), z `prefers-reduced-motion` bez animacji.
- **Klucze (`klucze.json`) i linki NIE do zmiany: Tosia ma apkę zainstalowaną.**

- Panel `/admin` to osobna apka (manifest `?panel=1`, start `/admin?a=…`): pasek przejść, „Jej otwarcia” na górze ze statystyką i auto-odświeżaniem (30 s / powrót do apki), przycisk włączenia powiadomień na tym urządzeniu. Push o otwarciu prowadzi do `/admin#otwarcia`.

- Pole dnia `gra` w prezenty.json: `"ucieka"` = mały prezent ucieka 8 stuknięć, potem duży na środku z czerwonym paskiem HP (bez liczb), 15 stuknięć → otwarcie. Ustawione tylko dla dnia 2. Potrząsanie odrzucone (wymaga zgody iOS na czujnik ruchu).

- Każdy kafelek klikalny. Przyszły dzień: prezent z kłódką (stukanie kiwa kłódką, docinki, odliczanie, ✕), bez treści i bez `gra` z serwera. O północy przy otwartym oknie: odświeżenie stanu → kluczyk → mechanika dnia. Pierwsze otwarcie dnia zawsze: kłódka → kluczyk → stuknięcie (dzień 1) / gra (dzień 2). Admin bez `?ona=1` nadal otwiera przyszłe dni od razu (podgląd).

- Podglądy admina (nic nie zapisują): `/?ona=1` = jak u niej (prawdziwy czas, kłódki), `/?test=1` = wszystko odblokowane i każdy dzień zawsze „nowy” (kłódka+kluczyk+gra). W obu (i każdym widoku admina, `S.podglad`) przycisk „Pomiń ⏭”. Kluczyk tylko przy pierwszym otwarciu dnia: `localStorage klucz_<tryb>_<rok>_<nr>`; w teście zawsze.

- Wejście z jej linku `?k=` kasuje ciasteczko admina (inaczej telefon Antka z oboma ciasteczkami był adminem i otwarcia się nie liczyły). „Wyczyść otwarte” podbija `stan.reset_nr` → kluczyk znowu na każdym urządzeniu.

- Tryb admina tylko przez jawny adres: `podglad()` = admin + (`?ona=1` | `?test=1` | `?dzien=`). Zwykły `/` nawet z ciasteczkiem admina = jej widok (liczy otwarcia, push do Antka, bez „Pomiń”, kłódki). Przycisk „Otwórz apkę (admin)” usunięty z panelu.

- Treści dni: Antek prosi, żeby poprawiać błędy i dekorować tekst emotkami (w różnych miejscach), akapity przez puste linie. Pola dnia: `ciekawostka_tytul` + `ciekawostka` = rozwijana ramka z animowanym ☝️ pod tekstem. Zdjęcia: bez EXIF/GPS, max 1600 px, tylko Pi.

- `gra: "ludzik"` (dzień 3): po kluczyku prezent wysuwa oczka/rączki/nóżki, rozgląda się, kręci, podchodzi, unosi pokrywkę, wyjmuje bukiet jasnoróżowych piwonii (SVG `piwonia()`), stuknięcie w kwiaty → lecą na ekran i zasłaniają, potem zwykły prezent do stuknięcia. Pole `motyw: "piwonie"` = różowe okienko z piwoniami w rogach i różowe konfetti.

- Głosówki: pola dnia `glosowka` (m4a), `glosowka_s`, `glosowka_fala` (44 słupki). Panel: „🎙️ Nagraj” (MediaRecorder) albo „📁 Wgraj plik” → `POST /api/admin/glosowka` → ffmpeg do AAC mono bez metadanych. W okienku dymek z falą (motyw piwonie: różowy).

## Otwarte
- Dzień 4: ona otworzyła go o 6:37, zanim była treść (snowman.mp3, 45 s, wgrany o 8:10).
- Antek wypełnia 24 okienka w `/admin` (do 1.12).
- Antek: włączyć powiadomienia w apce jako admin (na razie tylko jej urządzenie ma push), żeby dostawać info o jej otwarciach.
- Push nie testowany end-to-end (też powiadomienia o jej otwarciach): „Test push do mnie” z apki admina na ekranie początkowym.
- Prezent nr 2: karta „Wkrótce” czeka na pomysł.

## Dziennik
- 2026-12-06 (2): Dzień 8 „Ciasteczka z wróżbą” 🥠: pole `wrozby` (każda w nowej linii; 3 stuknięcia → rysa → pęka, połówki odlatują, karteczka; „Kolejne ciasteczko”; po ostatniej konfetti). 7 wróżb. Kopia ~/kopie/2026-12-06-dzien8.
- 2026-12-06: Dzień 7 „Six… seven!” 🤲: pole `intro: "67"` (przejście przed kłódką: kartka z kalendarza „6 grudnia” się zrywa, pod nią „7”, daty liczone z dnia okienka, dłonie ważą kartki, wibracje; tylko gdy dzień nieotwarty; kafelek ma `intro`, app.py zmienione) + **miłosometr** (`milosometr`: wynik; dochodzi do 10/10, skala pęka, przy 69 przystanek na 67). Kopia ~/kopie/2026-12-06-dzien7.
- 2026-12-05: Dzień 6 Mikołajki: motyw `mikolajki` (czerwień, pasek jak laska cukrowa, śnieg bez śnieżynek), nowa **zdrapka** (pola `zdrapka`, `zdrapka_tytul`; canvas, odkrywa się po ~50%, konfetti, zapamiętane w localStorage `zdrapka_<rok>_<nr>`, w podglądzie/teście zawsze od nowa). Pod złotem bon na wieczór (koc, kakao, film) do realizacji po wyzdrowieniu. Kopia ~/kopie/2026-12-05-dzien6.
- 2026-12-04 (2): Dzień 5 „Nasze początki” 🎞️: galeria 4 elementów (screen, zdjęcie z obozu, tutorial Garmin 20 s, jej filmik 5 s: z 4K HEVC na 1080p H.264, bez GPS), tekst poprawiony. Film w galerii pauzuje po przewinięciu. Pole `media_pod` (panel: „Zdjęcia i filmy: pod tekstem”) przenosi galerię pod tekst; dzień 5 ma je włączone. Kopia ~/kopie/2026-12-04-dzien5. Treść z apostrofem nie przez `ssh pi '…'`, tylko skrypt scp + python.
- 2026-12-04: Dzień 4: motyw `snieg` (granatowa karta, pada śnieg, śnieżynki), tekst o „Snowmanie”, bez gry. Nowy odtwarzacz muzyki pod tekstem (pola `muzyka`, `muzyka_s`, `muzyka_tytul`; upload w panelu „🎵 Muzyka” → `/api/admin/glosowka?muzyka=1`, stereo AAC 192k). Panel: wybór motywu (select). Uwaga: globalna funkcja `snieg()` w app.js = tło, nie dublować nazwy. Dzień 3: usunięty napis pod filmem. Kopia ~/kopie/2026-12-04-dzien4. Tailscale SSH bywa „check”: link do zatwierdzenia z `ssh pi`.
- 2026-12-02 (4): Ludzik „mówi” (dymek, litera po literze) z pola `ludzik_mowi` (też w kafelku jako `mowi`, panel ma pole). Dzień 3: dymek „Antek kazał przekazać: Bukiet dla Ciebie 💐”, tytuł okienka „Dla Ciebie 💗”, filmik 4:14 (210 MB, h264, streaming 206 OK). Kopia ~/kopie/2026-12-02-mowa.
- 2026-12-02 (3): Filmy: limit 600 MB, po wgraniu ffmpeg -c copy bez metadanych (GPS) + faststart, w apce 1. klatka (#t=0.1). Dzień 3 = filmik (głosówka przeniesiona na dzień 4). Kopia ~/kopie/2026-12-02-filmik.
- 2026-12-02 (2): Głosówki (nagrywanie w panelu, odtwarzacz w okienku). Kopia ~/kopie/2026-12-02-glosowka.
- 2026-12-02: Dzień 3 — ludzik-prezent z bukietem piwonii + motyw piwonie. Tekst dnia 3 czeka na Antka. Kopia ~/kopie/2026-12-02-ludzik.
- 2026-12-01 (18): Zmieniacz czasu na dole w podglądach admina (◀ ▶ +7, kalendarz, 🔓 = wszystko odblokowane); dzień → `?ona=1&dzien=…` (jej widok na ten dzień, kluczyk zawsze). Kopia ~/kopie/2026-12-01-zegar.
- 2026-12-01 (17): Kluczyk: obrót wg cos/sin, bok z 7 warstw (pełna grubość, bez podwójnego pierścienia). Dzień 1 poprawiony i ozdobiony emotkami, akapity. Kopia ~/kopie/2026-12-01-dzien1-ozdoby.
- 2026-12-01 (16): Dzień 2 uzupełniony (🌸 „Kwitnące kaktusy”, 3 zdjęcia, ciekawostka, gra). Nowe pole „Ciekawostka” w apce i panelu. Kopia ~/kopie/2026-12-01-dzien2.
- 2026-12-01 (15): ✕ przy każdym otwarciu w panelu (`POST /api/admin/otwarcie/usun {nr, czas}`), usuwa jedno konkretne. Kopia ~/kopie/2026-12-01-usun.
- 2026-12-01 (14): Gra startuje z normalnym napisem i pełnym rozmiarem (maleje dopiero przy 1. stuknięciu), webapka bez zoomu (viewport user-scalable=no, touch-action, gesture*). Kopia ~/kopie/2026-12-01-zoom.
- 2026-12-01 (13): Zaznaczanie zablokowane wszędzie (CSS * + selectstart/contextmenu w JS), kluczyk z grubością (warstwa boku, obrót przez zwężenie), bez ząbków. Reset (reset_nr=3). Kopia ~/kopie/2026-12-01-klucz3d.
- 2026-12-01 (12): Bez zaznaczania tekstu (user-select: none, poza polami). Liczenie i push do Antka potwierdzone (05:47, Apple przyjął). Reset postępów (reset_nr=2).
- 2026-12-01 (11): Druga naprawa liczenia: admin rozpoznawany po adresie, nie tylko po ciasteczku. Kopia ~/kopie/2026-12-01-licznik2.
- 2026-12-01 (10): Naprawa liczenia otwarć (ciasteczko admina przy jej linku), reset postępów (reset_nr=1). Kopia ~/kopie/2026-12-01-licznik.
- 2026-12-01 (9): Tryb testowy, „Pomiń”, kluczyk raz na dzień. Kopia ~/kopie/2026-12-01-podglady.
- 2026-12-01 (8): Kłódka na przyszłych dniach + animacja kluczyka przy odblokowaniu. Kopia ~/kopie/2026-12-01-klodka.
- 2026-12-01 (7): Gra „ucieka” dla dnia 2. Kopia ~/kopie/2026-12-01-gra.
- 2026-12-01 (4): Panel jako apka z powiadomieniami i przejściem do otwarć. Kopia ~/kopie/2026-12-01-panel.
- 2026-12-01 (5): „📊 Szczegóły i wykresy” (stuknięcie w kafelki otwarć): słupki na każdy dzień, ranking najczęściej/najrzadziej, wykres godzinowy, pory dnia, najszybsze otwarcie po odblokowaniu. Kopia ~/kopie/2026-12-01-wykresy.
- 2026-12-01 (6): NAPRAWA push: VAPID `sub` był `http://…` (Funnel), Apple odrzucał wszystko (0 urządzeń) → `_vapid_sub()` daje `https://<host>`. Testy push z odliczaniem 3 s, komunikat o pushu do niej różowy, liczba błędów. Kopia ~/kopie/2026-12-01-push-fix.
- 2026-12-01 (3): Galeria: licznik „1 / 2”, co 10 s lekkie „zajrzenie” do następnego zdjęcia (do pierwszego dotknięcia); strzałki usunięte na prośbę Antka. Literówki w dniu 1 poprawione. Kopia ~/kopie/2026-12-01-galeria2.
- 2026-12-01 (2): Animacje (rozpakowanie, wejście okna, odblokowanie kafelka), odblokowanie o północy z odliczaniem, pełna historia otwarć w panelu. Wdrożone (kopia ~/kopie/2026-12-01-animacje).
- 2026-12-01: Galeria kilku zdjęć, dzień 1 przygotowany, tryb „Zobacz jak u niej”, licznik jej otwarć z pushem do Antka. Wdrożone na Pi 04:59 (kopia ~/kopie/2026-12-01-galeria).
- 2026-11-26: Zbudowana apka (start + kalendarz adwentowy + admin), wdrożona na Pi, Funnel :10000.
