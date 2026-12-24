"""Webapka Trener: Flask na 127.0.0.1:8095, na zewnątrz tylko przez `tailscale serve` (HTTPS w tailnecie).
Długie rzeczy (czat, plan, analiza, sync) idą w wątku jako zadanie; front odpytuje /api/zadanie/<id>."""
import hashlib
import json
import logging
import secrets
import threading
import traceback
from datetime import date, datetime, timedelta

from flask import Flask, abort, jsonify, request, send_from_directory

from . import baza, budowa, config, dane, kontekst, plan, powiadom, szacunek, tierlista

log = logging.getLogger(__name__)
app = Flask(__name__, static_folder=None)


def db():
    return baza.polacz()


# ---------------------------------------------------------------- dostęp
# Z internetu (Tailscale Funnel: nagłówek Tailscale-Funnel-Request dokłada tailscaled, klient go nie usunie) — tylko
# zapamiętane urządzenia (losowy klucz w ciasteczku, w bazie tylko jego sha256). Z tailnetu / lokalnie — wolno, a
# urządzenie dostaje klucz automatycznie („zapamiętaj”), więc potem działa też bez Tailscale.
CIASTKO = "trener_klucz"
ROK = 400 * 86400


def _z_internetu():
    return bool(request.headers.get("Tailscale-Funnel-Request"))


def _h(k):
    return hashlib.sha256(k.encode()).hexdigest()


def _sesja():
    k = request.cookies.get(CIASTKO)
    if not k or len(k) > 100:
        return None
    d = db()
    r = d.execute("SELECT hash, ostatnio FROM urzadzenia WHERE hash=?", (_h(k),)).fetchone()
    if r and (r["ostatnio"] or "")[:10] != baza.teraz()[:10]:
        d.execute("UPDATE urzadzenia SET ostatnio=? WHERE hash=?", (baza.teraz(), r["hash"]))
        d.commit()
    return r


KOD_ZNAKI = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"


def nowy_kod(minuty=15):
    """jednorazowy kod parowania (Claude/Antek: python -m trener kod); w bazie tylko hash"""
    k = "".join(secrets.choice(KOD_ZNAKI) for _ in range(8))
    d = baza.polacz()
    baza.ustaw_kv(d, "parowanie", {"hash": _h(k), "wygasa": (datetime.now() + timedelta(minutes=minuty)).isoformat(),
                                    "proby": 0})
    return k


def _zapamietaj(r):
    k = secrets.token_urlsafe(32)
    d = db()
    d.execute("INSERT INTO urzadzenia VALUES (?,?,?,?)", (_h(k), (request.headers.get("User-Agent") or "")[:120],
                                                          baza.teraz(), baza.teraz()))
    d.commit()
    r.set_cookie(CIASTKO, k, max_age=ROK, secure=True, httponly=True, samesite="Lax", path="/")


# Hasło: to samo co do portalu (skrót tylko w ~/portal/dane/dostep.json, zmiana komendą portal-haslo). Logowanie tu
# daje też ciasteczko portalu (portal_sesja) — ten sam adres *.ts.net, port 8443 to portal przez Funnel — a portal
# przyjmuje trener_klucz, więc przełączanie apka <-> panel jest bez ponownego logowania.
PROBY = {}
PROBY_LOCK = threading.Lock()


def _portal_dostep():
    from pathlib import Path
    try:
        return json.loads((Path.home() / "portal" / "dane" / "dostep.json").read_text(encoding="utf-8"))
    except (OSError, ValueError):
        return None


def _portal_podpis(d):
    from itsdangerous import URLSafeTimedSerializer
    return URLSafeTimedSerializer(d["klucz"], salt="portal-sesja")


def _portal_sesja():
    from itsdangerous import BadData
    tok, d = request.cookies.get("portal_sesja"), None
    if not tok or not (d := _portal_dostep()):
        return False
    try:
        return _portal_podpis(d).loads(tok, max_age=365 * 86400).get("w") == d.get("wersja", 1)
    except BadData:
        return False


def _ip():
    if _z_internetu():
        return (request.headers.get("X-Forwarded-For") or "").split(",")[-1].strip() or "funnel"
    return request.remote_addr or "?"


@app.route("/api/logowanie", methods=["POST"])
def api_logowanie():
    import time
    import unicodedata
    from werkzeug.security import check_password_hash
    d = _portal_dostep()
    if not d:
        return jsonify({"blad": "Hasło nie jest ustawione (portal-haslo na Pi)"}), 503
    ip, t = _ip(), time.time()
    with PROBY_LOCK:
        p = PROBY[ip] = [x for x in PROBY.get(ip, []) if x > t - 300]
        if len(p) >= 5:
            return jsonify({"blad": f"Za dużo złych haseł. Spróbuj za {int(300 - (t - p[0])) // 60 + 1} min."}), 429
    haslo = unicodedata.normalize("NFKC", str((request.get_json(silent=True) or {}).get("haslo") or "")).strip()
    if not (0 < len(haslo) <= 200 and check_password_hash(d["hash"], haslo)):
        with PROBY_LOCK:
            PROBY.setdefault(ip, []).append(t)
        log.warning("logowanie: złe hasło z %s", ip)
        time.sleep(1)
        return jsonify({"blad": "Złe hasło"}), 401
    with PROBY_LOCK:
        PROBY.pop(ip, None)
    log.info("logowanie: ok z %s", ip)
    r = jsonify({"ok": True})
    _zapamietaj(r)
    r.set_cookie("portal_sesja", _portal_podpis(d).dumps({"w": d.get("wersja", 1)}), max_age=365 * 86400,
                 secure=True, httponly=True, samesite="Lax", path="/")
    return r


