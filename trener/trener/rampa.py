"""Test rampowy jak na badaniach wydolnościowych: stopnie 3 min, +25 W, do odmowy (Antek 17.12).
Po jeździe z „RAMPA” w nazwie czyta okrążenia z Garmina (każdy stopień treningu = okrążenie), liczy Wmax
(ostatni pełny stopień + ułamek niedokończonego), FTP ≈ 80% Wmax i tętno na każdym stopniu (do progów LT1/LT2).
Wynik: kv `rampa`, ustawienie `ftp_reczne` (nadpisuje FTP z Garmina w planie i strefach mocy)."""
import json
import logging

from . import baza, config
from .garmin import api

log = logging.getLogger(__name__)

START, KROK, STOPIEN_S, WSP_FTP = 100, 25, 180, 0.80


def kroki_testu():
    """kroki do planu: stopnie 100 → 400 W (dłużej nikt nie pojedzie; kończy się odmową)"""
    st = [{"rodzaj": "praca", "czas_min": 3, "cel": "moc", "od": w - 5, "do": w + 5,
           "opis": f"RAMPA {w} W — kadencja 85–95; gdy nie utrzymasz, wciśnij LAP (koniec testu)"}
          for w in range(START, 401, KROK)]
    return st


def jest_rampa(a, db=None):
    """jazda z testem: „rampa” w nazwie aktywności albo w planie tego dnia jest rampa (Edge nazywa jazdę po swojemu)"""
    typ = ((a.get("activityType") or {}).get("typeKey") or "").lower()
    if not any(x in typ for x in ("cycl", "ride", "bik")) or (a.get("duration") or 0) < 1200:
        return False
    if "rampa" in (a.get("activityName") or "").lower():
        return True
    dzien = (a.get("startTimeLocal") or "")[:10]
    return bool(db and dzien and db.execute(
        "SELECT 1 FROM plan WHERE dzien=? AND sport='rower' AND upper(tytul) LIKE '%RAMPA%' "
        "AND stan NOT IN ('usuniety','do_usuniecia')", (dzien,)).fetchone())


def ocen(g, db, a):
    """a: aktywność z Garmina (słownik). -> wynik albo None"""
    aid = a["activityId"]
    try:
        okr = (api(g, "GET", f"/activity-service/activity/{aid}/splits") or {}).get("lapDTOs") or []
    except Exception:
        log.exception("rampa: okrążenia %s", aid)
        return None
    stopnie = []                                   # okrążenia wyglądające na stopnie testu (~3 min, moc rośnie)
    for o in okr:
        p, d = o.get("averagePower") or 0, o.get("duration") or 0
        if p >= START - 20 and 20 <= d <= STOPIEN_S + 15:
            stopnie.append({"moc": round(p), "s": round(d), "hr": o.get("averageHR"), "hr_max": o.get("maxHR")})
    pelne = []                                     # pełne stopnie, dopóki moc rośnie (nieudany stopień ma niższą)
    for s in stopnie:
        if s["s"] >= STOPIEN_S - 10:
            if pelne and s["moc"] < pelne[-1]["moc"] + KROK / 2:
                break
            pelne.append(s)
        elif pelne:
            break
    if len(pelne) < 4:
        log.warning("rampa %s: za mało stopni (%d)", aid, len(pelne))
        return None
    ost = pelne[-1]
    po = stopnie[stopnie.index(ost) + 1:] if ost in stopnie else []
    ulamek = (po[0]["s"] / STOPIEN_S) if po and po[0]["s"] < STOPIEN_S - 10 else 0   # LAP przy odmowie
    cel_ost = round(ost["moc"] / KROK) * KROK       # moc docelowa stopnia (trenażer w ERG trzyma ją ±kilka W)
    wmax = round(cel_ost + ulamek * KROK)
    ftp = round(wmax * WSP_FTP)
    w = {"aktywnosc": aid, "dzien": (a.get("startTimeLocal") or "")[:10], "wmax": wmax, "ftp": ftp,
         "stopnie": stopnie, "hr_max": max((s.get("hr_max") or 0) for s in stopnie) or None}
    baza.ustaw_kv(db, "rampa", w)
    p = config.DANE / "ustawienia.json"
    u = json.loads(p.read_text(encoding="utf-8"))
    u["ftp_reczne"] = {"w": ftp, "dzien": w["dzien"], "zrodlo": f"rampa 3 min: Wmax {wmax} W × {WSP_FTP}"}
    p.write_text(json.dumps(u, ensure_ascii=False, indent=2), encoding="utf-8")
    log.info("rampa: Wmax %d W, FTP %d W", wmax, ftp)
    return w


def tekst(db):
    w = baza.kv(db, "rampa")
    if not w:
        return ""
    st = "; ".join(f"{s['moc']} W/{s['s']} s/HR {s.get('hr')}" for s in w["stopnie"])
    return (f"TEST RAMPOWY {w['dzien']}: Wmax {w['wmax']} W, FTP ≈ {w['ftp']} W (80% Wmax), HRmax {w.get('hr_max')}. "
            f"Stopnie (moc/czas/śr. tętno): {st}. Z tętna na stopniach wyznacz LT1 (koniec liniowego wzrostu, ~Z2/Z3) "
            "i LT2 (przegięcie, ~FTP) i podaj strefy tętna i mocy.")
