"""Jazdy z MyWhoosh → Garmin Connect (prośba Antka 14.12). MyWhoosh nie ma połączenia z Garminem, ale wysyła jazdy do
intervals.icu (oficjalne API, klucz INTERVALS_API_KEY z /etc/serwerek-bot/intervals.env, ten sam co bota; usługa
trener-cykl dostaje go przez EnvironmentFile, nigdy w repo ani w logach).

Co cykl (15 min): nowe aktywności MyWhoosh z intervals.icu (ostatnie 10 dni) → oryginalny plik FIT → urządzenie
podmienione na Edge 1050 (liczy się do statusu treningowego) → upload do Garmina → nazwa „MyWhoosh: …” →
kopia MyWhoosh w intervals.icu usuwana (Garmin i tak ją tam przyśle, więc zostaje jedna). Gdy Garmin już ma jazdę
w tym samym czasie (np. nagraną też na Edge), nic nie wrzuca, tylko usuwa kopię MyWhoosh. Stan w kv `mywhoosh`.

W drugą stronę (`wyslij_plan`): cały plan Trenera (dziś + 28 dni) → kalendarz intervals.icu: rower jako WORKOUT z
.zwo (intervals.icu sam wysyła go do MyWhoosh i Garmina), bieg z krokami w składni intervals, siłka z ćwiczeniami w
opisie, wolne jako notatki, fazy makrocyklu, start docelowy i szkic tygodni za zakresem planu (external_id
`trener-…`). Zmienione nadpisuje, usunięte z planu kasuje. Od 17.12 intervals.icu to GŁÓWNY kalendarz (zmiany
zrobione tam wracają do Trenera: `kalendarz.py`), „Upload planned workouts” do Garmina WŁĄCZONE; Trener wysyła na
Garmina już tylko siłkę (ćwiczenia, których intervals nie umie). Stan w kv `mywhoosh_plan`."""
import base64
import gzip
import hashlib
import json
import logging
import os
import tempfile
import urllib.error
import urllib.request
from datetime import date, datetime, timedelta

from . import baza, budowa, cel, config, fit_urzadzenie, zwo
from .garmin import polacz, wywolaj

log = logging.getLogger(__name__)
API = "https://intervals.icu/api/v1"
EDGE_1050 = (1, 4440)          # producent Garmin, model Edge 1050 (odczytane z pliku FIT z Edge'a Antka)
OKNO_MIN = 15                  # jazda w Garminie w tym oknie od startu = ta sama


def skonfigurowany():
    return bool(os.environ.get("INTERVALS_API_KEY"))


def _zapytanie(metoda, sciezka, surowe=False, cialo=None):
    klucz = base64.b64encode(f"API_KEY:{os.environ['INTERVALS_API_KEY']}".encode()).decode()
    nagl = {"Authorization": f"Basic {klucz}", "User-Agent": "trener-raspberry"}
    if cialo is not None:
        cialo, nagl["Content-Type"] = json.dumps(cialo, ensure_ascii=False).encode(), "application/json"
    req = urllib.request.Request(API + sciezka, method=metoda, data=cialo, headers=nagl)
    with urllib.request.urlopen(req, timeout=60) as r:
        d = r.read()
    return d if surowe else (json.loads(d) if d else None)


def jest_mywhoosh(a):
    return "WHOOSH" in str(a.get("source") or "").upper().replace("_", "") or "whoosh" in str(a.get("device_name") or "").lower()


def _plik(aid):
    """oryginalny plik aktywności z intervals.icu (bywa spakowany gzipem) -> bajty FIT"""
    d = _zapytanie("GET", f"/activity/{aid}/file", surowe=True)
    if d[:2] == b"\x1f\x8b":
        d = gzip.decompress(d)
    if d[8:12] != b".FIT":
        raise ValueError("plik z intervals.icu to nie FIT")
    return d


