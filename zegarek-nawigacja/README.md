# Nawiguj do: cel z telefonu na Garmina (fēnix 7 Pro, Edge)

Apka Connect IQ: wpisujesz cel w Google Maps, Apple Maps albo Waze, udostępniasz go, a cel trafia na zegarek lub Edge'a.
Tam apka zapisuje go w „Zapisanych lokalizacjach” Garmina i uruchamia **natywną nawigację Garmina**. Garmin pyta o potwierdzenie
(„Launch Waypoint?”), a potem o aktywność: bieg, rower, marsz itd. Trasę liczy Garmin na swoich mapach (OSM), a prowadzi
strzałkami, alertami skrętów i czasem do celu. Nie ma własnego serwera ani Pi.

Urządzenia: fēnix 7 Pro i Edge 530/830/1030/1030 Plus/540/840/850/1040/1050. Build `.iq` obejmuje wszystkie.

## Ekran apki
- **Odbierz z telefonu**: czeka na cel z kanału ntfy i sprawdza go co 3 s przez maksymalnie 3 min. Gdy cel przyjdzie,
  otwiera się menu „NOWY: …”.
- **Ulubione**: miejsca oznaczone jako ulubione, alfabetycznie.
- **Zapisz to miejsce**: bieżąca pozycja GPS. Nazwa przychodzi z OpenStreetMap, a bez telefonu jest „Cel dd.mm gg:mm”.
- Niżej **ostatnie cele**, maksymalnie 15, z odległością od ciebie. Działają **bez telefonu**, bo są w pamięci apki.
  Ulubione nigdy nie wypadają z listy (limit to 40 miejsc).
- Menu miejsca: **Nawiguj**, Do ulubionych / Usuń z ulubionych, Zmień nazwę (klawiatura Garmina), Współrzędne, Usuń.

Każdy cel, do którego nawigujesz, jest też w natywnym menu Garmina: Nawigacja → Zapisane lokalizacje.

## Jak przesłać cel z telefonu

### A. Wklejenie w ustawieniach (zawsze działa, bez nikogo pośrodku)
Skopiuj link z Map. Potem Connect IQ (apka w telefonie) → urządzenie → Nawiguj do → Ustawienia → pole **Cel** → wklej →
Zapisz. Zegarek dostaje to przy synchronizacji ustawień, a jeśli apka jest otwarta, od razu pokazuje „NOWY”.

### B. Szybko, jednym „Udostępnij” (kanał ntfy)
[ntfy.sh](https://ntfy.sh) to darmowy przekaźnik bez konta: telefon wrzuca link na kanał, a zegarek go odbiera.
1. Wymyśl **długą losową nazwę kanału**, np. `nawi-k7x2q9m4w8`. Nazwa działa jak hasło: kto ją zna, widzi twoje cele.
   Wiadomości leżą na ntfy.sh do 12 h. Nazwy kanału nie wpisuj do repo.
2. Wpisz ją w Connect IQ → Nawiguj do → Ustawienia → **Kanał ntfy**.
3. Ustaw telefon:

**iPhone: Skrót „Na Garmina”** (apka Skróty → +):
1. W ustawieniach skrótu (ikona ⓘ) włącz „Pokaż w arkuszu udostępniania”. Typy wejścia: Adresy URL, Tekst, Lokalizacje, Mapy.
2. Akcja **Pobierz adresy URL z danych wejściowych** (wejście: Dane wejściowe skrótu).
3. Akcja **Rozwiń adres URL** (wejście: adresy URL z kroku 2). Rozwija skrócony link Google do wersji ze współrzędnymi.
4. Akcja **Tekst**: `Dane wejściowe skrótu`, nowa linia, `Rozwinięty URL`.
5. Akcja **Pobierz zawartość adresu URL**: adres `https://ntfy.sh/TWOJ-KANAL`, Metoda **POST**, Treść żądania **Plik**
   → zmienna `Tekst`.
6. Opcjonalnie: **Pokaż powiadomienie** „Wysłano na Garmina”.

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
Klucz dewelopera jest poza repo (`Documents\Garmin\klucz\developer_key.der`). Wgranie przez kabel: `.prg` do
`GARMIN\Apps`. Na fēniksie jest to MTP bez litery dysku, więc kopiuj przez Eksplorator. Ustawienia z telefonu (pole Cel,
kanał) działają tylko w wersji z Connect IQ Store (beta). W wersji z kabla kanał wpisz na zegarku (ostatnia pozycja menu,
„Kanał ntfy”): wtedy Skrót / ntfy działa tak samo, nie działa tylko pole Cel.

## Ograniczenia
- Apka nie czyta nawigacji Google ani Waze na żywo. Przenosi cel, a prowadzi Garmin. Na iPhonie żadna apka nie może
  czytać powiadomień innych apek.
- Garmin przycina nazwy w Zapisanych lokalizacjach (fēnix: 15 znaków). W apce nazwa jest pełna.
- Na starcie nawigacji Garmin zawsze pyta „Launch Waypoint?”. Tego nie da się pominąć z Connect IQ.
