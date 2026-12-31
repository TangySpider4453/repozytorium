"""Test rampowy DOKŁADNIE jak na badaniach wydolnościowych (protokół z PDF laboratorium: „80-30” = start 80 W,
+30 W co 2 min; czas stopni potwierdzony nagraniem zegarka). Wyniki badań (ostatni pełny stopień, Wmax, progi)
są tylko w ustawieniach na Pi (`badania`), nie w repo. Po jeździe z „RAMPA” czyta okrążenia z Garmina (każdy stopień treningu = okrążenie), liczy Wmax
(ostatni pełny stopień + ułamek niedokończonego), FTP ≈ 75% Wmax (krótkie stopnie) i tętno na stopniach (LT1/LT2).
Wynik: kv `rampa`, ustawienie `ftp_reczne` (nadpisuje FTP z Garmina w planie i strefach mocy)."""
import json
import logging
import re

from . import baza, config
from .garmin import api

log = logging.getLogger(__name__)

START, KROK, STOPIEN_S, WSP_FTP = 80, 30, 120, 0.75
MIN_WZGL = 0.85                                    # wynik niższy niż 85% obecnego FTP = test nieudany


def badania():
    """wyniki ostatnich badań z ustawień: dzien, ostatni_pelny, wmax, hr_max, vt1/vt2 {w, hr}"""
    return config.ustawienia().get("badania") or {}


def kroki_testu():
    """kroki do planu: rozgrzewka jak na badaniach, potem stopnie 80 → 440 W (kończy się odmową)"""
    b = badania()
    st = [{"rodzaj": "rozgrzewka", "czas_min": 5, "cel": "moc", "od": 65, "do": 75, "opis": "jak na badaniach: ~70 W"}]
    for w in range(START, 441, KROK):
        if w == b.get("ostatni_pelny"):
            o = f"RAMPA {w} W — tu na badaniach {b.get('dzien', '')} był OSTATNI pełny stopień"
        elif b.get("ostatni_pelny") and w == b["ostatni_pelny"] + KROK:
            o = f"RAMPA {w} W — tu na badaniach odpadłeś; dociągnij = rekord"
        else:
            o = f"RAMPA {w} W — kadencja jak na badaniach (~90–100)"
        st.append({"rodzaj": "praca", "czas_min": STOPIEN_S / 60, "cel": "moc", "od": w - 5, "do": w + 5,
                   "opis": o + "; gdy nie utrzymasz — LAP aż do „Luz po teście”"})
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
    stopnie = []                                   # okrążenia wyglądające na stopnie testu (~2 min, moc rośnie)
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
    cel_ost = START + round((ost["moc"] - START) / KROK) * KROK   # moc docelowa stopnia (ERG trzyma ją ±kilka W)
    wmax = round(cel_ost + ulamek * KROK)
    ftp = round(wmax * WSP_FTP)
    from . import cel
    stary = cel.ftp(db)
    if stary and ftp < MIN_WZGL * stary:          # szarpiący trenażer, przerwany test: FTP nie spada tak z dnia na dzień
        log.warning("rampa %s: FTP %d W wobec %d W — test NIE zaliczony", aid, ftp, stary)
        from . import powiadom
        powiadom.powiadom("📈 Test rampowy", f"Wyszło tylko {ftp} W przy obecnym FTP {stary} W, więc testu nie zaliczam. "
                          "FTP i plan zostają bez zmian.", "/#plan", db)
        return None
    w = {"aktywnosc": aid, "dzien": (a.get("startTimeLocal") or "")[:10], "wmax": wmax, "ftp": ftp,
         "stopnie": stopnie, "hr_max": max((s.get("hr_max") or 0) for s in stopnie) or None}
    baza.ustaw_kv(db, "rampa", w)
    p = config.DANE / "ustawienia.json"
    u = json.loads(p.read_text(encoding="utf-8"))
    u["ftp_reczne"] = {"w": ftp, "dzien": w["dzien"], "zrodlo": f"rampa 2 min/+30 W: Wmax {wmax} W × {WSP_FTP}"}
    p.write_text(json.dumps(u, ensure_ascii=False, indent=2), encoding="utf-8")
    log.info("rampa: Wmax %d W, FTP %d W", wmax, ftp)
    return w


def _skaluj(kroki, wsp):
    for k in kroki:
        if k.get("kroki"):
            _skaluj(k["kroki"], wsp)
        elif k.get("cel") == "moc":
            for p in ("od", "do"):
                if k.get(p):
                    k[p] = round(k[p] * wsp)
    return kroki


def przelicz_plan(db, stary, nowy, od):
    """nowe FTP z rampy → waty w ułożonych już jazdach po dniu `od` (kroki i liczby „… W” w opisie). Zmian Antka
    z intervals i kolejnych ramp nie rusza. -> ile jazd"""
    if not stary or not nowy or not 0.8 <= nowy / stary <= 1.3 or nowy == stary:
        return 0
    from . import budowa
    wsp, n = nowy / stary, 0
    waty = lambda t: re.sub(r"\b(\d{2,3})(?:–(\d{2,3}))?(?= W\b)", lambda m: "–".join(
        str(round(int(x) * wsp)) for x in m.groups() if x), t or "")
    for r in [dict(x) for x in db.execute("SELECT * FROM plan WHERE dzien>? AND sport='rower' AND stan NOT IN "
                                          "('usuniety','do_usuniecia','zdjety')", (od,))]:
        if "RAMPA" in r["tytul"].upper() or (r["zrodlo"] or "").startswith("intervals:"):
            continue
        t = {"dzien": r["dzien"], "sport": "rower", "tytul": r["tytul"], "opis": waty(r["opis"]),
             "kroki": _skaluj(json.loads(r["kroki"] or "[]"), wsp)}
        db.execute("UPDATE plan SET opis=?, kroki=?, hash=?, stan='nowy', zmieniono=? WHERE id=?",
                   (t["opis"], json.dumps(t["kroki"], ensure_ascii=False), budowa.hash_treningu(t), baza.teraz(), r["id"]))
        n += 1
    db.commit()
    log.info("rampa: waty w %d jazdach przeliczone %s → %s W", n, stary, nowy)
    return n


def tekst(db):
    w = baza.kv(db, "rampa")
    if not w:
        return ""
    st = "; ".join(f"{s['moc']} W/{s['s']} s/HR {s.get('hr')}" for s in w["stopnie"])
    b = badania()
    bt = (f"Badania {b.get('dzien')} (laboratorium, ten sam protokół): ostatni pełny {b.get('ostatni_pelny')} W, "
          f"Wmax {b.get('wmax')} W, HRmax {b.get('hr_max')}, VT1 {b.get('vt1')}, VT2 {b.get('vt2')} — porównaj. ") if b else ""
    return (f"TEST RAMPOWY {w['dzien']} (protokół z badań: 2 min, +30 W od 80 W): Wmax {w['wmax']} W, FTP ≈ {w['ftp']} W "
            f"({WSP_FTP:.0%} Wmax), HRmax {w.get('hr_max')}. " + bt +
            f"Stopnie (moc/czas/śr. tętno): {st}. Z tętna na stopniach wyznacz LT1 (koniec liniowego wzrostu, ~Z2/Z3) "
            "i LT2 (przegięcie, ~FTP) i podaj strefy tętna i mocy.")