def _garmin_ma(g, start):
    """aktywność w Garminie zaczęta ±OKNO_MIN od `start` (datetime lokalny) -> jej id albo None"""
    d = start.date().isoformat()
    for a in wywolaj(g.get_activities_by_date, d, d) or []:
        try:
            t = datetime.fromisoformat(a["startTimeLocal"])
        except (KeyError, ValueError):
            continue
        if abs((t - start).total_seconds()) <= OKNO_MIN * 60:
            return a["activityId"]
    return None


def _wrzuc(g, fit, nazwa):
    """upload do Garmina; -> id nowej aktywności (albo None, gdy Garmin nie podał)"""
    with tempfile.TemporaryDirectory(prefix="mywhoosh-") as kat:
        p = os.path.join(kat, "mywhoosh.fit")
        with open(p, "wb") as f:
            f.write(fit)
        r = g.upload_activity(p)
    try:
        j = r.json() if hasattr(r, "json") else (r or {})
    except ValueError:
        j = {}
    wyn = (j.get("detailedImportResult") or {})
    if wyn.get("failures"):
        raise RuntimeError(f"Garmin odrzucił plik: {json.dumps(wyn['failures'])[:200]}")
    ok = wyn.get("successes") or []
    gid = ok[0].get("internalId") if ok else None
    if gid and nazwa:
        try:
            wywolaj(g.set_activity_name, gid, nazwa)
        except Exception:
            log.info("mywhoosh: nazwa %s się nie ustawiła", gid)
    return gid


def przenies(dni=10):
    """-> lista opisów przeniesionych jazd (pusta, gdy nic nowego albo brak klucza)"""
    if not skonfigurowany():
        return []
    db = baza.polacz()
    stan = baza.kv(db, "mywhoosh", {})
    od = (date.today() - timedelta(days=dni)).isoformat()
    lista = _zapytanie("GET", f"/athlete/0/activities?oldest={od}&newest={date.today().isoformat()}") or []
    wyn, g = [], None
    for a in lista:
        aid = str(a.get("id"))
        if not jest_mywhoosh(a) or stan.get(aid, {}).get("koniec"):
            continue
        st = stan.setdefault(aid, {"start": a.get("start_date_local"), "nazwa": a.get("name")})
        try:
            g = g or polacz()
            start = datetime.fromisoformat(a["start_date_local"])
            if not st.get("garmin"):
                jest = _garmin_ma(g, start)
                if jest:
                    st["garmin"], st["jak"] = jest, "Garmin już miał"
                else:
                    fit = fit_urzadzenie.podmien(_plik(aid), *EDGE_1050)
                    gid = _wrzuc(g, fit, f"MyWhoosh: {a.get('name') or 'jazda'}")
                    st["garmin"], st["jak"] = gid or "wrzucone", "wrzucone"
                    log.info("mywhoosh: %s → Garmin %s", aid, gid)
            try:                                         # kopia MyWhoosh z intervals.icu precz (Garmin przyśle swoją)
                _zapytanie("DELETE", f"/activity/{aid}")
                st["usunieta"] = True
            except urllib.error.HTTPError as ex:
                st["usunieta"] = f"HTTP {ex.code}"
                log.warning("mywhoosh: nie usunięto %s z intervals.icu (%s)", aid, ex.code)
            st["koniec"] = baza.teraz()
            wyn.append(f"{st['start'][:16]} {st['nazwa']}: {st['jak']}")
        except Exception as ex:
            st["blad"] = f"{type(ex).__name__}: {ex}"[:200]
            st["proby"] = st.get("proby", 0) + 1
            if st["proby"] >= 5:
                st["koniec"] = baza.teraz()              # nie męczy w kółko; widać w kv `mywhoosh`
            log.exception("mywhoosh %s", aid)
        finally:
            baza.ustaw_kv(db, "mywhoosh", stan)
    return wyn


TYP = {"rower": "Ride", "bieg": "Run", "silka": "WeightTraining"}
CEL_TXT = {"strefa_mocy": "Z{strefa} mocy", "strefa_tetna": "Z{strefa} tętna", "moc": "{od:.0f}–{do:.0f} W",
           "tetno": "{od:.0f}–{do:.0f} bpm", "tempo": "tempo {od}–{do}", "kadencja": "kadencja {od:.0f}–{do:.0f}"}


