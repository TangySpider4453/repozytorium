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
- Dni 1–24 mają treść. Antek: obejrzeć 15–24 w `/?test=1` (dzień 16 = puzzle z `d01-selfie.jpg`, 20 = koło zapisuje wynik w localStorage `kolo_<rok>_<nr>`).
- Antek wypełnia 24 okienka w `/admin` (do 1.12).
- Antek: włączyć powiadomienia w apce jako admin (na razie tylko jej urządzenie ma push), żeby dostawać info o jej otwarciach.
- Push nie testowany end-to-end (też powiadomienia o jej otwarciach): „Test push do mnie” z apki admina na ekranie początkowym.
- Prezent nr 2: karta „Wkrótce” czeka na pomysł.

## Dziennik
- 2026-12-13: Dni 15–24 („zaskocz mnie”, wszystko naraz): 10 nowych zabaw w `ZABAWY` + pola `zabawa_lista` (lista; quiz: „pytanie|odp|odp|odp|nr albo *|komentarz”), `zabawa_obraz` (puzzle), `zabawa_etykieta` (słoik/kula). 15 🎨 sweterek do pokolorowania, 16 🧩 puzzle 3×3 ze zdjęcia, 17 🍪 pierniczki (miska → mieszanie → piekarnik → serduszka „KOCHAM” do polukrowania), 18 🫙 słoik z 8 powodami, 19 🔮 kula śnieżna (3 potrząśnięcia → „Tosia + Antek”), 20 🎡 koło randek (1 zakręcenie), 21 🧦 skarpety na kominku, 22 ❓ quiz o nas, 23 🔔 dzwonki (Jingle Bells, WebAudio), 24 🤍 opłatek z życzeniami (motyw mikolajki). Test Playwright lokalnie: wszystkie dochodzą do końca. v=32. Kopia ~/kopie/2026-12-13-dni15-24 (static + prezenty.json).
- 2026-12-09 (2): Dni 10–14 („zaskocz mnie”): nowe pole `zabawa` (panel: „🎲 Zabawa w okienku”) + `zabawa_napis` (karta po skończeniu, 1. linia pogrubiona) + `zabawa_pary` (memory: linia „emoji opis”). 10 ⛄ bałwan (stukanie dokłada części, motyw snieg), 11 🃏 memory (pary z kalendarza), 12 ☕ kakao (przytrzymaj = nalewa, pianki, para w serce), 13 ✨ gwiazdy 1→12 w serce + spadająca gwiazda, 14 🎄 choinka (bombki lecą z tacki, gwiazda, światełka). Ukończona zabawa w localStorage `zabawa_<rok>_<nr>`. v=31. Kopia ~/kopie/2026-12-09-dni10-14.
- 2026-12-09: Dzień 9 „List do Ciebie” 💌: pola `list` (treść, akapity pustą linią) i `list_podpis`. Koperta z pieczęcią ♥ → klapka się otwiera, list wysuwa, tekst pisany linijka po linijce czcionką Caveat (`static/fonty/`, licencja OFL), na końcu podpis, wibracja, konfetti; zapamiętane w localStorage `list_<rok>_<nr>`. Okno przewija tylko kartę. v=30. Kopia ~/kopie/2026-12-09-dzien9.
- 2026-12-06 (2): Dzień 8 „Ciasteczka z wróżbą” 🥠: pole `wrozby` (każda w nowej linii; 3 stuknięcia → rysa → pęka, połówki odlatują, karteczka; „Kolejne ciasteczko”; po ostatniej konfetti). 7 wróżb. Kopia ~/kopie/2026-12-06-dzien8.
- 2026-12-06: Dzień 7 „Six… seven!” 🤲: pole `intro: "67"` (przejście przed kłódką: kartka z kalendarza „6 grudnia” się zrywa, pod nią „7”, daty liczone z dnia okienka, dłonie ważą kartki, wibracje; tylko gdy dzień nieotwarty; kafelek ma `intro`, app.py zmienione) + **miłosometr** (`milosometr`: wynik; dochodzi do 10/10, skala pęka, przy 69 przystanek na 67). Kopia ~/kopie/2026-12-06-dzien7.
- 2026-12-05: Dzień 6 Mikołajki: motyw `mikolajki` (czerwień, pasek jak laska cukrowa, śnieg bez śnieżynek), nowa **zdrapka** (pola `zdrapka`, `zdrapka_tytul`; canvas, odkrywa się po ~50%, konfetti, zapamiętane w localStorage `zdrapka_<rok>_<nr>`, w podglądzie/teście zawsze od nowa). Pod złotem bon na wieczór (koc, kakao, film) do realizacji po wyzdrowieniu. Kopia ~/kopie/2026-12-05-dzien6.
