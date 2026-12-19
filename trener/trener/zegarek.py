"""Wtyczka siłka → Garmin Connect: trening siłowy z ćwiczeniami (intervals.icu tego nie umie) + wpis w kalendarzu;
usuwanie TYLKO treningów ze znacznikiem. Od 17.12 (intervals = główny kalendarz) Trener wysyła do Garmina WYŁĄCZNIE
siłkę; rower i bieg idą na Garmina z intervals.icu („Upload planned workouts”)."""
import json
import logging
from datetime import date

from . import baza, budowa, config
from .garmin import api, wywolaj

log = logging.getLogger(__name__)


def nasz(g, workout_id):
    w = api(g, "GET", f"/workout-service/workout/{workout_id}")
    return w is not None and config.ZNACZNIK in (w.get("description") or ""), w


def usun(g, workout_id):
    """usuwa definicję treningu (Garmin zdejmuje go też z kalendarza) — tylko gdy ma znacznik apki"""
    if not workout_id:
        return True
    moj, w = nasz(g, workout_id)
    if w is None:
        return True                                   # już nie ma
    if not moj:
        log.warning("trening %s bez znacznika — NIE usuwam", workout_id)
        return False
    api(g, "DELETE", f"/workout-service/workout/{workout_id}")
    return True


def urzadzenie_rower(g, db):
    """deviceId licznika rowerowego (ustawienie `rower_urzadzenie`, domyślnie Edge 1050); zapamiętane w kv"""
    nazwa = (config.ustawienia().get("rower_urzadzenie") or "").strip()
    if not nazwa:
        return None
    zap = baza.kv(db, "rower_urzadzenie_id") or {}
    if zap.get("nazwa") == nazwa and zap.get("id"):
        return zap["id"]
    for d in api(g, "GET", "/device-service/deviceregistration/devices") or []:
        if nazwa.lower() == (d.get("productDisplayName") or d.get("displayName") or "").strip().lower():
            baza.ustaw_kv(db, "rower_urzadzenie_id", {"nazwa": nazwa, "id": d["deviceId"]})
            return d["deviceId"]
    log.warning("nie znalazłem urządzenia %r w Garmin Connect — rower pójdzie przez kalendarz", nazwa)
    return None


def wyslij(g, t, db=None):
    """t = wiersz planu (dict z kroki jako lista) → (workout_id, kalendarz_id).
    Rower: wysłanie na licznik + wpis w kalendarzu (ustawienie `rower_kalendarz`, domyślnie tak; bez niego tylko
    licznik, kalendarz_id = None). Reszta: wpis w kalendarzu Garmin Connect (idzie na zegarek)."""
    w = budowa.buduj(t)
    edge = urzadzenie_rower(g, db) if (db is not None and t.get("sport") == "rower") else None
    kal = not edge or config.ustawienia().get("rower_kalendarz", True)   # Antek 17.12: rower też w kalendarzu
    if edge and not kal:                              # bez daty w kalendarzu → data na początku nazwy
        w["workoutName"] = f"{t['dzien'][8:10]}.{t['dzien'][5:7]} {w['workoutName']}"[:48]
    r = wywolaj(g.upload_workout, w)
    wid = (r or {}).get("workoutId")
    if not wid:
        raise RuntimeError(f"Garmin nie zwrócił workoutId: {str(r)[:200]}")
    if edge:
        wywolaj(g.push_workout_to_device, wid, edge)
        if not kal:
            return wid, None
    s = wywolaj(g.schedule_workout, wid, t["dzien"])
    kid = (s or {}).get("workoutScheduleId") or (s or {}).get("id")
    return wid, kid


