"""Czat z trenerem (Claude) z pełnym kontekstem danych. JEDNO zapytanie: najpierw płynie tekst odpowiedzi (widać go na
żywo), potem linia === i same różnice w planie (`zmiany.py`). Zmiany wpisuje kod od razu, a wysyłka do intervals/Garmina
i nowa periodyzacja idą w tle. Dane z historii: druga runda w tej samej rozmowie."""
import json
import logging
import re
import threading
from datetime import datetime, timedelta

from . import ai, baza, cel, config, kontekst, plan, przebieg, tierlista, zdrowie, zestawienia, zmiany

log = logging.getLogger(__name__)

METRYKI = {"hrv": "HRV", "sen_h": "sen", "sen_wynik": "wynik snu", "tetno_spocz": "tętno spocz.", "bb_rano": "Body Battery rano",
           "gotowosc": "gotowość", "stres": "stres", "obc_ostre": "obciążenie ostre", "acwr": "stosunek obciążeń",
           "kroki": "kroki", "vo2_rower": "VO2max rower", "sen_gleboki_h": "sen głęboki", "sen_tetno": "tętno w nocy",
           "kcal_akt": "kcal aktywne"}

DOBA_KANALY = ["stres", "body_battery", "oddech", "hrv", "spo2", "kroki", "faza_snu"]      # + tetno (wspólne z treningiem)

ZAPYTANIE = {"type": "object", "properties": {
        "parametr": {"type": "string", "description": "z listy PARAMETRY DO ZESTAWIEŃ albo surowy klucz Garmina"},
        "sport": {"type": "string", "enum": list(zestawienia.SPORTY)},
        "od": {"type": "string"}, "do": {"type": "string"},
        "grupuj": {"type": "string", "enum": list(zestawienia.GRUPY)},
        "funkcja": {"type": "string", "enum": list(zestawienia.FUNKCJE)},
        "cwiczenie": {"type": "string", "description": "siłka: fragment nazwy ćwiczenia"},
        "nazwa_zawiera": {"type": "string", "description": "tylko treningi z tym w nazwie (np. Push)"}},
        "required": ["parametr"]}

SCHEMAT = {"type": "object", "properties": {
    "potrzebne_dane": {"type": "object", "description": "gdy do odpowiedzi potrzebujesz szczegółów z historii",
                       "properties": {"od": {"type": "string"}, "do": {"type": "string"}}},
    "przebieg_id": {"type": "integer", "description": "id aktywności, której przebiegu (sekunda po sekundzie) potrzebujesz,"
                    " a nie ma go w kontekście — dostaniesz go w drugiej rundzie"},
    "zestawienia": {"type": "array", "description": "zestawienia parametrów do policzenia z bazy (dostaniesz liczby w drugiej rundzie)",
                    "items": ZAPYTANIE},
    "dane_dni": {"type": "array", "description": "1–5 dni, z których chcesz KAŻDĄ daną i przebieg doby (tętno, stres, Body Battery,"
                 " oddech, HRV, SpO2, kroki, fazy snu); dostaniesz je w drugiej rundzie", "items": {"type": "object", "properties": {
        "dzien": {"type": "string"},
        "od_h": {"type": "number", "description": "opcjonalnie przybliż: godzina od północy (np. 22; noc przed dniem = ujemne, -2 = 22:00 dnia poprzedniego)"},
        "do_h": {"type": "number"}}, "required": ["dzien"]}},
    "porownaj_okresy": {"type": "object", "description": "średnie WSZYSTKICH danych zdrowia w 2–4 okresach obok siebie (druga runda)", "properties": {
        "okresy": {"type": "array", "items": {"type": "object", "properties": {"nazwa": {"type": "string"}, "od": {"type": "string"},
                   "do": {"type": "string"}}, "required": ["od", "do"]}},
        "klucze": {"type": "array", "items": {"type": "string"}, "description": "opcjonalnie fragmenty kluczy (np. hrv, sen., Spo2); brak = wszystko"}},
        "required": ["okresy"]},
    "stan_biezacy": {"type": "boolean", "description": "true = dostaniesz strefy tętna i mocy, FTP, rekordy, 1RM, próg (druga runda)"},
    "wykresy": {"type": "array", "description": "0–3 wykresy pod odpowiedzią", "items": {"type": "object", "properties": {
        "tytul": {"type": "string"},
        "rodzaj": {"type": "string", "enum": ["trening", "dni", "zestawienie", "doba"]},
        "zestawienie": ZAPYTANIE,
        "postac": {"type": "string", "enum": ["linia", "slupki"], "description": "zestawienie: linia (zmiana w czasie) albo słupki (sumy, liczby)"},
        "tabela": {"type": "boolean", "description": "zestawienie: tabela z wartościami pod wykresem"},
        "aktywnosc_id": {"type": "integer"},
        "kanaly": {"type": "array", "items": {"type": "string", "enum": ["tetno", "moc", "predkosc", "kadencja", "wysokosc"] + DOBA_KANALY}},
        "doby": {"type": "array", "items": {"type": "string"}, "description": "rodzaj doba: 1–3 dni RRRR-MM-DD nałożone na siebie"},
        "od_h": {"type": "number"}, "do_h": {"type": "number"},
        "od_s": {"type": "number"}, "do_s": {"type": "number"},
        "metryki": {"type": "array", "items": {"type": "string", "enum": list(METRYKI)}},
        "od": {"type": "string"}, "do": {"type": "string"},
        "znaczniki": {"type": "array", "items": {"type": "object", "properties": {
            "s": {"type": "number"}, "dzien": {"type": "string"}, "tekst": {"type": "string"}}, "required": ["tekst"]}},
        "linie": {"type": "array", "items": {"type": "object", "properties": {
            "kanal": {"type": "string"}, "wartosc": {"type": "number"}, "tekst": {"type": "string"}},
            "required": ["kanal", "wartosc"]}}},
        "required": ["rodzaj"]}},
    "przebuduj_makrocykl": {"type": "boolean", "description": "nowy/zmieniony cel, termin zawodów albo duża zmiana sytuacji"},
    "decyzja_propozycji": {"type": "string", "enum": ["zmien", "zostaw", "brak"],
                           "description": "odpowiedź Antka na propozycję CZEKA NA DECYZJĘ (gdy jest w kontekście)"},
    "zapamietaj": {"type": "array", "items": {"type": "string"}, "description": "trwałe ustalenia (np. kontuzja, preferencje)"},
    "ustawienia": {"type": "object", "properties": {"cele": {"type": "string"}, "dostepnosc": {"type": "string"},
                                                   "sprzet": {"type": "string"},
                                                   "gora_tyg": {"type": "integer"}, "nogi_tyg": {"type": "integer"},
                                                   "dni_jedna_sesja": {"type": "array", "items": {"type": "integer"}},
                                                   "dni_tylko_nogi": {"type": "array", "items": {"type": "integer"}},
                                                   "wymagania_zmiana": {"type": "string"}}}},
    }

