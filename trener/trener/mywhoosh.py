"""Jazdy z MyWhoosh → Garmin Connect (prośba Antka 14.12). MyWhoosh nie ma połączenia z Garminem, ale wysyła jazdy do
intervals.icu (oficjalne API, klucz INTERVALS_API_KEY z /etc/serwerek-bot/intervals.env, ten sam co bota; usługa
trener-cykl dostaje go przez EnvironmentFile, nigdy w repo ani w logach).

Co cykl (15 min): nowe aktywności MyWhoosh z intervals.icu (ostatnie 10 dni) → oryginalny plik FIT → urządzenie
podmienione na Edge 1050 (liczy się do statusu treningowego) → upload do Garmina → nazwa „MyWhoosh: …” →
kopia MyWhoosh w intervals.icu usuwana (Garmin i tak ją tam przyśle, więc zostaje jedna). Gdy Garmin już ma jazdę
w tym samym czasie (np. nagraną też na Edge), nic nie wrzuca, tylko usuwa kopię MyWhoosh. Stan w kv `mywhoosh`."""
import base64
import gzip
import json
import logging
import os
import tempfile
import urllib.error
import urllib.request
from datetime import date, datetime, timedelta

from . import baza, fit_urzadzenie
from .garmin import polacz, wywolaj

log = logging.getLogger(__name__)
API = "https://intervals.icu/api/v1"
EDGE_1050 = (1, 4440)          # producent Garmin, model Edge 1050 (odczytane z pliku FIT z Edge'a Antka)
OKNO_MIN = 15                  # jazda w Garminie w tym oknie od startu = ta sama


def skonfigurowany():
    return bool(os.environ.get("INTERVALS_API_KEY"))


def _zapytanie(metoda, sciezka, surowe=False):
    klucz = base64.b64encode(f"API_KEY:{os.environ['INTERVALS_API_KEY']}".encode()).decode()
    req = urllib.request.Request(API + sciezka, method=metoda,
                                 headers={"Authorization": f"Basic {klucz}", "User-Agent": "trener-raspberry"})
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
