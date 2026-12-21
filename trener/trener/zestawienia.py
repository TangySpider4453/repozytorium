"""Zestawienia parametrów w czasie (prośba Antka 13.12): dowolny parametr z każdego treningu (podsumowanie z listy
Garmina + pełne szczegóły z archiwum + serie siłowe) albo z dni (HRV, sen, …), na treningach albo zgrupowany
w tygodnie/miesiące/lata (średnia, suma, max, min, liczba). Wynik idzie do Claude (liczby do komentarza) i do apki
(wykres + tabela pod odpowiedzią w czacie)."""
import json
import re
from collections import Counter, defaultdict
from datetime import date, timedelta

from . import archiwum, baza, zdrowie
from .kontekst import kategoria

# parametr → (etykieta, jednostka, liczba miejsc, funkcja(j) -> wartość albo None)
def _k(klucz, mn=1.0):
    return lambda j: None if j.get(klucz) in (None, 0) else j[klucz] * mn


def _tempo(j):
    v = j.get("averageSpeed")
    return 1000 / v / 60 if v else None              # min/km (ułamek minut; apka pokaże m:ss)


def _strefa(i):
    return lambda j: (j.get(f"hrTimeInZone_{i}") or 0) / 60 if j.get("hrTimeInZone_1") is not None else None


PARAMETRY = {
    "czas_min": ("czas treningu", "min", 0, _k("duration", 1 / 60)),
    "czas_ruchu_min": ("czas w ruchu", "min", 0, _k("movingDuration", 1 / 60)),
    "dystans_km": ("dystans", "km", 1, _k("distance", 1 / 1000)),
    "predkosc_sr": ("średnia prędkość", "km/h", 1, _k("averageSpeed", 3.6)),
    "predkosc_max": ("max prędkość", "km/h", 1, _k("maxSpeed", 3.6)),
    "tempo_sr": ("średnie tempo", "min/km", 2, _tempo),
    "tetno_sr": ("średnie tętno", "bpm", 0, _k("averageHR")),
    "tetno_max": ("max tętno", "bpm", 0, _k("maxHR")),
    "moc_sr": ("średnia moc", "W", 0, _k("avgPower")),
    "moc_np": ("moc znormalizowana (NP)", "W", 0, _k("normPower")),
    "moc_max": ("max moc", "W", 0, _k("maxPower")),
    "moc_20min": ("najlepsze 20 min mocy", "W", 0, _k("max20MinPower")),
    "kadencja_sr": ("średnia kadencja", "rpm", 0, lambda j: j.get("averageBikingCadenceInRevPerMinute") or j.get("averageRunningCadenceInStepsPerMinute")),
    "przewyzszenie": ("przewyższenie", "m", 0, _k("elevationGain")),
    "kcal": ("kalorie", "kcal", 0, _k("calories")),
    "obciazenie": ("obciążenie treningowe", "", 0, _k("activityTrainingLoad")),
    "tss": ("TSS", "", 0, _k("trainingStressScore")),
    "if": ("IF (intensywność)", "", 2, _k("intensityFactor")),
    "te_tlenowy": ("efekt tlenowy", "", 1, _k("aerobicTrainingEffect")),
    "te_beztlenowy": ("efekt beztlenowy", "", 1, _k("anaerobicTrainingEffect")),
    "vo2max": ("VO2max", "", 0, _k("vO2MaxValue")),
    "temperatura_sr": ("średnia temperatura", "°C", 0, lambda j: j.get("averageTemperature") if j.get("averageTemperature") is not None else
                       (j["minTemperature"] + j["maxTemperature"]) / 2 if j.get("minTemperature") is not None and j.get("maxTemperature") is not None else None),
    "oddech_sr": ("średni oddech", "odd./min", 0, _k("avgRespirationRate")),
    "kroki": ("kroki", "", 0, _k("steps")),
    "body_battery": ("zmiana Body Battery", "", 0, lambda j: j.get("differenceBodyBattery")),
    "moc_na_tetno": ("moc / tętno (efektywność)", "W/bpm", 2, lambda j: j["avgPower"] / j["averageHR"] if j.get("avgPower") and j.get("averageHR") else None),
    "serie": ("serie", "", 0, lambda j: j.get("activeSets") or j.get("totalSets")),
    "powtorzenia": ("powtórzenia", "", 0, _k("totalReps")),
    **{f"strefa{i}_min": (f"czas w strefie tętna {i}", "min", 0, _strefa(i)) for i in range(1, 6)},
}
# siłka z serii (szczegoly): parametr wymaga `cwiczenie` (fragment nazwy) poza objętością całkowitą
SILKA = {
    "objetosc_kg": ("objętość (kg × powt.)", "kg", 0),
    "ciezar_max": ("max ciężar", "kg", 1),
    "e1rm": ("szacowany 1RM (Epley)", "kg", 1),
    "powt_max": ("max powtórzeń w serii", "", 0),
}
DNI = {"hrv": ("HRV", "ms", 0), "sen_h": ("sen", "h", 2), "sen_wynik": ("wynik snu", "", 0), "tetno_spocz": ("tętno spoczynkowe", "bpm", 0),
       "bb_rano": ("Body Battery rano", "", 0), "gotowosc": ("gotowość", "", 0), "stres": ("stres", "", 0),
       "obc_ostre": ("obciążenie ostre", "", 0), "acwr": ("stosunek obciążeń", "", 2), "kroki_dzien": ("kroki (dzień)", "", 0),
       "vo2_rower": ("VO2max rower", "", 0), "sen_gleboki_h": ("sen głęboki", "h", 2), "sen_tetno": ("tętno w nocy", "bpm", 0),
       "kcal_akt": ("kcal aktywne", "kcal", 0), "waga": ("waga", "kg", 1)}