def synchronizuj_plan(g, db):
    """stan planu → Garmin: siłka 'nowy' wysyła (starą definicję najpierw zdejmuje), 'do_usuniecia' usuwa;
    reszta sportów zostaje tylko w planie/intervals ('w_apce'). -> lista opisów zmian"""
    zm = []
    for r in db.execute("SELECT * FROM plan WHERE stan IN ('do_usuniecia') ORDER BY dzien").fetchall():
        if usun(g, r["workout_id"]):
            db.execute("UPDATE plan SET stan='usuniety', zmieniono=? WHERE id=?", (baza.teraz(), r["id"]))
            zm.append(f"usunięty: {r['dzien']} {r['tytul']}")
        db.commit()
    for r in db.execute("SELECT * FROM plan WHERE stan IN ('nowy') ORDER BY dzien").fetchall():
        t = dict(r)
        if r["workout_id"] and not usun(g, r["workout_id"]):
            log.warning("stara definicja %s została w Garminie", r["workout_id"])
        if t["sport"] != "silka":                     # rower/bieg → Garmin przez intervals; odpoczynek tylko w apce
            db.execute("UPDATE plan SET stan='w_apce', workout_id=NULL, kalendarz_id=NULL WHERE id=?", (r["id"],))
            db.commit()
            continue
        t["kroki"] = json.loads(r["kroki"] or "[]")
        try:
            wid, kid = wyslij(g, t, db)
            db.execute("UPDATE plan SET stan='na_zegarku', workout_id=?, kalendarz_id=?, zmieniono=? WHERE id=?",
                       (wid, kid, baza.teraz(), r["id"]))
            zm.append(f"{'na Edge' if t['sport'] == 'rower' and not kid else 'na zegarek'}: {t['dzien']} {t['tytul']}")
        except Exception as ex:                       # zły plan nie może zatrzymać reszty
            log.exception("nie wysłano %s", t["tytul"])
            db.execute("UPDATE plan SET stan='blad', zmieniono=?, zrodlo=? WHERE id=?",
                       (baza.teraz(), f"błąd: {str(ex)[:200]}", r["id"]))
        db.commit()
    return zm



def usun_kopie_intervals(g, db):
    """intervals.icu wysyła do Garmina też siłkę — pustą (sam opis, bez ćwiczeń) obok naszej z ćwiczeniami.
    Kopia od intervals (consumerName „Intervals.icu Training”, siłka) jest usuwana; nasza zostaje. -> lista nazw"""
    lista = wywolaj(g.get_workouts, 0, 500) or []
    sprawdzone = set(baza.kv(db, "garmin_nie_intervals") or [])     # siłki już obejrzane, które nie są od intervals
    wyn = []
    for w in lista:
        wid = w.get("workoutId")
        if (w.get("sportType") or {}).get("sportTypeKey") != "strength_training" or wid in sprawdzone:
            continue
        kto = w.get("consumerName")
        if kto is None:
            pelny = api(g, "GET", f"/workout-service/workout/{wid}") or {}
            kto = pelny.get("consumerName") or ""
        if "intervals" in kto.lower():
            api(g, "DELETE", f"/workout-service/workout/{wid}")
            wyn.append(w.get("workoutName"))
        else:
            sprawdzone.add(wid)
    baza.ustaw_kv(db, "garmin_nie_intervals", sorted(sprawdzone)[-1000:])
    if wyn:
        log.info("usunięte puste siłki od intervals: %s", wyn)
    return wyn


def sprzataj(g, db):
    """Treningi apki schodzą z Garmina 2 dni po swoim dniu (zegarek ma limit treningów: „przekroczono limit…”);
    w apce zostają jako 'zdjety'. Do tego pilnuje, żeby każdy zaplanowany trening był w Garmin Connect — zniknięty
    (usunięty ręcznie albo przez Garmina) idzie ponownie. -> lista opisów"""
    from datetime import timedelta
    dzis = date.today()
    granica = (dzis - timedelta(days=2)).isoformat()
    zm = []
    try:
        zm += [f"pusta kopia siłki z intervals usunięta: {x}" for x in usun_kopie_intervals(g, db)]
    except Exception:
        log.exception("kopie siłki z intervals")
    for r in db.execute("SELECT * FROM plan WHERE stan='na_zegarku' AND workout_id IS NOT NULL AND dzien<=? ORDER BY dzien",
                        (granica,)).fetchall():
        try:
            if usun(g, r["workout_id"]):
                db.execute("UPDATE plan SET stan='zdjety', zmieniono=? WHERE id=?", (baza.teraz(), r["id"]))
                db.commit()
                zm.append(f"zdjęty z zegarka: {r['dzien']} {r['tytul']}")
        except Exception:
            log.exception("sprzątanie %s", r["workout_id"])
    przyszle = db.execute("SELECT id, workout_id FROM plan WHERE stan='na_zegarku' AND dzien>=?", (dzis.isoformat(),)).fetchall()
    if przyszle and config.ustawienia()["auto_zegarek"]:
        lista = wywolaj(g.get_workouts, 0, 500)
        if lista:                                     # pusta odpowiedź = błąd Garmina, nie „wszystko zniknęło”
            sa = {x.get("workoutId") for x in lista}
            braki = [r["id"] for r in przyszle if r["workout_id"] not in sa]
            for pid in braki:
                db.execute("UPDATE plan SET stan='nowy', workout_id=NULL, kalendarz_id=NULL WHERE id=?", (pid,))
            db.commit()
            if braki:
                log.warning("w Garmin Connect brakuje %d zaplanowanych treningów — wysyłam ponownie", len(braki))
                zm += synchronizuj_plan(g, db)
    if zm:
        log.info("%s", zm)
    return zm