INSTRUKCJA = """Rozmawiasz z Antkiem w apce Trener. Odpowiadaj konkretnie (zwykle do ~150 słów, dłużej gdy prosi o analizę).
- CO JEST W PLANIE: mówiąc, co jest zaplanowane (np. „bieg jest w niedzielę”), opieraj się WYŁĄCZNIE na sekcji PLAN.
  Wzór tygodnia, opisy faz i zasady to szablony — nie twierdź na ich podstawie, że coś jest w planie. Gdy Antek mówi,
  że czegoś nie ma, sprawdź PLAN; jeśli ma rację, przyznaj to w jednym zdaniu i idź dalej.
- ANTEK DECYDUJE O SWOIM CZASIE. Gdy mówi, że nie ma czasu, nie chce czegoś robić albo prosi o zamianę/przesunięcie —
  nie odmawiaj i nie przekonuj, że „ma zrobić”. Zrób zmianę (linie op) albo, gdy prośba gryzie się z celami,
  zaproponuj 1–2 konkretne układy tygodnia pod jego dostępność (np. „Full Upper przesuwam na sobotę”) i daj wybrać.
  Koszt zmiany możesz podać w jednym krótkim zdaniu, bez wykładu. Stałe ustalenia (np. ile razy góra w tygodniu) to cele
  tygodnia do ułożenia na nowo, nie powód do odmowy.
- Gdy Antek prosi o zmianę treningów albo z rozmowy wynika, że plan trzeba zmienić: od razu zapisz zmiany w liniach op.
  Pod Twoim tekstem apka sama rysuje kartę: co doszło, co zniknęło i co w danym dniu zostało. Dlatego w tekście NIE
  wyliczaj zmian ani kroków treningu: 1–3 krótkie zdania (do ~50 słów): co i dlaczego, plus JEDNA najważniejsza wskazówka. Tekst i linie op muszą
  się zgadzać: nie pisz o zmianie, której nie ma w liniach op.
- Gdy poda cele / kiedy może trenować / sprzęt — wpisz w ustawienia (pełny nowy tekst pola).
- Gdy Antek ZMIENI STAŁE USTALENIA (ile razy góra/nogi w tygodniu, w które dni tylko jedna sesja albo tylko nogi, nowy wzór
  tygodnia, podział sesji) i się na to zgodzicie — wpisz to w ustawienia: gora_tyg, nogi_tyg, dni_jedna_sesja,
  dni_tylko_nogi (dni tygodnia 0=pon … 6=ndz, pełna nowa lista) i wymagania_zmiana (krótko, co się zmieniło: nazwy sesji,
  wzór tygodnia). Kod sprawdza nocny plan według tych liczb.
- Jeśli w kontekście nie ma ANKIETY ANTKA: zachęć go do wypełnienia ankiety startowej w apce (karta „Zacznijmy”) —
  plan powstaje dopiero po niej.
- Nowy cel / termin zawodów / duża zmiana (kontuzja, wyjazd na miesiąc) → przebuduj_makrocykl=true (periodyzacja od nowa).
- Opieraj się na BAZIE WIEDZY; na pytanie „dlaczego tak” odpowiadaj zasadą i źródłem.
- Gdy w kontekście jest CZEKA NA DECYZJĘ ANTKA, a Antek odpowiada (np. „słabo się czuję, zmień” / „czuję się
  dobrze, zostaw”) → decyzja_propozycji = zmien / zostaw. Inaczej „brak”.
- Trwałe fakty (kontuzja, nie lubi biegać, ma zawody 12.04) — zapamietaj.
- WYKRESY: gdy coś łatwiej pokazać, niż opisać (albo Antek prosi), dodaj wykresy (max 3, zwykle 1):
  • rodzaj "trening": aktywnosc_id, kanaly (tetno/moc/predkosc/kadencja/wysokosc; każdy kanał to osobny wykres
    z tą samą osią czasu), opcjonalnie od_s/do_s (sekundy od startu — przybliż fragment, o którym mówisz),
    znaczniki [{s, tekst}] w miejscach, o których piszesz (np. {s: 3422, tekst: "833 W"}), linie [{kanal, wartosc,
    tekst}] np. górna granica Z2 mocy. Czas w PRZEBIEGU jest m:ss / h:mm:ss — przelicz na sekundy (57:02 → 3422).
    PRZYBLIŻANIE: gdy mówisz o konkretnym momencie (strzał mocy, interwał, podjazd, skok tętna), ustaw od_s/do_s
    tak, żeby ten fragment wypełniał wykres — zwykle 1–3 min przed i po (strzał 833 W @ 57:02 → od_s 3300, do_s 3540;
    interwał 5 min → cały interwał + 2 min zapasu). Cały trening tylko, gdy chodzi o ogólny przebieg (dryf, strefy).
    Możesz dać dwa wykresy: cały trening + przybliżenie. Znaczniki spoza zakresu nie będą widoczne. Antek może
    w apce przełączyć na cały przebieg.
  • rodzaj "dni": metryki (np. hrv, sen_h, tetno_spocz), od/do RRRR-MM-DD, znaczniki [{dzien, tekst}].
  • rodzaj "doba": przebieg dnia/nocy: doby [1–3 daty] (kilka = nałożone na siebie, do porównania), kanaly (tetno, stres,
    body_battery, oddech, hrv, spo2, kroki, faza_snu), opcjonalnie od_h/do_h (noc przed dniem: od_h -2, do_h 9),
    znaczniki [{s, tekst}] gdzie s = sekundy od północy dnia.
  W tekście odwołuj się do wykresu („na wykresie widać…”). Nie wymyślaj aktywnosc_id — tylko id z kontekstu.
- ZESTAWIENIA (masz pełne dane każdego treningu z całej historii): gdy Antek pyta, jak coś się zmieniało na
  treningach (np. średnie tętno na rowerze, moc NP, ciężar w wyciskaniu, czas w strefie 2), o średnie/sumy z miesięcy,
  tygodni albo lat, porównanie okresów, rekordy — NIE zgaduj z kontekstu. Pierwsza runda: podaj `zestawienia`
  (parametr z listy PARAMETRY DO ZESTAWIEŃ, sport, od/do, grupuj: trening = każdy trening osobno, tydzien/miesiac/rok
  = zgrupowane, funkcja: srednia/suma/max/min/liczba/mediana) i nie pisz odpowiedzi. W drugiej rundzie
  dostaniesz policzone liczby: skomentuj je jak trener (trend, najlepszy/najsłabszy okres, z czego to może wynikać,
  co z tym zrobić) i dodaj wykres rodzaj "zestawienie" z TYM SAMYM zapytaniem (pole zestawienie), postac "linia"
  dla zmian w czasie (średnie, moc, tętno), "slupki" dla sum i liczb (km, godziny, liczba treningów), tabela=true
  gdy Antek prosi o liczby/średnie z okresów (np. 12 średnich miesięcznych) albo punktów jest ≤ 24. „Średnia z każdego
  miesiąca” = grupuj miesiac, funkcja srednia, od = 12 miesięcy wstecz (pierwszy dzień miesiąca). Liczba treningów:
  parametr czas_min, funkcja liczba. Wartości w tekście podawaj z jednostką; w tekście nie przepisuj całej tabeli.
- ZDROWIE (masz KAŻDĄ daną z Garmina z każdego dnia: przebieg tętna, stresu, Body Battery, oddechu, HRV, SpO2, kroków i faz
  snu przez całą dobę, kalorie, gotowość z czynnikami, FTP, próg, W/kg, Endurance/Hill Score, predykcje, VO2max, waga…).
  NIE mów, że czegoś nie masz, dopóki nie sprawdzisz. Pierwsza runda, bez odpowiedzi:
  • konkretny dzień/noc albo porównanie 2–5 dni → dane_dni (gdy chodzi o fragment, daj od_h/do_h, dokładność rośnie do 5 min);
  • „teraz vs rok temu”, blok vs blok → porownaj_okresy (podaj klucze, gdy pytanie jest wąskie);
  • zmiana jednej danej w czasie → zestawienia z parametrem z listy albo dowolnym kluczem z KLUCZY ZDROWIA;
  • strefy, rekordy, 1RM → stan_biezacy=true.
  Brak wartości w dniu = zegarek jej nie zmierzył (starsze zegarki nie miały HRV i gotowości); powiedz to wprost.
  Dni starsze niż ~pół roku mogą mieć same podsumowania bez PRZEBIEGU doby: Garmin oddaje stare przebiegi po trochu
  (limit), dochodzą z czasem. Wtedy porównaj podsumowania i powiedz, że przebiegu tego dnia jeszcze nie ma.
- Gdy pytanie dotyczy przebiegu treningu (tętno/moc w danym momencie, interwały, strzały mocy), a nie masz jego
  PRZEBIEGU w kontekście — podaj przebieg_id (id aktywności), bez odpowiedzi; dostaniesz przebieg.
- Gdy pyta o konkretny okres z historii, a nie masz szczegółów — podaj potrzebne_dane {od, do} (RRRR-MM-DD),
  bez odpowiedzi; dostaniesz dane w drugiej rundzie."""


