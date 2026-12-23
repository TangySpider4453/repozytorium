"""Pełne archiwum zdrowia: KAŻDA dana z Garmina z każdego dnia (prośba Antka 21.12), tak jak `archiwum.py` dla treningów.

Co i gdzie:
- tabela `surowe` (typ, dzien): pełne odpowiedzi Garmina. DZIENNE = jedno zapytanie na dzień (tętno co 2 min, stres i Body
  Battery co 3 min, oddech, SpO2, kroki co 15 min, piętra, ruch, cała noc bez przycinania…), OKRESOWE = jedno zapytanie na
  miesiąc rozbite na dni (FTP, W/kg, próg mleczanowy, wydolność, predykcje, VO2max, kalorie, waga…), BIEZACE = stan „teraz”
  (strefy, rekordy, 1RM), zapisywany tylko, gdy się zmienił.
- tabela `dni_pelne`: ten sam dzień spłaszczony do {klucz: wartość} („sum.restingHeartRate”, „ftp_rower.value”) + wyliczenia
  z przebiegu doby („doba.tetno_noc_min”). Z tego czat robi zestawienia, porównania i podgląd dnia.
- tabela `zdrowie_stan`: co już pobrane (dzień ostateczny = pobrany ≥ 2 dni po nim).
- NAS: Trener/zdrowie/RRRR/RRRR-MM-DD.json.gz (surowe odpowiedzi dnia).

Garmin po ok. pół roku odkłada przebiegi doby do archiwum i oddaje puste listy. `request_reload` przywraca dzień po kilku
sekundach (to samo robi ich apka przy otwarciu starego dnia), ale Garmin ma na to limit: po kilku dniach odpowiada DENIED.
Dlatego historia ma dwie części: (1) wszystko, co jest dostępne od razu, (2) przebiegi po kilka dni, do odmowy, i kolejna
próba po PRZERWA_ODMOWY godzinach."""
import gzip
import json
import logging
import os
import re
import time
from collections import Counter, defaultdict
from datetime import date, datetime, timedelta
from statistics import mean

from . import baza, config
from .garmin import polacz, wywolaj

log = logging.getLogger(__name__)

DZIENNE = {                      # typ → metoda(dzień)
    "tetno": "get_heart_rates", "stres": "get_all_day_stress", "oddech": "get_respiration_data",
    "spo2": "get_spo2_acclimation_data", "kroki": "get_steps_data", "pietra": "get_floors", "ruch": "get_daily_movement",
    "sen_pelny": "get_sleep_data", "hrv": "get_hrv_data", "bb_zdarzenia": "get_body_battery_events",
    "zdarzenia": "get_all_day_events", "minuty": "get_intensity_minutes_data", "nawodnienie": "get_hydration_all_data",
    "nawyki": "get_lifestyle_logging_data", "drzemki": "get_naps", "gotowosc_rano": "get_morning_training_readiness",
}
_z = lambda m, **kw: lambda g, a, b: (getattr(g, m), (a, b), kw)
OKRESOWE = {                     # typ → (metoda, argumenty, dodatkowe) dla okna ≤ 31 dni
    "wytrzymalosc": _z("get_endurance_score", aggregation="daily"), "podjazdy": _z("get_hill_score"),
    "predykcje": _z("get_race_predictions", _type="daily"), "kolarz": _z("get_cycling_ability_range"),
    "vo2max": _z("get_max_metrics_range"), "aklimatyzacja": _z("get_heat_altitude_acclimation_range"),
    "ftp_rower": _z("get_functional_threshold_power_range", sport="CYCLING"),
    "ftp_bieg": _z("get_functional_threshold_power_range", sport="RUNNING"),
    "w_na_kg": _z("get_power_to_weight_range"), "biometria": _z("get_biometric_stats"),
    "prog": lambda g, a, b: (g.get_lactate_threshold, (), dict(latest=False, start_date=a, end_date=b)),
    "ekonomia": _z("get_running_economy_range"), "tolerancja": _z("get_running_tolerance"),
    "kalorie": _z("get_calories_daily"), "sen_dzien": _z("get_sleep_daily"), "waga": _z("get_body_composition"),
    "cisnienie": _z("get_blood_pressure"), "migawki": _z("get_health_snapshots_range"), "ekg": _z("get_ecg_daily"),
    "glukoza": _z("get_glucose_data_range"),
}
BIEZACE = {
    "teraz_strefy_tetna": "get_heart_rate_zones", "teraz_strefy_mocy": "get_power_zones", "teraz_ftp": "get_cycling_ftp",
    "teraz_biometria": "get_current_biometrics", "teraz_rekordy": "get_personal_record", "teraz_typy_rekordow": "get_personal_record_types", "teraz_sila": "get_strength_benchmarks",
    "teraz_suma_zycia": "get_lifetime_totals", "teraz_vo2max": "get_max_metrics_latest", "teraz_cele": "get_effective_goals",
    "teraz_1rm": "get_one_rep_max",
}
PROBY = 3                        # tyle razy przywrócony dzień może wrócić niepełny, potem uznajemy, że Garmin nie ma więcej
PRZERWA_ODMOWY = 6               # h
SCHEMAT = """
CREATE TABLE IF NOT EXISTS dni_pelne (dzien TEXT PRIMARY KEY, dane BLOB, policzono TEXT);
CREATE TABLE IF NOT EXISTS zdrowie_stan (dzien TEXT PRIMARY KEY, pobrano TEXT, proby INTEGER DEFAULT 0, gotowe INTEGER DEFAULT 0,
    nas TEXT, uwagi TEXT);
"""
_NAS_TYPY = ("sum", "sen", "gotowosc", "status")   # zbierane wcześniej przez sync.py; do kopii dnia też należą


