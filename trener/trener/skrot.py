"""Skrócony zapis kroków treningu dla czatu: model pisze ~5× mniej znaków niż w JSON, więc zmiana jest gotowa szybciej.

R10min 110-145W; P20min 143-173W; 8x(P1min 115-125rpm "lekko"; O90s 125-155W); S10min 130-100W
C "Przysiad ze sztangą" SQUAT/BARBELL_BACK_SQUAT 4x8 60kg p120 t110 "RIR 2"; 3x(C "Plank" x45s p10; C "Pompki" x12)
"""
import re

LITERA = {"R": "rozgrzewka", "P": "praca", "O": "odpoczynek", "S": "schlodzenie", "W": "przerwa"}
RODZAJ = {v: k for k, v in LITERA.items()}

OPIS = """ZAPIS KROKÓW (pole "kroki" to jeden tekst; kroki rozdziela średnik):
- rower/bieg: litera R rozgrzewka, P praca, O odpoczynek, S schłodzenie + czas (10min, 90s) albo dystans (5km), potem cel:
  143-173W | 115-125rpm | 140-155bpm | 4:30-5:00/km | Z2 (strefa tętna) | nic; na końcu opcjonalnie "krótka uwaga".
- pętla: 8x(P1min 115-125rpm; O90s 125-155W)
- siłka: C "polska nazwa" KATEGORIA/NAZWA serie x powt. (4x8) albo na czas (3x45s), 60kg, p120 = przerwa s, t110 = przerwa do tętna,
  "uwaga"; np. C "Przysiad ze sztangą" SQUAT/BARBELL_BACK_SQUAT 4x8 60kg p120 "RIR 2". W superserii bez liczby serii: x12."""


class BladZapisu(ValueError):
    pass


def _l(x):
    return f"{round(float(x), 3):g}"


def _tempo(s):
    s = round(s)
    return f"{s // 60}:{s % 60:02d}"


def koduj(kroki, uwagi=True):
    w = []
    for k in kroki or []:
        r = k.get("rodzaj")
        op = (k.get("opis") or "").replace('"', "”").replace("\n", " ")
        if r == "powtorz":
            w.append(f"{int(k.get('razy') or 1)}x({koduj(k.get('kroki'), uwagi)})")
            continue
        if r == "cwiczenie":
            c = ['C "' + (k.get("nazwa") or "?").replace('"', "”") + '"']
            if k.get("garmin"):
                c.append(k["garmin"])
            c.append((str(k["serie"]) if k.get("serie") else "") + "x" + (f"{k['czas_s']}s" if k.get("czas_s") else str(k.get("powt") or 10)))
            c += [f"{k['kg']:g}kg"] if k.get("kg") else []
            c += [f"p{k['przerwa_s']}"] if k.get("przerwa_s") else []
            c += [f"t{k['przerwa_tetno']}"] if k.get("przerwa_tetno") else []
        else:
            cz = k.get("czas_min") or (k["czas_s"] / 60 if k.get("czas_s") else None)
            ile = (f"{_l(cz * 60)}s" if cz < 1 or cz * 60 % 60 and cz < 3 else f"{_l(cz)}min") if cz else \
                f"{_l(k['dystans_km'])}km" if k.get("dystans_km") else "lap"
            c = [RODZAJ.get(r, "P") + ile]
            cel, od, do = k.get("cel"), k.get("od"), k.get("do")
            if cel == "strefa_tetna" and k.get("strefa"):
                c.append(f"Z{k['strefa']}")
            elif cel == "strefa_mocy" and k.get("strefa"):
                c.append(f"Z{k['strefa']}W")
            elif od is not None and do is not None and cel in ("moc", "kadencja", "tetno", "tempo"):
                c.append(f"{_tempo(od)}-{_tempo(do)}/km" if cel == "tempo" else
                         f"{_l(od)}-{_l(do)}" + {"moc": "W", "kadencja": "rpm", "tetno": "bpm"}[cel])
        w.append(" ".join(c) + (f' "{op}"' if op and uwagi else ""))
    return "; ".join(w)


ZNAK = re.compile(r'\s*(?:(\d+)\s*[x×]\s*\(|(\))|([;\n])|"([^"]*)"|([^\s;()"]+))')
L = r"(\d+(?:[.,]\d+)?)"


