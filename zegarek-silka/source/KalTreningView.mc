import Toybox.Graphics;
import Toybox.Lang;
import Toybox.WatchUi;

// Szczegoly jednego treningu z kalendarza (tap na wierszu). Siłka: cwiczenia (serie x powt., kg, przerwa) i przycisk
// "ZRÓB DZIŚ" (plan trafia na ekran startu, START zaczyna; Trener zalicza ten plan). Rower / bieg: opis i kroki
// (czas, strefy). Swipe / UP / DOWN przewija, BACK / swipe w prawo = powrot.
class KalTreningView extends WatchUi.View {
    const WIERSZ = 40;
    const OKNO = 3;
    var wpis as Dictionary;                     // wiersz kalendarza: id, d, w, s, t, z
    var dane as Dictionary or Null = null;
    var stan as String = "Ładowanie...";
    var gora as Number = 0;
    private var _wiersze as Array<Array<String>> = [];
    private var _y as Float = -1.0;
    private var _yPill as Number = -1;

    function initialize(e as Dictionary) {
        View.initialize();
        wpis = e;
        if (e["id"] != null && Siec.skonfigurowane()) {
            Siec.pobierzTrening(e["id"] as Number, method(:odpowiedz));
        } else {
            stan = "Brak szczegółów";
        }
    }

    function odpowiedz(kod as Number, d as Dictionary or String or Null) as Void {
        if (kod == 200 && d instanceof Dictionary) {
            dane = d as Dictionary;
            _wiersze = wiersze(dane as Dictionary);
            stan = "";
        } else {
            stan = kod == 404 ? "Treningu już nie ma" : "Brak połączenia (" + kod + ")";
        }
        WatchUi.requestUpdate();
    }

    function silka() as Boolean {
        return "silka".equals(wpis["s"]);
    }

    // czy mozna zaczac ten trening dzis (siłka, nie zrobiona, w trakcie nie ma innego treningu)
    function moznaZaczac() as Boolean {
        return dane != null && silka() && (dane as Dictionary)["c"] != null && (dane as Dictionary)["z"] != 1;
    }

    private function wiersze(d as Dictionary) as Array<Array<String>> {
        var w = [] as Array<Array<String>>;
        if (d["c"] != null) {
            var c = d["c"] as Array;
            for (var i = 0; i < c.size(); i++) {
                var e = c[i] as Dictionary;
                var opis;
                if (e["min"] != null) {
                    opis = e["min"] + " min";
                } else {
                    var cel = e["cs"] != null ? TreningView.czas(e["cs"] as Number) : (e["r"] != null ? e["r"].toString() : "-");
                    opis = e["s"] + "×" + cel + (e["kg"] != null ? " · " + TreningView.kg(e["kg"]) + " kg" : "")
                        + (e["ph"] != null ? " · do " + e["ph"] + " bpm" : (e["p"] != null ? " · " + TreningView.czas(e["p"] as Number) : ""))
                        + (e["g"] != null ? " · MS" : "");
                }
                w.add([e["n"] as String, opis]);
            }
        } else {
            if (d["o"] != null && !"".equals(d["o"])) {
                w.add(["Opis", d["o"] as String]);
            }
            var l = d["l"] as Array or Null;
            if (l != null) {
                for (var i = 0; i < l.size(); i++) {
                    w.add([(i + 1) + ".", l[i] as String]);
                }
            }
        }
        return w;
    }

    function przewin(o as Number) as Boolean {
        var max = _wiersze.size() - OKNO;
        var n = gora + o;
        if (n > max) {
            n = max;
        }
        if (n < 0) {
            n = 0;
        }
        var ruch = n != gora;
        gora = n;
        WatchUi.requestUpdate();
        return ruch;
    }

    function trafionyPrzycisk(y as Number) as Boolean {
        return _yPill > 0 && (y - _yPill).abs() < 18;
    }