def _db(db=None):
    db = db or baza.polacz()
    db.executescript(SCHEMAT)
    return db


# ------------------------------------------------------------------ pobieranie
def _pusty(o):
    """odpowiedź bez żadnej treści (Garmin oddaje wtedy {} / [] / same nulle)"""
    if isinstance(o, dict):
        return all(_pusty(v) for k, v in o.items() if not re.search(r"(?i)date|gmt|local|user|pk$|descriptor|version", k))
    if isinstance(o, list):
        return all(_pusty(v) for v in o)
    return o is None


def _zapisz(db, typ, d, w):
    """nie nadpisuje pełnych danych pustą odpowiedzią"""
    if _pusty(w):
        st = baza.surowe(db, typ, d)
        if st is not None and not _pusty(st):
            return False
    baza.zapisz_surowe(db, typ, d, w)
    return True


def _za_duzo(ex):
    t = str(ex)
    return "429" in t or "Too Many" in t


def pobierz_dzien(g, db, d, pauza=0.1):
    """wszystkie DZIENNE dla dnia; -> lista błędów (pojedynczy błąd nie zatrzymuje reszty, 429 tak)"""
    bledy = []
    for typ, m in DZIENNE.items():
        try:
            _zapisz(db, typ, d, wywolaj(getattr(g, m), d, pauza=pauza))
        except Exception as ex:
            if _za_duzo(ex):
                db.commit()
                raise
            bledy.append(f"{typ}: {ex}"[:100])
    db.commit()
    return bledy


_DATA = re.compile(r"^\d{4}-\d\d-\d\d")
_KLUCZE_DATY = ("calendarDate", "date", "updatedDate", "from", "startDate", "startTimestampLocal")


def _data_z(o):
    for k in _KLUCZE_DATY:
        v = o.get(k)
        if isinstance(v, str) and _DATA.match(v):
            return v[:10]
    return None


def rozbij(o, od, do):
    """odpowiedź okresowa → {dzień: dane}; daty z pól elementów, z kluczy słownika albo poziom niżej (generic/cycling)"""
    wyn = defaultdict(dict)

    def dodaj(d, pref, el):
        if od <= d <= do:
            wyn[d].update({pref: el} if pref else el)

    def idz(x, pref):
        if isinstance(x, list):
            for el in x:
                if not isinstance(el, dict):
                    continue
                d = _data_z(el) or next((_data_z(v) for v in el.values() if isinstance(v, dict) and _data_z(v)), None)
                if d:
                    dodaj(d, pref, el)
        elif isinstance(x, dict):
            for k, v in x.items():
                if _DATA.match(k) and isinstance(v, dict):
                    dodaj(k[:10], "", v)
                elif isinstance(v, (list, dict)):
                    # jedna lista = same dni; kilka (np. próg: speed/heart_rate/power) = osobne gałęzie
                    ile = sum(isinstance(y, list) and bool(y) and isinstance(y[0], dict) for y in x.values())
                    idz(v, k if ile > 1 else "")
    idz(o, "")
    return dict(wyn)


def pobierz_okres(g, db, a, b, pauza=0.1):
    """wszystkie OKRESOWE dla okna [a, b] (≤ 31 dni); -> dni, które dostały dane"""
    dni = set()
    for typ, f in OKRESOWE.items():
        try:
            fn, arg, kw = f(g, a, b)
            for d, w in rozbij(wywolaj(fn, *arg, pauza=pauza, **kw), a, b).items():
                if _zapisz(db, typ, d, w):
                    dni.add(d)
        except Exception as ex:
            if _za_duzo(ex):
                db.commit()
                raise
            log.warning("zdrowie %s %s..%s: %s", typ, a, b, str(ex)[:120])
    db.commit()
    return dni


def krzywa_mocy(g, db, miesiac):
    """najlepsze moce miesiąca (1 s … kilka godzin), zapis pod pierwszym dniem miesiąca"""
    a = date.fromisoformat(miesiac + "-01")
    b = min((a + timedelta(days=32)).replace(day=1) - timedelta(days=1), date.today())
    w = wywolaj(g.get_power_curve, a.isoformat(), b.isoformat()) or {}
    e = {f"{x['duration']}s": x["power"] for x in w.get("entries") or [] if x.get("power")}
    if e:
        _zapisz(db, "krzywa_mocy", a.isoformat(), e)
        db.commit()
        return a.isoformat()


def pobierz_biezace(g, db):
    dzis = date.today().isoformat()
    for typ, m in BIEZACE.items():
        try:
            w = wywolaj(getattr(g, m), pauza=0.1)
        except Exception as ex:
            log.warning("zdrowie %s: %s", typ, str(ex)[:120])
            continue
        r = db.execute("SELECT dane FROM surowe WHERE typ=? ORDER BY dzien DESC LIMIT 1", (typ,)).fetchone()
        if not _pusty(w) and (not r or baza.rozpakuj(r[0]) != w):
            baza.zapisz_surowe(db, typ, dzis, w)
    db.commit()