@app.route("/api/paruj", methods=["POST"])
def api_paruj():
    d = db()
    p = baza.kv(d, "parowanie")
    kod = str((request.get_json(silent=True) or {}).get("kod") or "").upper().replace(" ", "").replace("-", "")[:20]
    if not p or p["wygasa"] < datetime.now().isoformat() or p["proby"] >= 5:
        return jsonify({"blad": "Kod wygasł albo go nie ma — poproś o nowy"}), 403
    if not secrets.compare_digest(_h(kod), p["hash"]):
        p["proby"] += 1
        baza.ustaw_kv(d, "parowanie", p)
        return jsonify({"blad": f"Zły kod (zostało prób: {5 - p['proby']})"}), 403
    baza.ustaw_kv(d, "parowanie", None)              # jednorazowy
    r = jsonify({"ok": True})
    _zapamietaj(r)
    return r


def _zegarek():
    return request.path.startswith("/api/zegarek/")


@app.before_request
def dostep():
    if _zegarek():
        # apka na zegarku: ZAWSZE token w nagłówku (też z tailnetu), ciasteczka nie liczą się
        import time
        from . import silka_zegarek
        ip, t = _ip(), time.time()
        with PROBY_LOCK:
            p = PROBY[ip] = [x for x in PROBY.get(ip, []) if x > t - 300]
            if len(p) >= 5:
                return jsonify({"blad": "za duzo prob"}), 429
        if not silka_zegarek.token_ok(db(), request.headers.get("Authorization")):
            with PROBY_LOCK:
                PROBY.setdefault(ip, []).append(t)
            log.warning("zegarek: zły token z %s", ip)
            return jsonify({"blad": "token"}), 401
        return None
    if not request.path.startswith("/api/") or request.path in ("/api/paruj", "/api/logowanie"):
        return None                                   # strona/ikony/sw bez danych — publiczne
    if _z_internetu() and not _sesja() and not _portal_sesja():
        return jsonify({"blad": "niezapamietane"}), 401
    return None


@app.after_request
def bez_cache(r):
    if request.path.startswith("/api/"):
        if not request.path.startswith("/api/waga/plik/"):
            r.headers["Cache-Control"] = "no-store"
        if request.path in ("/api/paruj", "/api/logowanie") or _zegarek():
            pass                                      # zegarek nie dostaje ciasteczek urządzenia
        elif not _z_internetu() and not _sesja():     # tailnet/lokalnie: zapamiętaj urządzenie
            _zapamietaj(r)
        elif request.cookies.get(CIASTKO):            # przedłużenie ważności
            r.set_cookie(CIASTKO, request.cookies[CIASTKO], max_age=ROK, secure=True, httponly=True, samesite="Lax", path="/")
    return r


@app.route("/api/urzadzenia", methods=["GET", "POST"])
def api_urzadzenia():
    d = db()
    if request.method == "POST":                      # odwołaj wszystkie poza bieżącym
        k = request.cookies.get(CIASTKO) or ""
        d.execute("DELETE FROM urzadzenia WHERE hash != ?", (_h(k),))
        d.commit()
    return jsonify([{"opis": r["opis"], "dodano": r["dodano"], "ostatnio": r["ostatnio"]}
                    for r in d.execute("SELECT * FROM urzadzenia ORDER BY ostatnio DESC")])


# ---------------------------------------------------------------- apka siłowa na zegarku (token, bez ciasteczek)
@app.route("/api/zegarek/silka")
def api_zegarek_silka():
    from . import silka_zegarek
    d = db()
    pid = request.args.get("id", type=int)
    if pid is None and not request.args.get("dzien"):
        p = silka_zegarek.stan_dnia(d)              # dziś: pierwsza niezrobiona siłka albo powód, czemu brak
    else:
        p = silka_zegarek.plan(d, request.args.get("dzien") or None, pid) or {"brak": 1, "nast": silka_zegarek.nastepna(d)}
    return app.response_class(json.dumps(p, ensure_ascii=False, separators=(",", ":")),
                              mimetype="application/json")


@app.route("/api/zegarek/rekordy")
def api_zegarek_rekordy():
    from . import rekordy
    return app.response_class(json.dumps(rekordy.dla_zegarka(db()), ensure_ascii=False, separators=(",", ":")),
                              mimetype="application/json")


@app.route("/api/rekordy")
def api_rekordy():
    from . import rekordy
    return jsonify(rekordy.wszystkie(db()))


@app.route("/api/zegarek/trening")
def api_zegarek_trening():
    from . import silka_zegarek
    t = silka_zegarek.trening(db(), request.args.get("id", type=int))
    if not t:
        return jsonify({"blad": "brak"}), 404
    return app.response_class(json.dumps(t, ensure_ascii=False, separators=(",", ":")), mimetype="application/json")


@app.route("/api/zegarek/kalendarz")
def api_zegarek_kalendarz():
    from . import silka_zegarek
    return app.response_class(json.dumps(silka_zegarek.kalendarz(db()), ensure_ascii=False, separators=(",", ":")),
                              mimetype="application/json")