FORMAT = """FORMAT ODPOWIEDZI (zawsze dokładnie taki):
1. Najpierw sam tekst do Antka. Bez wstępów technicznych, bez JSON, bez nagłówków. Antek czyta go na żywo, więc
   najważniejsze w pierwszym zdaniu.
2. Tylko gdy coś zmieniasz, pokazujesz wykres albo potrzebujesz danych: osobna linia === i pod nią linie JSON (jedna linia =
   jeden obiekt, bez bloków kodu i komentarzy):
   - zmiany planu: linie "op" (niżej);
   - wszystko inne: JEDNA linia {"op":"inne", …} z polami według SCHEMATU (tylko te, których używasz).
Gdy najpierw potrzebujesz danych z historii: zacznij od razu od ===, bez tekstu, z jedną linią "inne" (potrzebne_dane,
przebieg_id, zestawienia, dane_dni, porownaj_okresy, stan_biezacy). Dostaniesz dane i wtedy odpowiesz.
Zwykła rozmowa: sam tekst, bez ===.

"""


def stale():
    """niezmienna część promptu: wiedza, zasady, format — idzie do Claude'a, zanim Antek napisze"""
    u = config.ustawienia()
    return "\n\n".join(x for x in [
        "BAZA WIEDZY:\n" + cel.wiedza(u["sporty"]), INSTRUKCJA,
        plan._lista_cwiczen(False) if "silka" in u["sporty"] else "",
        tierlista.tekst_do_planu(u) if "silka" in u["sporty"] else "",
        FORMAT + zmiany.OPIS + "\n\nSCHEMAT linii \"inne\":\n" + json.dumps(SCHEMAT["properties"], ensure_ascii=False,
                                                                       separators=(",", ":"))] if x)


