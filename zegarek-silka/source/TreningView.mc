import Toybox.Activity;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Timer;
import Toybox.WatchUi;

// Ekran treningu: seria (cwiczenie, seria x/y, powt. x kg, czas serii) albo przerwa (odliczanie, poprawka
// ostatniej serii, co dalej).
class TreningView extends WatchUi.View {
    private var _t as Trening;
    private var _timer as Timer.Timer;
    private const J = Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER;

    function initialize(t as Trening) {
        View.initialize();
        _t = t;
        _timer = new Timer.Timer();
    }

    function onShow() as Void {
        _timer.start(method(:tik), 1000, true);
    }

    function onHide() as Void {
        _timer.stop();
    }

    function tik() as Void {
        _t.tik();
        WatchUi.requestUpdate();
    }

    function onUpdate(dc as Dc) as Void {
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
        dc.clear();
        if (_t.faza == FAZA_KONIEC) {
            rysujKoniec(dc);
        } else if (_t.faza == FAZA_SERIA) {
            rysujSerie(dc);
        } else {
            rysujPrzerwe(dc);
        }
        if (!_t.trwa() && _t.istnieje()) {
            dc.setColor(Graphics.COLOR_YELLOW, Graphics.COLOR_TRANSPARENT);
            dc.drawText(dc.getWidth() / 2, dc.getHeight() * 0.06, Graphics.FONT_XTINY, "PAUSED", J);
        }
    }