@app.route("/api/zegarek/wynik", methods=["POST"])
def api_zegarek_wynik():
    from . import silka_zegarek
    try:
        nid, nowy = silka_zegarek.zapisz_wynik(db(), request.get_data(cache=False, as_text=True))
    except (ValueError, TypeError) as ex:
        return jsonify({"blad": str(ex)[:100]}), 400
    log.info("zegarek: wynik %s (%s)", nid, "nowy" if nowy else "powtórka")
    return jsonify({"ok": 1, "id": nid})


@app.route("/api/zegarek/surowe", methods=["POST"])
def api_zegarek_surowe():
    """surowe dane akcelerometru jednej serii (tryb debug w apce) do strojenia licznika powtórzeń"""
    from . import silka_zegarek
    try:
        plik = silka_zegarek.zapisz_surowe(request.get_data(cache=False, as_text=True))
    except (ValueError, TypeError) as ex:
        return jsonify({"blad": str(ex)[:100]}), 400
    return jsonify({"ok": 1, "plik": plik})


# ---------------------------------------------------------------- statyczne
@app.route("/")
def index():
    # wersja w adresach CSS/JS: iPhone (apka z ekranu głównego) nie trzyma wtedy starych plików
    html = (config.STATIC / "index.html").read_text(encoding="utf-8")
    for f in ("styl.css", "app.js"):
        v = int((config.STATIC / f).stat().st_mtime)
        html = html.replace(f'"/{f}"', f'"/{f}?v={v}"')
    html = html.replace("<head>", f'<head>\n<meta name="wersja" content="{_wersja()}">', 1)
    r = app.response_class(html, mimetype="text/html")
    r.headers["Cache-Control"] = "no-store"
    return r


def _wersja():
    return str(max(int((config.STATIC / f).stat().st_mtime) for f in ("index.html", "styl.css", "app.js")))


@app.route("/wersja")
def wersja():
    # apka sprawdza to co chwilę: inna wersja = przeładuj się sama (bez zamykania z ekranu głównego)
    r = app.response_class(_wersja(), mimetype="text/plain")
    r.headers["Cache-Control"] = "no-store"
    return r


@app.route("/sw.js")
def sw():
    r = send_from_directory(config.STATIC, "sw.js")
    r.headers["Service-Worker-Allowed"] = "/"
    r.headers["Cache-Control"] = "no-cache"
    return r


@app.route("/<path:p>")
def plik(p):
    if p.startswith("api/"):
        abort(404)
    return send_from_directory(config.STATIC, p)


# ---------------------------------------------------------------- zadania w tle
NA_ZYWO = {}                                      # id zadania czatu → to, co trener właśnie pisze (tylko w pamięci)


def zadanie(rodzaj, fn, *a, **kw):
    d = db()
    zid = d.execute("INSERT INTO zadania (rodzaj, stan, utworzono) VALUES (?, 'trwa', ?)", (rodzaj, baza.teraz())).lastrowid
    d.commit()

    def run():
        dd = db()
        try:
            w = fn(*a, **kw)
            dd.execute("UPDATE zadania SET stan='ok', wynik=?, zakonczono=? WHERE id=?",
                       (json.dumps(w, ensure_ascii=False, default=str)[:20000], baza.teraz(), zid))
        except Exception as ex:
            log.error("zadanie %s: %s", rodzaj, traceback.format_exc())
            dd.execute("UPDATE zadania SET stan='blad', wynik=?, zakonczono=? WHERE id=?",
                       (json.dumps(str(ex)[:500], ensure_ascii=False), baza.teraz(), zid))
        dd.commit()
    threading.Thread(target=run, daemon=True).start()
    return zid


@app.route("/api/zadanie/<int:zid>")
def api_zadanie(zid):
    r = db().execute("SELECT * FROM zadania WHERE id=?", (zid,)).fetchone()
    if not r:
        abort(404)
    return jsonify({"stan": r["stan"], "wynik": json.loads(r["wynik"]) if r["wynik"] else None,
                    "zywo": NA_ZYWO.get(zid),
                    "postep": (baza.kv(db(), "postep") or {}).get("tekst", "")})


@app.route("/api/wersja")
def api_wersja():
    """Tani odcisk danych: apka odpytuje co minutę (częściej, gdy trener pracuje) i odświeża tylko, gdy coś się zmieniło."""
    d = db()
    od = (date.today() - timedelta(days=14)).isoformat()
    h = hashlib.sha1()
    for q, a in [("SELECT group_concat(id||':'||ifnull(stan,'')||':'||ifnull(hash,'')||':'||ifnull(zmieniono,''), ',') "
                  "FROM (SELECT * FROM plan WHERE dzien>=? ORDER BY id)", (od,)),
                 ("SELECT max(id) FROM aktywnosci", ()), ("SELECT max(id) FROM analizy", ()),
                 ("SELECT count(*)||':'||ifnull(max(id),0)||':'||ifnull(sum(gram),0) FROM jedzenie WHERE dzien>=?", (od,)),
                 ("SELECT group_concat(klucz||'='||wartosc, '|') FROM (SELECT * FROM kv WHERE klucz NOT IN "
                  "('postep','historia_postep','parowanie','adres_apki') ORDER BY klucz)", ())]:
        try:
            h.update(str(d.execute(q, a).fetchone()[0]).encode())
        except Exception:                       # np. brak tabeli jedzenia na świeżej bazie
            pass
    return jsonify({"czat": d.execute("SELECT ifnull(max(id),0)||':'||ifnull(sum(length(zmiany)),0)||':'||ifnull(sum(zmiany LIKE '%\"trwa\"%'),0) FROM czat").fetchone()[0],
                    "dane": h.hexdigest()[:16],
                    "trwa": d.execute("SELECT count(*) FROM zadania WHERE stan='trwa' AND utworzono>=?",
                                      ((datetime.now() - timedelta(minutes=20)).strftime("%Y-%m-%dT%H:%M:%S"),)).fetchone()[0]})