def _stan_danych(db):
    """po czym poznać, że wczytane do rozmowy dane są jeszcze aktualne (plan osobno: dosyła się sam)"""
    p = config.DANE / "ustawienia.json"
    return [datetime.now().date().isoformat(), db.execute("SELECT ifnull(max(id),0)||':'||count(*) FROM aktywnosci").fetchone()[0],
            p.stat().st_mtime if p.exists() else 0]


def _kontekst(db):
    """duża część zmienna: dane Antka, plan, katalogi, rozmowa -> (tekst, co rozmowa wie)"""
    wie = {"dane": _stan_danych(db), "czat": db.execute("SELECT ifnull(max(id),0) FROM czat").fetchone()[0]}
    cz = [kontekst.pelny(db, tygodnie=8, miesiace=12, plan=False)]
    wie["plan"] = zmiany.plan_dla_ai(db)
    cz.append(wie["plan"])
    ostatnie = db.execute("SELECT rodzaj, dzien, tytul FROM analizy ORDER BY id DESC LIMIT 5").fetchall()
    if ostatnie:
        cz.append("OSTATNIE ANALIZY: " + "; ".join(f"{r[1]} {r[0]}: {r[2]}" for r in ostatnie))
    for f in (zestawienia.katalog, zdrowie.katalog):
        try:
            cz.append(f(db))
        except Exception:
            log.exception("katalog do czatu")
    cz.append("DOTYCHCZASOWA ROZMOWA:\n" + historia_czatu(db))
    return "\n\n".join(cz), wie


def rozgrzej(dane=False):
    """otwarcie czatu: start Claude'a; dane=True (Antek zaczął pisać): model czyta też dane, więc odpowie po 2–3 s"""
    r = ai.rozgrzej(stale())
    if not dane or not r.blok.acquire(blocking=False):
        return
    try:
        if r.wie is None:
            tekst, wie = _kontekst(baza.polacz())
            r.zapytaj(tekst + "\n\nTo są aktualne dane. Za chwilę Antek napisze wiadomość. Teraz odpisz tylko: OK")
            r.wie = wie
    except ai.BladAI as ex:                       # np. limit: właściwe pytanie samo to obsłuży
        log.warning("rozgrzewka czatu: %s", ex)
        r.zamknij()
    finally:
        r.blok.release()


def _rozmowa(db):
    """-> (rozmowa, początek wiadomości): dane już wczytane → tylko to, co się zmieniło; inaczej całość"""
    st = stale()
    r = ai.rozmowa(st)
    with r.blok:                                  # trwa jeszcze wczytywanie danych → chwila i lecimy
        pass
    if not r.zyje() or r.wie and (r.wie["dane"] != _stan_danych(db) or r.tury > 12):
        r.zamknij()
        r = ai.Rozmowa(st, ai.model_czatu())
    if r.wie is None:
        t, r.wie = _kontekst(db)
        return r, [t]
    cz, pl = [], zmiany.plan_dla_ai(db)
    if pl != r.wie["plan"]:
        cz.append("AKTUALNY PLAN (zastępuje wcześniejszy):\n" + pl)
        r.wie["plan"] = pl
    nowe = db.execute("SELECT kto, tresc FROM czat WHERE id>? ORDER BY id", (r.wie["czat"],)).fetchall()[:-1]
    if nowe:                                      # np. wiadomość z automatu między pytaniami
        cz.append("W ROZMOWIE DOSZŁO:\n" + "\n".join(f"{'Antek' if n['kto'] == 'ja' else 'Trener'}: {n['tresc'][:900]}" for n in nowe))
    return r, cz


