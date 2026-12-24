"""Zmiany planu z czatu: model podaje tylko różnice (dodaj / zmień / usuń), kod sprawdza je i wpisuje w ułamku sekundy.
`karta` = stan każdego ruszonego dnia po zmianie (co doszło, co zniknęło, co zostało) — rysuje ją czat."""
import fcntl
import json
import logging
import time
from datetime import date, timedelta

from . import baza, budowa, config, kontekst, plan, skrot

log = logging.getLogger(__name__)

OPIS = """ZMIANY PLANU — każda w osobnej linii JSON, bez zawijania; podajesz TYLKO to, co się zmienia:
{"op":"zmien","id":12,"dzien":"RRRR-MM-DD"}  ← przeniesienie; możesz podać dowolne z pól: dzien, tytul, opis, kroki
{"op":"usun","id":12}
{"op":"dodaj","dzien":"RRRR-MM-DD","sport":"rower|bieg|silka","tytul":"…","opis":"…","kroki":"…","opcjonalny":false}
- id bierz z sekcji PLAN. Treningów, o których nie piszesz, nikt nie rusza: NIE wypisuj ich i nie przepisuj.
- Zamiana treningu na inny tego samego sportu w tym dniu = "zmien" (nie usun + dodaj). Przeniesienie = "zmien" z samym "dzien".
- Dnia wolnego nie dodawaj: robi się sam, gdy w dniu nic nie zostaje.
- tytul ≤ 40 znaków. opis ≤ 200 znaków: cel i jedna najważniejsza wskazówka. Zmieniasz kroki → popraw też tytul i opis.
- Minione dni są nietykalne. Zmień tylko to, o co Antek prosi, plus to, co MUSI się przez to przesunąć.
""" + skrot.OPIS


def _lekki(r):
    return (r.get("tytul") or "").lower().startswith("opcjonal")


def wczytaj(db, od=None, do=None):
    dzis = date.today()
    w = [dict(r) for r in db.execute(
        "SELECT * FROM plan WHERE dzien BETWEEN ? AND ? AND stan NOT IN ('usuniety','do_usuniecia') ORDER BY dzien, id",
        (od or dzis.isoformat(), do or (dzis + timedelta(days=60)).isoformat()))]
    for r in w:
        r["kroki"] = json.loads(r["kroki"] or "[]")
    return w


def plan_dla_ai(db, dni=21):
    """plan z id i krokami w skrócie; dalsze niż 12 dni bez kroków"""
    dzis = date.today()
    w = ["PLAN (JEDYNE źródło tego, co jest zaplanowane; wzór tygodnia i fazy to szablony). Ostatni tydzień:"]
    w += [f"{kontekst.z_dniem(r['dzien'])} {r['sport']} {r['tytul']}" for r in db.execute(
        "SELECT * FROM plan WHERE dzien BETWEEN ? AND ? AND stan NOT IN ('usuniety','do_usuniecia') ORDER BY dzien, id",
        ((dzis - timedelta(days=7)).isoformat(), (dzis - timedelta(days=1)).isoformat()))]
    w.append("Od dziś (id | dzień | sport | tytuł | minuty | kroki | opis):")
    for r in wczytaj(db, do=(dzis + timedelta(days=dni)).isoformat()):
        blisko = r["dzien"] <= (dzis + timedelta(days=12)).isoformat()
        w.append(f"id {r['id']} | {kontekst.z_dniem(r['dzien'])} | {r['sport']} | {r['tytul']} | {budowa.czas_min(r)} min"
                 + (f" | {skrot.koduj(r['kroki'], uwagi=r['sport'] == 'silka')} | {(r['opis'] or '')[:160]}" if blisko else "")
                 + (" | (ustawił to sam Antek)" if (r["zrodlo"] or "").startswith("intervals:") else ""))
    return "\n".join(w).replace("\n\n", "\n")


