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


# ---------------------------------------------------------------- historia ćwiczeń (dla planu na zegarek)
def historia(db, do_dnia=None):
    """(kategoria, nazwa) → lista sesji od najstarszej: {"dzien", "aid", "s": [(kg, powt.), ...]}; sesja = jedna
    aktywność (Garmin) albo jeden log z zegarka, który jeszcze nie trafił do Garmina. Tylko dni przed `do_dnia`."""
    from . import silka_zegarek
    do_dnia = do_dnia or date.today().isoformat()
    h = {}
    for aid, dzien, sz in db.execute(
            "SELECT id, dzien, szczegoly FROM aktywnosci WHERE typ='strength_training' AND szczegoly IS NOT NULL "
            "AND dzien < ? ORDER BY start", (do_dnia,)):
        sesje = {}
        for x in (baza.rozpakuj(sz) or {}).get("exerciseSets") or []:
            if x.get("setType") != "ACTIVE":
                continue
            kg, r = (x.get("weight") or 0) / 1000, x.get("repetitionCount") or 0
            e = (x.get("exercises") or [{}])[0] or {}
            if r < 1 or not e.get("category") or e["category"] == "UNKNOWN":
                continue
            sesje.setdefault((e["category"], e.get("name") or ""), []).append((round(kg, 2), int(r)))
        for k, s in sesje.items():
            h.setdefault(k, []).append({"dzien": dzien, "aid": aid, "s": s})
    for pid, dane, stan in db.execute("SELECT plan_id, dane, garmin_stan FROM zegarek_wyniki WHERE plan_id > 0"):
        if stan and stan.startswith("ok"):
            continue                                  # już są w Garminie (wyżej)
        d = json.loads(dane)
        dzien = (d.get("start") or "")[:10]
        if dzien >= do_dnia:
            continue
        sesje = {}
        for x in d.get("serie") or []:
            if not x.get("r"):
                continue
            kat, cw = silka_zegarek._cwiczenie_garmin(db, pid, x)
            if kat != "UNKNOWN":
                sesje.setdefault((kat, cw or ""), []).append((float(x.get("kg") or 0), int(x["r"])))
        for k, s in sesje.items():
            h.setdefault(k, []).append({"dzien": dzien, "aid": None, "s": s})
    for v in h.values():
        v.sort(key=lambda x: x["dzien"])
    return h


def _dm(d):
    return f"{d[8:10]}.{d[5:7]}" if d and len(d) >= 10 else ""


def dla_planu(db, plan, kroki, dzien):
    """dopisuje do planu dla zegarka: c[]["o"] = ostatnio [[kg, powt.], ...] + c[]["od"] = "dd.mm",
    c[]["h"] = progres [["dd.mm", 1RM], ...] (do 8 sesji), plan["pt"] = poprzedni podobny trening"""
    h = historia(db, dzien)
    garmin = {}
    for k in kroki:
        for x in [k] + (k.get("kroki") or []):
            if x.get("rodzaj") == "cwiczenie" and x.get("nazwa"):
                garmin[(x["nazwa"] or "")[:40]] = x.get("garmin", "")
    klucze = set()
    for c in plan.get("c") or []:
        if c.get("min") is not None:
            continue
        kat, cw = budowa.dopasuj(c["n"], garmin.get(c["n"], ""))
        sesje = h.get((kat, cw or "")) if kat else None
        if not sesje:
            continue
        klucze.add((kat, cw or ""))
        ost = sesje[-1]
        c["o"] = [[_liczba(kg), r] for kg, r in ost["s"][:6]]
        c["od"] = _dm(ost["dzien"])
        z_kg = [s for s in sesje if any(kg > 0 for kg, _ in s["s"])]
        if z_kg:
            c["h"] = [[_dm(s["dzien"]), round(max(e1rm(kg, r) for kg, r in s["s"] if kg > 0), 1)] for s in z_kg[-8:]]
    # poprzedni podobny trening: ostatnia siłka, w której było >= połowa ćwiczeń z tego planu
    if klucze:
        akt = {}
        for k in klucze:
            for s in h.get(k, []):
                if s["aid"]:
                    akt.setdefault(s["aid"], {"dzien": s["dzien"], "k": 0, "ton": 0.0, "s": 0})
                    a = akt[s["aid"]]
                    a["k"] += 1
        for aid in sorted(akt, key=lambda a: akt[a]["dzien"], reverse=True):
            a = akt[aid]
            if a["k"] * 2 < len(klucze):
                continue
            r = db.execute("SELECT dane, szczegoly, nazwa FROM aktywnosci WHERE id=?", (aid,)).fetchone()
            ton, ile = 0.0, 0
            for x in (baza.rozpakuj(r["szczegoly"]) or {}).get("exerciseSets") or []:
                if x.get("setType") == "ACTIVE" and (x.get("repetitionCount") or 0) > 0:
                    ton += (x.get("weight") or 0) / 1000 * x["repetitionCount"]
                    ile += 1
            j = baza.rozpakuj(r["dane"]) or {}
            plan["pt"] = {"d": _dm(a["dzien"]), "t": (r["nazwa"] or "")[:30], "ton": round(ton), "s": ile,
                          "min": round((j.get("duration") or 0) / 60)}
            break
    return plan


def _liczba(x):
    x = float(x)
    return int(x) if x.is_integer() else round(x, 2)


def tekst_dla_trenera(db, ile=3):
    """kontekst planowania: ostatnie siłki z apki na zegarku (progresja, rozgrzewka, tętno regeneracji, RIR)
    + najlepsze rekordy"""
    w = []
    for (dane,) in db.execute("SELECT dane FROM zegarek_wyniki WHERE plan_id > 0 ORDER BY id DESC LIMIT ?", (ile,)):
        d = json.loads(dane)
        serie = [x for x in d.get("serie") or [] if x.get("r")]
        hrr = [x["hrr"] for x in serie if x.get("hrr")]
        rir = [x["rir"] for x in serie if x.get("rir") is not None]
        t = f"- {(d.get('start') or '')[:10]} {d.get('t') or ''}: {len(serie)} serii"
        if d.get("rozg"):
            t += f" + {len(d['rozg'])} rozgrzewkowych"
        if hrr:
            t += f", tętno regeneracji śr. −{round(sum(hrr) / len(hrr))} bpm/60 s"
        if rir:
            t += f", RIR śr. {sum(rir) / len(rir):.1f}"
        if d.get("pp"):
            t += "; zegarek proponuje progresję: " + ", ".join(
                f"{p.get('n')} {p.get('kg')} kg × {p.get('r')}" for p in d["pp"])
        w.append(t)
    rek = licz(db)[:12]
    if rek:
        w.append("Rekordy (najlepsza seria, szac. 1RM): " + "; ".join(
            f"{x['nazwa']} {x['naj']['kg']:g}×{x['naj']['r']} (~{x['naj']['e']:g}, {x['naj']['dzien']})" for x in rek))
    return "\n".join(w)
