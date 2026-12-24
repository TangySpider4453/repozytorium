"""intervals.icu = GŁÓWNY kalendarz planu (decyzja Antka 17.12).

Dwie strony:
  intervals → Trener (`pobierz_zmiany`): Antek przeciąga kafelek na inny dzień, zmienia nazwę, opis albo kroki,
      usuwa trening albo dodaje własny → to samo dzieje się w planie Trenera (zrodlo „intervals: …”, planowanie
      takie treningi zostawia). Wykrywanie: porównanie z tym, jak intervals miał zdarzenie po naszym ostatnim
      wysłaniu (kv `mywhoosh_plan`, pola d/n/o/w).
  Trener → intervals (`mywhoosh.wyslij_plan`) i siłka → Garmin (`zegarek.synchronizuj_plan`, jedyna rzecz, którą
      Trener wysyła do Garmina: intervals nie umie ćwiczeń). Rower i bieg wysyła na Garmina samo intervals.
`synchronizuj()` robi oba kierunki; woła go cykl (co 15 min) i `szybki` (co 5 min)."""
import json
import logging
import re
from datetime import date, timedelta

from . import baza, budowa, cel, config, plan
from .mywhoosh import _h, _zapytanie, skonfigurowany, stan_planu, wyslij_plan, wzorzec, zdarzenie

log = logging.getLogger(__name__)

SPORT = {"Ride": "rower", "VirtualRide": "rower", "MountainBikeRide": "rower", "GravelRide": "rower",
         "Run": "bieg", "TrailRun": "bieg", "VirtualRun": "bieg", "WeightTraining": "silka"}
CW = re.compile(r"^(?P<n>.+?): (?P<s>\d+)× ?(?:(?P<p>\d+) powt\.|(?P<c>\d+) s)?(?: @ (?P<kg>[\d.,]+) kg)?"
                r"(?:, przerwa (?P<pm>\d+):(?P<ps>\d\d))?(?: \((?P<o>.*)\))?$")
CZAS = re.compile(r"^(?P<r>rozgrzewka|praca|odpoczynek|schlodzenie|przerwa) (?P<m>[\d.,]+) min(?P<reszta>.*)$")
OBWOD = re.compile(r"^(?P<r>\d+)× \[(?P<w>.*)\]$")


# ---------------------------------------------------------------- intervals → kroki Trenera
def z_workout_doc(steps, ftp, max_hr=None):
    """kroki z edytora treningów intervals.icu → kroki planu (rower, bieg)"""
    out = []
    for s in steps or []:
        if s.get("reps"):
            out.append({"rodzaj": "powtorz", "razy": int(s["reps"]), "kroki": z_workout_doc(s.get("steps"), ftp, max_hr)})
            continue
        k = {"rodzaj": "rozgrzewka" if s.get("warmup") else "schlodzenie" if s.get("cooldown") else "praca", "cel": "brak"}
        if s.get("duration"):
            k["czas_min"] = round(s["duration"] / 60, 2)
        elif s.get("distance"):
            k["dystans_km"] = round(s["distance"] / 1000, 2)
        else:
            k["czas_min"] = 1
        p, hr = s.get("power") or {}, s.get("hr") or {}
        a, b = p.get("start", p.get("value")), p.get("end", p.get("value"))
        if p.get("units") in ("%ftp", "w") and a is not None and (ftp or p["units"] == "w"):
            m = (ftp / 100) if p["units"] == "%ftp" else 1
            lo, hi = sorted((a * m, (b if b is not None else a) * m))
            if hi - lo < 10:
                lo, hi = (lo + hi) / 2 - 5, (lo + hi) / 2 + 5
            k.update(cel="moc", od=round(lo), do=round(hi))
        elif p.get("units") == "power_zone" and a:
            k.update(cel="strefa_mocy", strefa=int(a))
        elif hr.get("units") == "hr_zone" and hr.get("value", hr.get("start")):
            k.update(cel="strefa_tetna", strefa=int(hr.get("value", hr.get("start"))))
        elif hr.get("units") == "%hr" and max_hr and hr.get("start", hr.get("value")):
            lo, hi = hr.get("start", hr.get("value")), hr.get("end", hr.get("value"))
            k.update(cel="tetno", od=round(lo * max_hr / 100), do=round(hi * max_hr / 100))
        if s.get("text"):
            k["opis"] = s["text"][:120]
        out.append(k)
    return out


def _cwiczenie(linia, stare):
    m = CW.match(linia.strip())
    if not m:
        return None
    k = dict(stare.get(m["n"].strip().lower()) or {})
    k.update(rodzaj="cwiczenie", nazwa=m["n"].strip(), serie=int(m["s"]))
    for x in ("powt", "czas_s", "kg", "przerwa_s", "opis"):
        k.pop(x, None)
    if m["p"]:
        k["powt"] = int(m["p"])
    if m["c"]:
        k["czas_s"] = int(m["c"])
    if m["kg"]:
        k["kg"] = float(m["kg"].replace(",", "."))
    if m["pm"]:
        k["przerwa_s"] = int(m["pm"]) * 60 + int(m["ps"])
    if m["o"]:
        k["opis"] = m["o"]
    return k