def _krok_txt(k):
    """krok planu → linia tekstu do opisu w intervals"""
    r = k.get("rodzaj")
    if r == "powtorz":
        return f"{k.get('razy') or 1}× [" + " | ".join(_krok_txt(x) for x in k.get("kroki") or []) + "]"
    if r == "cwiczenie":
        ile = f"{k['powt']} powt." if k.get("powt") else (f"{k['czas_s']} s" if k.get("czas_s") else "")
        s = f"{k.get('nazwa') or k.get('garmin') or 'ćwiczenie'}: {k.get('serie') or 1}× {ile}".strip()
        if k.get("kg"):
            s += f" @ {k['kg']:g} kg"
        if k.get("przerwa_s"):
            s += f", przerwa {k['przerwa_s'] // 60}:{k['przerwa_s'] % 60:02d}"
    else:
        dl = f"{k['czas_min']:g} min" if k.get("czas_min") else (f"{k['dystans_km']:g} km" if k.get("dystans_km") else "")
        s = f"{r} {dl}".strip()
        wz = CEL_TXT.get(k.get("cel") or "")
        if wz:
            try:
                s += " — " + wz.format(strefa=k.get("strefa") or "?", od=k.get("od") or 0, do=k.get("do") or 0)
            except (ValueError, TypeError):
                pass
    if k.get("opis"):
        s += f" ({k['opis'].strip()})"
    return s


def _opis(t):
    o = "\n".join(x for x in (t.get("opis") or "").split("\n") if config.ZNACZNIK not in x).strip()
    kroki = [_krok_txt(k) for k in t["kroki"]]
    return (o + ("\n\n" if o and kroki else "") + "\n".join("• " + x for x in kroki)).strip()


def _notatki(db, ost_dzien, dzis, tyg=4):
    """fazy makrocyklu, start i szkic tygodni za zakresem dokładnego planu (do dziś+tyg tygodni)"""
    m = cel.makrocykl(db) or {}
    ev = []
    for f in m.get("fazy", []):
        ev.append({"category": "NOTE", "start_date_local": f"{f['od']}T00:00:00", "end_date_local": f"{f['do']}T00:00:00",
                   "name": f"Faza: {f['nazwa']}", "external_id": f"trener-faza-{f['od']}",
                   "description": f"{f['cel']}\n\n{f['godziny_tyg_od']:g}–{f['godziny_tyg_do']:g} h/tydz.\n"
                                  f"Intensywność: {f['intensywnosc']}\n"
                                  + "".join(f"• {s}\n" for s in f.get("sesje_kluczowe") or [])
                                  + (f"Siłka: {f['silka_tyg']:g}×/tydz.\n" if f.get("silka_tyg") else "")
                                  + (f"Rytm: {f['rytm']}\n" if f.get("rytm") else "")
                                  + "".join(f"Test: {s}\n" for s in f.get("testy") or [])})
    if m.get("data_docelowa") and m["data_docelowa"] >= dzis.isoformat():
        ev.append({"category": "RACE_A", "type": "Ride", "start_date_local": f"{m['data_docelowa']}T00:00:00",
                   "name": "🏁 Start docelowy", "external_id": "trener-start",
                   "description": m.get("cel_glowny") or ""})
    d, koniec = ost_dzien + timedelta(days=1), dzis + timedelta(weeks=tyg)
    while d <= koniec:
        nd = d + timedelta(days=6 - d.weekday())
        f = cel.faza_teraz(m, d.isoformat())
        if f:
            ev.append({"category": "NOTE", "start_date_local": f"{d}T00:00:00", "end_date_local": f"{nd}T00:00:00",
                       "name": f"Szkic tygodnia ({f['godziny_tyg_od']:g}–{f['godziny_tyg_do']:g} h)",
                       "external_id": f"trener-szkic-{d}",
                       "description": "Szkic — dokładny plan pojawi się, gdy tydzień się zbliży.\n\n"
                                      f"{f['nazwa']}\nIntensywność: {f['intensywnosc']}\n"
                                      + "".join(f"• {s}\n" for s in f.get("sesje_kluczowe") or [])})
        d = nd + timedelta(days=1)
    return ev