def policz(rows, ops):
    """czysta funkcja: plan + operacje -> (zmiany, błędy). zmiana: {"typ", "przed": wiersz|None, "po": trening|None}"""
    dzis = date.today().isoformat()
    po_id, zm, bl = {r["id"]: r for r in rows}, {}, []
    for n, o in enumerate(ops):
        try:
            if o["op"] == "dodaj":
                t = {"dzien": o["dzien"], "sport": o["sport"], "tytul": str(o["tytul"])[:60], "opis": o.get("opis") or "",
                     "kroki": skrot.dekoduj(o["kroki"]), "opcjonalny": bool(o.get("opcjonalny"))}
                if t["opcjonalny"] and not _lekki(t):
                    t["tytul"] = ("Opcjonalny: " + t["tytul"])[:60]
                przed, klucz = None, f"n{n}"
            else:
                przed, klucz = po_id.get(int(o["id"])), int(o["id"])
                if not przed:
                    raise ValueError(f"nie ma w planie treningu o id {o['id']}")
                t = None
                if o["op"] == "zmien":
                    t = {k: przed[k] for k in ("dzien", "sport", "tytul", "opis", "kroki")}
                    if (zm.get(klucz) or {}).get("po"):          # druga zmiana tego samego treningu
                        t = dict(zm[klucz]["po"])
                    t.update({k: o[k] for k in ("dzien", "tytul", "opis") if o.get(k)})
                    t["tytul"] = str(t["tytul"])[:60]
                    if o.get("kroki"):
                        t["kroki"] = skrot.dekoduj(o["kroki"])
            if t:
                date.fromisoformat(t["dzien"])
                if t["dzien"] < dzis:
                    raise ValueError("ten dzień już minął")
                budowa.buduj(t)
                if przed and all(t[k] == przed[k] for k in ("dzien", "tytul", "opis", "kroki")):
                    continue
            zm[klucz] = {"typ": o["op"], "przed": przed, "po": t}
        except Exception as ex:
            tyt = o.get("tytul") or (po_id.get(o.get("id")) or {}).get("tytul") or ""
            bl.append(f"{tyt or 'zmiana'}: {ex}")
    return list(zm.values()), bl


def _poz(t, typ, **dod):
    return {"typ": typ, "sport": t["sport"], "tytul": t["tytul"], "min": budowa.czas_min(t), **dod}


def _godz(ts):
    return round(sum(budowa.czas_min(t) for t in ts if t["sport"] != "odpoczynek" and not _lekki(t)) / 60, 1)


def karta(rows, zm, bledy=()):
    """-> {"dni": [{"dzien", "poz": [...]}], "tyg": [{"od", "przed", "po"}], "bledy": [...]}"""
    if not zm and not bledy:
        return None
    ruszone = {z["przed"]["id"] for z in zm if z["przed"]}
    dni = {}
    for z in zm:
        a, b = z["przed"], z["po"]
        if a and b and a["dzien"] != b["dzien"]:
            dni.setdefault(a["dzien"], []).append(_poz(a, "wyszlo", dokad=b["dzien"]))
            dni.setdefault(b["dzien"], []).append(_poz(b, "weszlo", skad=a["dzien"], bylo=_poz(a, "")))
        elif a and b:
            dni.setdefault(b["dzien"], []).append(_poz(b, "zmienione", bylo=_poz(a, "")))
        elif b:
            dni.setdefault(b["dzien"], []).append(_poz(b, "dodane"))
        elif a["sport"] != "odpoczynek":
            dni.setdefault(a["dzien"], []).append(_poz(a, "usuniete"))
    for d, poz in dni.items():
        poz += [_poz(r, "bez") for r in rows if r["dzien"] == d and r["id"] not in ruszone and r["sport"] != "odpoczynek"]
        if not any(p["typ"] in ("dodane", "zmienione", "weszlo", "bez") for p in poz):
            poz.append({"typ": "wolne"})
    pon = lambda d: (date.fromisoformat(d) - timedelta(days=date.fromisoformat(d).weekday())).isoformat()
    po = [r for r in rows if r["id"] not in ruszone] + [z["po"] for z in zm if z["po"]]
    dzis = pon(date.today().isoformat())
    tyg = [{"od": t, "przed": _godz([r for r in rows if pon(r["dzien"]) == t]), "po": _godz([r for r in po if pon(r["dzien"]) == t]),
            "reszta": t == dzis} for t in sorted({pon(d) for d in dni})]
    return {"dni": [{"dzien": d, "poz": dni[d]} for d in sorted(dni)], "tyg": tyg, "bledy": list(bledy)}


def tekst(k):
    """karta słowami (historia rozmowy dla modelu)"""
    zn = {"dodane": "+", "usuniete": "−", "zmienione": "zmienione na", "weszlo": "przeniesione na ten dzień:"}
    return "; ".join(f"{kontekst.slownie(d['dzien'])}: {zn[p['typ']]} {p['tytul']}" for d in k.get("dni") or []
                     for p in d["poz"] if p["typ"] in zn)