@app.route("/api/akcja", methods=["POST"])
def api_akcja():
    b = request.get_json(silent=True) or {}
    r = b.get("rodzaj")
    if r == "sync":
        from .cykl import cykl
        return jsonify(zadanie("sync", lambda: cykl() or "ok"))
    if r == "plan":
        from .cykl import przeplanuj
        return jsonify(zadanie("plan", przeplanuj, "ręcznie z apki", b.get("prosba", "")))
    if r == "makrocykl":
        from .cel import zbuduj
        from .cykl import przeplanuj
        return jsonify(zadanie("makrocykl", lambda: (zbuduj(b.get("prosba", "")), przeplanuj("nowy makrocykl"))[0]))
    if r == "badania":
        from .badania import zbadaj
        from .cel import zbuduj
        from .cykl import przeplanuj
        return jsonify(zadanie("badania", lambda: (zbadaj(prosba=b.get("prosba", "")), zbuduj(b.get("prosba", "")),
                                                   przeplanuj("nowe źródła"))[0]))
    if r == "propozycja":                     # decyzja Antka: duża zmiana planu po ocenie snu
        def decyzja():
            from .plan import zdecyduj
            d = db()
            zm = zdecyduj(d, bool(b.get("zmien")), "przycisk w apce")
            if zm:
                from . import kalendarz
                kalendarz.po_zmianie(d)
            return zm or "bez zmian"
        return jsonify(zadanie("plan", decyzja))
    if r == "analiza":
        from .analiza import analizuj
        return jsonify(zadanie("analiza", analizuj, b.get("typ", "rano"), True))
    abort(400)


# ---------------------------------------------------------------- dane
def _masa():
    try:
        from . import dieta
        return dieta.sklad_ciala().get("masa")
    except Exception:
        return None


def _plan(d, od, do):
    wyn = []
    for r in d.execute("SELECT * FROM plan WHERE dzien BETWEEN ? AND ? AND stan NOT IN ('usuniety','do_usuniecia') "
                       "ORDER BY dzien, id", (od, do)):
        t = dict(r)
        t["kroki"] = json.loads(t["kroki"] or "[]")
        t["min"] = budowa.czas_min(t) if t["sport"] != "odpoczynek" else 0
        try:
            t["szac"] = szacunek.trening(d, t, _masa())
        except Exception:
            log.exception("szacunek planu %s", t.get("id"))
        wyn.append(t)
    return wyn


@app.route("/api/dzis")
def api_dzis():
    d = db()
    dzis = date.today()
    dni = baza.dni_zakres(d, (dzis - timedelta(days=29)).isoformat(), dzis.isoformat())
    ost = d.execute("SELECT id, rodzaj, dzien, utworzono, tytul, dane, przeczytano FROM analizy ORDER BY id DESC LIMIT 1").fetchone()
    zrobione, sporty = set(), {}            # sporty: dzień → {rower: 1, silka: 2…} (ile aktywności danej kategorii)
    ids = {}                                # dzień → {rower: [id aktywności…]} — zrobiony trening w planie otwiera dane
    for aid, dz, typ in d.execute("SELECT id, dzien, typ FROM aktywnosci WHERE dzien >= ? ORDER BY id", ((dzis - timedelta(days=7)).isoformat(),)):
        zrobione.add(dz)
        k = kontekst.kategoria(typ)
        sporty.setdefault(dz, {})[k] = sporty.get(dz, {}).get(k, 0) + 1
        ids.setdefault(dz, {}).setdefault(k, []).append(aid)
    return jsonify({
        "dzis": dzis.isoformat(), "dni": dni,
        "analiza": dict(ost, dane=json.loads(ost["dane"])) if ost else None,
        "plan": _plan(d, dzis.isoformat(), (dzis + timedelta(days=2)).isoformat()), "progi": _progi_wykres(d),
        "propozycja": plan.propozycja(d), "do_oceny": tierlista.do_oceny(d),
        "zrobione_dni": sorted(zrobione), "zrobione_sporty": sporty, "zrobione_id": ids,
        "ostatni_sync": baza.kv(d, "ostatni_sync"), "historia": baza.kv(d, "historia_postep"),
        "ustawienia_puste": not config.ustawienia().get("start_gotowy")})


@app.route("/api/dni")
def api_dni():
    od = request.args.get("od") or (date.today() - timedelta(days=90)).isoformat()
    do = request.args.get("do") or date.today().isoformat()
    return jsonify(baza.dni_zakres(db(), od, do))


