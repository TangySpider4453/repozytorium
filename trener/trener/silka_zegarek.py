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
import secrets
from datetime import date

from . import baza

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
    return {"id": w["id"], "d": w["dzien"], "t": (w["tytul"] or "Siłka")[:40],
            "c": zwarty(json.loads(w["kroki"] or "[]")), "inne": [x["id"] for x in wiersze[1:]]}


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