# ------------------------------------------------------------------ spłaszczenie dnia
_SMIECI = re.compile(r"(?i)(pk|uuid|gmt|timestamp|version|descriptor|offset|origin|deviceid|userid|profileid|summaryid|sampleid"
                     r"|activityid|privacy|imageurl|devicename|\brule\b|sequence|source|^id$|millis|typeid|unitid"
                     r"|includes|tomorrow|optimal(start|end)|ideal(start|end)|calendardate|startdate|enddate|updateddate|createdate|biodate)")


# opakowania Garmina bez treści: pomijane w ścieżce klucza (krótsze klucze = mniej tokenów w czacie)
_OPAKOWANIA = {"dailySleepDTO", "hrvSummary", "values", "mostRecentTrainingLoadBalance", "metricsTrainingLoadBalanceDTOMap",
               "mostRecentTrainingStatus", "latestTrainingStatusData", "acuteTrainingLoadDTO", "mostRecentVO2Max", "stats"}


def plaskie(o, pref, wyn, poziom=0):
    """liczby i krótkie teksty z zagnieżdżonego JSON-a → {"typ.klucz.podklucz": wartość}; bez list, identyfikatorów i dat"""
    if poziom > 7 or not isinstance(o, dict):
        return wyn
    for k, v in o.items():
        k = str(k)
        if _SMIECI.search(k) or v is None or isinstance(v, bool):
            continue
        p = pref if k.isdigit() or k in _OPAKOWANIA else f"{pref}.{k}"         # numer urządzenia w ścieżce pomijamy
        if isinstance(v, (int, float)):
            wyn[p] = round(v, 4) if isinstance(v, float) else v
        elif isinstance(v, str):
            if len(v) <= 60 and not _DATA.match(v) and v not in ("NONE", ""):
                wyn[p] = v
        elif isinstance(v, dict):
            plaskie(v, p, wyn, poziom + 1)
    return wyn


def _ms(s):
    return datetime.fromisoformat(s[:19]).timestamp() * 1000 if s else None


def _ts(v):
    """czas GMT z Garmina (ms albo ISO) → ms UTC"""
    if isinstance(v, (int, float)):
        return v
    return (datetime.fromisoformat(v[:19]) - datetime(1970, 1, 1)).total_seconds() * 1000 if v else None


def _polnoc(sur, d):
    """północ lokalna dnia w ms UTC (przesunięcie strefy z odpowiedzi Garmina)"""
    for typ in ("tetno", "stres", "oddech", "ruch"):
        o = sur.get(typ) or {}
        if isinstance(o, dict) and o.get("startTimestampGMT"):
            return _ts(o["startTimestampGMT"])
    return _ms(d)


# kanał → ile sekund obowiązuje pomiar (odstęp próbek Garmina)
KANALY = {"tetno": 120, "stres": 180, "body_battery": 180, "oddech": 120, "hrv": 300, "spo2": 300, "kroki": 900, "ruch": 60,
          "faza_snu": 60}
OPISY = {"tetno": "tętno [bpm]", "stres": "stres [0-100]", "body_battery": "Body Battery", "oddech": "oddech [/min]", "hrv": "HRV [ms]",
         "spo2": "SpO2 [%]", "kroki": "kroki [na 15 min]", "ruch": "ruch", "faza_snu": "faza snu (0 głęboki, 1 lekki, 2 REM, 3 czuwanie)"}


def _indeks(o, klucz_listy, szukaj, dom):
    for x in (o.get(klucz_listy) or []):
        if isinstance(x, dict) and szukaj in [v for v in x.values() if isinstance(v, str)]:
            return next((v for v in x.values() if isinstance(v, int)), dom)
    return dom


