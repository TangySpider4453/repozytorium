# Nawiguj do: cel z telefonu na Garmina (fēnix 7 Pro, Edge)

Apka Connect IQ: wpisujesz cel w Google Maps, Apple Maps albo Waze, udostępniasz go, a cel trafia na zegarek lub Edge'a.
Tam apka zapisuje go w „Zapisanych lokalizacjach” Garmina i uruchamia **natywną nawigację Garmina**. Garmin pyta o potwierdzenie
(„Launch Waypoint?”), a potem o aktywność: bieg, rower, marsz itd. Trasę liczy Garmin na swoich mapach (OSM), a prowadzi
strzałkami, alertami skrętów i czasem do celu. Nie ma własnego serwera ani Pi.

Urządzenia: fēnix 7 Pro, Venu X1 (kwadratowy) i Edge 530/830/1030/1030 Plus/540/840/850/1040/1050. Build `.iq`
obejmuje wszystkie. Wygląd ma cztery układy (`Uklad.mc`): okrągły zegarek (karuzela), kwadratowy zegarek, mały Edge
i duży Edge (lista z paskiem; na Edge 1040/1050 bez własnego tytułu, bo system ma swój pasek).

## Odbiór celu
- **Apka otwarta**: sprawdza kanał co 6 s. Nowy cel od razu otwiera ekran „NOWY CEL”, z wibracją i dźwiękiem.
  ntfy.sh pozwala na około 1 zapytanie na 5 s, a przy błędzie 429 apka po cichu próbuje ponownie.
- **Apka zamknięta**: nic nie przychodzi. Odbiór w tle z pytaniem „Otworzyć?” był, ale przeszkadzał, więc jest
  wyłączony (`Tlo.mc` tylko kończy stare zdarzenie, a apka przy starcie kasuje rejestrację).
- **Glance** (fēnix, Edge 540/840/850/1040/1050, Venu X1): „NAWIGUJ DO” i ostatni cel.

## Ekrany
- **Zegarki (okrągły, kwadratowy): siatka 6 ikon (3 × 2)**: Zapisane (gwiazdka, z licznikiem), Ostatnie (zegar),
  Ostatni cel (strzałka), Zapisz tu (+), Odbierz teraz (telefon), Kanał ntfy. Pod wybraną ikoną jest podpis.
  Zapisane i Ostatnie otwierają osobne listy.
- **Edge: 6 dużych kart (2 kolumny × 3 rzędy)** z tymi samymi funkcjami, potem listy jak niżej. Na ekranie celu
  są dwa przyciski: „Opcje” i „NAWIGUJ”.
- **Dotyk**: system zamienia dotknięcie na `onSelect`. Dopiero gdy `onSelect` zwróci false, przychodzi `onTap`
  ze współrzędnymi względem widoku (już pod paskiem systemu). Dlatego na ekranach dotykowych `onSelect` oddaje
  dotknięcie, a przycisk START/ENTER obsługuje `onKey` (`Wejscie.mc`). Na Edge'u przesunięcie palcem przewija listę stronami.
- **Dawna jedna lista (tryb `:wszystko`)**: najpierw ulubione (gwiazdka), potem ostatnie (pinezka, z odległością), na końcu „Zapisz to miejsce”
  i „Kanał ntfy”. Działa **bez telefonu**. Ulubione nigdy nie wypadają z listy (limit to 40 miejsc).
- **Cel**: kompas ze strzałką w stronę celu (kierunek z GPS i kompasu), odległość, nazwa i przycisk **NAWIGUJ**
  (START albo dotknięcie). W dół, MENU albo przytrzymanie otwiera opcje: ulubione, zmiana nazwy (klawiatura Garmina),
  współrzędne, usuń.

Każdy cel, do którego nawigujesz, jest też w natywnym menu Garmina: Nawigacja → Zapisane lokalizacje.

## Jak przesłać cel z telefonu

### A. Wklejenie w ustawieniach (zawsze działa, bez nikogo pośrodku)
Skopiuj link z Map. Potem Connect IQ (apka w telefonie) → urządzenie → Nawiguj do → Ustawienia → pole **Cel** → wklej →
Zapisz. Zegarek dostaje to przy synchronizacji ustawień, a jeśli apka jest otwarta, od razu pokazuje „NOWY”.