def _h(x):
    return hashlib.sha1(json.dumps(x, sort_keys=True, ensure_ascii=False).encode()).hexdigest()[:16]


def _lthr_maxhr():
    """(lthr, max_hr) biegu z ustawień intervals.icu (raz dziennie w kv)"""
    db = baza.polacz()
    z = baza.kv(db, "intervals_tetno") or {}
    if z.get("dzien") != date.today().isoformat():
        try:
            for s in (_zapytanie("GET", "/athlete/0") or {}).get("sportSettings") or []:
                if "Run" in (s.get("types") or []):
                    z = {"dzien": date.today().isoformat(), "lthr": s.get("lthr"), "max_hr": s.get("max_hr")}
            baza.ustaw_kv(db, "intervals_tetno", z)
        except Exception:
            log.exception("intervals: tętno biegu")
    return z.get("lthr"), z.get("max_hr")


def _bieg_kroki(kroki, max_hr):
    """kroki biegu → składnia treningu intervals.icu (z niej intervals robi kroki i wysyła je do Garmina)"""
    lin = []
    for k in kroki:
        if k.get("rodzaj") == "powtorz":
            lin += ["", f"{k.get('razy') or 1}x"] + _bieg_kroki(k.get("kroki") or [], max_hr) + [""]
            continue
        dl = f"{k['czas_min']:g}m" if k.get("czas_min") else (f"{k['dystans_km']:g}km" if k.get("dystans_km") else "1m")
        c, od, do = k.get("cel"), k.get("od"), k.get("do")
        cel = ""
        if c == "strefa_tetna" and k.get("strefa"):
            cel = f" Z{int(k['strefa'])} HR"
        elif c == "tetno" and od and do and max_hr:
            cel = f" {round(min(od, do) / max_hr * 100)}-{round(max(od, do) / max_hr * 100)}% HR"
        elif c == "tempo" and od and do:
            cel = " {}:{:02d}-{}:{:02d}/km Pace".format(*divmod(int(min(od, do)), 60), *divmod(int(max(od, do)), 60))
        lin.append(f"- {dl}{cel}")
    return lin


def zdarzenie(t, ftp):
    """wiersz planu (kroki jako lista) → zdarzenie kalendarza intervals.icu"""
    ev = {"start_date_local": f"{t['dzien']}T00:00:00", "name": t["tytul"], "external_id": f"trener-{t['id']}"}
    if t["sport"] == "odpoczynek":
        ev.update(category="NOTE", name=f"😴 {t['tytul']}", description=(t.get("opis") or "").strip())
    else:
        ev.update(category="WORKOUT", type=TYP.get(t["sport"], "Other"), description=_opis(t),
                  moving_time=int(budowa.czas_min(t) * 60))
        if t["sport"] == "rower":
            ev.update(filename=f"trener-{t['id']}.zwo", file_contents=zwo.buduj(t, ftp))
        elif t["sport"] == "bieg":                    # kroki w składni intervals → Garmin dostaje bieg z celami tętna
            o = "\n".join(x for x in (t.get("opis") or "").split("\n") if config.ZNACZNIK not in x).strip()
            ev["description"] = (o + "\n\n" + "\n".join(_bieg_kroki(t["kroki"], _lthr_maxhr()[1]))).strip()
    return ev


def wzorzec(e, h=None):
    """to, co intervals.icu ma w zdarzeniu (do wykrywania zmian zrobionych ręcznie w intervals)"""
    return {"h": h, "id": e.get("id"), "d": (e.get("start_date_local") or "")[:10], "n": e.get("name") or "",
            "o": _h(e.get("description") or ""), "w": _h((e.get("workout_doc") or {}).get("steps") or [])}