@app.route("/api/agregaty")
def api_agregaty():
    """per tydzień/miesiąc dla wykresów: godziny per sport, obciążenie, sen, HRV, RHR"""
    okres = request.args.get("okres", "tydzien")
    d = db()
    from collections import defaultdict
    from statistics import mean
    klucz = (lambda x: (x - timedelta(days=x.weekday())).isoformat()) if okres == "tydzien" else (lambda x: x.isoformat()[:7])
    g = defaultdict(lambda: {"h": defaultdict(float), "km": defaultdict(float), "obc": 0.0, "sen": [], "hrv": [], "rhr": [],
                             "vo2": []})
    for r in d.execute("SELECT dzien, typ, dane FROM aktywnosci"):
        j = baza.rozpakuj(r[2]) or {}
        x = g[klucz(date.fromisoformat(r[0]))]
        k = kontekst.kategoria(r[1])
        x["h"][k] += (j.get("duration") or 0) / 3600
        x["km"][k] += (j.get("distance") or 0) / 1000
        x["obc"] += j.get("activityTrainingLoad") or 0
    for r in d.execute("SELECT dzien, dane FROM dni"):
        w = json.loads(r[1])
        x = g[klucz(date.fromisoformat(r[0]))]
        for a, b in (("sen", "sen_h"), ("hrv", "hrv"), ("rhr", "tetno_spocz"), ("vo2", "vo2_rower")):
            if w.get(b):
                x[a].append(w[b])
    sr = lambda xs: round(mean(xs), 1) if xs else None   # noqa: E731
    return jsonify([{"okres": k, "h": {s: round(v, 1) for s, v in x["h"].items()}, "km": {s: round(v) for s, v in x["km"].items()},
                     "obc": round(x["obc"]), "sen": sr(x["sen"]), "hrv": sr(x["hrv"]), "rhr": sr(x["rhr"]), "vo2": sr(x["vo2"])}
                    for k, x in sorted(g.items())])


@app.route("/api/aktywnosci")
def api_aktywnosci():
    d = db()
    lim = min(int(request.args.get("limit", 50)), 500)
    off = int(request.args.get("offset", 0))
    typ = request.args.get("sport")
    rows = d.execute("SELECT typ, dane FROM aktywnosci ORDER BY start DESC LIMIT ? OFFSET ?", (lim * 4 if typ else lim, off)).fetchall()
    w = [kontekst.dane.streszczenie_aktywnosci(baza.rozpakuj(r[1]) or {}) for r in rows
         if not typ or kontekst.kategoria(r[0]) == typ]
    return jsonify(w[:lim])


@app.route("/api/aktywnosc/<int:aid>")
def api_aktywnosc(aid):
    r = db().execute("SELECT * FROM aktywnosci WHERE id=?", (aid,)).fetchone()
    if not r:
        abort(404)
    s = kontekst.dane.streszczenie_aktywnosci(baza.rozpakuj(r["dane"]) or {})
    if r["szczegoly"]:
        s["cwiczenia"] = kontekst.cwiczenia_silki(baza.rozpakuj(r["szczegoly"]))
    s["dzien_slownie"] = kontekst.slownie(r["dzien"])
    s["progi"] = _progi_wykres(db())
    s["wiecej"] = dane.statystyki_pelne(baza.rozpakuj(r["dane"]) or {})
    return jsonify(s)


@app.route("/api/aktywnosc/<int:aid>/przebieg")
def api_przebieg(aid):
    """przebieg do wykresów (pobierany z Garmina przy pierwszym otwarciu, potem z bazy)"""
    from . import przebieg
    d = db()
    if not d.execute("SELECT 1 FROM aktywnosci WHERE id=?", (aid,)).fetchone():
        abort(404)
    try:
        p = przebieg.pobierz(d, aid)
    except Exception as ex:
        log.exception("przebieg %s", aid)
        return jsonify({"blad": f"{type(ex).__name__}: {ex}"[:200]}), 502
    if not p:
        return jsonify({"t": []})
    f = lambda k: float(request.args[k]) if request.args.get(k) not in (None, "") else None
    w = przebieg.wycinek(p, f("od"), f("do"), int(request.args.get("n") or 600))
    w["okrazenia"] = p.get("okrazenia") or []
    w["koniec"] = p["t"][-1] if p["t"] else 0
    return jsonify(w)


@app.route("/api/doba/<d>")
def api_doba(d):
    """przebieg doby z archiwum zdrowia (tętno, stres, Body Battery, oddech, HRV, SpO2, kroki, fazy snu)"""
    from . import zdrowie
    try:
        date.fromisoformat(d)
        f = lambda k: float(request.args[k]) if request.args.get(k) not in (None, "") else None
        od, do = f("od_h"), f("do_h")
    except ValueError:
        abort(400)
    dl = (do if do is not None else 24) - (od if od is not None else 0)
    return jsonify(zdrowie.siatka(db(), d, od, do, 120 if dl <= 6 else 180 if dl <= 12 else 300))


@app.route("/api/plan/<int:pid>")
def api_plan_jeden(pid):
    d = db()
    r = d.execute("SELECT dzien FROM plan WHERE id=?", (pid,)).fetchone()
    if not r:
        abort(404)
    t = next((x for x in _plan(d, r[0], r[0]) if x["id"] == pid), None)
    if not t:
        abort(404)
    t["dzien_slownie"] = kontekst.slownie(r[0])
    t["progi"] = _progi_wykres(d)
    return jsonify(t)


@app.route("/api/plan/<int:pid>/zwo")
def api_plan_zwo(pid):
    """plik .zwo (Zwift / MyWhoosh) dla treningu rowerowego"""
    from urllib.parse import quote
    from . import cel, zwo
    d = db()
    r = d.execute("SELECT * FROM plan WHERE id=?", (pid,)).fetchone()
    if not r or r["sport"] != "rower":
        abort(404)
    t = dict(r)
    t["kroki"] = json.loads(t["kroki"] or "[]")
    tresc = zwo.buduj(t, cel.ftp(d))
    nazwa = f"{t['dzien']} {t['tytul']}.zwo".replace("/", "-")
    odp = app.response_class(tresc, mimetype="application/xml")
    odp.headers["Content-Disposition"] = f"attachment; filename=\"trening-{pid}.zwo\"; filename*=UTF-8''{quote(nazwa)}"
    return odp


