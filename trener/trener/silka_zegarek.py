"""Apka siłowa na zegarku (Connect IQ, `zegarek-silka/`): plan siłki na dziś w zwartym JSON i log treningu.

Zegarek pyta przez telefon (Communications.makeWebRequest) przez Funnel, bez ciasteczek, więc dostęp jest na token
w nagłówku `Authorization: Bearer <token>`. Token generuje `python -m trener token-zegarka` (pokazuje go raz),
w bazie jest tylko jego sha256 (kv `zegarek_token`). Antek wpisuje token w ustawieniach apki w Garmin Connect.

Plan dla zegarka (mały, bo makeWebRequest ma mało pamięci):
  {"id": 157, "d": "2026-12-08", "t": "Siłka Dół A", "c": [ćwiczenie...], "inne": [id innych siłek tego dnia]}
  ćwiczenie: {"i": nr kroku w planie, "n": nazwa, "s": serie (rundy), "r": powt. | "cs": czas serii [s],
              "kg": ciężar, "p": przerwa po serii [s], "g": nr superserii/obwodu (gdy jest), "j": nr ćwiczenia w niej}
  krok na czas (rozgrzewka, schłodzenie): {"i", "n", "min"}
  W superserii przerwa liczy się po całej rundzie: zegarek bierze `p` ostatniego ćwiczenia grupy.
"""
import hashlib
import json
import logging
import secrets
from datetime import date

from . import baza

log = logging.getLogger(__name__)

KLUCZ_TOKENU = "zegarek_token"
MAX_WYNIK = 256 * 1024                                # bajty logu z zegarka
NAZWY_KROKOW = {"rozgrzewka": "Rozgrzewka", "schlodzenie": "Schłodzenie", "praca": "Praca", "odpoczynek": "Odpoczynek"}


def _h(t):
    return hashlib.sha256(t.encode()).hexdigest()


# ---------------------------------------------------------------- token
def nowy_token(db):
    """nowy token (stary przestaje działać); zwraca go jawnie tylko tu"""
    t = secrets.token_urlsafe(24)
    baza.ustaw_kv(db, KLUCZ_TOKENU, {"hash": _h(t), "utworzono": baza.teraz()})
    return t


def token_ok(db, naglowek):
    zapis = baza.kv(db, KLUCZ_TOKENU)
    if not zapis or not naglowek:
        return False
    t = naglowek.strip()
    if t.lower().startswith("bearer "):
        t = t[7:].strip()
    if not 10 <= len(t) <= 100:
        return False
    return secrets.compare_digest(_h(t), zapis["hash"])


# ---------------------------------------------------------------- plan
def _liczba(x):
    """70.0 -> 70, 37.5 -> 37.5 (mniej bajtów w JSON)"""
    if x is None:
        return None
    x = float(x)
    return int(x) if x.is_integer() else round(x, 2)


def _cwiczenie(k, i, serie=None, grupa=None, nr=None):
    c = {"i": i, "n": (k.get("nazwa") or "?")[:40], "s": int(serie or k.get("serie") or 1)}
    if k.get("czas_s"):
        c["cs"] = int(k["czas_s"])
    else:
        c["r"] = int(k.get("powt") or 10)
    for klucz, pole in (("kg", "kg"), ("przerwa_s", "p")):
        if k.get(klucz):
            c[pole] = _liczba(k[klucz])
    if k.get("przerwa_tetno"):
        c["ph"] = int(k["przerwa_tetno"])            # przerwa do spadku tętna (bpm); "p" = maks.
    kat = (k.get("garmin") or "").split("/")[0].strip().lower()
    if kat:
        c["k"] = kat[:24]                             # kategoria Garmina: rysunek ruchu i mięśni na zegarku
    if grupa is not None:
        c["g"], c["j"] = grupa, nr
    return c


def _krok_na_czas(k, i):
    n = (k.get("opis") or "").split(".")[0] if k.get("rodzaj") == "praca" else ""
    return {"i": i, "n": (n or NAZWY_KROKOW.get(k.get("rodzaj"), "Krok"))[:40], "min": _liczba(k.get("czas_min") or 0)}


