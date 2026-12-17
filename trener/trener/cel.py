"""Makrocykl: z celów Antka + danych + bazy wiedzy Claude układa fazy do celu (baza → budowanie → szczyt/taper …).
Tygodniowe plany trzymają się bieżącej fazy. Przebudowa: zmiana celów/dostępności, koniec makrocyklu, prośba w czacie."""
import hashlib
import json
import re
import logging
from datetime import date
from pathlib import Path

from . import ai, baza, config, kontekst

log = logging.getLogger(__name__)
WIEDZA = Path(__file__).resolve().parent / "wiedza"

SCHEMAT = {"type": "object", "properties": {
    "cel_glowny": {"type": "string"}, "data_docelowa": {"type": "string", "description": "RRRR-MM-DD albo pusty"},
    "ocena_wyjsciowa": {"type": "string", "description": "obecna forma i mocne/słabe strony na podstawie danych"},
    "fazy": {"type": "array", "items": {"type": "object", "properties": {
        "nazwa": {"type": "string"}, "od": {"type": "string"}, "do": {"type": "string"}, "cel": {"type": "string"},
        "godziny_tyg_od": {"type": "number"}, "godziny_tyg_do": {"type": "number"},
        "intensywnosc": {"type": "string", "description": "rozkład intensywności i liczba akcentów w tygodniu"},
        "sesje_kluczowe": {"type": "array", "items": {"type": "string"}},
        "silka_tyg": {"type": "number"}, "bieg_tyg": {"type": "number"},
        "rytm": {"type": "string", "description": "np. 3+1 z tygodniem lżejszym"},
        "testy": {"type": "array", "items": {"type": "string"}}},
        "required": ["nazwa", "od", "do", "cel", "godziny_tyg_od", "godziny_tyg_do", "intensywnosc", "sesje_kluczowe"]}},
    "zasady_indywidualne": {"type": "array", "items": {"type": "string"}},
    "uzasadnienie": {"type": "string", "description": "dlaczego tak — odwołania do zasad z bazy wiedzy"}},
    "required": ["cel_glowny", "ocena_wyjsciowa", "fazy", "zasady_indywidualne", "uzasadnienie"]}


def wiedza(sporty=None):
    """baza wiedzy (pliki .md); bez sportów spoza planu"""
    pomin = set()
    if sporty is not None:
        if "bieg" not in sporty:
            pomin.add("04_bieg.md")
        if "silka" not in sporty:
            pomin.add("03_silka.md")
    ogolna = "\n\n".join(p.read_text(encoding="utf-8") for p in sorted(WIEDZA.glob("*.md")) if p.name not in pomin)
    from .badania import wiedza_celu
    cel = wiedza_celu()
    return ogolna + ("\n\n=== WIEDZA POD CEL ANTKA (wyszukana w źródłach dla jego celu — ma pierwszeństwo przy "
                     "specyfice dyscypliny) ===\n\n" + cel if cel else "")


def progi(db):
    """FTP, tętno progowe, strefy tętna — czytelnie dla Claude"""
    s = baza.kv(db, "strefy", {}) or {}
    w = []
    ftp_g = (s.get("ftp") or {}).get("functionalThresholdPower")
    r = config.ustawienia().get("ftp_reczne") or {}
    if ftp(db) and ftp(db) == r.get("w"):
        w.append(f"FTP rower: {r['w']} W (test {r.get('dzien')}: {r.get('zrodlo')}) — tego używaj"
                 + (f"; Garmin podaje {ftp_g} W" if ftp_g else ""))
    elif ftp_g:
        w.append(f"FTP rower: {ftp_g} W (z Garmina, {str((s.get('ftp') or {}).get('calendarDate', ''))[:10]})")
    from . import rampa
    if rampa.tekst(db):
        w.append(rampa.tekst(db))
    lt = (s.get("prog_mleczanowy") or {}).get("speed_and_heart_rate") or {}
    if lt.get("heartRateCycling") or lt.get("heartRate"):
        w.append(f"Tętno progowe: rower {lt.get('heartRateCycling')}, bieg {lt.get('heartRate')}"
                 + (f", tempo progowe bieg {kontekst.dane.tempo(lt['speed'] * 10)}" if lt.get("speed") else ""))
    for z in s.get("tetno") or []:
        if z.get("zone1Floor"):
            w.append(f"Strefy tętna ({z.get('sport')}): Z1 {z['zone1Floor']}+, Z2 {z['zone2Floor']}+, Z3 {z['zone3Floor']}+, "
                     f"Z4 {z['zone4Floor']}+, Z5 {z['zone5Floor']}+ (max {z.get('maxHeartRateUsed')})")
    return "\n".join(w) or "(brak progów — prowadź po strefach tętna, zaplanuj test FTP)"


def ftp(db):
    """FTP do planu: z testu rampowego (`ftp_reczne`), gdy nowszy niż FTP z Garmina; inaczej Garmin"""
    g = (baza.kv(db, "strefy", {}) or {}).get("ftp") or {}
    r = config.ustawienia().get("ftp_reczne") or {}
    if r.get("w") and (not g.get("functionalThresholdPower") or r.get("dzien", "") >= str(g.get("calendarDate", ""))[:10]):
        return r["w"]
    return g.get("functionalThresholdPower")


def odcisk_celow():
    u = config.ustawienia()
    return hashlib.sha1(json.dumps([u["cele"], u["dostepnosc"], u["sprzet"], u["sporty"], u.get("ankieta")],
                                   ensure_ascii=False, sort_keys=True).encode()).hexdigest()[:12]