@app.route("/api/plan")
def api_plan():
    dzis = date.today()
    od = request.args.get("od") or (dzis - timedelta(days=7)).isoformat()
    do = request.args.get("do") or (dzis + timedelta(days=14)).isoformat()
    d = db()
    zrobione = {}
    for r in d.execute("SELECT dzien, typ, nazwa, dane FROM aktywnosci WHERE dzien BETWEEN ? AND ?", (od, do)):
        zrobione.setdefault(r[0], []).append(kontekst.dane.streszczenie_aktywnosci(baza.rozpakuj(r[3]) or {}))
    return jsonify({"plan": _plan(d, od, do), "zrobione": zrobione, "dzis": dzis.isoformat(), "propozycja": plan.propozycja(d),
                    "progi": _progi_wykres(d)})


def _progi_wykres(d):
    """progi do wysokości bloczków na wykresie treningu (FTP, tętno progowe, tempo progowe)"""
    s = baza.kv(d, "strefy", {}) or {}
    lt = (s.get("prog_mleczanowy") or {}).get("speed_and_heart_rate") or {}
    return {"ftp": (s.get("ftp") or {}).get("functionalThresholdPower"),
            "hr_rower": lt.get("heartRateCycling"), "hr_bieg": lt.get("heartRate"),
            "tempo_bieg": round(100 / lt["speed"]) if lt.get("speed") else None}  # s/km


# ---------------------------------------------------------------- jedzenie
@app.route("/api/dieta")
def api_dieta():
    from . import dieta
    dz = request.args.get("dzien") or date.today().isoformat()
    date.fromisoformat(dz)
    w = dieta.dzien(dz)
    if dieta.potrzebny_przelicz(dieta.polacz(), dz):
        zadanie("makro", dieta.przelicz, dz)
        w["cel"]["liczy"] = True
    return jsonify(w)


@app.route("/api/dieta/historia")
def api_dieta_historia():
    from . import dieta
    return jsonify(dieta.historia(min(int(request.args.get("dni", 30)), 365)))


@app.route("/api/dieta/wpis", methods=["POST"])
def api_dieta_wpis():
    from . import dieta
    b = request.get_json(silent=True) or {}
    try:
        if b.get("usun"):
            dieta.usun(b["usun"])
        elif b.get("id"):
            dieta.zmien(b["id"], b.get("gram"))
        else:
            if b.get("produkt"):                    # nowy produkt ręcznie (na 100 g) i od razu wpis
                p = b["produkt"]
                kod = dieta.zapisz_produkt(dieta.polacz(), {
                    "kod": "".join(c for c in str(p.get("kod") or "") if c.isdigit())[:20] or None,
                    "nazwa": str(p.get("nazwa") or "").strip()[:120] or "produkt", "marka": str(p.get("marka") or "")[:60],
                    "kcal": float(p["kcal"]), "b": float(p.get("b") or 0), "w": float(p.get("w") or 0),
                    "t": float(p.get("t") or 0), "porcja_g": dieta._liczba(p.get("porcja_g")) or None,
                    "masa_g": dieta._liczba(p.get("masa_g")) or None, "zrodlo": "reczny"})
                b["kod"] = kod
            dieta.dodaj(b)
    except (ValueError, KeyError, TypeError) as ex:
        return jsonify({"blad": str(ex)}), 400
    return jsonify(dieta.dzien(b.get("dzien") or date.today().isoformat()))


@app.route("/api/dieta/przelicz", methods=["POST"])
def api_dieta_przelicz():
    from . import dieta
    dz = (request.get_json(silent=True) or {}).get("dzien") or date.today().isoformat()
    date.fromisoformat(dz)
    baza.ustaw_kv(db(), "makro_cel_" + dz, None)
    return jsonify(zadanie("makro", dieta.przelicz, dz))


@app.route("/api/produkt/<kod>")
def api_produkt(kod):
    from . import dieta
    try:
        p = dieta.produkt(kod)
    except dieta.BrakMakro as ex:
        return jsonify({"blad": "Open Food Facts zna ten produkt, ale bez wartości odżywczych", **ex.args[0]}), 404
    except RuntimeError as ex:
        return jsonify({"blad": str(ex)}), 502
    return jsonify(p) if p else (jsonify({"blad": "nie ma tego kodu w Open Food Facts — wpisz ręcznie"}), 404)


@app.route("/api/produkt/<kod>", methods=["POST"])
def api_produkt_popraw(kod):
    from . import dieta
    try:
        return jsonify(dieta.popraw_produkt(kod, request.get_json(silent=True) or {}))
    except (ValueError, TypeError) as ex:
        return jsonify({"blad": str(ex)}), 400


def _jpg(pole="zdjecie"):
    """zdjęcie z formularza (apka zmniejsza je w przeglądarce); None, gdy brak"""
    f = request.files.get(pole)
    if not f:
        return None
    dane = f.read(6_000_001)
    if len(dane) > 6_000_000:
        raise ValueError("zdjęcie za duże")
    if not dane.startswith(b"\xff\xd8"):
        raise ValueError("to nie jest JPG")
    return dane