def zwarty(kroki):
    """kroki planu (format budowa.py) -> lista dla zegarka"""
    wyn, grupa = [], 0
    for i, k in enumerate(kroki or []):
        r = k.get("rodzaj")
        if r == "cwiczenie":
            wyn.append(_cwiczenie(k, i))
        elif r == "powtorz":
            cw = [x for x in (k.get("kroki") or []) if x.get("rodzaj") == "cwiczenie"]
            if len(cw) == 1:                          # „obwód” z jednego ćwiczenia = zwykłe serie
                wyn.append(_cwiczenie(cw[0], i, serie=k.get("razy")))
            elif cw:
                grupa += 1
                wyn += [_cwiczenie(x, i, serie=k.get("razy"), grupa=grupa, nr=j) for j, x in enumerate(cw)]
        elif k.get("czas_min"):
            wyn.append(_krok_na_czas(k, i))
    return wyn


def plan(db, dzien=None, pid=None):
    """dzisiejsza (albo wskazana) siłka; None gdy nie ma"""
    dzien = dzien or date.today().isoformat()
    wiersze = db.execute("SELECT id, dzien, tytul, kroki FROM plan WHERE sport='silka' AND dzien=? "
                         "AND stan NOT IN ('usuniety','do_usuniecia') ORDER BY id", (dzien,)).fetchall()
    if pid is not None:
        wiersze = [w for w in wiersze if w["id"] == pid] or db.execute(
            "SELECT id, dzien, tytul, kroki FROM plan WHERE id=? AND sport='silka' "
            "AND stan NOT IN ('usuniety','do_usuniecia')", (pid,)).fetchall()
    if not wiersze:
        return None
    w = wiersze[0]
    kroki = json.loads(w["kroki"] or "[]")
    p = {"id": w["id"], "d": w["dzien"], "t": (w["tytul"] or "Siłka")[:40], "c": zwarty(kroki),
         "inne": [x["id"] for x in wiersze[1:]]}
    try:                                              # ostatnio / progres / poprzedni trening (zegarek pokazuje)
        from . import rekordy
        rekordy.dla_planu(db, p, kroki, w["dzien"])
    except Exception:
        log.exception("historia do planu zegarka")
    return p


DNI = ("pn", "wt", "śr", "cz", "pt", "sb", "nd")


def _zrobione(db, dzien, plany):
    """id planów z listy (jednego dnia, po kolei), które są już zrobione: log z zegarka z plan_id albo aktywność
    w Garminie tej kategorii (kolejne aktywności zaliczają kolejne plany danego sportu)"""
    from . import kontekst
    zrob = {r[0] for r in db.execute("SELECT plan_id FROM zegarek_wyniki WHERE plan_id IS NOT NULL")
            if r[0] in {p["id"] for p in plany}}
    akt = {}
    for (typ,) in db.execute("SELECT typ FROM aktywnosci WHERE dzien=?", (dzien,)):
        k = kontekst.kategoria(typ)
        akt[k] = akt.get(k, 0) + 1
    for sport in {p["sport"] for p in plany}:
        juz = sum(1 for p in plany if p["sport"] == sport and p["id"] in zrob)
        wolne = akt.get(sport, 0) - juz                # aktywności bez logu z zegarka
        for p in plany:
            if wolne <= 0:
                break
            if p["sport"] == sport and p["id"] not in zrob:
                zrob.add(p["id"])
                wolne -= 1
    return zrob


def _plany_dnia(db, dzien):
    return [dict(r) for r in db.execute(
        "SELECT id, dzien, sport, tytul FROM plan WHERE dzien=? AND stan NOT IN ('usuniety','do_usuniecia') ORDER BY id",
        (dzien,))]


def stan_dnia(db, dzien=None):
    """plan siłki na dziś (pierwsza niezrobiona) albo {"brak": 1, "pow": "zrobiony"|"inny"|"wolne", "t", "nast"}"""
    dzien = dzien or date.today().isoformat()
    plany = _plany_dnia(db, dzien)
    zrob = _zrobione(db, dzien, plany)
    silki = [p for p in plany if p["sport"] == "silka"]
    for p in silki:
        if p["id"] not in zrob:
            return plan(db, dzien, p["id"])
    nast = nastepna(db, dzien)
    if silki:
        return {"brak": 1, "pow": "zrobiony", "t": (silki[-1]["tytul"] or "Siłka")[:40], "nast": nast}
    inne = [p for p in plany if p["sport"] not in ("silka", "odpoczynek")]
    if inne:
        return {"brak": 1, "pow": "inny", "t": (inne[0]["tytul"] or inne[0]["sport"])[:40],
                "z": 1 if inne[0]["id"] in zrob else 0, "nast": nast}
    return {"brak": 1, "pow": "wolne", "nast": nast}