# czytelne nazwy na najważniejsze klucze pełnego archiwum zdrowia (zdrowie.py); każdy inny klucz („typ.pole”) też działa
ZDROWIE = {"ftp": ("FTP rower", "W", 0, "ftp_rower.value"), "ftp_bieg": ("moc progowa biegu", "W", 0, "ftp_bieg.value"),
           "w_na_kg": ("moc progowa na kg", "W/kg", 2, "w_na_kg.value"), "tetno_progowe": ("tętno progowe", "bpm", 0, "prog.heart_rate.value"),
           "spo2": ("saturacja", "%", 0, "sum.averageSpo2"), "spo2_min": ("najniższa saturacja", "%", 0, "sum.lowestSpo2"),
           "oddech_noc": ("oddech w nocy", "odd./min", 1, "doba.oddech_noc_sr"), "tetno_noc_min": ("najniższe tętno w nocy", "bpm", 0, "doba.tetno_noc_min"),
           "tetno_dzien_sr": ("tętno w ciągu dnia", "bpm", 0, "doba.tetno_dzien_sr"), "tetno_dnia_max": ("max tętno dnia", "bpm", 0, "sum.maxHeartRate"),
           "stres_noc": ("stres w nocy", "", 0, "doba.stres_noc_sr"), "hrv_max": ("najwyższe HRV (5 min)", "ms", 0, "hrv.lastNight5MinHigh"),
           "kcal_razem": ("kalorie razem", "kcal", 0, "sum.totalKilocalories"), "kcal_spocz": ("kalorie spoczynkowe", "kcal", 0, "sum.bmrKilocalories"),
           "wytrzymalosc": ("Endurance Score", "", 0, "wytrzymalosc.groupAverage"), "podjazdy": ("Hill Score", "", 0, "podjazdy.overallScore"),
           "zasniecie": ("zaśnięcie (godz. od północy)", "h", 2, "doba.zasniecie_h"), "pobudka": ("pobudka", "h", 2, "doba.pobudka_h"),
           "sen_rem_s": ("sen REM", "s", 0, "sen.remSleepSeconds")}
SPORTY = ("rower", "bieg", "silka", "inne", "wszystkie")
GRUPY = ("trening", "dzien", "tydzien", "miesiac", "rok")
FUNKCJE = ("srednia", "suma", "max", "min", "liczba", "mediana")
MIES = ["sty", "lut", "mar", "kwi", "maj", "cze", "lip", "sie", "wrz", "paź", "lis", "gru"]


