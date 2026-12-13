"""Pełne archiwum każdego treningu (prośba Antka 13.12): u siebie i na NAS-ie.

Na Pi (dane/archiwum/RRRR/):  <dzień>_<id>.fit.zip  — oryginalny plik z zegarka/licznika (wszystko, co nagrał)
W bazie (tabela `archiwum`):  pełne szczegóły aktywności z Garmina (get_activity: summaryDTO, wszystkie parametry),
                              przebieg sekunda po sekundzie trafia do `przebiegi` (przebieg.pobierz).
Na NAS (/mnt/nas/Raspberry/Trener/treningi/RRRR/): ten sam .fit.zip + <dzień>_<id>.json (lista + szczegóły + serie).

Uzupełnianie od najnowszych, porcjami w cyklu (Garmin nie lubi setek zapytań naraz). NAS niedostępny → plik czeka na
Pi i trafi na NAS przy następnym cyklu (kolumna `nas`)."""
import json
import logging
import os
import shutil
from pathlib import Path

from . import baza, config, przebieg
from .garmin import polacz, wywolaj

log = logging.getLogger(__name__)

KAT = config.DANE / "archiwum"
NAS = Path(os.environ.get("TRENER_NAS", "/mnt/nas/Raspberry"))
NAS_KAT = NAS / "Trener" / "treningi"
SCHEMAT = """CREATE TABLE IF NOT EXISTS archiwum (id INTEGER PRIMARY KEY, pelne BLOB, fit TEXT, nas TEXT, zrobiono TEXT,
    blad TEXT)"""


def _db():
    db = baza.polacz()
    db.execute(SCHEMAT)
    return db


def nas_jest():
    """NAS zamontowany (znacznik .nas jak w portalu) i da się pisać"""
    try:
        return (NAS / ".nas").exists() and os.access(NAS, os.W_OK)
    except OSError:
        return False


def pelne(db, aid):
    """pełne szczegóły z archiwum (dict) albo None"""
    db.execute(SCHEMAT)
    r = db.execute("SELECT pelne FROM archiwum WHERE id=?", (aid,)).fetchone()
    return baza.rozpakuj(r[0]) if r and r[0] else None


def _nazwa(dzien, aid):
    return f"{dzien}_{aid}"


def _na_nas(db, aid, dzien, typ):
    """kopiuje .fit.zip i .json na NAS; -> True gdy się udało"""
    if not nas_jest():
        return False
    rok = dzien[:4]
    cel = NAS_KAT / rok
    cel.mkdir(parents=True, exist_ok=True)
    fit = KAT / rok / (_nazwa(dzien, aid) + ".fit.zip")
    if fit.is_file():
        shutil.copyfile(fit, cel / fit.name)
    r = db.execute("SELECT a.dane, a.szczegoly, r.pelne FROM aktywnosci a LEFT JOIN archiwum r ON r.id=a.id WHERE a.id=?",
                   (aid,)).fetchone()
    j = {"id": aid, "dzien": dzien, "typ": typ, "lista": baza.rozpakuj(r[0]), "szczegoly": baza.rozpakuj(r[2]) if r[2] else None,
         "serie": baza.rozpakuj(r[1]) if r[1] else None}
    tmp = cel / (_nazwa(dzien, aid) + ".json.tmp")
    tmp.write_text(json.dumps(j, ensure_ascii=False), encoding="utf-8")
    os.replace(tmp, cel / (_nazwa(dzien, aid) + ".json"))
    return True


def archiwizuj(g, db, aid, dzien, typ):
    """pełna kopia jednej aktywności; błędy pojedynczych części nie zatrzymują reszty"""
    db.execute(SCHEMAT)
    stan = db.execute("SELECT pelne, fit, nas FROM archiwum WHERE id=?", (aid,)).fetchone()
    pel, fit, nas = (stan[0], stan[1], stan[2]) if stan else (None, None, None)
    bledy = []
    if not pel:
        try:
            d = wywolaj(g.get_activity, aid)
            pel = baza.pakuj(d or {})                 # 404 = Garmin nie ma szczegółów: nie pytaj w kółko
        except Exception as ex:
            bledy.append(f"szczegóły: {ex}"[:120])
    if not fit:
        try:
            z = wywolaj(g.download_activity, aid, dl_fmt=g.ActivityDownloadFormat.ORIGINAL)
            if z:
                p = KAT / dzien[:4] / (_nazwa(dzien, aid) + ".fit.zip")
                p.parent.mkdir(parents=True, exist_ok=True)
                p.with_suffix(".tmp").write_bytes(z)
                os.replace(p.with_suffix(".tmp"), p)
                fit = str(p.relative_to(config.DANE))
            else:
                fit = "brak"                           # np. aktywność wpisana ręcznie: nie ma pliku
        except Exception as ex:
            bledy.append(f"fit: {ex}"[:120])
    if typ != "strength_training":
        try:
            przebieg.pobierz(db, aid, g)              # zapisuje się w tabeli `przebiegi`
        except Exception as ex:
            bledy.append(f"przebieg: {ex}"[:120])
    db.execute("INSERT OR REPLACE INTO archiwum (id, pelne, fit, nas, zrobiono, blad) VALUES (?,?,?,?,?,?)",
               (aid, pel, fit, nas, baza.teraz(), "; ".join(bledy) or None))
    db.commit()
    if not nas:
        try:
            if _na_nas(db, aid, dzien, typ):
                db.execute("UPDATE archiwum SET nas=? WHERE id=?", (baza.teraz(), aid))
                db.commit()
        except OSError as ex:
            log.info("archiwum %s na NAS: %s", aid, ex)
    return not bledy


def uzupelnij(g=None, ile=25):
    """porcja brakujących (od najnowszych) + zaległe kopie na NAS; -> ile zarchiwizowano"""
    db = _db()
    brak = db.execute("""SELECT a.id, a.dzien, a.typ FROM aktywnosci a LEFT JOIN archiwum r ON r.id=a.id
                         WHERE r.id IS NULL OR r.pelne IS NULL OR r.fit IS NULL
                         ORDER BY r.zrobiono IS NOT NULL, a.start DESC LIMIT ?""", (ile,)).fetchall()
    # nieudane próby nie blokują kolejki: najpierw nigdy nie próbowane, powtórki po nich
    n = 0
    if brak:
        g = g or polacz()
        for aid, dzien, typ in brak:
            if archiwizuj(g, db, aid, dzien, typ):
                n += 1
    if nas_jest():                                   # zaległe kopie na NAS (np. NAS był wyłączony)
        for aid, dzien, typ in db.execute("""SELECT a.id, a.dzien, a.typ FROM archiwum r JOIN aktywnosci a ON a.id=r.id
                                             WHERE r.nas IS NULL LIMIT 200""").fetchall():
            try:
                if _na_nas(db, aid, dzien, typ):
                    db.execute("UPDATE archiwum SET nas=? WHERE id=?", (baza.teraz(), aid))
            except OSError as ex:
                log.info("archiwum %s na NAS: %s", aid, ex)
                break
        db.commit()
    return n


def stan(db):
    db.execute(SCHEMAT)
    w = db.execute("""SELECT COUNT(*), SUM(r.pelne IS NOT NULL), SUM(r.fit IS NOT NULL), SUM(r.nas IS NOT NULL)
                      FROM aktywnosci a LEFT JOIN archiwum r ON r.id=a.id""").fetchone()
    return {"aktywnosci": w[0], "szczegoly": w[1] or 0, "fit": w[2] or 0, "nas": w[3] or 0, "nas_dostepny": nas_jest()}