def odcisk_makro():
    """odcisk celów + stałych wymagań: zmiana wymagań przebudowuje makrocykl (bez nowych badań źródeł)"""
    u = config.ustawienia()
    return odcisk_celow() + hashlib.sha1(json.dumps([u.get("gora_tyg"), u.get("wymagania")], ensure_ascii=False)
                                         .encode()).hexdigest()[:6]


def makrocykl(db=None):
    db = db or baza.polacz()
    return baza.kv(db, "makrocykl")


def faza_teraz(m, d=None):
    d = d or date.today().isoformat()
    for f in (m or {}).get("fazy", []):
        if f["od"] <= d <= f["do"]:
            return f
    return None


def potrzebny(db):
    """makrocykl do (prze)budowy: brak, inne cele, skończył się"""
    u = config.ustawienia()
    if not u["cele"] or not u.get("start_gotowy"):
        return False
    m = makrocykl(db)
    if not m or m.get("_odcisk") != odcisk_makro():
        return True
    return not m.get("fazy") or m["fazy"][-1]["do"] < date.today().isoformat()


def zbuduj(prosba="", db=None):
    db = db or baza.polacz()
    from . import badania
    if badania.potrzebne(db):                 # nowy cel → najpierw ocena bazy i wyszukanie źródeł
        badania.zbadaj(db, prosba)
    badania.postep(db, "Układam periodyzację do celu")
    u = config.ustawienia()
    ob = u.get("objetosc_tyg") or []
    b = baza.kv(db, "badania") or {}
    oc = b.get("ocena") or {}
    prompt = "\n\n".join([
        "BAZA WIEDZY (zasady treningu ze źródeł — trzymaj się ich, odstępstwa uzasadnij):\n" + wiedza(u["sporty"]),
        "PROGI:\n" + progi(db),
        "OCENA BAZY WIEDZY POD CEL: " + oc.get("dopasowanie", "") + "\nBraki: " + "; ".join(oc.get("braki", []))
        + "\nWątpliwości: " + "; ".join(oc.get("watpliwosci", [])),
        kontekst.pelny(db, tygodnie=26),
        "ZADANIE: Ułóż makrocykl (periodyzację) do celu Antka: fazy z datami od dziś do celu (albo na ~12–16 tygodni, "
        "gdy brak daty), w każdej: cel fazy, widełki godzin tygodniowo (realne względem jego obecnej objętości "
        "z ostatnich tygodni i dostępności — bez skoków), rozkład intensywności, sesje kluczowe (konkretne, z biblioteki),"
        " ile siłowni i biegu tygodniowo (siłka góra = STAŁE WYMAGANIA ANTKA, w każdej fazie), rytm tygodni lżejszych, testy (np. FTP). Zasady indywidualne = wnioski z jego "
        "danych (np. słabszy sen w tygodniu szkolnym, reakcja HRV na ciężkie bloki)."
        + (f"\nOBJĘTOŚĆ (decyzja Antka, wiążąca): w fazach budowy {ob[0]}–{ob[1]} h/tydz. razem z siłką; "
           "niżej tylko tydzień lżejszy, taper, wyjazd/przerwa i regeneracja po starcie." if len(ob) == 2 else "")
        + (f"\nDODATKOWO: {prosba}" if prosba else "")])
    w = ai.zapytaj(prompt, SCHEMAT, effort="high", limit_s=600, ciezki=True)
    if len(ob) == 2:                          # pilnuj widełek Antka (model lubi ciąć objętość „na wszelki wypadek”)
        for f in w.get("fazy", []):
            if not re.search(r"luz|taper|narty|narciar|regener|po wyścigu|przerw|start", f.get("nazwa") or "", re.I):
                f["godziny_tyg_od"] = max(f.get("godziny_tyg_od") or 0, ob[0])
                f["godziny_tyg_do"] = max(f.get("godziny_tyg_do") or 0, ob[1])
    w["_odcisk"] = odcisk_makro()
    w["_utworzono"] = baza.teraz()
    baza.ustaw_kv(db, "makrocykl", w)
    badania.postep(db, "Układam plan tygodnia i sprawdzam go z zasadami")
    log.info("makrocykl: %s, %d faz", w.get("cel_glowny"), len(w.get("fazy", [])))
    return w


def tekst(m):
    """makrocykl skrótowo do promptów planu/analiz/czatu"""
    if not m:
        return "(brak makrocyklu — Antek nie podał jeszcze celów)"
    f = faza_teraz(m)
    linie = [f"CEL: {m.get('cel_glowny')} (do {m.get('data_docelowa') or 'bez daty'})"]
    for x in m.get("fazy", []):
        znak = "▶ " if x is f else "  "
        linie.append(f"{znak}{x['nazwa']} {x['od']}..{x['do']}: {x['cel']} | {x['godziny_tyg_od']}-{x['godziny_tyg_do']} h/tydz | "
                     f"{x['intensywnosc']} | kluczowe: {'; '.join(x.get('sesje_kluczowe', []))} | siłka {x.get('silka_tyg', '-')}/tydz, "
                     f"bieg {x.get('bieg_tyg', '-')}/tydz | {x.get('rytm', '')} | testy: {', '.join(x.get('testy', []) or ['-'])}")
    if m.get("zasady_indywidualne"):
        linie.append("ZASADY INDYWIDUALNE: " + " | ".join(m["zasady_indywidualne"]))
    return "\n".join(linie)