def pomiary(sur, d):
    """{kanał: [(sekunda od lokalnej północy, wartość)]}; noc sprzed północy ma czas ujemny (z danych snu)"""
    t0 = _polnoc(sur, d)
    w = defaultdict(dict)

    def dodaj(k, t, v, nadpisz=True):
        t = _ts(t)
        if t is None or v is None or not isinstance(v, (int, float)) or (v < 0 and k != "hrv"):
            return
        s = round((t - t0) / 1000)
        if nadpisz or s not in w[k]:
            w[k][s] = v
    for t, v, *_ in (sur.get("tetno") or {}).get("heartRateValues") or []:
        dodaj("tetno", t, v)
    st = sur.get("stres") or {}
    for x in st.get("stressValuesArray") or []:
        dodaj("stres", x[0], x[1])
    ib = _indeks(st, "bodyBatteryValueDescriptorsDTOList", "bodyBatteryLevel", 2)
    for x in st.get("bodyBatteryValuesArray") or []:
        dodaj("body_battery", x[0], x[ib] if len(x) > ib else None)
    for x in (sur.get("oddech") or {}).get("respirationValuesArray") or []:
        dodaj("oddech", x[0], x[1])
    minuty = (sur.get("sen_pelny") or {}).get("wellnessEpochSPO2DataDTOList") or []
    for x in minuty:                                          # noc: saturacja co minutę
        dodaj("spo2", x.get("epochTimestamp"), x.get("spo2Reading"))
    zakr = (min(w["spo2"]), max(w["spo2"])) if w.get("spo2") else None
    for x in (sur.get("spo2") or {}).get("spO2HourlyAverages") or []:
        for i in range(0, 3600, 300):                         # poza nią średnia godzinowa trzyma całą godzinę
            s = round((_ts(x[0]) - t0) / 1000) + i
            if not zakr or not zakr[0] - 300 <= s <= zakr[1] + 300:
                dodaj("spo2", _ts(x[0]) + i * 1000, x[1])
    for x in sur.get("kroki") or []:
        dodaj("kroki", x.get("startGMT"), x.get("steps"))
    for x in (sur.get("ruch") or {}).get("movementValues") or []:
        dodaj("ruch", x[0], x[1])
    for x in (sur.get("hrv") or {}).get("hrvReadings") or []:
        dodaj("hrv", x.get("readingTimeGMT"), x.get("hrvValue"))
    sen = sur.get("sen_pelny") or {}
    for x in sen.get("hrvData") or []:
        dodaj("hrv", x.get("startGMT"), x.get("value"), False)
    for klucz, kan in (("sleepHeartRate", "tetno"), ("sleepStress", "stres"), ("sleepBodyBattery", "body_battery")):
        for x in sen.get(klucz) or []:
            if (_ts(x.get("startGMT")) or t0) < t0:           # po północy to samo jest już w przebiegu doby
                dodaj(kan, x.get("startGMT"), x.get("value"))
    for x in sen.get("wellnessEpochRespirationDataDTOList") or []:
        if (_ts(x.get("startTimeGMT")) or t0) < t0:
            dodaj("oddech", x.get("startTimeGMT"), x.get("respirationValue"))
    for x in sen.get("sleepLevels") or []:
        a, b = _ts(x.get("startGMT")), _ts(x.get("endGMT"))
        while a and b and a < b and x.get("activityLevel") is not None:
            dodaj("faza_snu", a, x["activityLevel"])
            a += 60000
    return {k: sorted(v.items()) for k, v in w.items() if v}


def _sen_zakres(sur, d):
    s = (sur.get("sen_pelny") or sur.get("sen") or {}).get("dailySleepDTO") or {}
    a, b = s.get("sleepStartTimestampGMT"), s.get("sleepEndTimestampGMT")
    t0 = _polnoc(sur, d)
    return (round((a - t0) / 1000), round((b - t0) / 1000)) if a and b else None


def _surowe_dnia(db, d):
    return {r[0]: baza.rozpakuj(r[1]) for r in db.execute("SELECT typ, dane FROM surowe WHERE dzien=? AND typ NOT LIKE 'teraz_%'", (d,))}


def przelicz(db, d):
    """surowe → dni_pelne (płasko) + statystyki przebiegu doby"""
    sur = _surowe_dnia(db, d)
    w = {}
    for typ, o in sur.items():
        if typ in ("sen", "sen_dzien") and sur.get("sen_pelny") and not _pusty(sur["sen_pelny"]):
            continue                                          # skróty tego samego (surowe zostają)
        if typ == "gotowosc" and isinstance(o, list):
            o = max(o, key=lambda x: x.get("timestamp") or "", default={})
        if typ == "cisnienie" and _pusty(o):
            continue
        plaskie(o, "sen" if typ == "sen_pelny" else typ, w)
    p = pomiary(sur, d)
    noc = _sen_zakres(sur, d)
    for k, xs in p.items():
        if k in ("ruch", "faza_snu"):
            continue
        dz = [v for s, v in xs if s >= 0]
        if k == "kroki":
            if dz:
                w["doba.kroki_max_15min"] = max(dz)
            continue
        if dz:
            w.update({f"doba.{k}_sr": round(mean(dz), 1), f"doba.{k}_min": min(dz), f"doba.{k}_max": max(dz)})
        if noc:
            n = [v for s, v in xs if noc[0] <= s <= noc[1]]
            c = [v for s, v in xs if s >= 0 and not noc[0] <= s <= noc[1]]
            if n:
                w.update({f"doba.{k}_noc_sr": round(mean(n), 1), f"doba.{k}_noc_min": min(n), f"doba.{k}_noc_max": max(n)})
            if c and k != "hrv":
                w[f"doba.{k}_dzien_sr"] = round(mean(c), 1)
    if noc:
        w["doba.zasniecie_h"] = round(noc[0] / 3600, 2)       # godziny od północy (ujemne = przed północą)
        w["doba.pobudka_h"] = round(noc[1] / 3600, 2)
    if w:
        db.execute("INSERT OR REPLACE INTO dni_pelne VALUES (?,?,?)", (d, baza.pakuj(w), baza.teraz()))
    return w


# ------------------------------------------------------------------ NAS
def _na_nas(db, d):
    from .archiwum import NAS, nas_jest
    if not nas_jest():
        return False
    kat = NAS / "Trener" / "zdrowie" / d[:4]
    kat.mkdir(parents=True, exist_ok=True)
    tmp = kat / f"{d}.json.gz.tmp"
    with gzip.open(tmp, "wt", encoding="utf-8") as f:
        json.dump({"dzien": d, "surowe": _surowe_dnia(db, d)}, f, ensure_ascii=False)
    os.replace(tmp, kat / f"{d}.json.gz")
    return True