def z_opisu_silki(opis, stare_kroki):
    """linie „• …” z opisu siłki (format `mywhoosh._krok_txt`) → kroki; None, gdy któraś linia się nie czyta.
    Ćwiczenie o tej samej nazwie zachowuje swoje pola (kod ćwiczenia Garmina)."""
    stare = {}
    for k in stare_kroki or []:
        for x in ([k] + list(k.get("kroki") or [])):
            if x.get("rodzaj") == "cwiczenie" and x.get("nazwa"):
                stare[x["nazwa"].strip().lower()] = x
    out = []
    for linia in (opis or "").split("\n"):
        if not linia.strip().startswith("•"):
            continue
        linia = linia.strip()[1:].strip()
        o = OBWOD.match(linia)
        if o:
            w = [_cwiczenie(x, stare) or _czas(x) for x in o["w"].split(" | ")]
            if not all(w):
                return None
            out.append({"rodzaj": "powtorz", "razy": int(o["r"]), "kroki": w})
            continue
        k = _cwiczenie(linia, stare) or _czas(linia)
        if not k:
            log.info("intervals: nie czytam linii siłki %r", linia[:80])
            return None
        out.append(k)
    return out or None


def _czas(linia):
    m = CZAS.match(linia.strip())
    if not m:
        return None
    k = {"rodzaj": m["r"], "czas_min": float(m["m"].replace(",", ".")), "cel": "brak"}
    o = re.search(r"\((.*)\)\s*$", m["reszta"])
    if o:
        k["opis"] = o[1]
    return k


def _tekst(opis):
    """sam tekst opisu, bez linii kroków (• …, - …, 3x)"""
    return "\n".join(x for x in (opis or "").split("\n")
                     if not re.match(r"^\s*(•|- |\d+x\s*$)", x)).strip()


# ---------------------------------------------------------------- pobieranie zmian
def _zmien(db, r, e, base, ftp, max_hr):
    """zdarzenie intervals różni się od tego, co wysłaliśmy → zmiana wiersza planu. -> opis zmiany albo None"""
    zm, co = {}, []
    d = (e.get("start_date_local") or "")[:10]
    if d and d != base.get("d"):
        zm["dzien"] = d
        co.append(f"przeniesione {r['dzien']} → {d}")
    nazwa = (e.get("name") or "").strip()
    if r["sport"] == "odpoczynek":
        nazwa = nazwa.removeprefix("😴").strip()
    if (e.get("name") or "") != base.get("n") and nazwa:
        zm["tytul"] = nazwa[:60]
        co.append(f"nazwa „{nazwa[:40]}”")
    opis, kroki = e.get("description") or "", json.loads(r["kroki"] or "[]")
    nowe_kroki = None
    if _h(((e.get("workout_doc") or {}).get("steps")) or []) != base.get("w") and r["sport"] in ("rower", "bieg"):
        nowe_kroki = z_workout_doc((e.get("workout_doc") or {}).get("steps"), ftp, max_hr) or None
    if _h(opis) != base.get("o"):
        if r["sport"] == "silka":
            nowe_kroki = z_opisu_silki(opis, kroki)
        tekst = _tekst(opis)
        if tekst != _tekst(r["opis"] or ""):
            zm["opis"] = tekst
            co.append("opis")
    if nowe_kroki and nowe_kroki != kroki:
        zm["kroki"] = json.dumps(nowe_kroki, ensure_ascii=False)
        co.append("kroki")
    if not zm:
        return None
    t = dict(r)
    t.update(zm)
    t["kroki"] = json.loads(t["kroki"] or "[]")
    zm["hash"] = budowa.hash_treningu(t)
    zm["zrodlo"] = f"intervals: Antek — {', '.join(co)}"[:200]
    zm["zmieniono"] = baza.teraz()
    if r["sport"] == "silka":                        # siłka idzie na Garmina od nowa (stara definicja schodzi)
        zm["stan"] = "nowy"
    db.execute(f"UPDATE plan SET {', '.join(k + '=?' for k in zm)} WHERE id=?", (*zm.values(), r["id"]))
    return f"{r['tytul']}: {', '.join(co)}"