    // ------------------------------------------------------------ seria
    private function rysujSerie(dc as Dc) as Void {
        var w = dc.getWidth();
        var h = dc.getHeight();
        var c = _t.biezace();
        var sek = _t.sekundyFazy();

        if (_t.naCzas(c)) {
            naglowek(dc, (c["n"] as String).toUpper(), Graphics.COLOR_BLUE);
            var zostalo = ((c["min"] as Numeric) * 60).toNumber() - sek;
            dc.setColor(zostalo < 0 ? Graphics.COLOR_GREEN : Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
            dc.drawText(w / 2, h * 0.47, Graphics.FONT_NUMBER_HOT, czas(zostalo), J);
            stopka(dc, "LAP: done");
            return;
        }

        naglowek(dc, "SET " + ((c["d"] as Number) + 1) + "/" + c["s"] + (_t.wGrupie(_t.cur) ? "  SS" : ""),
            Graphics.COLOR_ORANGE);
        nazwa(dc, c["n"] as String, h * 0.31, Graphics.COLOR_WHITE);

        // powtorzenia (auto: liczone na zywo / cel; recznie: cel) albo czas serii, obok ciezar
        var auto = _t.auto(c);
        var cel = c["r"] != null ? c["r"].toString() : "-";
        var lewa = c["cs"] != null ? czas((c["cs"] as Number) - sek) : (auto ? _t.licznik.liczba().toString() : cel);
        dc.setColor(auto ? Graphics.COLOR_GREEN : Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(w * 0.33, h * 0.55, Graphics.FONT_NUMBER_MEDIUM, lewa, J);
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(w * 0.69, h * 0.55, Graphics.FONT_NUMBER_MEDIUM, kg(c["kg"]), J);
        dc.setColor(Graphics.COLOR_LT_GRAY, Graphics.COLOR_TRANSPARENT);
        dc.drawText(w * 0.33, h * 0.68, Graphics.FONT_XTINY, c["cs"] != null ? "left" : (auto ? "auto / " + cel : "reps"), J);
        dc.drawText(w * 0.69, h * 0.68, Graphics.FONT_XTINY, "kg", J);

        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(w * 0.40, h * 0.79, Graphics.FONT_SMALL, czas(sek), J);
        tetno(dc, w * 0.66, h * 0.79);
        stopka(dc, "LAP: set done");
    }

    // ------------------------------------------------------------ przerwa
    private function rysujPrzerwe(dc as Dc) as Void {
        var w = dc.getWidth();
        var h = dc.getHeight();
        var sek = _t.sekundyFazy();
        var c = _t.biezace();
        var start = _t.log.size() == 0;

        if (_t.przerwaDo > 0) {
            var zostalo = _t.przerwaDo - sek;
            naglowek(dc, "REST", Graphics.COLOR_BLUE);
            dc.setColor(zostalo <= 0 ? Graphics.COLOR_GREEN : Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
            dc.drawText(w / 2, h * 0.30, Graphics.FONT_NUMBER_MEDIUM, zostalo <= 0 ? "GO +" + czas(-zostalo) : czas(zostalo), J);
        } else {
            naglowek(dc, start ? "GET READY" : "NEXT", Graphics.COLOR_GREEN);
            dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
            dc.drawText(w / 2, h * 0.30, Graphics.FONT_NUMBER_MILD, czas(sek), J);
        }

        // ostatnia seria: do poprawki UP/DOWN (powt.) i MENU/dotyk (ciezar)
        if (!start) {
            var o = _t.log[_t.log.size() - 1];
            var tekst = o["r"] != null ? "Done: " + o["r"] + " x " + kg(o["kg"]) + " kg"
                : (o["cs"] != null ? "Done: " + czas(o["cs"] as Number) : "Done");
            if (o["rir"] != null) {
                tekst += "  RIR " + o["rir"];
            } else if (o["re"] != null) {
                tekst += "  ~RIR " + o["re"];
            }
            dc.setColor(Graphics.COLOR_YELLOW, Graphics.COLOR_TRANSPARENT);
            dc.drawText(w / 2, h * 0.46, Graphics.FONT_TINY, tekst, J);
        }

        // co dalej
        dc.setColor(Graphics.COLOR_LT_GRAY, Graphics.COLOR_TRANSPARENT);
        if (_t.naCzas(c)) {
            nazwa(dc, (c["n"] as String) + " " + c["min"] + " min", h * 0.62, Graphics.COLOR_WHITE);
        } else {
            nazwa(dc, c["n"] as String, h * 0.60, Graphics.COLOR_WHITE);
            var cel = c["cs"] != null ? czas(c["cs"] as Number) : (c["r"] != null ? c["r"].toString() : "-");
            dc.setColor(Graphics.COLOR_LT_GRAY, Graphics.COLOR_TRANSPARENT);
            dc.drawText(w / 2, h * 0.73, Graphics.FONT_XTINY, "Set " + ((c["d"] as Number) + 1) + "/" + c["s"] + ":  "
                + cel + " x " + kg(c["kg"]) + " kg" + (_t.wGrupie(_t.cur) ? "  SS" : ""), J);
        }
        tetno(dc, w / 2, h * 0.83);
        stopka(dc, _t.naCzas(c) ? "LAP: start" : "LAP: start set");
    }

    // ------------------------------------------------------------ koniec
    private function rysujKoniec(dc as Dc) as Void {
        var w = dc.getWidth();
        var h = dc.getHeight();
        var serii = 0;
        var powt = 0;
        for (var k = 0; k < _t.log.size(); k++) {
            var r = _t.log[k]["r"];
            if (r != null) {
                serii++;
                powt += r as Number;
            }
        }
        naglowek(dc, "WORKOUT DONE", Graphics.COLOR_GREEN);
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(w / 2, h * 0.40, Graphics.FONT_MEDIUM, serii + " sets", J);
        dc.drawText(w / 2, h * 0.55, Graphics.FONT_SMALL, powt + " reps", J);
        stopka(dc, "START: save");
    }

    // ------------------------------------------------------------ pomocnicze
    private function naglowek(dc as Dc, tekst as String, kolor as Graphics.ColorType) as Void {
        dc.setColor(kolor, Graphics.COLOR_TRANSPARENT);
        dc.drawText(dc.getWidth() / 2, dc.getHeight() * 0.14, Graphics.FONT_SMALL, tekst, J);
    }

    private function nazwa(dc as Dc, tekst as String, y as Numeric, kolor as Graphics.ColorType) as Void {
        var w = dc.getWidth();
        dc.setColor(kolor, Graphics.COLOR_TRANSPARENT);
        dc.drawText(w / 2, y, Graphics.FONT_TINY,
            Graphics.fitTextToArea(tekst, Graphics.FONT_TINY, w * 0.80, dc.getHeight() * 0.16, true), J);
    }

    private function stopka(dc as Dc, tekst as String) as Void {
        dc.setColor(Graphics.COLOR_DK_GRAY, Graphics.COLOR_TRANSPARENT);
        dc.drawText(dc.getWidth() / 2, dc.getHeight() * 0.92, Graphics.FONT_XTINY, tekst, J);
    }

    private function tetno(dc as Dc, x as Numeric, y as Numeric) as Void {
        var info = Activity.getActivityInfo();
        var hr = info != null ? info.currentHeartRate : null;
        dc.setColor(Graphics.COLOR_RED, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x, y, Graphics.FONT_SMALL, (hr != null ? hr.toString() : "--") + " bpm", J);
    }

    static function czas(s as Number) as String {
        var m = (s < 0 ? -s : s);
        return (s < 0 ? "-" : "") + (m / 60) + ":" + (m % 60).format("%02d");
    }

    static function kg(v) as String {
        if (v == null) {
            return "-";
        }
        var f = (v as Numeric).toFloat();
        return f == f.toNumber().toFloat() ? f.toNumber().toString() : f.format("%.1f");
    }
}