@app.route("/api/dieta/etykieta", methods=["POST"])
def api_dieta_etykieta():
    from . import dieta
    try:
        jpg = _jpg()
    except ValueError as ex:
        return jsonify({"blad": str(ex)}), 400
    if not jpg:
        return jsonify({"blad": "brak zdjęcia"}), 400
    return jsonify(zadanie("etykieta", dieta.z_etykiety, jpg))


def _jpgi(pole="zdjecie", maks=6):
    """kilka zdjęć z formularza (to samo pole powtórzone); łącznie do 20 MB"""
    out, razem = [], 0
    for f in request.files.getlist(pole)[:maks]:
        dane = f.read(6_000_001)
        if len(dane) > 6_000_000:
            raise ValueError("zdjęcie za duże")
        if not dane.startswith(b"\xff\xd8"):
            raise ValueError("to nie jest JPG")
        razem += len(dane)
        if razem > 20_000_000:
            raise ValueError("zdjęcia razem za duże")
        out.append(dane)
    return out


@app.route("/api/dieta/posilek", methods=["POST"])
def api_dieta_posilek():
    from . import dieta
    try:
        jpgi = _jpgi()
        czesc = float(request.form.get("czesc") or 1)
    except ValueError as ex:
        return jsonify({"blad": str(ex)}), 400
    opis = (request.form.get("opis") or "").strip()
    if not jpgi and not opis:
        return jsonify({"blad": "dodaj zdjęcie albo opis"}), 400
    return jsonify(zadanie("posilek", dieta.szacuj_posilek, jpgi, opis, czesc))


@app.route("/api/produkty")
def api_produkty():
    from . import dieta
    return jsonify(dieta.szukaj(request.args.get("q", "")))


# ---------------------------------------------------------------- waga (dziennik Progres z portalu na tym samym Pi)
PORTAL = "http://127.0.0.1"


def _portal(sciezka, dane=None, typ=None, metoda=None):
    import urllib.error
    import urllib.request
    req = urllib.request.Request(PORTAL + sciezka, data=dane, method=metoda or ("POST" if dane is not None else "GET"))
    if typ:
        req.add_header("Content-Type", typ)
    try:
        with urllib.request.urlopen(req, timeout=60) as r:
            return r.status, r.headers.get("Content-Type", "application/json"), r.read()
    except urllib.error.HTTPError as ex:
        return ex.code, "application/json", ex.read()
    except OSError as ex:
        return 502, "application/json", json.dumps({"blad": f"portal nie odpowiada: {ex}"}).encode()


@app.route("/api/waga")
def api_waga():
    k, t, b = _portal("/api/progres")
    return app.response_class(b, status=k, mimetype=t)


@app.route("/api/waga/wpis", methods=["POST"])
def api_waga_wpis():
    from . import dieta
    k, t, b = _portal("/api/progres/wpis", request.get_data(), "application/json")
    dieta.progres(swiezy=True)
    # nowa masa = cel jedzenia na dziś ze wzoru się zmienia; trenera przeliczamy przy następnym wejściu
    baza.ustaw_kv(db(), "makro_cel_" + date.today().isoformat(), None)
    return app.response_class(b, status=k, mimetype=t)


@app.route("/api/waga/zdjecie", methods=["POST"])
def api_waga_zdjecie():
    k, t, b = _portal("/api/progres/zdjecie", request.get_data(), request.headers.get("Content-Type"))
    return app.response_class(b, status=k, mimetype=t)


@app.route("/api/waga/zdjecie/<zid>", methods=["POST"])
def api_waga_zdjecie_zmien(zid):
    if not all(c in "0123456789abcdef" for c in zid) or len(zid) != 32:
        abort(404)
    k, t, b = _portal(f"/api/progres/zdjecie/{zid}", request.get_data(), "application/json")
    return app.response_class(b, status=k, mimetype=t)


@app.route("/api/waga/plik/<nazwa>")
def api_waga_plik(nazwa):
    import re
    if not re.fullmatch(r"[0-9a-f]{32}(_m)?\.jpg", nazwa):
        abort(404)
    k, t, b = _portal(f"/api/progres/plik/{nazwa}")
    r = app.response_class(b, status=k, mimetype=t)
    if k == 200:
        r.headers["Cache-Control"] = "private, max-age=86400"
    return r


@app.route("/api/makrocykl")
def api_makrocykl():
    from . import cel
    d = db()
    m = cel.makrocykl(d)
    f = cel.faza_teraz(m) if m else None
    return jsonify({"makrocykl": m, "faza": f, "plan_uzasadnienie": baza.kv(d, "plan_uzasadnienie"),
                    "progi": cel.progi(d)})


@app.route("/api/wiedza")
def api_wiedza():
    from . import badania, cel
    pliki = [{"plik": p.name, "rodzaj": "ogólna", "tresc": p.read_text(encoding="utf-8")} for p in sorted(cel.WIEDZA.glob("*.md"))]
    pliki += [{"plik": p.name, "rodzaj": "pod cel", "tresc": p.read_text(encoding="utf-8")} for p in badania.pliki_celu()]
    return jsonify({"pliki": pliki, "badania": baza.kv(db(), "badania")})


