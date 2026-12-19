import Toybox.Graphics;
import Toybox.Lang;
import Toybox.System;
import Toybox.WatchUi;

// Po zapisie treningu: podsumowanie (czas, tonaz, serie, rekordy, porownanie z poprzednim podobnym treningiem,
// tetno regeneracji, propozycje progresji) + stan wysylki do Trenera. Swipe / UP / DOWN przewija, BACK / START = wyjscie.
class PodsumowanieView extends WatchUi.View {
    const WIERSZ = 40;
    const OKNO = 4;
    var gora as Number = 0;
    private var _wiersze as Array<Array> = [];   // [etykieta, wartosc, kolor]
    private var _stan as String = "Wysyłam do Trenera...";
    private var _y as Float = -1.0;

    function initialize(t as Trening) {
        View.initialize();
        var sek = t.czasTreningu();
        var ton = t.tonaz();
        _wiersze.add(["czas", TreningView.czas(sek) + " · serie " + t.serieRobocze()
            + (t.rozgLog.size() > 0 ? " + " + t.rozgLog.size() + " rozgrz." : ""), Graphics.COLOR_WHITE]);
        var tt = ton.format("%.0f") + " kg";
        var kolor = Graphics.COLOR_WHITE;
        if (t.pt != null && (t.pt as Dictionary)["ton"] != null && ((t.pt as Dictionary)["ton"] as Number) > 0) {
            var p = ((t.pt as Dictionary)["ton"] as Number).toFloat();
            var d = (ton - p) / p * 100;
            tt += "  (" + (d >= 0 ? "+" : "") + d.format("%.0f") + "%)";
            kolor = d >= 0 ? Rys.ZIELONY : Rys.POMARANCZ;
        }
        _wiersze.add(["tonaż (kg × powt.)", tt, kolor]);
        if (t.pt != null) {
            var p = t.pt as Dictionary;
            _wiersze.add(["poprzednio " + p["d"], (p["ton"] != null ? p["ton"] + " kg · " : "") + p["s"] + " serii · "
                + p["min"] + " min", Graphics.COLOR_LT_GRAY]);
        }
        _wiersze.add([t.pobite.size() > 0 ? "rekordy pobite: " + t.pobite.size() : "rekordy",
            t.pobite.size() > 0 ? lista(t.pobite) : "bez nowych", t.pobite.size() > 0 ? Rys.POMARANCZ : Rys.SZARY]);
        var hrr = t.hrrSrednio();
        if (hrr != null) {
            _wiersze.add(["tętno regeneracji", "−" + hrr + " bpm w 60 s (średnio)", Rys.NIEBIESKI]);
        }
        var pp = t.progresja();
        for (var i = 0; i < pp.size(); i++) {
            var x = pp[i] as Dictionary;
            _wiersze.add(["następnym razem", (x["n"] as String) + ": " + (x["kg"] != null ? TreningView.kg(x["kg"]) + " kg × "
                + x["r"] : x["r"] + " powt."), Rys.ZIELONY]);
        }
        if (Siec.skonfigurowane()) {
            new Siec.Wysylacz(method(:poWysylce)).start();
        } else {
            _stan = "log zostaje w zegarku";
        }
    }

    private function lista(a as Array) as String {
        var s = "";
        for (var i = 0; i < a.size(); i++) {
            s += (i > 0 ? ", " : "") + a[i];
        }
        return s;
    }

    function poWysylce(ok as Number, zle as Number) as Void {
        _stan = zle == 0 ? "wysłano do Trenera" : "nie wysłano (telefon?) · ponowię";
        WatchUi.requestUpdate();
    }

    function przewin(o as Number) as Void {
        var max = _wiersze.size() - OKNO;
        gora += o;
        if (gora > max) {
            gora = max;
        }
        if (gora < 0) {
            gora = 0;
        }
        WatchUi.requestUpdate();
    }

    function onUpdate(dc as Dc) as Void {
        var w = dc.getWidth();
        var h = dc.getHeight();
        Rys.tlo(dc);
        var ok = "wysłano do Trenera".equals(_stan);
        Rys.pierscien(dc, 1.0, ok ? Rys.ZIELONY : Rys.NIEBIESKI, Rys.CIEMNY);
        Rys.tekst(dc, w / 2, h * 0.10, Graphics.FONT_XTINY, "ZAPISANO", Rys.ZIELONY);
        Rys.tekst(dc, w / 2, h * 0.17, Graphics.FONT_XTINY, _stan, ok ? Rys.ZIELONY : Graphics.COLOR_LT_GRAY);
        var y0 = (h * 0.23).toNumber();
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
            var r = _wiersze[p];
            Rys.napis(dc, x0 + 4, y + 11, Graphics.FONT_XTINY, r[0] as String, Rys.SZARY, szer, true);
            Rys.napis(dc, x0 + 4, y + 30, Graphics.FONT_XTINY, r[1] as String, r[2] as Number, szer, true);
        }
        Rys.koniecKlipu(dc);
        if (gora + OKNO < _wiersze.size()) {
            Rys.strzalka(dc, w / 2, (h * 0.90).toNumber(), -1, Rys.SZARY);
        } else {
            Rys.tekst(dc, w / 2, h * 0.90, Graphics.FONT_XTINY, "BACK  wyjście", Rys.SZARY);
        }
    }
}

class PodsumowanieDelegate extends WatchUi.BehaviorDelegate {
    private var _v as PodsumowanieView;

    function initialize(v as PodsumowanieView) {
        BehaviorDelegate.initialize();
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
        System.exit();
    }

    function onSelect() as Boolean {
        System.exit();
    }
}