def kalendarz(db, dni=7):
    """najbliższe treningi dla zegarka: {"k": [{"d": "09.12", "w": "wt", "s": sport, "t": tytuł, "z": 0|1}]}"""
    from datetime import timedelta
    dzis = date.today()
    wyn = []
    for i in range(dni):
        dz = dzis + timedelta(days=i)
        plany = _plany_dnia(db, dz.isoformat())
        zrob = _zrobione(db, dz.isoformat(), plany)      # też przyszłe: siłka zrobiona wcześniej z kalendarza
        for p in plany:
            wyn.append({"id": p["id"], "d": dz.strftime("%d.%m"), "w": "dziś" if i == 0 else DNI[dz.weekday()], "s": p["sport"],
                        "t": (p["tytul"] or p["sport"])[:30], "z": 1 if p["id"] in zrob else 0})
    return {"k": wyn[:14]}


def _min_s(x):
    x = int(x or 0)
    return f"{x // 60}:{x % 60:02d}"


def _krok_linia(k):
    """jeden krok treningu (rower/bieg) jako krótki tekst na zegarek"""
    if k.get("rodzaj") == "powtorz":
        sub = [_krok_linia(x) for x in k.get("kroki") or []]
        return f"{k.get('razy') or 1}× (" + " / ".join(sub) + ")"
    t = NAZWY_KROKOW.get(k.get("rodzaj"), (k.get("nazwa") or "Krok"))
    if k.get("czas_min"):
        t += f" {_liczba(k['czas_min'])} min"
    elif k.get("dystans_km"):
        t += f" {_liczba(k['dystans_km'])} km"
    cel, od, do = k.get("cel"), k.get("od"), k.get("do")
    if cel == "strefa_tetna" and k.get("strefa"):
        t += f" Z{k['strefa']} tętno"
    elif cel == "strefa_mocy" and k.get("strefa"):
        t += f" Z{k['strefa']} moc"
    elif cel == "tetno" and od:
        t += f" {_liczba(od)}-{_liczba(do)} bpm"
    elif cel == "moc" and od:
        t += f" {_liczba(od)}-{_liczba(do)} W"
    elif cel == "tempo" and od:
        t += f" {_min_s(od)}-{_min_s(do)}/km"
    elif cel == "kadencja" and od:
        t += f" kad. {_liczba(od)}-{_liczba(do)}"
    return t


def trening(db, pid):
    """szczegóły jednego treningu z kalendarza: siłka = plan jak dla zegarka (+ "s", "z"), inne = linie kroków + opis"""
    r = db.execute("SELECT id, dzien, sport, tytul, opis, kroki FROM plan WHERE id=? "
                   "AND stan NOT IN ('usuniety','do_usuniecia')", (pid,)).fetchone()
    if not r:
        return None
    z = 1 if r["id"] in _zrobione(db, r["dzien"], _plany_dnia(db, r["dzien"])) else 0
    if r["sport"] == "silka":
        p = plan(db, pid=pid) or {}
        return dict(p, s="silka", z=z)
    kroki = json.loads(r["kroki"] or "[]")
    return {"id": r["id"], "d": r["dzien"], "s": r["sport"], "t": (r["tytul"] or r["sport"])[:40], "z": z,
            "o": (r["opis"] or "")[:300], "l": [_krok_linia(k)[:80] for k in kroki][:20]}


def nastepna(db, dzien=None):
    r = db.execute("SELECT dzien FROM plan WHERE sport='silka' AND dzien>? AND stan NOT IN ('usuniety','do_usuniecia') "
                   "ORDER BY dzien LIMIT 1", (dzien or date.today().isoformat(),)).fetchone()
    return r[0] if r else None


# ---------------------------------------------------------------- wynik
def zapisz_wynik(db, surowe):
    """log treningu z zegarka -> tabela zegarek_wyniki. Powtórka tego samego `u` (ponowna wysyłka) nic nie dubluje.
    Wymagane: "u" (unikalny id treningu z zegarka, np. czas startu), "serie" (lista). Reszta zapisana jak przyszła."""
    if len(surowe) > MAX_WYNIK:
        raise ValueError("za duży log")
    dane = json.loads(surowe)
    if not isinstance(dane, dict) or not isinstance(dane.get("serie"), list):
        raise ValueError("brak listy 'serie'")
    u = str(dane.get("u") or "")[:64]
    if not u:
        raise ValueError("brak 'u'")
    pid = dane.get("id") if isinstance(dane.get("id"), int) else None
    stary = db.execute("SELECT id FROM zegarek_wyniki WHERE u=?", (u,)).fetchone()
    if stary:
        return stary[0], False
    nid = db.execute("INSERT INTO zegarek_wyniki (u, plan_id, start, odebrano, dane) VALUES (?,?,?,?,?)",
                     (u, pid, str(dane.get("start") or "")[:32], baza.teraz(),
                      json.dumps(dane, ensure_ascii=False, separators=(",", ":")))).lastrowid
    db.commit()
    return nid, True