@app.route("/api/analizy")
def api_analizy():
    d = db()
    if request.args.get("id"):
        r = d.execute("SELECT * FROM analizy WHERE id=?", (request.args["id"],)).fetchone()
        return jsonify(dict(r, dane=json.loads(r["dane"])) if r else None)
    return jsonify([dict(r, dane=json.loads(r["dane"])) for r in
                    d.execute("SELECT * FROM analizy ORDER BY id DESC LIMIT ?", (int(request.args.get("limit", 30)),))])


@app.route("/api/analizy/<int:aid>/przeczytane", methods=["POST"])
def api_przeczytane(aid):
    d = db()
    d.execute("UPDATE analizy SET przeczytano=? WHERE id=? AND przeczytano IS NULL", (baza.teraz(), aid))
    d.commit()
    return jsonify(True)


# ---------------------------------------------------------------- czat
@app.route("/api/czat", methods=["GET", "POST"])
def api_czat():
    if request.method == "GET":
        rows = db().execute("SELECT * FROM czat ORDER BY id DESC LIMIT 100").fetchall()[::-1]
        return jsonify([dict(r, akcje=json.loads(r["akcje"]) if r["akcje"] else [],
                             wykresy=json.loads(r["wykresy"]) if r["wykresy"] else [],
                             zmiany=json.loads(r["zmiany"]) if r["zmiany"] else None) for r in rows])
    b = request.get_json(silent=True) or {}
    t = (b.get("tresc") or "").strip()
    if not t or len(t) > 4000:
        abort(400)
    from .czat import odpowiedz
    aid = b.get("aktywnosc_id")
    zywo = {"faza": "mysli", "tekst": "", "zmiany": None}
    zid = zadanie("czat", odpowiedz, t, b.get("analiza_id"), int(aid) if aid else None, bool(b.get("omow")), zywo=zywo,
                  w_tle=lambda fn, *a: zadanie("wysylka", fn, *a))
    NA_ZYWO[zid] = zywo
    for stary in sorted(NA_ZYWO)[:-10]:
        NA_ZYWO.pop(stary, None)
    return jsonify(zid)


@app.route("/api/czat/rozgrzej", methods=["POST"])
def api_czat_rozgrzej():
    """otwarcie czatu: Claude startuje; {dane: true} (pierwsza litera w polu): czyta też dane, zanim Antek skończy pisać"""
    from .czat import rozgrzej
    threading.Thread(target=rozgrzej, args=(bool((request.get_json(silent=True) or {}).get("dane")),), daemon=True).start()
    return jsonify(True)


# ---------------------------------------------------------------- ustawienia, push
@app.route("/api/ustawienia", methods=["GET", "POST"])
def api_ustawienia():
    if request.method == "POST":
        u = config.zapisz_ustawienia(request.get_json(silent=True) or {})
        d = db()
        baza.ustaw_kv(d, "pamiec_trenera", (request.get_json(silent=True) or {}).get("pamiec", baza.kv(d, "pamiec_trenera", [])))
        return jsonify(u)
    return jsonify(dict(config.ustawienia(), pamiec=baza.kv(db(), "pamiec_trenera", [])))


@app.route("/api/tierlista", methods=["GET", "POST"])
def api_tierlista():
    """GET: ćwiczenia do oceny; POST {nazwa, tier: S/A/B/C/X/pomin}"""
    d = db()
    if request.method == "POST":
        b = request.get_json(silent=True) or {}
        if not (b.get("nazwa") or "").strip():
            return jsonify({"blad": "brak nazwy"}), 400
        try:
            tierlista.ocen(d, b["nazwa"].strip()[:80], b.get("tier"))
        except ValueError as e:
            return jsonify({"blad": str(e)}), 400
    return jsonify({"do_oceny": tierlista.do_oceny(d)})


@app.route("/api/start", methods=["GET", "POST"])
def api_start():
    from . import start
    if request.method == "GET":
        u = config.ustawienia()
        return jsonify({"ankieta": u.get("ankieta") or {}, "gotowy": u.get("start_gotowy"), "pytania": baza.kv(db(), "start_pytania")})
    a = request.get_json(silent=True) or {}
    if not isinstance(a, dict) or len(json.dumps(a)) > 20000:
        abort(400)
    return jsonify(zadanie("start", start.dopytaj, a))


@app.route("/api/start/koniec", methods=["POST"])
def api_start_koniec():
    from . import start
    o = (request.get_json(silent=True) or {}).get("odpowiedzi") or []
    return jsonify(zadanie("start_koniec", start.zakoncz, o))


@app.route("/api/push/klucz")
def api_push_klucz():
    return jsonify(powiadom.klucz_publiczny())


@app.route("/api/push/subskrybuj", methods=["POST"])
def api_push_sub():
    s = request.get_json(silent=True) or {}
    if not s.get("endpoint", "").startswith("https://"):
        abort(400)
    d = db()
    d.execute("INSERT OR REPLACE INTO push VALUES (?,?,?)", (s["endpoint"], json.dumps(s), baza.teraz()))
    d.commit()
    return jsonify(True)


@app.route("/api/push/test", methods=["POST"])
def api_push_test():
    za = min(int((request.get_json(silent=True) or {}).get("za", 0) or 0), 60)
    if za:   # opóźnienie po stronie Pi: zdążysz zablokować telefon (zablokowany iPhone wstrzymuje apkę)
        threading.Timer(za, powiadom.push, ("🏋️ Trener", "Test: działa też na zablokowanym telefonie.", "/")).start()
        return jsonify(-1)
    return jsonify(powiadom.push("🏋️ Trener", "Powiadomienia działają.", "/"))