def _plaskie(j, pref="", wyn=None):
    """liczbowe pola słownika (z zagnieżdżonych: klucz.podklucz); bez list"""
    wyn = {} if wyn is None else wyn
    for k, v in (j or {}).items():
        if isinstance(v, bool):
            continue
        if isinstance(v, (int, float)):
            wyn[pref + k] = v
        elif isinstance(v, dict) and len(pref) < 40:
            _plaskie(v, pref + k + ".", wyn)
    return wyn


def _serie(sz, cwiczenie):
    """aktywne serie siłowe pasujące do ćwiczenia (fragment nazwy, bez wielkości liter); -> [(powt, kg)]"""
    c = (cwiczenie or "").lower().replace(" ", "_")
    wyn = []
    for s in (sz or {}).get("exerciseSets") or []:
        if s.get("setType") != "ACTIVE":
            continue
        cw = (s.get("exercises") or [{}])[0] or {}
        nazwa = f"{cw.get('category') or ''} {cw.get('name') or ''}".lower()
        if c and c not in nazwa.replace(" ", "_") and c not in nazwa:
            continue
        wyn.append((s.get("repetitionCount") or 0, (s.get("weight") or 0) / 1000))
    return wyn


def _wartosc_silki(sz, par, cwiczenie):
    s = _serie(sz, cwiczenie)
    if not s:
        return None
    if par == "objetosc_kg":
        return sum(p * kg for p, kg in s) or None
    if par == "ciezar_max":
        return max(kg for _, kg in s) or None
    if par == "e1rm":
        return max((kg * (1 + p / 30) for p, kg in s if kg and p and p <= 12), default=None)
    if par == "powt_max":
        return max(p for p, _ in s) or None


def _klucz_grupy(d, grupuj):
    if grupuj == "tydzien":
        return (d - timedelta(days=d.weekday())).isoformat()
    if grupuj == "miesiac":
        return d.isoformat()[:7]
    if grupuj == "rok":
        return d.isoformat()[:4]
    return d.isoformat()


