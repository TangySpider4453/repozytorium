"""Claude przez CLI na Pi (token nowego konta z /etc/serwerek-bot/claude.env w usłudze). Bez narzędzi, bez sesji,
w pustym katalogu (żadnego CLAUDE.md). Wynik: tekst albo JSON wg schematu (--json-schema)."""
import json
import logging
import os
import re
import subprocess
import tempfile
import threading
import time

from . import config

log = logging.getLogger(__name__)

SYSTEM = (
    "Jesteś osobistym trenerem i analitykiem danych Antka (nastolatek, uczeń technikum; głównie kolarz szosowy/MTB, "
    "do tego siłownia i bieganie; zegarek Garmin fenix 7 Pro, licznik Edge 1050, pas HRM-Pro). Masz jego dane z Garmin "
    "Connect. Piszesz po polsku, konkretnie, jak dobry trener: liczby, wnioski, co zrobić. Bez lania wody, bez "
    "Markdown-owych tabel (krótkie akapity i listy są OK). Dbasz o zdrowie: to młody sportowiec — regeneracja, sen i "
    "stopniowe obciążenie przed ambicją; przy objawach choroby lub bólu odradzasz trening i radzisz lekarza. "
    "Nie wymyślaj danych, których nie dostałeś; gdy czegoś brakuje, powiedz to. "
    "Dni nazywaj słowami, nie datami (Antka mylą daty): „dziś”, „jutro”, „wczoraj”, „w czwartek”, „w przyszłą "
    "sobotę”, „w ostatni wtorek”. Daty (np. 19.11) tylko przy terminach dalej niż 2 tygodnie (zawody, koniec fazy) "
    "i wtedy z dniem tygodnia. Czas trwania (sen, trening, fazy snu) zawsze w godzinach:minutach — „7:34 h” albo "
    "„7 h 34 min” — nigdy ułamkiem godziny („7,57 h”); krótkie odcinki w minutach („45 min”).")


class BladAI(Exception):
    pass


class BrakTokenow(BladAI):
    """limit konta Claude wyczerpany; .reset = datetime odnowienia (albo None, gdy nie podano godziny)"""
    def __init__(self, tekst):
        super().__init__(tekst)
        self.reset = _godzina_resetu(tekst)


def _godzina_resetu(tekst):
    from datetime import datetime, timedelta
    m = re.search(r"resets?\s+(?:at\s+)?(\d{1,2})(?::(\d{2}))?\s*([ap]m)?", tekst, re.I)
    if not m:
        return None
    h, mi = int(m[1]) % 12 if m[3] else int(m[1]), int(m[2] or 0)
    if (m[3] or "").lower() == "pm":
        h += 12
    t = datetime.now().replace(hour=h % 24, minute=mi, second=0, microsecond=0)
    return t if t > datetime.now() else t + timedelta(days=1)


def _blad(tekst):
    if re.search(r"limit", tekst, re.I) and re.search(r"reset|limit reached|hit your", tekst, re.I):
        return BrakTokenow(tekst)
    return BladAI(tekst)