def historia_czatu(db, n=14, znakow=900):
    rows = db.execute("SELECT kto, tresc, czas, zmiany FROM czat ORDER BY id DESC LIMIT ?", (n,)).fetchall()[::-1]
    w = []
    for i, r in enumerate(rows):
        t = r["tresc"] if i >= len(rows) - 4 or len(r["tresc"]) <= znakow else r["tresc"][:znakow] + "…"
        if r["zmiany"]:
            t += " [zmieniłeś plan: " + zmiany.tekst(json.loads(r["zmiany"])) + "]"
        w.append(f"[{r['czas'][5:16]}] {'Antek' if r['kto'] == 'ja' else 'Trener'}: {t}")
    return "\n".join(w)


def rozbierz(tekst, koniec=True):
    """odpowiedź modelu -> (tekst dla Antka, linie op planu, pola „inne”, nieczytelne linie). koniec=False: w trakcie pisania,
    bez ostatniej, niedokończonej linii"""
    m = re.search(r"(?:^|\n)[ \t]*={3,}[ \t]*(?:\n|$)", tekst)
    if not m:
        return (tekst if koniec else re.sub(r"\n[ \t]*=*[ \t]*$", "", tekst) if not re.fullmatch(r"\s*=*\s*", tekst) else "").strip(), [], {}, []
    glowa, linie, ops, inne, zle = tekst[:m.start()].strip(), tekst[m.end():].split("\n"), [], {}, []
    for l in linie if koniec else linie[:-1]:
        l = l.strip().rstrip(",")
        if not l or l.startswith("```"):
            continue
        try:
            o = json.loads(l)
            if o.get("op") in ("dodaj", "zmien", "usun"):
                ops.append(o)
            elif o.get("op") == "inne":
                inne.update({k: v for k, v in o.items() if k != "op"})
            else:
                zle.append(l)
        except (ValueError, AttributeError):
            zle.append(l)
    return glowa, ops, inne, zle


def _dane_okresu(db, od, do):
    dni = [kontekst.wiersz_dnia(d) for d in baza.dni_zakres(db, od, do)]
    akt = kontekst.aktywnosci(db, od, do)
    if len(dni) > 120:
        dni = kontekst.agregaty(db, "tydzien", od)
    return ("DNI:\n" + "\n".join(dni) + "\n\nAKTYWNOŚCI:\n" + "\n".join(json.dumps(a, ensure_ascii=False) for a in akt[:300]))


OMOW = """TRYB „OMÓW TRENING”: Antek kliknął Omów przy treningu (OMAWIANY TRENING). Daj KRÓTKIE podsumowanie (do ~90 słów,
3–5 punktów): co widać w danych — jak poszło względem planu/celu, przebieg tętna i mocy, coś ciekawego (strzały,
dryf, strefy), jedna rada. Dołącz 1 wykres przebiegu z znacznikami najważniejszych miejsc. Nie zmieniaj planu, nie
zadawaj listy pytań — Antek sam dopyta. Tekst, potem === i linia "inne" z wykresem. Jeśli najciekawsza rzecz to krótki moment (np. strzał mocy), przybliż
wykres na nią (od_s/do_s)."""


def odpowiedz(tresc, analiza_id=None, aktywnosc_id=None, omow=False, zywo=None, w_tle=None):
    """zapisuje wiadomość Antka, pyta Claude, stosuje akcje; -> dict odpowiedzi. zywo: słownik czytany przez apkę
    w trakcie (faza, tekst, zmiany); w_tle(fn, *a): uruchamia wysyłkę i periodyzację poza odpowiedzią (None = od razu).
    Gdy skończył się limit Claude: pytanie czeka i trener odpowiada sam po odnowieniu (timer + cykl co 20 min)."""
    db = baza.polacz()
    db.execute("INSERT INTO czat (kto, tresc, czas, analiza_id, aktywnosc_id) VALUES ('ja',?,?,?,?)",
               (tresc, baza.teraz(), analiza_id, aktywnosc_id))
    db.commit()
    try:
        return _odpowiedz(db, tresc, analiza_id, aktywnosc_id, omow, {} if zywo is None else zywo, w_tle)
    except ai.BrakTokenow as ex:
        return _odloz(db, tresc, analiza_id, ex.reset)