    function onUpdate(dc as Dc) as Void {
        var w = dc.getWidth();
        var h = dc.getHeight();
        var s = wpis["s"];
        var kolor = "silka".equals(s) ? Rys.POMARANCZ : ("rower".equals(s) ? Rys.NIEBIESKI
            : ("bieg".equals(s) ? Rys.ZIELONY : Rys.SZARY));
        Rys.tlo(dc);
        Rys.pierscien(dc, wpis["z"] == 1 ? 1.0 : 0.0, wpis["z"] == 1 ? Rys.ZIELONY : kolor, Rys.CIEMNY);
        Rys.tekst(dc, w / 2, h * 0.10, Graphics.FONT_XTINY, wpis["w"] + "  " + wpis["d"] + (wpis["z"] == 1 ? "  · zrobione" : ""),
            kolor);
        Rys.dopasowany(dc, h * 0.19, Graphics.FONT_TINY, wpis["t"] as String, Graphics.COLOR_WHITE, 0.8);
        _yPill = -1;
        if (_wiersze.size() == 0) {
            Rys.tekst(dc, w / 2, h * 0.5, Graphics.FONT_TINY, stan, Graphics.COLOR_LT_GRAY);
            return;
        }
        var y0 = (h * 0.27).toNumber();
        var cel = (gora * WIERSZ).toFloat();
        _y = _y < 0 ? cel : Rys.zbliz(_y, cel);
        var x0 = (w * 0.12).toNumber();
        for (var i = 0; i < OKNO; i++) {
            var lewo = (w / 2 - Rys.polowa(dc, y0 + i * WIERSZ + 2, y0 + (i + 1) * WIERSZ - 2)).toNumber();
            if (lewo > x0) {
                x0 = lewo;
            }
        }
        Rys.klip(dc, 0, y0, w, OKNO * WIERSZ);
        var pierwszy = (_y / WIERSZ).toNumber();
        for (var p = pierwszy; p <= pierwszy + OKNO && p < _wiersze.size(); p++) {
            var y = (y0 + p * WIERSZ - _y).toNumber();
            var pol = Rys.polowa(dc, y + 2, y + WIERSZ - 2);
            var szer = (w / 2 + pol - x0 - 8).toNumber();
            Rys.napis(dc, x0 + 4, y + 11, Graphics.FONT_XTINY, _wiersze[p][0], Graphics.COLOR_WHITE, szer, true);
            Rys.napis(dc, x0 + 4, y + 30, Graphics.FONT_XTINY, _wiersze[p][1], kolor, szer, true);
        }
        Rys.koniecKlipu(dc);
        if (gora > 0) {
            Rys.strzalka(dc, (w / 2 + Rys.polowa(dc, h * 0.26, h * 0.30) - 12).toNumber(), (h * 0.28).toNumber(), 1, Rys.SZARY);
        }
        if (gora + OKNO < _wiersze.size()) {
            Rys.strzalka(dc, (w / 2 + Rys.polowa(dc, h * 0.72, h * 0.76) - 12).toNumber(), (h * 0.74).toNumber(), -1, Rys.SZARY);
        }
        if (moznaZaczac()) {
            _yPill = (h * 0.85).toNumber();
            Rys.pastylka(dc, w / 2, _yPill, "ZRÓB DZIŚ", Graphics.FONT_XTINY, Rys.ZIELONY, Graphics.COLOR_BLACK);
        } else if (silka() && wpis["z"] == 1) {
            Rys.tekst(dc, w / 2, h * 0.85, Graphics.FONT_XTINY, "zrobione", Rys.ZIELONY);
        }
    }

    // plan na ekran startu (START zaczyna), zamyka szczegoly i kalendarz
    function zacznij() as Void {
        if (!moznaZaczac()) {
            return;
        }
        var st = app().start;
        if (st != null) {
            var v = st as StartView;
            v.plan = dane;
            v.brak = null;
            v.offline = false;
            v.demo = false;
            v.zKalendarza = wpis["w"] + " " + wpis["d"];
        }
        WatchUi.popView(WatchUi.SLIDE_IMMEDIATE);
        WatchUi.popView(WatchUi.SLIDE_DOWN);
    }
}

class KalTreningDelegate extends Przyciski {
    private var _v as KalTreningView;

    function initialize(v as KalTreningView) {
        Przyciski.initialize();
        _v = v;
    }

    function onNextPage() as Boolean {
        _v.przewin(1);
        return true;
    }

    function onPreviousPage() as Boolean {
        _v.przewin(-1);
        return true;
    }

    function onBack() as Boolean {
        WatchUi.popView(WatchUi.SLIDE_RIGHT);
        return true;
    }

    function onKey(evt as WatchUi.KeyEvent) as Boolean {
        return evt.getKey() == WatchUi.KEY_LAP ? onBack() : false;
    }

    // START (przycisk) = zrob dzis; dotyk trafia do onTap
    function onSelect() as Boolean {
        if (!przycisk(WatchUi.KEY_ENTER)) {
            return false;
        }
        _v.zacznij();
        return true;
    }

    function onTap(evt as WatchUi.ClickEvent) as Boolean {
        if (_v.trafionyPrzycisk(evt.getCoordinates()[1])) {
            _v.zacznij();
        }
        return true;
    }
}