def zapytaj(prompt, schemat=None, model=None, effort="medium", limit_s=300, narzedzia=None, ciezki=False, pliki=None, czat=False):
    """-> str albo dict (gdy schemat). narzedzia: np. ["WebSearch", "WebFetch"] (tylko odczyt internetu).
    czat=True -> Opus (rozmowa w apce); reszta (w tle) -> Sonnet; modele w ustawieniach (model_czat / model / model_ciezki).
    pliki={"z.jpg": bytes}: zapisane w pustym katalogu roboczym, Claude czyta je narzędziem Read (prompt podaje nazwy)."""
    u = config.ustawienia()
    model = model or u.get("model_czat" if czat else "model_ciezki" if ciezki else "model") or "claude-sonnet-5-5"
    if "haiku" in model.lower():                      # Haiku już nie (decyzja Antka 26.11)
        model = "claude-sonnet-5-5"
    nz = ",".join([*(narzedzia or []), *(["Read"] if pliki else [])])
    cmd = [str(config.CLAUDE), "-p", "--output-format", "json", "--model", model, "--tools", nz,
           *(["--allowedTools", nz] if nz else []),
           "--strict-mcp-config", "--no-session-persistence", "--permission-mode", "dontAsk",
           "--setting-sources", "", "--system-prompt", SYSTEM, "--effort", effort]
    if schemat:
        cmd += ["--json-schema", json.dumps(schemat, ensure_ascii=False)]
    with tempfile.TemporaryDirectory(prefix="trener-ai-") as kat:
        for nazwa, dane in (pliki or {}).items():
            with open(os.path.join(kat, os.path.basename(nazwa)), "wb") as f:
                f.write(dane)
        t0 = time.monotonic()
        try:
            p = subprocess.run(cmd, input=prompt, capture_output=True, text=True, timeout=limit_s, cwd=kat,
                               env={**{k: v for k, v in os.environ.items() if not k.startswith("INTERVALS_")},   # klucz intervals.icu nie trafia do Claude
                                    "HOME": os.environ.get("HOME", "/home/tonyg")})
        except subprocess.TimeoutExpired as ex:
            raise BladAI(f"Claude nie odpowiedział w {limit_s} s") from ex
    try:
        w = json.loads(p.stdout)
    except ValueError:
        raise _blad(f"Claude: {(p.stderr or p.stdout)[-300:]}")
    uz = w.get("usage") or {}
    log.info("claude %s/%s: %.0f s, prompt %d zn., wej. %s (+cache %s), wyj. %s tok.", model, effort, time.monotonic() - t0, len(prompt),
             uz.get("input_tokens"), uz.get("cache_read_input_tokens"), uz.get("output_tokens"))
    if w.get("is_error"):
        raise _blad(f"Claude: {str(w.get('result'))[:300]}")
    if schemat:
        so = w.get("structured_output")
        if so is None:
            try:
                so = json.loads(w.get("result") or "")
            except ValueError:
                raise BladAI("Claude nie zwrócił JSON")
        return so
    return w.get("result") or ""


# ---------------------------------------------------------------- rozmowa na żywo (czat)
class Rozmowa:
    """Jeden proces `claude` z otwartym wejściem: startuje z wyprzedzeniem (start na Pi trwa ~3 s), odpowiedź płynie słowo
    po słowie, a dodatkowa runda (dane z historii) idzie w tym samym procesie. Bez „myślenia” — liczy się czas."""
    def __init__(self, stale, model):
        self.klucz, self.model, self.od = _klucz(stale, model), model, time.monotonic()
        self.wie = None                           # co rozmowa już ma w kontekście (ustawia czat); None = nic
        self.tury = 0
        self.blok = threading.RLock()             # wczytywanie danych i pytanie nigdy naraz
        self.kat = tempfile.TemporaryDirectory(prefix="trener-ai-")
        plik = os.path.join(self.kat.name, "system.txt")
        with open(plik, "w", encoding="utf-8") as f:
            f.write(SYSTEM + "\n\n" + stale)
        self.p = subprocess.Popen(
            [str(config.CLAUDE), "-p", "--input-format", "stream-json", "--output-format", "stream-json", "--verbose",
             "--include-partial-messages", "--model", model, "--tools", "", "--strict-mcp-config", "--no-session-persistence",
             "--permission-mode", "dontAsk", "--setting-sources", "", "--system-prompt-file", plik, "--effort", "low"],
            stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, encoding="utf-8", cwd=self.kat.name,
            env={**{k: v for k, v in os.environ.items() if not k.startswith("INTERVALS_")},
                 "HOME": os.environ.get("HOME", "/home/tonyg"), "MAX_THINKING_TOKENS": "0"})

    def zyje(self):
        return self.p.poll() is None

    def zapytaj(self, tekst, na_zywo=None, limit_s=240):
        """na_zywo(dotychczasowy_tekst) po każdym kawałku; -> cały tekst odpowiedzi"""
        with self.blok:
            self.od = time.monotonic()
            self.tury += 1
            try:
                return self._zapytaj(tekst, na_zywo, limit_s)
            finally:
                self.od = time.monotonic()

    def _zapytaj(self, tekst, na_zywo, limit_s):
        t0, pierwszy, wyn, smieci = time.monotonic(), None, "", ""
        straznik = threading.Timer(limit_s, self.zamknij)
        straznik.daemon = True
        straznik.start()
        try:
            self.p.stdin.write(json.dumps({"type": "user", "message": {"role": "user", "content": tekst}}, ensure_ascii=False) + "\n")
            self.p.stdin.flush()
            for linia in self.p.stdout:
                try:
                    e = json.loads(linia)
                except ValueError:
                    smieci = (smieci + linia)[-400:]
                    continue
                if e.get("type") == "stream_event":
                    d = e["event"].get("delta") or {}
                    if d.get("type") == "text_delta":
                        pierwszy = pierwszy or time.monotonic() - t0
                        wyn += d["text"]
                        if na_zywo:
                            na_zywo(wyn)
                elif e.get("type") == "result":
                    uz = e.get("usage") or {}
                    log.info("czat %s: pierwsze słowo %.1f s, całość %.1f s, prompt %d zn., wej. %s (+cache %s), wyj. %s tok.", self.model,
                             pierwszy or 0, time.monotonic() - t0, len(tekst), (uz.get("input_tokens") or 0)
                             + (uz.get("cache_creation_input_tokens") or 0), uz.get("cache_read_input_tokens"), uz.get("output_tokens"))
                    if e.get("is_error"):
                        raise _blad(f"Claude: {str(e.get('result'))[:300]}")
                    return wyn or e.get("result") or ""
        except OSError as ex:
            raise BladAI(f"Claude się nie uruchomił ({ex})") from ex
        finally:
            straznik.cancel()
        raise _blad(f"Claude przerwał odpowiedź {smieci}".strip())

    def zamknij(self):
        if self.zyje():
            self.p.terminate()                    # tylko własny proces potomny
            try:
                self.p.wait(5)
            except subprocess.TimeoutExpired:
                self.p.kill()
                self.p.wait()
        for r in (self.p.stdin, self.p.stdout):
            try:
                r.close()
            except (OSError, ValueError):
                pass
        self.kat.cleanup()