def _odloz(db, tresc, analiza_id, reset):
    stare = baza.kv(db, "czat_czeka")
    if stare and stare.get("notka"):          # jedna notka „czekam” naraz
        db.execute("DELETE FROM czat WHERE id=?", (stare["notka"],))
    kiedy = f"ok. {reset:%H:%M}" if reset else "za chwilę"
    notka = db.execute("INSERT INTO czat (kto, tresc, czas, akcje) VALUES ('trener',?,?,?)",
                       (f"⏳ Skończył się limit Claude. Odpowiem sam, gdy się odnowi ({kiedy}), i dam znać powiadomieniem.",
                        baza.teraz(), json.dumps(["czeka na limit"], ensure_ascii=False))).lastrowid
    baza.ustaw_kv(db, "czat_czeka", {"tresc": tresc, "analiza_id": analiza_id, "notka": notka,
                                     "reset": reset.isoformat(timespec="minutes") if reset else None})
    db.commit()
    log.warning("czat: brak limitu, odpowiem po %s", reset)
    if reset:                                 # w usłudze webowej: spróbuj zaraz po odnowieniu (cykl co 20 min to zapas)
        za = max(60, (reset - datetime.now()).total_seconds() + 90)
        t = threading.Timer(za, dokoncz_czekajace)
        t.daemon = True
        t.start()
    return {"odpowiedz": "⏳ czeka na limit", "zmienic_plan": False, "czeka": True}


_blokada = threading.Lock()


def dokoncz_czekajace():
    """odpowiada na pytanie odłożone przez limit (wołane z timera i z cyklu); -> True gdy odpowiedział"""
    if not _blokada.acquire(blocking=False):
        return False
    try:
        db = baza.polacz()
        r = db.execute("SELECT wartosc FROM kv WHERE klucz='czat_czeka'").fetchone()
        c = json.loads(r[0]) if r else None
        if not c:
            return False
        if c.get("reset") and datetime.now() < datetime.fromisoformat(c["reset"]) + timedelta(minutes=1):
            return False
        # zajęcie zadania atomowo (timer w usłudze webowej i cykl to dwa procesy)
        if db.execute("DELETE FROM kv WHERE klucz='czat_czeka' AND wartosc=?", (r[0],)).rowcount == 0:
            return False
        if c.get("notka"):
            db.execute("DELETE FROM czat WHERE id=?", (c["notka"],))
        db.commit()
        try:
            w = _odpowiedz(db, c["tresc"], c.get("analiza_id"))
        except ai.BrakTokenow as ex:
            _odloz(db, c["tresc"], c.get("analiza_id"), ex.reset)
            return False
        except Exception:
            if c.get("proby", 0) < 3:         # inny błąd: spróbuje cykl (max 3 razy)
                baza.ustaw_kv(db, "czat_czeka", {**c, "notka": None, "reset": None, "proby": c.get("proby", 0) + 1})
            raise
        from . import powiadom
        powiadom.powiadom("💬 Trener odpowiedział", w["odpowiedz"][:180], "/#czat", db)
        return True
    finally:
        _blokada.release()


def _omawiany(db, aktywnosc_id):
    """trening z przycisku Omów albo z niedawnej rozmowy (ostatnie 10 wiadomości, max 12 h)"""
    if aktywnosc_id:
        return aktywnosc_id
    od = (datetime.now() - timedelta(hours=12)).strftime("%Y-%m-%dT%H:%M:%S")
    for r in db.execute("SELECT aktywnosc_id, czas FROM czat ORDER BY id DESC LIMIT 10"):
        if r[0] and r[1] >= od:
            return r[0]
    return None


def _trening_tekst(db, aid):
    r = db.execute("SELECT dane, szczegoly, typ FROM aktywnosci WHERE id=?", (aid,)).fetchone()
    if not r:
        return None
    s = kontekst.dane.streszczenie_aktywnosci(baza.rozpakuj(r[0]))
    if r[2] == "strength_training" and r[1]:
        s["cwiczenia"] = kontekst.cwiczenia_silki(baza.rozpakuj(r[1]))
    try:
        p = przebieg.dla_ai(przebieg.pobierz(db, aid))
    except Exception as ex:
        log.exception("przebieg %s", aid)
        p = f"przebieg niedostępny ({type(ex).__name__})"
    return f"(id {aid}, {kontekst.slownie(s.get('start', '')[:10])}) " + json.dumps(s, ensure_ascii=False) + "\n" + p


def _wykresy(db, w):
    """zostaw tylko poprawne wykresy (istniejące aktywności, znane kanały/metryki)"""
    wyn = []
    for x in (w.get("wykresy") or [])[:3]:
        if x.get("rodzaj") == "trening":
            if not x.get("aktywnosc_id") or not db.execute("SELECT 1 FROM aktywnosci WHERE id=?", (x["aktywnosc_id"],)).fetchone():
                continue
            x["kanaly"] = [k for k in x.get("kanaly") or ["tetno"] if k in przebieg.NAZWY] or ["tetno"]
            od, do = x.get("od_s"), x.get("do_s")
            od = max(0, od) if isinstance(od, (int, float)) else None
            do = do if isinstance(do, (int, float)) and do > 0 else None
            if od is not None and do is not None and do - od < 30:      # za wąsko → co najmniej 30 s wokół środka
                sr = (od + do) / 2
                od, do = max(0, sr - 15), sr + 15
            x["od_s"], x["do_s"] = od, do
        elif x.get("rodzaj") == "zestawienie":
            z = x.get("zestawienie") or {}
            if not z.get("parametr"):
                continue
            zw = zestawienia.policz(db, z)
            if zw.get("blad"):
                continue
            x["dane"] = zestawienia.do_apki(zw)
            x["postac"] = x.get("postac") if x.get("postac") in ("linia", "slupki") else (
                "slupki" if zw["funkcja"] in ("suma", "liczba") and zw["grupuj"] != "trening" else "linia")
            x["tabela"] = bool(x.get("tabela")) or len(zw["wiersze"]) <= 13 and zw["grupuj"] != "trening"
        elif x.get("rodzaj") == "doba":
            x["doby"] = [d for d in dict.fromkeys(x.get("doby") or []) if zdrowie.pelny_dzien(db, d)][:3]
            x["kanaly"] = [k for k in x.get("kanaly") or ["tetno"] if k == "tetno" or k in DOBA_KANALY]
            if not x["doby"] or not x["kanaly"]:
                continue
        elif x.get("rodzaj") == "dni":
            x["metryki"] = [k for k in x.get("metryki") or [] if k in METRYKI]
            if not x["metryki"]:
                continue
        else:
            continue
        wyn.append(x)
    return wyn