# ---------------------------------------------------------------- surowe dane akcelerometru (tryb debug)
MAX_SUROWE = 512 * 1024


def zapisz_surowe(surowe):
    """jedna seria z zegarka -> dane/zegarek_surowe/<u>-<x>.json (do strojenia: zegarek-silka/narzedzia/strojenie.py)"""
    import re
    from . import config
    if len(surowe) > MAX_SUROWE:
        raise ValueError("za duże")
    d = json.loads(surowe)
    if not isinstance(d, dict) or not isinstance(d.get("ay"), list):
        raise ValueError("brak danych")
    u, x = str(d.get("u") or ""), str(d.get("x") if d.get("x") is not None else "")
    if not re.fullmatch(r"\d{1,12}", u) or not re.fullmatch(r"\d{1,3}", x):
        raise ValueError("złe u/x")
    kat = config.DANE / "zegarek_surowe"
    kat.mkdir(exist_ok=True)
    plik = kat / f"{u}-{int(x):03d}.json"
    plik.write_text(json.dumps(d, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")
    return plik.name


# ---------------------------------------------------------------- serie do Garmin Connect (etap 6)
# Log z zegarka -> PUT /activity-service/activity/<id>/exerciseSets aktywności nagranej przez apkę (dopasowanej po
# czasie startu). Ruszamy TYLKO aktywności, do których jest log z apki; oryginał przed pierwszym zapisem w
# dane/kopie_serii/<id>.json. PUT podmienia całą tablicę; waga w GRAMACH; ćwiczenie z enumu FIT (budowa.dopasuj).
CZAS_GC = "%Y-%m-%dT%H:%M:%S.0"


def _gc(t):
    """czas dla Garmin Connect z dziesiątą częścią sekundy (zegarek mierzy serie z dokładnością do ms)"""
    return t.strftime("%Y-%m-%dT%H:%M:%S.") + str(t.microsecond // 100000)
TOLERANCJA_S = 300
PROB = 5


def _utc(s):
    from datetime import datetime, timezone
    if not s:
        return None
    try:
        return datetime.strptime(s.rstrip("Z")[:19], "%Y-%m-%dT%H:%M:%S").replace(tzinfo=timezone.utc)
    except ValueError:
        return None


def znajdz_aktywnosc(db, start):
    """siłka z Garmina, której start (GMT) jest najbliżej startu z zegarka (max 5 min)"""
    from datetime import datetime, timedelta, timezone
    naj, roznica = None, TOLERANCJA_S + 1
    od, do = (start - timedelta(days=1)).date().isoformat(), (start + timedelta(days=1)).date().isoformat()
    for r in db.execute("SELECT id, dane FROM aktywnosci WHERE dzien BETWEEN ? AND ? AND typ LIKE '%strength%'",
                        (od, do)):
        gmt = (baza.rozpakuj(r["dane"]) or {}).get("startTimeGMT")
        if not gmt:
            continue
        t = datetime.strptime(gmt[:19], "%Y-%m-%d %H:%M:%S").replace(tzinfo=timezone.utc)
        dt = abs((t - start).total_seconds())
        if dt < roznica:
            naj, roznica = r["id"], dt
    return naj


def _cwiczenie_garmin(db, plan_id, wpis, _cache={}):
    """(category, name) z planu Trenera dla wpisu logu; nieznane -> ("UNKNOWN", None)"""
    from . import budowa
    if plan_id not in _cache:
        r = db.execute("SELECT kroki FROM plan WHERE id=?", (plan_id,)).fetchone() if plan_id else None
        _cache[plan_id] = json.loads(r[0] or "[]") if r else []
    kroki, i, n = _cache[plan_id], wpis.get("i"), (wpis.get("n") or "")
    k = kroki[i] if isinstance(i, int) and 0 <= i < len(kroki) else {}
    if k.get("rodzaj") == "powtorz":
        k = next((x for x in k.get("kroki") or [] if (x.get("nazwa") or "")[:40] == n[:40]), {})
    kat, cw = budowa.dopasuj(k.get("nazwa") or n, k.get("garmin", ""))
    return (kat, cw) if kat else ("UNKNOWN", None)


def zbuduj_serie(db, dane, aid, wzor=None):
    """log z zegarka -> payload PUT exerciseSets (ACTIVE na każdą serię, REST w przerwach)"""
    from datetime import timedelta
    start = _utc(dane.get("start"))
    puste = {k: None for k in ((wzor or [{}])[0] if wzor else {})
             if k not in ("exercises", "duration", "repetitionCount", "weight", "setType", "startTime",
                          "wktStepIndex", "messageIndex")}
    serie, koniec_poprz = [], None
    for w in dane.get("serie") or []:
        if w.get("r") is None and w.get("cs") is None:
            continue                                  # rozgrzewka / schłodzenie
        t0 = start + timedelta(seconds=float(w.get("t") or 0))
        dt = float(w.get("dt") or 0)
        if koniec_poprz is not None and (t0 - koniec_poprz).total_seconds() >= 0.5:
            serie.append(dict(puste, exercises=[], duration=(t0 - koniec_poprz).total_seconds(),
                              repetitionCount=None, weight=None, setType="REST",
                              startTime=_gc(koniec_poprz)))
        kat, cw = _cwiczenie_garmin(db, dane.get("id"), w)
        kg = w.get("kg")
        serie.append(dict(puste, exercises=[{"category": kat, "name": cw, "probability": 100.0}], duration=dt,
                          repetitionCount=w.get("r"), weight=float(kg) * 1000 if kg else 0.0, setType="ACTIVE",
                          startTime=_gc(t0)))
        koniec_poprz = t0 + timedelta(seconds=dt)
    for n, s in enumerate(serie):
        s["wktStepIndex"], s["messageIndex"] = None, n
    return {"activityId": aid, "exerciseSets": serie}


def wpisz_serie(g, db, proba=False):
    """cykl Trenera: logi z zegarka -> serie w Garmin Connect. proba=True: nic nie zapisuje, zwraca payloady."""
    from datetime import datetime, timedelta
    from . import config, garmin
    wynik = []
    for w in db.execute("SELECT * FROM zegarek_wyniki WHERE garmin_stan IS NULL OR garmin_stan LIKE 'czeka%' "
                        "ORDER BY id").fetchall():
        dane = json.loads(w["dane"])
        start = _utc(dane.get("start"))

        def stan(s, aid=None):
            if not proba:
                db.execute("UPDATE zegarek_wyniki SET garmin_stan=?, aktywnosc_id=COALESCE(?, aktywnosc_id) "
                           "WHERE id=?", (s[:200], aid, w["id"]))
                db.commit()

        if not start:
            stan("blad: brak startu")
            continue
        aid = znajdz_aktywnosc(db, start)
        if not aid:
            # zegarek mógł się jeszcze nie zsynchronizować; po 2 dniach odpuszczamy
            if datetime.now() - datetime.fromisoformat(w["odebrano"]) > timedelta(days=2):
                stan("brak_aktywnosci")
            continue
        sciezka = f"/activity-service/activity/{aid}/exerciseSets"
        proby = int((w["garmin_stan"] or "czeka:0:").split(":")[1] or 0) if (w["garmin_stan"] or "").startswith("czeka") else 0
        try:
            stare = garmin.api(g, "GET", sciezka) or {}
            kopia = config.DANE / "kopie_serii" / f"{aid}.json"
            if not proba and not kopia.exists():
                kopia.parent.mkdir(exist_ok=True)
                kopia.write_text(json.dumps(stare, ensure_ascii=False), encoding="utf-8")
            nowe = zbuduj_serie(db, dane, aid, stare.get("exerciseSets"))
            if proba:
                wynik.append(nowe)
                continue
            if not any(s["setType"] == "ACTIVE" for s in nowe["exerciseSets"]):
                stan("pusto", aid)
                continue
            garmin.wywolaj(g.client.put, "connectapi", sciezka, json=nowe, api=True)
            spr = garmin.api(g, "GET", sciezka) or {}
            akt = [s for s in spr.get("exerciseSets") or [] if s.get("setType") == "ACTIVE"]
            if len(akt) != sum(1 for s in nowe["exerciseSets"] if s["setType"] == "ACTIVE"):
                raise RuntimeError(f"po zapisie {len(akt)} serii")
            stan("ok", aid)
            log.info("zegarek: serie wpisane do aktywności %s (%d)", aid, len(akt))
        except Exception as ex:
            proby += 1
            stan((f"czeka:{proby}:" if proby < PROB else "blad: ") + f"{type(ex).__name__}: {ex}", aid)
            log.warning("zegarek: serie do %s: %s", aid, ex)
    return wynik