### B. Szybko, jednym „Udostępnij” (kanał ntfy)
[ntfy.sh](https://ntfy.sh) to darmowy przekaźnik bez konta: telefon wrzuca link na kanał, a zegarek go odbiera.
1. Wymyśl **długą losową nazwę kanału**, np. `nawi-r3t8w5zq1m`. Nazwa działa jak hasło: kto ją zna, widzi twoje cele.
   Wiadomości leżą na ntfy.sh do 12 h. Nazwy kanału nie wpisuj do repo.
2. Wpisz ją w Connect IQ → Nawiguj do → Ustawienia → **Kanał ntfy**.
3. Ustaw telefon:

**iPhone: Skrót „Na Garmina”** (apka Skróty → +). Ta wersja jest sprawdzona na iPhonie 10.12.2026:
```
Dane wejściowe (Aplikacje i 18 innych) przyjmowane z  Arkusz udostępniania
Pobierz adresy URL z  [Dane wejściowe skrótu]
Rozwiń  [Adresy URL]
Tekst   [Rozwinięty URL]
        #[Bieżąca data]        <- nowa linia: znak # i zmienna Bieżąca data
Pobierz zawartość  https://ntfy.sh/TWOJ-KANAL   (Metoda POST, Treść żądania: Plik → Tekst)
```
- `#[Bieżąca data]` sprawia, że ten sam link wysłany drugi raz (np. „Dom”) jest nową wiadomością. Apka ignoruje
  wszystko od `#` do końca linii, a bez tej linii pomija powtórzenie ostatniego linku.
- „Pobierz adresy URL” jest konieczne, bo Apple Maps przekazuje tekst, a „Rozwiń” bez tego się wywala.
- Zmienną wybiera się z paska nad klawiaturą albo w „Wybierz zmienną”, klikając kafelek akcji.
- Google Maps po rozwinięciu daje link do strony zgody Google (`consent.google.com/…?continue=`).
  Apka rozpakowuje go sama. Google podaje tam nazwę z adresem, ale bez współrzędnych, więc apka szuka adresu
  w OpenStreetMap. Etykiety bez adresu („Dom”, „Praca”) apka bierze z listy na zegarku, jeśli jest tam miejsce o tej nazwie.
  Wystarczy raz zrobić „Zapisz tu” w domu i zmienić nazwę na „Dom”.
- Apple Maps przy trasie wysyła `directions?destination=…&source=<twoja pozycja>`. Apka bierze cel, a start pomija.

Użycie: w Google Maps, Apple Maps albo Waze wybierz miejsce → Udostępnij → **Na Garmina**. Na zegarku otwórz apkę: cel
przychodzi od razu przy starcie albo po wejściu w „Odbierz z telefonu”.

**Android: apka ntfy** (Google Play / F-Droid): w Mapach Udostępnij → **ntfy** → wpisz nazwę kanału (zapamięta ją) → Wyślij.
Waze zawsze podaje współrzędne. Google na Androidzie wysyła czasem tylko skrócony link z nazwą miejsca. Wtedy apka szuka
nazwy i adresu w OpenStreetMap, co zwykle trafia, ale przy samej „Upuszczonej pinezce” nie zadziała. Przytrzymaj wtedy
mapę, skopiuj współrzędne z pola wyszukiwania i udostępnij je.

Zamiast ntfy.sh można użyć własnego serwera ntfy: pole „Serwer ntfy” w ustawieniach.

## Co apka rozpoznaje (`source/Cel.mc`)
- Google: `!3d…!4d…` (pinezka), `@lat,lon`, `?q=`, `query=`, `destination=`, `daddr=`, nazwa z `/place/…`.
- Apple: `coordinate=`, `ll=`, `name=`, `q=`, `address=` (sam adres → OpenStreetMap).
- Waze: `ll=` oraz `waze.com/ul/h<geohash>`.
- Zwykły tekst: `52.2297, 21.0122`, `Dom | 52.2297 21.0122`, a nazwa i adres bez współrzędnych idą do Nominatim (OSM).
- Testy: `.\zbuduj.ps1 -Testy` (na fenixie i `-Urzadzenie edge530`, bo stare API 3.3 nie zna `substring(x, null)`).

## Build
```powershell
.\zbuduj.ps1                        # bin\nawiguj.prg (fenix7pro)
.\zbuduj.ps1 -Urzadzenie edge1040   # inny model
.\zbuduj.ps1 -Testy
.\zbuduj.ps1 -Paczka                # bin\nawiguj.iq na wszystkie modele (beta w Connect IQ Store)
```
Klucz dewelopera jest poza repo (`Documents\Garmin\klucz\developer_key.der`). Kanał ntfy można wbudować w apkę: plik `Documents\Garmin\klucz
awiguj.json` z `{"kanal": "..."}` (poza repo),
`zbuduj.ps1` robi z niego `bin/konfig/Konfig.mc`. To konieczne na Edge 1040/1050, gdzie klawiatura Connect IQ nie przyjmuje liter.
Build z F5 / samego `monkey.jungle` bierze pusty `demo/Konfig.mc`. Wgranie przez kabel: `.prg` do
`GARMIN\Apps`. Na fēniksie jest to MTP bez litery dysku, więc kopiuj przez Eksplorator. Ustawienia z telefonu (pole Cel,
kanał) działają tylko w wersji z Connect IQ Store (beta). W wersji z kabla kanał wpisz na zegarku (ostatnia pozycja menu,
„Kanał ntfy”): wtedy Skrót / ntfy działa tak samo, nie działa tylko pole Cel.

## Ograniczenia
- Apka nie czyta nawigacji Google ani Waze na żywo. Przenosi cel, a prowadzi Garmin. Na iPhonie żadna apka nie może
  czytać powiadomień innych apek.
- Garmin przycina nazwy w Zapisanych lokalizacjach (fēnix: 15 znaków). W apce nazwa jest pełna.
- Na starcie nawigacji Garmin zawsze pyta „Launch Waypoint?”. Tego nie da się pominąć z Connect IQ.