def pobierz_zmiany(db=None):
    """intervals.icu → plan Trenera. -> lista opisów zmian"""
    if not skonfigurowany():
        return []
    db = db or baza.polacz()
    dzis = date.today()
    od, do = dzis - timedelta(days=1), dzis + timedelta(days=42)
    evs = _zapytanie("GET", f"/athlete/0/events?oldest={od}&newest={do}")
    if not isinstance(evs, list):
        return []
    stan = stan_planu(db)
    po_ext = {e.get("external_id"): e for e in evs if e.get("external_id")}
    ftp = cel.ftp(db)
    from .mywhoosh import _lthr_maxhr
    max_hr = _lthr_maxhr()[1]
    wyn, znikniete = [], []
    for ext, base in list(stan.items()):
        if not re.fullmatch(r"trener-\d+", ext):
            continue
        r = db.execute("SELECT * FROM plan WHERE id=?", (int(ext[7:]),)).fetchone()
        if not r or r["stan"] in ("usuniety", "do_usuniecia", "zdjety") or r["dzien"] < od.isoformat():
            continue
        e = po_ext.get(ext)
        if e is None:
            if base.get("d") and base["d"] >= dzis.isoformat():
                znikniete.append((ext, r))
            continue
        if not base.get("d"):                         # stary stan bez wzorca: zapamiętaj, nic nie zmieniaj
            stan[ext] = wzorzec(e, base.get("h"))
            continue
        try:
            z = _zmien(db, r, e, base, ftp, max_hr)
        except Exception:
            log.exception("intervals: zmiana %s", ext)
            continue
        if z:
            wyn.append(z)
            t = dict(db.execute("SELECT * FROM plan WHERE id=?", (r["id"],)).fetchone())
            t["kroki"] = json.loads(t["kroki"] or "[]")
            stan[ext] = wzorzec(e, _h(zdarzenie(t, ftp)))  # wersja Antka zostaje w intervals (bez ponownego wysyłania)
    # usunięte w intervals (bezpiecznik: odpowiedź bez żadnego naszego treningu = raczej błąd intervals)
    if znikniete and not any(re.fullmatch(r"trener-\d+", k or "") for k in po_ext) and len(znikniete) > 2:
        log.warning("intervals: zniknęło %d treningów naraz i brak jakichkolwiek naszych — pomijam", len(znikniete))
    else:
        for ext, r in znikniete:
            plan._usun(db, r)
            db.execute("UPDATE plan SET zrodlo=? WHERE id=?", ("intervals: Antek usunął", r["id"]))
            stan.pop(ext, None)
            wyn.append(f"usunięte: {r['dzien']} {r['tytul']}")
    # dodane w intervals przez Antka → plan Trenera (zdarzenie Antka zastępuje nasze `trener-<id>`)
    for e in evs:
        d = (e.get("start_date_local") or "")[:10]
        if e.get("category") != "WORKOUT" or (e.get("external_id") or "").startswith("trener-") \
                or d < dzis.isoformat() or e.get("type") not in SPORT or e.get("paired_activity_id"):
            continue
        sport = SPORT[e["type"]]
        kroki = (z_opisu_silki(e.get("description"), []) if sport == "silka" else
                 z_workout_doc((e.get("workout_doc") or {}).get("steps"), ftp, max_hr)) or \
            [{"rodzaj": "praca", "czas_min": round((e.get("moving_time") or 3600) / 60), "cel": "brak"}]
        t = {"dzien": d, "sport": sport, "tytul": (e.get("name") or "Trening")[:60], "opis": _tekst(e.get("description")),
             "kroki": kroki}
        txt = plan._dodaj(db, t, "intervals: Antek dodał")
        if txt.startswith("⚠️"):
            log.warning("intervals: nie dodano %s: %s", e.get("name"), txt)
            continue
        try:
            _zapytanie("DELETE", f"/athlete/0/events/{e['id']}")
        except Exception:
            log.exception("intervals: usunięcie oryginału %s", e.get("id"))
        wyn.append(f"dodane: {d} {t['tytul']}")
    db.commit()
    baza.ustaw_kv(db, "mywhoosh_plan", stan)
    if wyn:
        log.info("intervals → plan: %s", wyn)
    return wyn


# ---------------------------------------------------------------- oba kierunki
def po_zmianie(db=None, g=None, po_intervals=None):
    """plan Trenera się zmienił → intervals.icu + siłka na Garmina. -> lista opisów"""
    db = db or baza.polacz()
    wyn = []
    try:
        wyn += wyslij_plan()
        if po_intervals:
            from .mywhoosh import skonfigurowany
            po_intervals(skonfigurowany())
    except Exception as ex:
        log.exception("intervals: wysyłanie planu")
        wyn.append(f"intervals: błąd {ex}")
        if po_intervals:
            po_intervals(False)
    if config.ustawienia()["auto_zegarek"]:
        try:
            from . import zegarek
            if g is None:
                from .garmin import polacz
                g = polacz()
            wyn += zegarek.synchronizuj_plan(g, db)
            wyn += [f"pusta siłka z intervals usunięta: {x}" for x in zegarek.usun_kopie_intervals(g, db)]
        except Exception as ex:
            log.exception("siłka → Garmin")
            wyn.append(f"siłka → Garmin: błąd {ex}")
    return wyn


def synchronizuj(db=None, g=None):
    """intervals → Trener, potem Trener → intervals i siłka → Garmin (gdy coś się zmieniło)"""
    db = db or baza.polacz()
    zm = pobierz_zmiany(db)
    if zm or db.execute("SELECT 1 FROM plan WHERE stan IN ('nowy','do_usuniecia')").fetchone():
        zm += po_zmianie(db, g)
        try:
            from . import dieta
            dieta.po_zmianie_planu()
        except Exception:
            log.exception("cel kalorii po zmianie planu")
    return zm
