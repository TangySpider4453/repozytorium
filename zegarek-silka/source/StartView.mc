import Toybox.Graphics;
import Toybox.Lang;
import Toybox.WatchUi;

// Ekran startowy: pobiera plan z Trenera (albo bierze dzisiejszy z pamieci), START = zaczynamy.
class StartView extends WatchUi.View {
    var plan as Dictionary or Null = null;
    var stan as String = "Ładowanie...";
    var offline as Boolean = false;
    var demo as Boolean = false;
    private var _wyslane as String = "";

    function initialize() {
        View.initialize();
        pobierz();
        if (Siec.kolejka().size() > 0) {
            new Siec.Wysylacz(method(:poWysylce)).start();
        }
    }

    function pobierz() as Void {
        if (!Siec.skonfigurowane()) {
            plan = Siec.planZPamieci();
            if (plan == null) {
                plan = Siec.planDemo();
                demo = true;
            }
            stan = "";
            return;
        }
        stan = "Ładowanie...";
        plan = null;
        Siec.pobierzPlan(method(:odpowiedz));
        WatchUi.requestUpdate();
    }

    function odpowiedz(kod as Number, dane as Dictionary or String or Null) as Void {
        if (kod == 200 && dane instanceof Dictionary) {
            var d = dane as Dictionary;
            if (d["brak"] != null) {
                stan = "Dziś bez siłowni" + (d["nast"] != null ? "\nnastępna: " + d["nast"] : "");
            } else {
                plan = d;
                offline = false;
                stan = "";
                Siec.zapamietajPlan(d);
            }
        } else {
            plan = Siec.planZPamieci();
            offline = plan != null;
            stan = plan != null ? "" : (kod == 401 ? "Zły token" : "Brak połączenia (" + kod + ")\nSTART: ponów");
        }
        WatchUi.requestUpdate();
    }

    function poWysylce(ok as Number, zle as Number) as Void {
        _wyslane = ok > 0 ? "Wysłano zaległe: " + ok : "";
        WatchUi.requestUpdate();
    }

    function onUpdate(dc as Dc) as Void {
        var w = dc.getWidth();
        var h = dc.getHeight();
        Rys.tlo(dc);
        Rys.pierscien(dc, 1.0, Rys.POMARANCZ, Rys.POMARANCZ);
        Rys.hantel(dc, w / 2, (h * 0.19).toNumber(), Rys.POMARANCZ);
        Rys.tekst(dc, w / 2, h * 0.31, Graphics.FONT_XTINY, "SIŁOWNIA", Rys.POMARANCZ);

        if (plan == null) {
            Rys.tekst(dc, w / 2, h * 0.55, Graphics.FONT_TINY, stan, Graphics.COLOR_WHITE);
        } else {
            var p = plan as Dictionary;
            var c = p["c"] as Array or Null;
            var ile = 0;
            var serii = 0;
            var minut = 0;
            if (c != null) {
                for (var k = 0; k < c.size(); k++) {
                    var e = c[k] as Dictionary;
                    if (e["min"] == null) {
                        ile++;
                        serii += e["s"] != null ? e["s"] as Number : 1;
                    }
                }
            }
            minut = serii * 2 + 10;                     // z grubsza: seria + przerwa ~2 min, plus rozgrzewka
            Rys.dopasowany(dc, h * 0.44, Graphics.FONT_MEDIUM, p["t"] as String, Graphics.COLOR_WHITE, 0.78);
            // trzy liczby: cwiczenia, serie, ~minuty
            var xs = [w * 0.27, w * 0.50, w * 0.73];
            var wart = [ile.toString(), serii.toString(), "~" + minut];
            var opis = ["ćwiczeń", "serii", "min"];
            for (var i = 0; i < 3; i++) {
                Rys.tekst(dc, xs[i], h * 0.59, Graphics.FONT_SMALL, wart[i], Graphics.COLOR_WHITE);
                Rys.tekst(dc, xs[i], h * 0.67, Graphics.FONT_XTINY, opis[i], Rys.SZARY);
            }
            if (demo) {
                Rys.tekst(dc, w / 2, h * 0.735, Graphics.FONT_XTINY, "demo · ustaw Trenera w Connect IQ", Graphics.COLOR_YELLOW);
            } else if (offline) {
                Rys.tekst(dc, w / 2, h * 0.735, Graphics.FONT_XTINY, "offline · zapisany plan", Graphics.COLOR_YELLOW);
            }
            Rys.pastylka(dc, w / 2, (h * 0.85).toNumber(), "START", Graphics.FONT_SMALL, Rys.ZIELONY, Graphics.COLOR_BLACK);
        }
        if (!_wyslane.equals("")) {
            Rys.tekst(dc, w / 2, h * 0.93, Graphics.FONT_XTINY, _wyslane, Rys.SZARY);
        }
    }
}

class StartDelegate extends WatchUi.BehaviorDelegate {
    private var _v as StartView;

    function initialize(v as StartView) {
        BehaviorDelegate.initialize();
        _v = v;
    }

    function onSelect() as Boolean {
        if (_v.plan == null) {
            _v.pobierz();
            return true;
        }
        var t = new Trening(_v.plan as Dictionary);
        app().trening = t;
        t.start();
        var tv = new TreningView(t);
        WatchUi.switchToView(tv, new TreningDelegate(t, tv), WatchUi.SLIDE_LEFT);
        return true;
    }
}