def _f(x):
    x = float(x.replace(",", "."))
    return int(x) if x == int(x) else x


def _slowo(k, s):
    """dopisuje do kroku jedno słowo zapisu"""
    s = s.replace("–", "-").replace("×", "x")
    if k["rodzaj"] == "cwiczenie":
        if m := re.fullmatch(r"(\d+)?x(\d+)(s)?", s):
            if m[1]:
                k["serie"] = int(m[1])
            k["czas_s" if m[3] else "powt"] = int(m[2])
        elif m := re.fullmatch(L + "kg", s):
            k["kg"] = _f(m[1])
        elif m := re.fullmatch(r"p(\d+)s?", s):
            k["przerwa_s"] = int(m[1])
        elif m := re.fullmatch(r"t(\d+)", s):
            k["przerwa_tetno"] = int(m[1])
        elif re.fullmatch(r"[A-Z_]+/[A-Z0-9_]+", s):
            k["garmin"] = s
        else:
            raise BladZapisu(f"nie rozumiem „{s}” w ćwiczeniu {k.get('nazwa')}")
        return
    if m := re.fullmatch(L + "-" + L + "(W|rpm|bpm)", s):
        k.update(cel={"W": "moc", "rpm": "kadencja", "bpm": "tetno"}[m[3]], od=_f(m[1]), do=_f(m[2]))
    elif m := re.fullmatch(L + "(W|rpm|bpm)", s):                    # jedna liczba → wąskie widełki
        x = _f(m[1])
        k.update(cel={"W": "moc", "rpm": "kadencja", "bpm": "tetno"}[m[2]], od=x - 5, do=x + 5)
    elif m := re.fullmatch(r"(\d+):(\d\d)-(\d+):(\d\d)/km", s):
        k.update(cel="tempo", od=int(m[1]) * 60 + int(m[2]), do=int(m[3]) * 60 + int(m[4]))
    elif m := re.fullmatch(r"Z([1-7])(W)?", s):
        k.update(cel="strefa_mocy" if m[2] else "strefa_tetna", strefa=int(m[1]))
    else:
        raise BladZapisu(f"nie rozumiem „{s}”")


def dekoduj(tekst):
    """-> lista kroków (format `plan.kroki`); BladZapisu, gdy czegoś nie rozumie (nic nie zgaduje)"""
    stos, k, i = [[]], None, 0
    tekst = (tekst or "").strip()

    def koniec():
        nonlocal k
        if k is not None:
            if k["rodzaj"] == "cwiczenie" and not (k.get("nazwa") and (k.get("powt") or k.get("czas_s"))):
                raise BladZapisu(f"ćwiczenie bez nazwy albo powtórzeń: {k}")
            stos[-1].append(k)
        k = None
    while i < len(tekst):
        m = ZNAK.match(tekst, i)
        if not m:
            raise BladZapisu(f"nie rozumiem „{tekst[i:i + 20]}”")
        i = m.end()
        petla, zamk, sred, cyt, sl = m.groups()
        if petla:
            koniec()
            p = {"rodzaj": "powtorz", "razy": int(petla), "kroki": []}
            stos[-1].append(p)
            stos.append(p["kroki"])
        elif zamk:
            koniec()
            if len(stos) < 2 or not stos[-1]:
                raise BladZapisu("nawias bez pętli")
            stos.pop()
        elif sred:
            koniec()
        elif cyt is not None:
            if k is None:
                raise BladZapisu(f"uwaga bez kroku: {cyt}")
            if k["rodzaj"] == "cwiczenie" and "nazwa" not in k:
                k["nazwa"] = cyt
            elif cyt:
                k["opis"] = cyt
        elif k is None:
            if sl == "C":
                k = {"rodzaj": "cwiczenie"}
            elif n := re.fullmatch(r"([RPOSW])(?:" + L + "(min|s|km)|lap)", sl):
                k = {"rodzaj": LITERA[n[1]]}
                if n[2]:
                    x = _f(n[2])
                    k.update({"dystans_km": x} if n[3] == "km" else {"czas_min": x if n[3] == "min" else round(x / 60, 4)})
            else:
                raise BladZapisu(f"nie rozumiem kroku „{sl}”")
        else:
            _slowo(k, sl)
    koniec()
    if len(stos) != 1:
        raise BladZapisu("niezamknięta pętla")
    return stos[0]