def stan_planu(db):
    """kv `mywhoosh_plan`: external_id -> {h: skrót wysłanej treści, id, d, n, o, w: jak to wygląda w intervals}"""
    return {k: (v if isinstance(v, dict) else {"h": v}) for k, v in (baza.kv(db, "mywhoosh_plan", {}) or {}).items()}


def ustaw_ftp(db):
    """FTP roweru w intervals.icu = FTP Trenera (rampa / Garmin), żeby waty w treningach zgadzały się wszędzie"""
    ftp = cel.ftp(db)
    if not ftp:
        return None
    for s in (_zapytanie("GET", "/athlete/0") or {}).get("sportSettings") or []:
        if "Ride" in (s.get("types") or []) and s.get("ftp") != ftp:
            _zapytanie("PUT", f"/athlete/0/sport-settings/{s['id']}", cialo={"ftp": ftp})
            return f"FTP w intervals.icu {s.get('ftp')} → {ftp} W"
    return None


def wyslij_plan(dni=28):
    """cały plan Trenera → kalendarz intervals.icu (główny kalendarz): rower (.zwo → MyWhoosh i Garmin), bieg (kroki
    w składni intervals), siłka z ćwiczeniami w opisie, wolne, fazy makrocyklu, start i szkic tygodni. Rower i bieg
    na Garmina wysyła intervals („Upload planned workouts” WŁĄCZONE); siłkę Trener (`zegarek`), bo intervals nie
    umie ćwiczeń. -> lista zmian"""
    if not skonfigurowany():
        return []
    db = baza.polacz()
    stan = stan_planu(db)
    dzis = date.today()
    rows = db.execute("SELECT * FROM plan WHERE dzien BETWEEN ? AND ? "
                      "AND stan NOT IN ('usuniety','do_usuniecia','zdjety') ORDER BY dzien, id",
                      (dzis.isoformat(), (dzis + timedelta(days=dni)).isoformat())).fetchall()
    ftp = cel.ftp(db)
    wyn = []
    try:
        x = ustaw_ftp(db)
        if x:
            wyn.append(x)
    except Exception:
        log.exception("intervals: FTP")
    teraz, nowe, ost = {}, [], dzis
    for r in rows:
        t = dict(r)
        t["kroki"] = json.loads(t["kroki"] or "[]")
        ost = max(ost, date.fromisoformat(t["dzien"]))
        nowe.append(zdarzenie(t, ftp))
    nowe += _notatki(db, ost, dzis)
    wysl = []
    for ev in nowe:
        skrot = _h(ev)
        teraz[ev["external_id"]] = dict(stan.get(ev["external_id"]) or {}, h=skrot)
        if (stan.get(ev["external_id"]) or {}).get("h") != skrot:
            wysl.append(ev)
    if wysl:
        odp = _zapytanie("POST", "/athlete/0/events/bulk?upsert=true", cialo=wysl)
        for e in odp if isinstance(odp, list) else []:        # jak intervals to zapisał = punkt odniesienia
            if e.get("external_id") in teraz:
                teraz[e["external_id"]] = wzorzec(e, teraz[e["external_id"]]["h"])
        wyn += [f"+ {e['start_date_local'][:10]} {e['name']}" for e in wysl]
    # zniknęło z planu: treningi tylko przyszłe (przeszłe zostają jako historia), notatki zawsze
    do_usun = []
    for k in stan:
        if k in teraz or not k.startswith("trener-"):
            continue
        reszta = k.split("-", 1)[1]
        if reszta.isdigit():
            r = db.execute("SELECT dzien FROM plan WHERE id=?", (int(reszta),)).fetchone()
            if not r or r["dzien"] < dzis.isoformat():
                continue
        elif reszta[-10:] < dzis.isoformat() and not reszta.startswith("faza"):
            continue
        do_usun.append(k)
    if do_usun:
        _zapytanie("PUT", "/athlete/0/events/bulk-delete", cialo=[{"external_id": k} for k in do_usun])
        wyn += [f"− {k}" for k in do_usun]
    baza.ustaw_kv(db, "mywhoosh_plan", teraz)
    return wyn