def _zalegle_nas(db, ile=300):
    for (d,) in db.execute("SELECT dzien FROM zdrowie_stan WHERE nas IS NULL AND dzien<=? ORDER BY dzien DESC LIMIT ?",
                             ((date.today() - timedelta(days=2)).isoformat(), ile)).fetchall():
        try:
            if not _na_nas(db, d):
                return
        except OSError as ex:
            log.info("zdrowie %s na NAS: %s", d, ex)
            return
        db.execute("UPDATE zdrowie_stan SET nas=? WHERE dzien=?", (baza.teraz(), d))
        db.commit()


# ------------------------------------------------------------------ co godzinę i cała historia
def _braki(db, d):
    """czego brakuje w przebiegach, choć podsumowanie dnia mówi, że zegarek to zmierzył"""
    s = baza.surowe(db, "sum", d) or {}
    b = []
    if s.get("minHeartRate") and not (baza.surowe(db, "tetno", d) or {}).get("heartRateValues"):
        b.append("tętno")
    if (s.get("averageStressLevel") or -1) > 0 and not (baza.surowe(db, "stres", d) or {}).get("stressValuesArray"):
        b.append("stres")
    if ((baza.surowe(db, "sen", d) or {}).get("dailySleepDTO") or {}).get("sleepTimeSeconds") \
            and not (baza.surowe(db, "sen_pelny", d) or {}).get("sleepLevels"):
        b.append("sen")
    return b


def _zakoncz_dzien(db, d, bledy, przywrocony=False):
    braki = _braki(db, d)
    ostateczny = date.today() >= date.fromisoformat(d) + timedelta(days=2)
    r = db.execute("SELECT proby FROM zdrowie_stan WHERE dzien=?", (d,)).fetchone()
    proby = (r[0] if r else 0) + int(przywrocony)             # liczą się tylko pobrania po przyjętej prośbie o przywrócenie
    gotowe = int(ostateczny and (not (braki or bledy) or proby >= PROBY))
    uw = "; ".join(([("brak przebiegu: " + ", ".join(braki))] if braki else []) + bledy) or None
    przelicz(db, d)
    db.execute("INSERT OR REPLACE INTO zdrowie_stan (dzien, pobrano, proby, gotowe, nas, uwagi) VALUES (?,?,?,?,NULL,?)",
               (d, baza.teraz(), proby, gotowe, uw))
    db.commit()
    return gotowe


def _okna(od, do):
    """miesiące kalendarzowe od najnowszego (miesiąc = klucz postępu, więc okna muszą się z nim pokrywać)"""
    b = date.fromisoformat(do)
    while b.isoformat() >= od:
        a = b.replace(day=1)
        yield a.isoformat(), b.isoformat()
        b = a - timedelta(days=1)


def godzina():
    """co godzinę: dziś, wczoraj i świeże dni bez ostatecznej wersji, ostatnie 28 dni okresowych, stan bieżący, NAS"""
    from .sync import _zablokuj
    blok = _zablokuj("zdrowie")
    if not blok:
        log.info("zdrowie: poprzednia godzina jeszcze trwa")
        return
    db, g = _db(), polacz()
    dzis = date.today()
    got = {r[0] for r in db.execute("SELECT dzien FROM zdrowie_stan WHERE gotowe=1")}
    dni = [d for d in ((dzis - timedelta(days=i)).isoformat() for i in range(8)) if d not in got]
    for d in dni:
        _zakoncz_dzien(db, d, pobierz_dzien(g, db, d))
    zm = pobierz_okres(g, db, (dzis - timedelta(days=27)).isoformat(), dzis.isoformat())
    m = krzywa_mocy(g, db, dzis.isoformat()[:7])
    for d in sorted((zm | ({m} if m else set())) - set(dni)):
        przelicz(db, d)
    db.commit()
    pobierz_biezace(g, db)
    _zalegle_nas(db)
    baza.ustaw_kv(db, "zdrowie_godzina", baza.teraz())
    log.info("zdrowie: pobrane dni %s", ", ".join(dni))


def odswiez(db, d):
    """świeże pełne dane jednego dnia (przed analizą poranną); błąd Garmina nie blokuje analizy"""
    try:
        _db(db)
        g = polacz()
        _zakoncz_dzien(db, d, pobierz_dzien(g, db, d))
    except Exception:
        log.exception("odświeżenie %s", d)