GOTOWA_S = 600                                    # nieużyta rozgrzana rozmowa znika po 10 min (~200 MB RAM)
_gotowa, _gotowa_blok = None, threading.Lock()


def _klucz(stale, model):
    return hash((stale, model))


def model_czatu():
    m = config.ustawienia().get("model_czat") or "claude-sonnet-5-5"
    return "claude-sonnet-5-5" if "haiku" in m.lower() else m


def rozgrzej(stale):
    """uruchamia Claude'a z wyprzedzeniem (otwarcie czatu); jedna rozgrzana rozmowa naraz. -> rozmowa"""
    global _gotowa
    with _gotowa_blok:
        if _gotowa and _gotowa.zyje() and _gotowa.klucz == _klucz(stale, model_czatu()):
            _gotowa.od = time.monotonic()
            return _gotowa
        stara, _gotowa = _gotowa, Rozmowa(stale, model_czatu())
        r = _gotowa
    if stara:
        stara.zamknij()
    _sprzataj_potem()
    return r


def odloz(r):
    """rozmowa po odpowiedzi zostaje na następne pytanie (dane są już wczytane)"""
    global _gotowa
    with _gotowa_blok:
        stara, _gotowa = _gotowa, r
    if stara and stara is not r:
        stara.zamknij()
    _sprzataj_potem()


def _sprzataj_potem():
    t = threading.Timer(GOTOWA_S + 5, _sprzataj)
    t.daemon = True
    t.start()


def _sprzataj():
    global _gotowa
    with _gotowa_blok:
        if not _gotowa:
            return
        if time.monotonic() - _gotowa.od < GOTOWA_S:
            _sprzataj_potem()
            return
        stara, _gotowa = _gotowa, None
    stara.zamknij()


def rozmowa(stale):
    """rozgrzana rozmowa, a gdy jej nie ma — nowa (wołający zamyka)"""
    global _gotowa
    with _gotowa_blok:
        r, _gotowa = _gotowa, None
    if r and r.zyje() and r.klucz == _klucz(stale, model_czatu()):
        return r
    if r:
        r.zamknij()
    return Rozmowa(stale, model_czatu())