def _agreguj(xs, f):
    xs = [x for x in xs if x is not None]
    if f == "liczba":
        return len(xs)
    if not xs:
        return None
    if f == "suma":
        return sum(xs)
    if f == "max":
        return max(xs)
    if f == "min":
        return min(xs)
    if f == "mediana":
        s = sorted(xs)
        return s[len(s) // 2] if len(s) % 2 else (s[len(s) // 2 - 1] + s[len(s) // 2]) / 2
    return sum(xs) / len(xs)


def _etykieta_x(k, grupuj):
    if grupuj == "miesiac":
        return f"{MIES[int(k[5:7]) - 1]} {k[2:4]}"
    if grupuj == "rok":
        return k
    if grupuj == "tydzien":
        d = date.fromisoformat(k)
        return f"{d.day}.{d.month:02d}"
    d = date.fromisoformat(k[:10])
    return f"{d.day}.{d.month:02d}.{str(d.year)[2:]}"


def opis_parametru(par, cwiczenie=None):
    if par in PARAMETRY:
        e, j, dz, _ = PARAMETRY[par]
    elif par in SILKA:
        e, j, dz = SILKA[par]
        e = f"{e}: {cwiczenie}" if cwiczenie else e
    elif par in DNI:
        e, j, dz = DNI[par]
    elif par in ZDROWIE:
        e, j, dz, _ = ZDROWIE[par]
    else:
        e, j, dz = par, "", 1
    return e, j, dz


def policz(db, z):
    """z: {parametr, sport, od, do, grupuj, funkcja, cwiczenie, nazwa_zawiera} -> wynik zestawienia (dict) albo {"blad"}"""
    par = str(z.get("parametr") or "").strip()
    sport = z.get("sport") if z.get("sport") in SPORTY else "wszystkie"
    grupuj = z.get("grupuj") if z.get("grupuj") in GRUPY else "trening"
    f = z.get("funkcja") if z.get("funkcja") in FUNKCJE else "srednia"
    do = str(z.get("do") or date.today().isoformat())[:10]
    od = str(z.get("od") or (date.fromisoformat(do) - timedelta(days=365)).isoformat())[:10]
    cw = (z.get("cwiczenie") or "").strip()
    fraza = (z.get("nazwa_zawiera") or "").strip().lower()
    etyk, jedn, dz = opis_parametru(par, cw)
    if f == "liczba":
        jedn, dz = "", 0
    punkty = []                                       # (dzień, wartość, id aktywności|None, nazwa)
    if par in DNI:
        klucz = {"kroki_dzien": "kroki"}.get(par, par)
        for d in baza.dni_zakres(db, od, do):
            v = d.get(klucz)
            if isinstance(v, (int, float)):
                punkty.append((d["dzien"], v, None, ""))
        if grupuj == "trening":
            grupuj = "dzien"
    elif par in ZDROWIE or zdrowie.jest_klucz(par):   # pełne archiwum zdrowia
        klucz = ZDROWIE[par][3] if par in ZDROWIE else par
        for d, p in zdrowie.zakres(db, od, do):
            v = p.get(klucz)
            if isinstance(v, (int, float)):
                punkty.append((d, v, None, ""))
        if grupuj == "trening":
            grupuj = "dzien"
    else:
        fn = PARAMETRY[par][3] if par in PARAMETRY else None
        archiwum._db()
        for r in db.execute("""SELECT a.id, a.dzien, a.typ, a.nazwa, a.dane, a.szczegoly, r.pelne FROM aktywnosci a
                               LEFT JOIN archiwum r ON r.id=a.id WHERE a.dzien BETWEEN ? AND ? ORDER BY a.start""", (od, do)):
            if sport != "wszystkie" and kategoria(r[2]) != sport:
                continue
            if fraza and fraza not in (r[3] or "").lower():
                continue
            if par in SILKA:
                if r[2] != "strength_training":
                    continue
                v = _wartosc_silki(baza.rozpakuj(r[5]), par, cw)
            else:
                j = baza.rozpakuj(r[4]) or {}
                if fn:
                    v = fn(j)
                    if v is None and r[6]:            # brak w liście → pełne szczegóły z archiwum (summaryDTO)
                        p = baza.rozpakuj(r[6]) or {}
                        v = fn({**(p.get("summaryDTO") or {}), **{k: x for k, x in j.items() if x not in (None, 0)}})
                else:                                 # surowy klucz Garmina (z listy albo ze szczegółów)
                    v = _plaskie(j).get(par)
                    if v is None and r[6]:
                        v = _plaskie(baza.rozpakuj(r[6]) or {}).get(par)
                    if v is None and r[6]:
                        v = (_plaskie((baza.rozpakuj(r[6]) or {}).get("summaryDTO") or {})).get(par)
            if f == "liczba":
                v = 1 if v is not None or par in ("", "liczba") else None
            if v is not None:
                punkty.append((r[1], v, r[0], r[3] or ""))
    if not punkty:
        return {"blad": f"brak danych: {etyk} ({sport}, {od}..{do})", "parametr": par}
    if grupuj == "trening":
        wiersze = [{"k": d, "x": _etykieta_x(d, "dzien"), "y": round(v, dz + 1), "n": 1, "id": aid, "nazwa": nz} for d, v, aid, nz in punkty]
    else:
        gr = defaultdict(list)
        for d, v, *_ in punkty:
            gr[_klucz_grupy(date.fromisoformat(d), grupuj)].append(v)
        wiersze = [{"k": k, "x": _etykieta_x(k, grupuj), "y": None if _agreguj(xs, f) is None else round(_agreguj(xs, f), dz + 1),
                    "n": len(xs)} for k, xs in sorted(gr.items())]
    ys = [w["y"] for w in wiersze if w["y"] is not None]
    trend = None
    if len(ys) >= 3:                                  # prosta regresja po kolejnych punktach
        xs = [i for i, w in enumerate(wiersze) if w["y"] is not None]
        mx, my = sum(xs) / len(xs), sum(ys) / len(ys)
        mian = sum((x - mx) ** 2 for x in xs)
        if mian:
            a = sum((x - mx) * (y - my) for x, y in zip(xs, ys)) / mian
            trend = {"na_punkt": round(a, dz + 2), "od": round(my - a * mx, dz + 1), "do": round(my + a * (len(wiersze) - 1 - mx), dz + 1)}
    return {"parametr": par, "etykieta": etyk, "jednostka": jedn, "dz": dz, "sport": sport, "grupuj": grupuj, "funkcja": f,
            "od": od, "do": do, "cwiczenie": cw or None, "wiersze": wiersze[-400:],
            "podsum": {"n": len(punkty), "srednia": round(sum(ys) / len(ys), dz + 1), "min": min(ys), "max": max(ys),
                       "pierwszy": ys[0], "ostatni": ys[-1]}, "trend": trend}


def dla_ai(w):
    """krótki tekst z wyniku (liczby do komentarza)"""
    if w.get("blad"):
        return w["blad"]
    p, t = w["podsum"], w.get("trend")
    nag = (f"{w['etykieta']} [{w['jednostka'] or '-'}], {w['sport']}, {w['od']}..{w['do']}, "
           f"{'każdy trening' if w['grupuj'] == 'trening' else w['funkcja'] + ' / ' + w['grupuj']}; "
           f"punktów {len(w['wiersze'])} (treningów/dni {p['n']}), średnia {p['srednia']}, min {p['min']}, max {p['max']}"
           + (f", trend {t['od']} → {t['do']}" if t else ""))
    wiersze = w["wiersze"]
    if len(wiersze) > 120:                            # dużo punktów: co n-ty + skrajne
        krok = len(wiersze) // 100 + 1
        wiersze = wiersze[::krok] + [wiersze[-1]]
    return nag + "\n" + "; ".join(f"{x['k']}{'' if w['grupuj'] == 'trening' else ' (n' + str(x['n']) + ')'}: {x['y']}" for x in wiersze)


_KATALOG = {"t": None, "tekst": ""}


def katalog(db):
    """lista parametrów dla Claude (z dostępnymi surowymi kluczami Garmina, liczona raz na godzinę)"""
    import time
    if _KATALOG["t"] and time.time() - _KATALOG["t"] < 3600:
        return _KATALOG["tekst"]
    licz = Counter()
    for (d,) in db.execute("SELECT dane FROM aktywnosci ORDER BY start DESC LIMIT 300"):
        licz.update(_plaskie(baza.rozpakuj(d) or {}).keys())
    surowe = [k for k, n in licz.most_common() if n >= 5 and not re.search(r"(Id|ID|Pk|Uuid|Timestamp|Time|Date|Gmt|Version)$", k)
              and k not in ("ownerId",)][:140]
    cw = Counter()
    for (s,) in db.execute("SELECT szczegoly FROM aktywnosci WHERE typ='strength_training' AND szczegoly IS NOT NULL ORDER BY start DESC LIMIT 80"):
        for x in (baza.rozpakuj(s) or {}).get("exerciseSets") or []:
            if x.get("setType") == "ACTIVE":
                c = (x.get("exercises") or [{}])[0] or {}
                cw[(c.get("name") or c.get("category") or "").lower()] += 1
    t = ("PARAMETRY DO ZESTAWIEŃ (zestawienia / wykres rodzaj \"zestawienie\"):\n"
         "• z treningów: " + ", ".join(f"{k} ({v[0]}{', ' + v[1] if v[1] else ''})" for k, v in PARAMETRY.items()) + "\n"
         "• siłka z serii (podaj cwiczenie = fragment nazwy z listy niżej; objetosc_kg bez ćwiczenia = cały trening): "
         + ", ".join(f"{k} ({v[0]})" for k, v in SILKA.items()) + "\n"
         "• z dni (zdrowie): " + ", ".join(f"{k} ({v[0]})" for k, v in DNI.items()) + ", "
         + ", ".join(f"{k} ({v[0]})" for k, v in ZDROWIE.items()) + " oraz każdy klucz z KLUCZY ZDROWIA\n"
         "• dowolny surowy klucz Garmina z podsumowania treningu (np. " + ", ".join(surowe) + ")\n"
         "• ćwiczenia siłowe w historii: " + ", ".join(k for k, _ in cw.most_common(40) if k))
    _KATALOG.update(t=time.time(), tekst=t)
    return t


def do_apki(w):
    """wynik zestawienia w kształcie do zapisu w wiadomości czatu (bez ciężkich pól)"""
    if w.get("blad"):
        return w
    return {k: w[k] for k in ("parametr", "etykieta", "jednostka", "dz", "sport", "grupuj", "funkcja", "od", "do", "cwiczenie",
                               "wiersze", "podsum", "trend")}
