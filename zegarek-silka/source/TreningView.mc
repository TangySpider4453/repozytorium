import Toybox.Activity;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Timer;
import Toybox.WatchUi;

// Ekran treningu.
//   Seria:   pierscien = serie cwiczenia (pomaranczowe zrobione, biala biezaca), nazwa, duze powtorzenia
//            (zielone = liczy akcelerometr), ciezar, czas serii, tetno.
//   Przerwa: pierscien = uplyw przerwy (niebieski, zielony po czasie), duzy czas, ostatnia seria, karta "Next".
//   Koniec:  podsumowanie.
class TreningView extends WatchUi.View {
    private var _t as Trening;
    private var _timer as Timer.Timer;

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
        Rys.tlo(dc);
        if (_t.faza == FAZA_KONIEC) {
            rysujKoniec(dc);
        } else if (_t.faza == FAZA_SERIA) {
            rysujSerie(dc);
        } else {
            rysujPrzerwe(dc);
        }
        if (!_t.trwa() && _t.istnieje()) {
            Rys.pastylka(dc, dc.getWidth() / 2, (dc.getHeight() * 0.09).toNumber(), "PAUSED", Graphics.FONT_XTINY,
                Graphics.COLOR_YELLOW, Graphics.COLOR_BLACK);
        }
    }

    // ------------------------------------------------------------ seria
    private function rysujSerie(dc as Dc) as Void {
        var w = dc.getWidth();
        var h = dc.getHeight();
        var c = _t.biezace();
        var sek = _t.sekundyFazy();

        if (_t.naCzas(c)) {
            var limit = ((c["min"] as Numeric) * 60).toNumber();
            var zostalo = limit - sek;
            Rys.pierscien(dc, limit > 0 ? (sek.toFloat() / limit) : 1.0, zostalo < 0 ? Rys.ZIELONY : Rys.NIEBIESKI, Rys.CIEMNY);
            Rys.tekst(dc, w / 2, h * 0.24, Graphics.FONT_XTINY, "TIMED", Rys.NIEBIESKI);
            Rys.dopasowany(dc, h * 0.34, Graphics.FONT_SMALL, c["n"] as String, Graphics.COLOR_WHITE, 0.72);
            Rys.tekst(dc, w / 2, h * 0.56, Graphics.FONT_NUMBER_HOT, czas(zostalo < 0 ? -zostalo : zostalo),
                zostalo < 0 ? Rys.ZIELONY : Graphics.COLOR_WHITE);
            Rys.tetno(dc, w / 2, (h * 0.78).toNumber(), hr());
            Rys.tekst(dc, w / 2, h * 0.90, Graphics.FONT_XTINY, "LAP  done", Rys.SZARY);
            return;
        }

        Rys.segmenty(dc, c["s"] as Number, c["d"] as Number);

        // naglowek: seria x/y (+ superseria) i nazwa
        var grupa = _t.wGrupie(_t.cur);
        Rys.tekst(dc, w / 2, h * 0.14, Graphics.FONT_XTINY,
            "SET " + ((c["d"] as Number) + 1) + "/" + c["s"] + (grupa ? "  ·  SUPERSET" : ""),
            grupa ? Rys.NIEBIESKI : Rys.POMARANCZ);
        Rys.dopasowany(dc, h * 0.27, Graphics.FONT_TINY, c["n"] as String, Graphics.COLOR_WHITE, 0.74);

        // powtorzenia: duza liczba (zielona, gdy liczy akcelerometr), pod spodem cel
        var auto = _t.auto(c);
        var cel = c["r"] != null ? c["r"].toString() : "-";
        if (c["cs"] != null) {
            Rys.tekst(dc, w * 0.36, h * 0.52, Graphics.FONT_NUMBER_HOT, czas((c["cs"] as Number) - sek), Graphics.COLOR_WHITE);
            Rys.tekst(dc, w * 0.36, h * 0.69, Graphics.FONT_XTINY, "left", Rys.SZARY);
        } else {
            Rys.tekst(dc, w * 0.36, h * 0.52, Graphics.FONT_NUMBER_HOT,
                auto ? _t.licznik.liczba().toString() : cel, auto ? Rys.ZIELONY : Graphics.COLOR_WHITE);
            Rys.tekst(dc, w * 0.36, h * 0.69, Graphics.FONT_XTINY, auto ? "of " + cel + "  auto" : "reps", Rys.SZARY);
        }

        // ciezar
        dc.setColor(Rys.CIEMNY, Graphics.COLOR_TRANSPARENT);
        dc.fillRoundedRectangle((w * 0.58).toNumber(), (h * 0.42).toNumber(), (w * 0.30).toNumber(), (h * 0.22).toNumber(), 10);
        Rys.tekst(dc, w * 0.73, h * 0.50, Graphics.FONT_NUMBER_MILD, kg(c["kg"]), Graphics.COLOR_WHITE);
        Rys.tekst(dc, w * 0.73, h * 0.60, Graphics.FONT_XTINY, "kg", Rys.SZARY);

        // dol: czas serii i tetno
        Rys.tekst(dc, w * 0.36, h * 0.80, Graphics.FONT_SMALL, czas(sek), Graphics.COLOR_LT_GRAY);
        Rys.tetno(dc, (w * 0.66).toNumber(), (h * 0.80).toNumber(), hr());
        Rys.tekst(dc, w / 2, h * 0.91, Graphics.FONT_XTINY, "LAP  set done", Rys.SZARY);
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
            var po = zostalo <= 0;
            Rys.pierscien(dc, po ? 1.0 : sek.toFloat() / _t.przerwaDo, po ? Rys.ZIELONY : Rys.NIEBIESKI, Rys.CIEMNY);
            Rys.tekst(dc, w / 2, h * 0.14, Graphics.FONT_XTINY, po ? "GO!" : "REST", po ? Rys.ZIELONY : Rys.NIEBIESKI);
            Rys.tekst(dc, w / 2, h * 0.31, Graphics.FONT_NUMBER_HOT, po ? "+" + czas(-zostalo) : czas(zostalo),
                po ? Rys.ZIELONY : Graphics.COLOR_WHITE);
        } else {
            Rys.pierscien(dc, 1.0, Rys.CIEMNY, Rys.CIEMNY);
            Rys.tekst(dc, w / 2, h * 0.14, Graphics.FONT_XTINY, start ? "GET READY" : "NEXT UP", Rys.ZIELONY);
            Rys.tekst(dc, w / 2, h * 0.31, Graphics.FONT_NUMBER_MEDIUM, czas(sek), Graphics.COLOR_LT_GRAY);
        }

        // ostatnia seria (UP/DOWN = powtorzenia, tap = ciezar)
        if (!start) {
            var o = _t.log[_t.log.size() - 1];
            var t = o["r"] != null ? o["r"] + " × " + kg(o["kg"]) + " kg"
                : (o["cs"] != null ? czas(o["cs"] as Number) : "done");
            if (o["rir"] != null) {
                t += "   RIR " + o["rir"];
            } else if (o["re"] != null) {
                t += "   ~RIR " + o["re"];
            }
            Rys.strzalka(dc, (w * 0.17).toNumber(), (h * 0.48).toNumber(), 1, Rys.SZARY);
            Rys.strzalka(dc, (w * 0.83).toNumber(), (h * 0.48).toNumber(), -1, Rys.SZARY);
            Rys.tekst(dc, w / 2, h * 0.48, Graphics.FONT_TINY, t, Graphics.COLOR_YELLOW);
        }

        // karta "co dalej"
        dc.setColor(Rys.CIEMNY, Graphics.COLOR_TRANSPARENT);
        dc.fillRoundedRectangle((w * 0.12).toNumber(), (h * 0.57).toNumber(), (w * 0.76).toNumber(), (h * 0.27).toNumber(), 14);
        if (_t.naCzas(c)) {
            Rys.tekst(dc, w / 2, h * 0.63, Graphics.FONT_XTINY, "NEXT", Rys.SZARY);
            Rys.dopasowany(dc, h * 0.72, Graphics.FONT_TINY, (c["n"] as String) + "  " + c["min"] + " min",
                Graphics.COLOR_WHITE, 0.70);
        } else {
            var cel = c["cs"] != null ? czas(c["cs"] as Number) : (c["r"] != null ? c["r"].toString() : "-");
            Rys.tekst(dc, w / 2, h * 0.62, Graphics.FONT_XTINY,
                "NEXT  ·  SET " + ((c["d"] as Number) + 1) + "/" + c["s"] + (_t.wGrupie(_t.cur) ? "  ·  SS" : ""), Rys.SZARY);
            Rys.dopasowany(dc, h * 0.70, Graphics.FONT_TINY, c["n"] as String, Graphics.COLOR_WHITE, 0.70);
            Rys.tekst(dc, w / 2, h * 0.79, Graphics.FONT_XTINY, cel + " × " + kg(c["kg"]) + " kg", Rys.POMARANCZ);
        }
        Rys.tetno(dc, w / 2, (h * 0.91).toNumber(), hr());
    }

    // ------------------------------------------------------------ koniec
    private function rysujKoniec(dc as Dc) as Void {
        var w = dc.getWidth();
        var h = dc.getHeight();
        var serii = 0;
        var powt = 0;
        var tonaz = 0.0;
        for (var k = 0; k < _t.log.size(); k++) {
            var r = _t.log[k]["r"];
            if (r != null) {
                serii++;
                powt += r as Number;
                var kgw = _t.log[k]["kg"];
                if (kgw != null) {
                    tonaz += (r as Number) * (kgw as Numeric).toFloat();
                }
            }
        }
        Rys.pierscien(dc, 1.0, Rys.ZIELONY, Rys.ZIELONY);
        Rys.ptaszek(dc, w / 2, (h * 0.24).toNumber(), 20);
        Rys.tekst(dc, w / 2, h * 0.42, Graphics.FONT_SMALL, "WORKOUT DONE", Graphics.COLOR_WHITE);
        Rys.tekst(dc, w * 0.32, h * 0.56, Graphics.FONT_NUMBER_MILD, serii.toString(), Rys.POMARANCZ);
        Rys.tekst(dc, w * 0.68, h * 0.56, Graphics.FONT_NUMBER_MILD, powt.toString(), Rys.POMARANCZ);
        Rys.tekst(dc, w * 0.32, h * 0.65, Graphics.FONT_XTINY, "sets", Rys.SZARY);
        Rys.tekst(dc, w * 0.68, h * 0.65, Graphics.FONT_XTINY, "reps", Rys.SZARY);
        Rys.tekst(dc, w / 2, h * 0.74, Graphics.FONT_XTINY, (tonaz / 1000).format("%.1f") + " t lifted", Graphics.COLOR_LT_GRAY);
        Rys.pastylka(dc, w / 2, (h * 0.86).toNumber(), "START  save", Graphics.FONT_XTINY, Rys.ZIELONY, Graphics.COLOR_BLACK);
    }

    // ------------------------------------------------------------ pomocnicze
    private function hr() as Number or Null {
        var info = Activity.getActivityInfo();
        return info != null ? info.currentHeartRate : null;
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
