"""Rekordy siłowe: liczone z całej historii serii z Garmina (exerciseSets aktywności „trening siłowy”) i z logów
apki siłowej na zegarku, plus oficjalne rekordy Garmina („maks. ciężar” dla 5 bojów, z get_personal_record).

Rekord ćwiczenia = seria z najwyższym szacowanym 1RM (wzór Epleya: kg × (1 + powt./30), powt. do 15), z datą
i treningiem, w którym padła; osobno najcięższa seria (maks. kg). Klucz ćwiczenia = (kategoria, nazwa) Garmina,
nazwa po polsku z listy Antka (`zasoby/cwiczenia_antka.json`), inaczej nazwa Garmina czytelnie.
"""
import json
import logging
from datetime import date, datetime

from . import baza, budowa

log = logging.getLogger(__name__)

# typy rekordów Garmina (personalrecord-service/personalrecordtype): pr.label.max.rep.weight.*
GARMIN_TYPY = {28: ("BENCH_PRESS", "Wyciskanie leżąc"), 29: ("SHOULDER_PRESS", "Wyciskanie nad głowę"),
               30: ("SQUAT", "Przysiad"), 31: ("DEADLIFT", "Martwy ciąg"), 32: ("ROW", "Wiosłowanie")}
KLUCZ_GARMIN = "garmin_rekordy_silowe"


def e1rm(kg, r):
    r = min(max(int(r), 1), 15)
    return kg * (1 + r / 30)


def _polskie():
    m = {}
    for e in json.loads((budowa.ZASOBY / "cwiczenia_antka.json").read_text(encoding="utf-8")):
        if e.get("category"):
            m.setdefault((e["category"], e.get("exerciseName") or ""), e["nazwa"])
    return m


def _czytelna(kat, cw):
    t = (cw or kat or "?").replace("_", " ").lower()
    return t[:1].upper() + t[1:]


def _dodaj(wyn, klucz, kg, r, dzien, aid, trening):
    e = e1rm(kg, r)
    w = wyn.setdefault(klucz, {"naj": None, "max": None, "ile": 0})
    w["ile"] += 1
    s = {"kg": round(kg, 2), "r": int(r), "e": round(e, 1), "dzien": dzien, "aid": aid, "trening": trening}
    if not w["naj"] or e > w["naj"]["e"] + 0.05:
        w["naj"] = s
    if not w["max"] or kg > w["max"]["kg"] + 0.01 or (abs(kg - w["max"]["kg"]) <= 0.01 and r > w["max"]["r"]):
        w["max"] = s


def licz(db):
    """lista rekordów ćwiczeń, od najwyższego 1RM"""
    from . import silka_zegarek
    wyn = {}
    for aid, dzien, nazwa, sz in db.execute(
            "SELECT id, dzien, nazwa, szczegoly FROM aktywnosci WHERE typ='strength_training' AND szczegoly IS NOT NULL "
            "ORDER BY start"):
        for x in (baza.rozpakuj(sz) or {}).get("exerciseSets") or []:
            if x.get("setType") != "ACTIVE":
                continue
            kg, r = (x.get("weight") or 0) / 1000, x.get("repetitionCount") or 0
            e = (x.get("exercises") or [{}])[0] or {}
            kat = e.get("category")
            if kg <= 0 or r < 1 or not kat or kat == "UNKNOWN":
                continue
            _dodaj(wyn, (kat, e.get("name") or ""), kg, r, dzien, aid, nazwa)
    # logi z zegarka (zanim serie trafią do Garmina); bez planu = test / demo, pomijane
    for pid, dane in db.execute("SELECT plan_id, dane FROM zegarek_wyniki WHERE plan_id > 0"):
        d = json.loads(dane)
        dzien = (d.get("start") or "")[:10]
        for x in d.get("serie") or []:
            if not x.get("kg") or not x.get("r"):
                continue
            kat, cw = silka_zegarek._cwiczenie_garmin(db, pid, x)
            if kat == "UNKNOWN":
                continue
            _dodaj(wyn, (kat, cw or ""), float(x["kg"]), int(x["r"]), dzien, None, d.get("t") or "Siłka (zegarek)")
    pl = _polskie()
    lista = [{"kat": k[0], "cw": k[1], "nazwa": pl.get(k) or pl.get((k[0], "")) or _czytelna(*k), **w}
             for k, w in wyn.items() if w["naj"]]
    return sorted(lista, key=lambda x: -x["naj"]["e"])


# ---------------------------------------------------------------- oficjalne rekordy Garmina
def odswiez_garmin(g, db):
    """raz dziennie (albo po nowej siłce): rekordy siłowe z Garmin Connect → kv"""
    from . import garmin
    stare = baza.kv(db, KLUCZ_GARMIN) or {}
    nowa_silka = db.execute("SELECT max(pobrano) FROM aktywnosci WHERE typ='strength_training'").fetchone()[0] or ""
    if stare.get("dzien") == date.today().isoformat() and stare.get("silka") == nowa_silka:
        return stare
    pr = garmin.wywolaj(g.get_personal_record) or []
    lista = []
    for p in pr:
        t = GARMIN_TYPY.get(p.get("typeId"))
        if not t or not p.get("value"):
            continue
        lista.append({"typ": p["typeId"], "kat": t[0], "nazwa": t[1], "kg": round(p["value"] / 1000, 2),
                      "dzien": (p.get("activityStartDateTimeLocalFormatted") or "")[:10], "aid": p.get("activityId"),
                      "trening": p.get("activityName")})
    w = {"dzien": date.today().isoformat(), "silka": nowa_silka, "lista": sorted(lista, key=lambda x: x["typ"])}
    baza.ustaw_kv(db, KLUCZ_GARMIN, w)
    return w


def wszystkie(db):
    """dla webapki: {"garmin": [...], "cwiczenia": [...]}"""
    return {"garmin": (baza.kv(db, KLUCZ_GARMIN) or {}).get("lista") or [], "cwiczenia": licz(db)}


# ---------------------------------------------------------------- dla zegarka
def dla_zegarka(db):
    """{"r": {nazwa z planu: [e1RM, kg, powt., "dd.mm.rrrr", trening]}} dla ćwiczeń z planów (−90…+21 dni)
    i z listy Antka; zegarek bierze lepszy z własnym"""
    from datetime import timedelta
    rek = {(x["kat"], x["cw"]): x["naj"] for x in licz(db)}
    nazwy = set(e["nazwa"] for e in json.loads((budowa.ZASOBY / "cwiczenia_antka.json").read_text(encoding="utf-8")))
    od = (date.today() - timedelta(days=90)).isoformat()
    do = (date.today() + timedelta(days=21)).isoformat()
    garmin_nazwy = {}
    for (kroki,) in db.execute("SELECT kroki FROM plan WHERE sport='silka' AND dzien BETWEEN ? AND ?", (od, do)):
        for k in json.loads(kroki or "[]"):
            for x in [k] + (k.get("kroki") or []):
                if x.get("rodzaj") == "cwiczenie" and x.get("nazwa"):
                    nazwy.add(x["nazwa"])
                    garmin_nazwy[x["nazwa"]] = x.get("garmin", "")
    wyn = {}
    for n in nazwy:
        kat, cw = budowa.dopasuj(n, garmin_nazwy.get(n, ""))
        s = rek.get((kat, cw or "")) if kat else None
        if s:
            d = s["dzien"]
            wyn[n[:40]] = [s["e"], s["kg"], s["r"], f"{d[8:10]}.{d[5:7]}.{d[:4]}" if len(d) >= 10 else "",
                           (s["trening"] or "")[:30]]
    return {"r": wyn}
