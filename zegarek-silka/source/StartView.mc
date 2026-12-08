import Toybox.Graphics;
import Toybox.Lang;
import Toybox.WatchUi;

// Ekran startowy: pobiera plan z Trenera (albo bierze dzisiejszy z pamieci), START = zaczynamy.
class StartView extends WatchUi.View {
    var plan as Dictionary or Null = null;
    var stan as String = "Loading...";
    var offline as Boolean = false;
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
            stan = plan != null ? "" : "No config\n(build without\nsilka.json)";
            return;
        }
        stan = "Loading...";
        plan = null;
        Siec.pobierzPlan(method(:odpowiedz));
        WatchUi.requestUpdate();
    }

    function odpowiedz(kod as Number, dane as Dictionary or String or Null) as Void {
        if (kod == 200 && dane instanceof Dictionary) {
            var d = dane as Dictionary;
            if (d["brak"] != null) {
                stan = "No strength today" + (d["nast"] != null ? "\nnext: " + d["nast"] : "");
            } else {
                plan = d;
                offline = false;
                stan = "";
                Siec.zapamietajPlan(d);
            }
        } else {
            plan = Siec.planZPamieci();
            offline = plan != null;
            stan = plan != null ? "" : (kod == 401 ? "Bad token" : "No connection (" + kod + ")\nSTART: retry");
        }
        WatchUi.requestUpdate();
    }

    function poWysylce(ok as Number, zle as Number) as Void {
        _wyslane = ok > 0 ? "Sent " + ok + " old log(s)" : "";
        WatchUi.requestUpdate();
    }

    function onUpdate(dc as Dc) as Void {
        var w = dc.getWidth();
        var h = dc.getHeight();
        var j = Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER;
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
        dc.clear();
        dc.setColor(Graphics.COLOR_ORANGE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(w / 2, h * 0.15, Graphics.FONT_SMALL, "STRENGTH", j);

        if (plan == null) {
            dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
            dc.drawText(w / 2, h / 2, Graphics.FONT_TINY, stan, j);
        } else {
            var p = plan as Dictionary;
            var c = p["c"] as Array or Null;
            var ile = 0;
            var serii = 0;
            if (c != null) {
                for (var k = 0; k < c.size(); k++) {
                    var e = c[k] as Dictionary;
                    if (e["min"] == null) {
                        ile++;
                        serii += e["s"] != null ? e["s"] as Number : 1;
                    }
                }
            }
            dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
            dc.drawText(w / 2, h * 0.36, Graphics.FONT_MEDIUM,
                Graphics.fitTextToArea(p["t"] as String, Graphics.FONT_MEDIUM, w * 0.8, h * 0.2, true), j);
            dc.setColor(Graphics.COLOR_LT_GRAY, Graphics.COLOR_TRANSPARENT);
            dc.drawText(w / 2, h * 0.55, Graphics.FONT_TINY, ile + " exercises, " + serii + " sets", j);
            if (offline) {
                dc.setColor(Graphics.COLOR_YELLOW, Graphics.COLOR_TRANSPARENT);
                dc.drawText(w / 2, h * 0.66, Graphics.FONT_XTINY, "offline (saved plan)", j);
            }
            dc.setColor(Graphics.COLOR_GREEN, Graphics.COLOR_TRANSPARENT);
            dc.drawText(w / 2, h * 0.78, Graphics.FONT_SMALL, "START", j);
        }
        if (!_wyslane.equals("")) {
            dc.setColor(Graphics.COLOR_LT_GRAY, Graphics.COLOR_TRANSPARENT);
            dc.drawText(w / 2, h * 0.90, Graphics.FONT_XTINY, _wyslane, j);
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
        WatchUi.switchToView(tv, new TreningDelegate(t), WatchUi.SLIDE_LEFT);
        return true;
    }
}
