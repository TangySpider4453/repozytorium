import Toybox.Graphics;
import Toybox.Lang;
import Toybox.SensorHistory;
import Toybox.System;
import Toybox.Time;
import Toybox.WatchUi;

// Wykres tetna z ostatnich 30 min (historia zegarka; zapasowo probki z treningu co 5 s), z najwyzszym i najnizszym.
// Dane liczone raz przy otwarciu (60 przedzialow po 30 s), ekran rysuje sie tylko wtedy, gdy trzeba.
class TetnoView extends WatchUi.View {
    const OKRES = 1800;     // s
    const KUBLY = 60;
    private var _t as Trening;
    private var _kubly as Array = [];         // srednie tetno w przedziale albo null
    private var _min as Number = 0;
    private var _max as Number = 0;
    private var _iMin as Number = -1;
    private var _iMax as Number = -1;

    function initialize(t as Trening) {
        View.initialize();
        _t = t;
        policz();
    }

    private function policz() as Void {
        var suma = new [KUBLY] as Array<Number>;
        var ile = new [KUBLY] as Array<Number>;
        for (var i = 0; i < KUBLY; i++) {
            suma[i] = 0;
            ile[i] = 0;
        }
        var teraz = Time.now().value();
        if (Toybox has :SensorHistory && SensorHistory has :getHeartRateHistory) {
            var it = SensorHistory.getHeartRateHistory({:period => new Time.Duration(OKRES),
                :order => SensorHistory.ORDER_OLDEST_FIRST});
            var p = it.next();
            while (p != null) {
                if (p.data != null && p.when != null && (p.data as Number) > 0) {
                    var k = KUBLY - 1 - (teraz - (p.when as Time.Moment).value()) * KUBLY / OKRES;
                    if (k >= 0 && k < KUBLY) {
                        suma[k] += p.data as Number;
                        ile[k]++;
                    }
                }
                p = it.next();
            }
        }
        {                                         // probki z tego treningu co 5 s [sekunda zegara, tetno, ...]
            var h = _t.hrHist;
            var sek = System.getTimer() / 1000;
            for (var i = 0; i + 1 < h.size(); i += 2) {
                var k = KUBLY - 1 - (sek - h[i]) * KUBLY / OKRES;
                if (k >= 0 && k < KUBLY) {
                    suma[k] += h[i + 1];
                    ile[k]++;
                }
            }
        }
        _kubly = new [KUBLY];
        for (var i = 0; i < KUBLY; i++) {
            if (ile[i] > 0) {
                var v = suma[i] / ile[i];
                _kubly[i] = v;
                if (_iMax < 0 || v > _max) {
                    _max = v;
                    _iMax = i;
                }
                if (_iMin < 0 || v < _min) {
                    _min = v;
                    _iMin = i;
                }
            }
        }
    }

    function onUpdate(dc as Dc) as Void {
        var w = dc.getWidth();
        var h = dc.getHeight();
        Rys.tlo(dc);
        Rys.pierscien(dc, 1.0, Graphics.COLOR_RED, Graphics.COLOR_RED);
        Rys.tekst(dc, w / 2, h * 0.13, Graphics.FONT_XTINY, "TĘTNO  ·  30 MIN", Graphics.COLOR_RED);
        var teraz = _t.tetno();
        Rys.tetno(dc, w / 2, (h * 0.24).toNumber(), teraz > 0 ? teraz : null);

        if (_iMax < 0) {
            Rys.tekst(dc, w / 2, h * 0.55, Graphics.FONT_TINY, "brak danych", Rys.SZARY);
            return;
        }
        var x0 = w * 0.13;
        var x1 = w * 0.87;
        var y0 = h * 0.38;
        var y1 = h * 0.70;
        var zakres = _max - _min < 10 ? 10 : _max - _min;
        var dol = _min - 2;
        // siatka: linie min i max
        dc.setColor(Rys.SZARY, Graphics.COLOR_TRANSPARENT);
        dc.drawLine(x0, y1, x1, y1);
        dc.drawLine(x0, y0, x1, y0);
        // wykres
        dc.setPenWidth(2);
        dc.setColor(Graphics.COLOR_RED, Graphics.COLOR_TRANSPARENT);
        var px = null;
        var py = null;
        var luka = 0;
        for (var i = 0; i < KUBLY; i++) {
            var v = _kubly[i];
            if (v == null) {
                luka++;
                if (luka > 8) {                       // dziura > 4 min: przerwa w linii
                    px = null;
                }
                continue;
            }
            luka = 0;
            var x = x0 + (x1 - x0) * i / (KUBLY - 1);
            var y = y1 - (y1 - y0) * ((v as Number) - dol) / (zakres + 4);
            if (px != null) {
                dc.drawLine(px as Numeric, py as Numeric, x, y);
            }
            px = x;
            py = y;
        }
        dc.setPenWidth(1);
        // najwyzsze i najnizsze: kropka + wartosc
        punkt(dc, _iMax, _max, x0, x1, y0, y1, dol, zakres, -14, Rys.POMARANCZ);
        punkt(dc, _iMin, _min, x0, x1, y0, y1, dol, zakres, 14, Rys.NIEBIESKI);
        Rys.tekst(dc, x0 + 14, h * 0.76, Graphics.FONT_XTINY, "-30", Rys.SZARY);
        Rys.tekst(dc, x1 - 24, h * 0.76, Graphics.FONT_XTINY, "teraz", Rys.SZARY);
        Rys.tekst(dc, w / 2, h * 0.86, Graphics.FONT_XTINY, "min " + _min + "  ·  max " + _max, Graphics.COLOR_LT_GRAY);
    }

    private function punkt(dc as Dc, i as Number, v as Number, x0 as Float, x1 as Float, y0 as Float, y1 as Float,
            dol as Number, zakres as Number, dy as Number, kolor as Number) as Void {
        var x = x0 + (x1 - x0) * i / (KUBLY - 1);
        var y = y1 - (y1 - y0) * (v - dol) / (zakres + 4);
        dc.setColor(kolor, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(x, y, 4);
        var tx = x < x0 + 14 ? x0 + 14 : (x > x1 - 14 ? x1 - 14 : x);
        Rys.tekst(dc, tx, y + dy, Graphics.FONT_XTINY, v.toString(), kolor);
    }
}