def historia(limit_s=None):
    """cała historia od najnowszych, wznawialna: okresowe → dzienne dostępne od razu → przywracanie przebiegów"""
    from .sync import _zablokuj
    blok = _zablokuj("zdrowie-historia")
    if not blok:
        log.info("historia zdrowia już trwa")
        return
    db, start = _db(), time.time()
    pierwszy = db.execute("SELECT MIN(dzien) FROM dni").fetchone()[0] or config.START_HISTORII
    wczoraj = date.today() - timedelta(days=1)
    wszystkie = [(wczoraj - timedelta(days=i)).isoformat() for i in range((wczoraj - date.fromisoformat(pierwszy)).days + 1)]
    got = {r[0] for r in db.execute("SELECT dzien FROM zdrowie_stan")}
    kol = [d for d in wszystkie if d not in got]
    okna = baza.kv(db, "zdrowie_okna", [])
    g = polacz()
    czas = lambda: limit_s and time.time() - start > limit_s
    for a, b in _okna(pierwszy, wczoraj.isoformat()):         # okresowe: ~70 okien
        if czas():
            return
        if a[:7] in okna:
            continue
        for d in pobierz_okres(g, db, a, b):
            if d in got:
                przelicz(db, d)
        k = krzywa_mocy(g, db, a[:7])
        if k and k in got:
            przelicz(db, k)
        okna.append(a[:7])
        baza.ustaw_kv(db, "zdrowie_okna", okna)
        log.info("zdrowie: okres %s..%s", a, b)
    if not baza.kv(db, "zdrowie_przeliczone"):                # FTP, kalorie, predykcje… widoczne od razu, zanim dojdą przebiegi
        for d in wszystkie:
            przelicz(db, d)
            db.commit()                                       # krótkie transakcje: czat i cykl piszą do tej samej bazy
        baza.ustaw_kv(db, "zdrowie_przeliczone", baza.teraz())
        log.info("zdrowie: przeliczone wszystkie dni")
    zly, i = 0, 0
    while i < len(kol):
        if czas():
            log.info("zdrowie: przerwa, zostało %d dni", len(kol) - i)
            return
        d = kol[i]
        try:
            _zakoncz_dzien(db, d, pobierz_dzien(g, db, d, pauza=0.05))
            zly = 0
        except Exception as ex:
            zly += 1
            log.warning("zdrowie: %s: %s; przerwa %d min", d, str(ex)[:120], 5 * zly)
            if zly >= 4:
                raise
            time.sleep(300 * zly)
            continue
        i += 1
        if i % 10 == 0 or i == len(kol):
            _zalegle_nas(db, 30)
            baza.ustaw_kv(db, "zdrowie_postep", {"dzien": d, "zostalo": len(kol) - i, "czas": baza.teraz()})
        if i % 50 == 0:
            log.info("zdrowie: %s, zostało %d dni", d, len(kol) - i)
    przywracaj(g, db, czas)


def _popros(g, d):
    """prośba o przywrócenie dnia; False = Garmin odmówił (limit)"""
    w = wywolaj(g.request_reload, d, pauza=0.3) or {}
    return w.get("status") != "DENIED"


def przywracaj(g, db, czas=lambda: False):
    """przebiegi starych dni, od najnowszych, dopóki Garmin się zgadza; po odmowie cisza na PRZERWA_ODMOWY h"""
    # dni już przywrócone, ale pobrane za wcześnie (Garmin czasem potrzebuje minut): samo pobranie, bez zużywania limitu
    swieze = (datetime.now() - timedelta(days=2)).strftime("%Y-%m-%dT%H:%M:%S")
    prosby = {d: c for d, c in baza.kv(db, "zdrowie_prosby", {}).items() if c > swieze}

    def dobierz():
        for d in list(prosby):
            if czas():
                break
            r = db.execute("SELECT gotowe FROM zdrowie_stan WHERE dzien=?", (d,)).fetchone()
            if (r and r[0]) or _zakoncz_dzien(db, d, pobierz_dzien(g, db, d)):
                prosby.pop(d)
        baza.ustaw_kv(db, "zdrowie_prosby", prosby)
    dobierz()
    od = baza.kv(db, "zdrowie_odmowa")
    if od and datetime.now() < datetime.fromisoformat(od) + timedelta(hours=PRZERWA_ODMOWY):
        return 0
    n, odmowa = 0, False
    while not czas() and not odmowa:
        dni = [r[0] for r in db.execute("SELECT dzien FROM zdrowie_stan WHERE gotowe=0 AND dzien<=? ORDER BY proby, dzien DESC",
                                        ((date.today() - timedelta(days=8)).isoformat(),)) if r[0] not in prosby][:4]
        if not dni:
            if not prosby:
                baza.ustaw_kv(db, "zdrowie_historia_koniec", baza.teraz())
            break
        zgoda = []
        for d in dni:
            if not _popros(g, d):
                odmowa = True
                baza.ustaw_kv(db, "zdrowie_odmowa", baza.teraz())
                break
            zgoda.append(d)
        if zgoda:
            time.sleep(20)
        for d in zgoda:
            if not _zakoncz_dzien(db, d, pobierz_dzien(g, db, d), przywrocony=True):
                prosby[d] = baza.teraz()
                baza.ustaw_kv(db, "zdrowie_prosby", prosby)
            n += 1
    if n and prosby:
        time.sleep(60)
        dobierz()
    log.info("zdrowie: przywrócone %d dni%s", n, ", dalej limit Garmina" if odmowa else "")
    baza.ustaw_kv(db, "zdrowie_przywrocone", {"n": n, "czas": baza.teraz()})
    _zalegle_nas(db)
    return n


def stan(db):
    _db(db)
    r = db.execute("SELECT COUNT(*), SUM(gotowe), SUM(uwagi IS NOT NULL), SUM(nas IS NOT NULL), MIN(dzien) FROM zdrowie_stan").fetchone()
    return {"dni": r[0], "gotowe": r[1] or 0, "z_uwagami": r[2] or 0, "nas": r[3] or 0, "od": r[4],
            "postep": baza.kv(db, "zdrowie_postep"), "godzina": baza.kv(db, "zdrowie_godzina"), "koniec": baza.kv(db, "zdrowie_historia_koniec"),
            "odmowa": baza.kv(db, "zdrowie_odmowa"), "przywrocone": baza.kv(db, "zdrowie_przywrocone")}