def uwagi(db, rows, zm):
    """nowe zastrzeżenia reguł treningowych, których przed zmianą nie było (do karty; decyzja Antka jest ważniejsza)"""
    from . import cel
    try:
        ruszone = {z["przed"]["id"] for z in zm if z["przed"]}
        po = [r for r in rows if r["id"] not in ruszone] + [z["po"] for z in zm if z["po"]]
        tyg = {date.fromisoformat(t["dzien"]).isocalendar()[:2] for z in zm for t in (z["przed"], z["po"]) if t}
        filtr = lambda ts: [t for t in ts if date.fromisoformat(t["dzien"]).isocalendar()[:2] in tyg]
        m, ftp = cel.makrocykl(db), cel.ftp(db)
        stare, nowe = (plan.kontrola(db, filtr(x), [], m, ftp) for x in (rows, po))
        return [x for x in nowe if "dzień po dniu" in x and x not in stare or "WYKLUCZONE" in x and x not in stare]
    except Exception:
        log.exception("uwagi do zmian")
        return []


def zapisz(db, rows, zm, zrodlo="prośba w czacie"):
    """wpisuje zmiany do planu (jedna transakcja). Dzień nigdy nie zostaje pusty: automat dopisałby tam trening."""
    blok = open(config.DANE / "plan.lock", "w")
    for _ in range(40):                          # układa się akurat plan nocny → chwila cierpliwości
        try:
            fcntl.flock(blok, fcntl.LOCK_EX | fcntl.LOCK_NB)
            break
        except BlockingIOError:
            time.sleep(.5)
    try:
        for z in zm:
            a, b = z["przed"], z["po"]
            if not a:
                plan._dodaj(db, dict(b), zrodlo)
            elif not b:
                plan._usun(db, a)
            else:
                db.execute("UPDATE plan SET dzien=?, tytul=?, opis=?, kroki=?, hash=?, stan='nowy', zmieniono=?, zrodlo=? WHERE id=?",
                           (b["dzien"], b["tytul"], b["opis"], json.dumps(b["kroki"], ensure_ascii=False),
                            budowa.hash_treningu(b), baza.teraz(), zrodlo, a["id"]))
        for d in sorted({t["dzien"] for z in zm for t in (z["przed"], z["po"]) if t}):
            jest = db.execute("SELECT id, sport, workout_id, dzien, tytul FROM plan WHERE dzien=? AND stan NOT IN "
                              "('usuniety','do_usuniecia')", (d,)).fetchall()
            if not jest:
                plan._dodaj(db, {"dzien": d, "sport": "odpoczynek", "tytul": "Wolne", "opis": ""}, zrodlo)
            elif any(r["sport"] != "odpoczynek" and not _lekki(dict(r)) for r in jest):
                for r in jest:
                    if r["sport"] == "odpoczynek":
                        plan._usun(db, dict(r))
        db.commit()
    finally:
        blok.close()


def wyslij(czat_id):
    """w tle po odpowiedzi: plan → intervals.icu, siłka → Garmin, cel kalorii; stan widać na karcie w czacie"""
    from . import dieta, kalendarz
    from .sync import _zablokuj
    db = baza.polacz()

    def stan(**x):
        r = db.execute("SELECT zmiany FROM czat WHERE id=?", (czat_id,)).fetchone()
        if r and r[0]:
            k = json.loads(r[0])
            k["wysylka"] = {**(k.get("wysylka") or {}), **x}
            db.execute("UPDATE czat SET zmiany=? WHERE id=?", (json.dumps(k, ensure_ascii=False), czat_id))
            db.commit()
    blok = None
    for _ in range(30):                          # nie równolegle z cyklem: dwie wysyłki naraz = podwójna siłka w Garminie
        blok = _zablokuj("cykl")
        if blok:
            break
        time.sleep(1)
    try:
        w = kalendarz.po_zmianie(db, po_intervals=lambda ok: stan(intervals="ok" if ok else "blad"))
        zle = db.execute("SELECT count(*) FROM plan WHERE stan IN ('nowy','blad') AND sport='silka' AND dzien>=?",
                         (date.today().isoformat(),)).fetchone()[0]
        stan(garmin="blad" if zle or any(x.startswith("siłka → Garmin: błąd") for x in w) else "ok")
    except Exception:
        log.exception("wysyłka po czacie")
        stan(garmin="blad")
    finally:
        if blok:
            blok.close()
    try:
        dieta.po_zmianie_planu()
    except Exception:
        log.exception("cel kalorii po zmianie planu")