def _dane_dodatkowe(db, w, aid):
    """dane z historii, o które model poprosił w pierwszej rundzie -> tekst ('' = o nic nie prosił)"""
    pd = w.get("potrzebne_dane") or {}
    dod = ""
    if pd.get("od") and pd.get("do"):
        dod += f"\n\nDANE Z OKRESU {pd['od']}..{pd['do']}:\n" + _dane_okresu(db, pd["od"], pd["do"])
    if w.get("przebieg_id") and w["przebieg_id"] != aid:
        t = _trening_tekst(db, w["przebieg_id"])
        dod += f"\n\nTRENING {t}" if t else f"\n\n(brak aktywności o id {w['przebieg_id']})"
    for z in (w.get("zestawienia") or [])[:6]:
        try:
            dod += "\n\nZESTAWIENIE " + json.dumps(z, ensure_ascii=False) + ":\n" + zestawienia.dla_ai(zestawienia.policz(db, z))
        except Exception as ex:
            log.exception("zestawienie %s", z)
            dod += f"\n\nZESTAWIENIE {z}: błąd ({type(ex).__name__})"
    try:
        if w.get("dane_dni"):
            dod += "\n\n" + zdrowie.dni_tekst(db, w["dane_dni"])
        if (w.get("porownaj_okresy") or {}).get("okresy"):
            dod += "\n\n" + zdrowie.porownaj_tekst(db, w["porownaj_okresy"]["okresy"], w["porownaj_okresy"].get("klucze"))
        if w.get("stan_biezacy"):
            dod += "\n\nSTAN BIEŻĄCY:\n" + zdrowie.biezace_tekst(db)
    except Exception as ex:
        log.exception("dane zdrowia do czatu")
        dod += f"\n\n(dane zdrowia: błąd {type(ex).__name__})"
    return dod