# ------------------------------------------------------------------ dla czatu i apki
def pelny_dzien(db, d):
    r = db.execute("SELECT dane FROM dni_pelne WHERE dzien=?", (d,)).fetchone()
    return baza.rozpakuj(r[0]) if r else {}


def jest_klucz(par):
    """klucz pełnego archiwum: „typ.pole” ze znanym typem"""
    a, _, b = str(par).partition(".")
    return bool(b) and (a in DZIENNE or a in OKRESOWE or a in ("sum", "sen", "gotowosc", "status", "doba", "krzywa_mocy"))


def zakres(db, od, do):
    _db(db)
    return [(r[0], baza.rozpakuj(r[1])) for r in
            db.execute("SELECT dzien, dane FROM dni_pelne WHERE dzien BETWEEN ? AND ? ORDER BY dzien", (od, do))]


def siatka(db, d, od_h=None, do_h=None, krok_s=300, kanaly=None):
    """przebieg doby na wspólnej osi: {"t": [s od północy], kanał: [średnia z kroku]}; kroki = suma, HRV i SpO2 trzymają wartość"""
    p = pomiary(_surowe_dnia(db, d), d)
    p = {k: v for k, v in p.items() if not kanaly or k in kanaly}
    if not p:
        return {"t": []}
    pocz = min(v[0][0] for v in p.values())
    a = int(od_h * 3600) if od_h is not None else min(0, pocz // 3600 * 3600)
    b = int(do_h * 3600) if do_h is not None else 86400
    krok_s = max(60, int(krok_s))
    t = list(range(a, b, krok_s))
    wyn = {"t": t}
    for k, xs in p.items():
        kub = defaultdict(list)
        for s, v in xs:
            if a - 3600 <= s < b:
                kub[(s - a) // krok_s].append(v)
        trzym = max(0, -(-KANALY[k] // krok_s) - 1) if k != "kroki" else 0
        s_ = []
        for i in range(len(t)):
            j = next((i - q for q in range(trzym + 1) if i - q in kub), None)
            x = kub.get(j)
            s_.append(None if not x else sum(x) if k == "kroki" else max(set(x), key=x.count) if k == "faza_snu" else round(mean(x), 1))
        if any(v is not None for v in s_):
            wyn[k] = s_
    return wyn


def _gg(s):
    s = int(s) % 86400
    return f"{s // 3600:02d}:{s % 3600 // 60:02d}"


FAZY = {0: "głęboki", 1: "lekki", 2: "REM", 3: "czuwanie"}


def _przebieg_tekst(db, d, od_h, do_h):
    dl = ((do_h if do_h is not None else 24) - (od_h if od_h is not None else 0))
    krok = 300 if dl <= 4 else 900 if dl <= 10 else 1800
    s = siatka(db, d, od_h, do_h, krok, [k for k in KANALY if k != "ruch"])
    if not s["t"]:
        return "(brak przebiegu doby)"
    kan = [k for k in KANALY if k in s]
    lin = [f"PRZEBIEG {d} co {krok // 60} min (godzina lokalna; " + ", ".join(OPISY[k] for k in kan) + "):", "godz | " + " | ".join(kan)]
    for i, t in enumerate(s["t"]):
        w = [s[k][i] for k in kan]
        if any(v is not None for v in w):
            lin.append(("wcz. " if t < 0 else "") + _gg(t) + " | " + " | ".join(
                "-" if v is None else FAZY.get(int(v), "?") if k == "faza_snu" else f"{v:g}" for k, v in zip(kan, w)))
    return "\n".join(lin)


def _zdarzenia_tekst(db, d):
    w = []
    for x in baza.surowe(db, "bb_zdarzenia", d) or []:
        e = (x or {}).get("event") or {}
        if e.get("eventStartTimeGmt"):
            t = _ts(e["eventStartTimeGmt"]) + (e.get("timezoneOffset") or 0)
            w.append(f"{_gg(t / 1000)} {e.get('eventType')} {x.get('activityName') or ''} {round((e.get('durationInMilliseconds') or 0) / 60000)} min, "
                     f"Body Battery {e.get('bodyBatteryImpact')}, średni stres {round(x.get('averageStress') or 0)}")
    for x in (baza.surowe(db, "nawyki", d) or {}).get("dailyLogsReport") or []:
        if x.get("logStatus") or x.get("details"):
            il = [str(q.get("amount")) + " " + str(q.get("subTypeName") or "") for q in x.get("details") or [] if q.get("amount")]
            if il or x.get("logStatus") == "YES":
                w.append(f"nawyk: {x.get('name')} {', '.join(il)}")
    return "ZDARZENIA: " + "; ".join(w) if w else ""


def _f(v):
    return "-" if v is None else v if isinstance(v, str) else f"{v:.6g}"


def dni_tekst(db, zap):
    """zap: [{dzien, od_h, do_h}] → wszystkie dane tych dni obok siebie + przebieg doby każdego"""
    zap = [z for z in zap if _DATA.match(str(z.get("dzien") or ""))][:5]
    if not zap:
        return "(brak dni)"
    _db(db)
    dni = list(dict.fromkeys(z["dzien"][:10] for z in zap))
    pel = {d: pelny_dzien(db, d) for d in dni}
    cz = ["WSZYSTKIE DANE DNIA (klucz: " + " | ".join(dni) + "):"]
    for k in sorted({k for p in pel.values() for k in p}):
        cz.append(f"{k}: " + " | ".join(_f(pel[d].get(k)) for d in dni))
    for z in zap:
        cz.append(_zdarzenia_tekst(db, z["dzien"][:10]))
        g = lambda k: float(z[k]) if isinstance(z.get(k), (int, float)) else None
        cz.append(_przebieg_tekst(db, z["dzien"][:10], g("od_h"), g("do_h")))
    return "\n".join(c for c in cz if c)


def porownaj_tekst(db, okresy, klucze=None):
    """okresy: [{nazwa, od, do}] → średnia (min–max, n) każdej danej w każdym okresie obok siebie"""
    _db(db)
    okresy = [o for o in okresy if o.get("od") and o.get("do")][:4]
    if len(okresy) < 1:
        return "(brak okresów)"
    kol = []
    for o in okresy:
        zb = defaultdict(list)
        z = zakres(db, o["od"][:10], o["do"][:10])
        for _, p in z:
            for k, v in p.items():
                if isinstance(v, (int, float)):
                    zb[k].append(v)
        kol.append((o, len(z), zb))
    wsz = sorted({k for _, _, zb in kol for k in zb if not klucze or any(q.lower() in k.lower() for q in klucze)})
    cz = ["PORÓWNANIE OKRESÓW (średnia [min–max] n=dni z pomiarem): " + " | ".join(
        f"{o.get('nazwa') or ''} {o['od']}..{o['do']} ({n} dni)" for o, n, _ in kol)]
    for k in wsz:
        p = []
        for _, _, zb in kol:
            x = zb.get(k)
            p.append("-" if not x else f"{mean(x):.5g}" + (f" [{min(x):.5g}–{max(x):.5g}] n{len(x)}" if len(x) > 1 else ""))
        if len({q for q in p}) > 1 or len(kol) == 1 or klucze:  # stałe identyczne w każdym okresie (np. cele) nic nie wnoszą
            cz.append(f"{k}: " + " | ".join(p))
    return "\n".join(cz)


_KATALOG = {"t": 0, "tekst": ""}


def katalog(db):
    """klucze dni_pelne dla Claude, pogrupowane po typie (raz na godzinę)"""
    if time.time() - _KATALOG["t"] < 3600 and _KATALOG["tekst"]:
        return _KATALOG["tekst"]
    _db(db)
    licz = Counter()
    for (b,) in db.execute("SELECT dane FROM dni_pelne ORDER BY dzien DESC LIMIT 60"):
        licz.update(k for k, v in baza.rozpakuj(b).items() if isinstance(v, (int, float)))
    for (b,) in db.execute("SELECT dane FROM dni_pelne WHERE dzien LIKE '%-01' OR dzien LIKE '%-15'"):
        licz.update(k for k, v in baza.rozpakuj(b).items() if isinstance(v, (int, float)))
    gr = defaultdict(list)
    for k in sorted(licz):
        a, _, b = k.partition(".")
        gr[a].append(b)
    r = db.execute("SELECT MIN(dzien), MAX(dzien), COUNT(*) FROM dni_pelne").fetchone()
    t = (f"KLUCZE ZDROWIA (każda dana Garmina z każdego dnia, w bazie {r[2]} dni: {r[0]}..{r[1]}). Parametr zestawienia / klucz = "
         "typ.klucz, np. sum.restingHeartRate, ftp_rower.value:\n" + "\n".join(f"• {a}: " + ", ".join(b) for a, b in sorted(gr.items())))
    _KATALOG.update(t=time.time(), tekst=t)
    return t


def biezace_tekst(db):
    """strefy, FTP, rekordy, 1RM: najnowszy zapis każdego (z datą zmiany)"""
    w = []
    ost = lambda typ: db.execute("SELECT dzien, dane FROM surowe WHERE typ=? ORDER BY dzien DESC LIMIT 1", (typ,)).fetchone()
    for typ in BIEZACE:
        if typ == "teraz_typy_rekordow":
            continue
        if typ == "teraz_rekordy" and ost(typ):               # typeId → nazwa; czasy w sekundach, dystanse w metrach
            t = ost("teraz_typy_rekordow")
            nazwy = {x.get("id"): str(x.get("key") or "").removeprefix("pr.label.") for x in (baza.rozpakuj(t[1]) if t else [])}
            w.append("rekordy (wg nazwy: sekundy, metry, waty; ciężary max.rep.weight w gramach): " + "; ".join(
                f"{nazwy.get(x.get('typeId')) or 'typ ' + str(x.get('typeId'))} {_f(x.get('value'))} ({str(x.get('actStartDateTimeInGMTFormatted') or x.get('prStartTimeGmtFormatted') or '')[:10]}"
                f" {x.get('activityName') or ''})" for x in baza.rozpakuj(ost(typ)[1]) or []))
            continue
        r = db.execute("SELECT dzien, dane FROM surowe WHERE typ=? ORDER BY dzien DESC LIMIT 1", (typ,)).fetchone()
        if r:
            o = baza.rozpakuj(r[1])
            el = [plaskie(x, "", {}) for x in o] if isinstance(o, list) else [plaskie(o, "", {})]
            w.append(f"{typ[6:]} (od {r[0]}): " + "; ".join(", ".join(f"{k.lstrip('.')} {_f(v)}" for k, v in e.items()) for e in el[:40]))
    return "\n".join(w)