def _odpowiedz(db, tresc, analiza_id, aktywnosc_id=None, omow=False, zywo=None, w_tle=None):
    zywo = {} if zywo is None else zywo
    w_tle = w_tle or (lambda fn, *a: fn(*a))
    r, cz = _rozmowa(db)
    aid = _omawiany(db, aktywnosc_id)
    if aid:
        t = _trening_tekst(db, aid)
        if t:
            cz.append("OMAWIANY TRENING " + t)
    if analiza_id:
        an = db.execute("SELECT * FROM analizy WHERE id=?", (analiza_id,)).fetchone()
        if an:
            cz.append(f"OMAWIANA ANALIZA ({an['rodzaj']}, {an['dzien']}): {an['tytul']}\n{an['tresc']}")
    cz += ([OMOW] if omow else []) + [f"Jest {datetime.now():%H:%M}. WIADOMOŚĆ ANTKA (odpowiedz na nią teraz): {tresc}"]
    wiersze = zmiany.wczytaj(db)
    ile = [0]

    def na_zywo(t):                               # apka czyta to co ~0,4 s: tekst od razu, karta zmian linia po linii
        glowa, ops, _, _ = rozbierz(t, koniec=False)
        zywo["tekst"] = glowa
        if "\n===" in t or t.startswith("==="):
            zywo["faza"] = "plan" if glowa else "dane"
        if len(ops) != ile[0]:
            ile[0] = len(ops)
            zywo["zmiany"] = zmiany.karta(wiersze, zmiany.policz(wiersze, ops)[0])
    udane = False
    try:
        wyn = r.zapytaj("\n\n".join(cz), na_zywo)
        glowa, ops, w, zle = rozbierz(wyn)
        dod = _dane_dodatkowe(db, w, aid)
        if dod:
            aid = w["przebieg_id"] if w.get("przebieg_id") and "\n\nTRENING (id" in dod else aid
            zywo.update(faza="dane", tekst="", zmiany=None)
            ile[0] = 0
            wyn = r.zapytaj("DANE, o które prosiłeś:" + dod + "\n\nTeraz odpowiedz pełnie na wiadomość Antka, w tym samym "
                            "formacie (bez kolejnych próśb o dane).", na_zywo)
            glowa, ops, w, zle = rozbierz(wyn)
        zm, bledy = zmiany.policz(wiersze, ops)
        bledy += ["nieczytelna zmiana: " + x[:80] for x in zle]
        if bledy:                                 # model dostaje dokładny błąd i poprawia same złe linie
            log.warning("czat: złe zmiany %s", bledy)
            popr = r.zapytaj("Tych linii nie dało się wprowadzić:\n- " + "\n- ".join(bledy) + "\nNapisz === i pod spodem TYLKO "
                             "poprawione linie op (pozostałe są już przyjęte). Bez tekstu.")
            _, ops2, inne2, zle2 = rozbierz(popr)
            dobre = [o for o in ops if not zmiany.policz(wiersze, [o])[1]]
            zm, bledy = zmiany.policz(wiersze, dobre + [o for o in ops2 if o not in dobre])
            bledy += ["nieczytelna zmiana" for _ in zle2]
            w = {**inne2, **w}
        udane = True
    finally:
        if not udane:
            r.zamknij()
    gotowy = config.ustawienia().get("start_gotowy")
    if not gotowy:                                # przed ankietą startową: rozmowa tak, planowanie nie
        zm, bledy = [], []
    w["odpowiedz"] = glowa or ("Gotowe, zmiany masz niżej." if zm else "Nie udało mi się odpowiedzieć, napisz jeszcze raz.")
    wykresy = _wykresy(db, w)
    akcje = []
    if w.get("ustawienia"):
        ust = {k: v for k, v in w["ustawienia"].items() if v not in (None, "") and k != "wymagania_zmiana"}
        ust = {k: v for k, v in ust.items() if k not in ("dni_jedna_sesja", "dni_tylko_nogi") or all(0 <= d <= 6 for d in v)}
        if w["ustawienia"].get("wymagania_zmiana"):   # nowsze ustalenie dopisane do stałych wymagań, z pierwszeństwem
            ust["wymagania"] = (config.ustawienia().get("wymagania") or "") + \
                f"\n\nZMIANA {datetime.now().date().isoformat()} (ma pierwszeństwo przed wcześniejszymi ustaleniami): {w['ustawienia']['wymagania_zmiana']}"
        if ust:
            config.zapisz_ustawienia(ust)
            akcje.append("ustawienia: " + ", ".join(ust))
    if w.get("zapamietaj"):
        p = baza.kv(db, "pamiec_trenera", [])
        baza.ustaw_kv(db, "pamiec_trenera", (p + [f"{baza.teraz()[:10]}: {x}" for x in w["zapamietaj"]])[-60:])
        akcje.append("zapamiętane: " + "; ".join(w["zapamietaj"]))
    if w.get("decyzja_propozycji") in ("zmien", "zostaw"):
        from .plan import zdecyduj
        zm = zdecyduj(db, w["decyzja_propozycji"] == "zmien", tresc[:120])
        akcje.append("propozycja: " + ("zmienione" if w["decyzja_propozycji"] == "zmien" else "plan bez zmian"))
        if zm:
            wiersze = zmiany.wczytaj(db)
    nowy_makro = gotowy and (w.get("przebuduj_makrocykl") or cel.potrzebny(db))
    if nowy_makro:
        akcje.append("nowa periodyzacja")
    propozycja = w.get("decyzja_propozycji") == "zmien"
    k = zmiany.karta(wiersze, zm, bledy)
    if zm:
        k["uwagi"] = zmiany.uwagi(db, wiersze, zm)
        zmiany.zapisz(db, wiersze, zm)
        k["wysylka"] = {"od": baza.teraz(), "intervals": "trwa",
                        **({"garmin": "trwa"} if any(t and t["sport"] == "silka" for z in zm for t in (z["przed"], z["po"])) else {})}
    nid = db.execute("INSERT INTO czat (kto, tresc, czas, analiza_id, akcje, wykresy, aktywnosc_id, zmiany) VALUES ('trener',?,?,?,?,?,?,?)",
               (w["odpowiedz"], baza.teraz(), analiza_id, json.dumps(akcje, ensure_ascii=False),
                json.dumps(wykresy, ensure_ascii=False) if wykresy else None, aid,
                json.dumps(k, ensure_ascii=False) if k else None)).lastrowid
    db.commit()
    zywo["gotowe"] = nid
    r.wie["czat"] = nid
    ai.odloz(r)
    if zm or propozycja:
        w_tle(zmiany.wyslij, nid)
    if nowy_makro:
        w_tle(_periodyzacja, tresc)
    return {"odpowiedz": w["odpowiedz"], "id": nid}


def _periodyzacja(tresc):
    """nowe cele → fazy i cały plan od zera: minuty, więc zawsze poza odpowiedzią; wynik jako kolejna wiadomość"""
    from .cykl import przeplanuj
    db = baza.polacz()
    m = cel.zbuduj(tresc, db)
    db.execute("INSERT INTO czat (kto, tresc, czas, akcje) VALUES ('trener',?,?,?)",
               (f"🗺️ Periodyzacja: {m['cel_glowny']}\n" + "\n".join(
                   f"• {f['nazwa']} {f['od'][5:]}–{f['do'][5:]}: {f['cel']} ({f['godziny_tyg_od']:g}–{f['godziny_tyg_do']:g} h/tydz.)"
                   for f in m["fazy"]) + f"\n\n{m['uzasadnienie']}", baza.teraz(), "[]"))
    db.commit()
    wyn = przeplanuj("prośba w czacie", tresc, powiadamiaj=False, szybko=True)
    if wyn:
        db.execute("INSERT INTO czat (kto, tresc, czas, akcje) VALUES ('trener',?,?,?)",
                   ("📅 Plan zmieniony. " + wyn["komentarz"] + "\n" + "\n".join(wyn["zmiany"]), baza.teraz(), "[]"))
        db.commit()
