import Toybox.Graphics;
import Toybox.Lang;
import Toybox.WatchUi;

// Ekran startowy: pobiera plan z Trenera (albo bierze dzisiejszy z pamieci), START = zaczynamy.
// Gdy dzis siłka zrobiona / trening innego sportu / wolne: komunikat, bez startu. Swipe w gore (DOWN) = kalendarz.
class StartView extends WatchUi.View {
    var plan as Dictionary or Null = null;
    var stan as String = "Ładowanie...";
    var offline as Boolean = false;
    var demo as Boolean = false;
    var zKalendarza as String or Null = null;   // plan wybrany w kalendarzu ("śr 09.12")
    var brak as Dictionary or Null = null;      // {pow: zrobiony|inny|wolne, t, z, nast}
    private var _wyslane as String = "";

    function initialize() {
        View.initialize();
        pobierz();
        if (Siec.kolejka().size() > 0) {
            new Siec.Wysylacz(method(:poWysylce)).start();
        }
    }

    function pobierz() as Void {
        brak = null;
        zKalendarza = null;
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
                brak = d;
                plan = null;
                stan = "";
            } else if (Siec.zrobionyDzis(d["id"] as Number or Null)) {
                brak = {"pow" => "zrobiony", "t" => d["t"]};   // zapisany tu, Trener jeszcze nie wie
                stan = "";
            } else {
                plan = d;
                offline = false;
                stan = "";
                Siec.zapamietajPlan(d);
            }
            Siec.pobierzRekordy(method(:rekordy));       // po planie (jedno zapytanie naraz)
        } else {
            plan = Siec.planZPamieci();
            offline = plan != null;
            if (plan != null && Siec.zrobionyDzis((plan as Dictionary)["id"] as Number or Null)) {
                brak = {"pow" => "zrobiony", "t" => (plan as Dictionary)["t"]};
                plan = null;
            }
            stan = plan != null || brak != null ? "" : (kod == 401 ? "Zły token" : "Brak połączenia (" + kod + ")\nSTART: ponów");
        }
        WatchUi.requestUpdate();
    }

    function rekordy(kod as Number, dane as Dictionary or String or Null) as Void {
        if (kod == 200 && dane instanceof Dictionary && (dane as Dictionary)["r"] instanceof Dictionary) {
            Rekordy.polacz((dane as Dictionary)["r"] as Dictionary);
        }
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

        if (brak != null) {
            dzienBez(dc, w, h, brak as Dictionary);
        } else if (plan == null) {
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
            if (zKalendarza != null) {
                Rys.tekst(dc, w / 2, h * 0.735, Graphics.FONT_XTINY, "z kalendarza: " + zKalendarza, Rys.NIEBIESKI);
            } else if (demo) {
                Rys.tekst(dc, w / 2, h * 0.735, Graphics.FONT_XTINY, "demo · ustaw Trenera w Connect IQ", Graphics.COLOR_YELLOW);
            } else if (offline) {
                Rys.tekst(dc, w / 2, h * 0.735, Graphics.FONT_XTINY, "offline · zapisany plan", Graphics.COLOR_YELLOW);
            }
            Rys.pastylka(dc, w / 2, (h * 0.85).toNumber(), "START", Graphics.FONT_SMALL, Rys.ZIELONY, Graphics.COLOR_BLACK);
        }
        if (!_wyslane.equals("")) {
            Rys.tekst(dc, w / 2, h * 0.93, Graphics.FONT_XTINY, _wyslane, Rys.SZARY);
        } else if (plan != null) {
            Rys.strzalka(dc, w / 2, (h * 0.955).toNumber(), 1, Rys.SZARY);   // swipe w gore = kalendarz
        }
    }

    // dzis nie ma czego zaczac: zrobione / inny sport / wolne (+ nastepna siłka)
    private function dzienBez(dc as Dc, w as Number, h as Number, b as Dictionary) as Void {
        var pow = b["pow"];
        if ("zrobiony".equals(pow)) {
            Rys.ptaszek(dc, w / 2, (h * 0.45).toNumber(), 17);
            Rys.tekst(dc, w / 2, h * 0.58, Graphics.FONT_SMALL, "Dziś zrobione", Graphics.COLOR_WHITE);
            Rys.dopasowany(dc, h * 0.665, Graphics.FONT_XTINY, b["t"] != null ? b["t"] as String : "", Rys.SZARY, 0.8);
        } else if ("inny".equals(pow)) {
            Rys.tekst(dc, w / 2, h * 0.45, Graphics.FONT_SMALL, "Dziś nie siłownia", Graphics.COLOR_WHITE);
            Rys.dopasowany(dc, h * 0.56, Graphics.FONT_XTINY, (b["t"] != null ? b["t"] as String : "")
                + (b["z"] == 1 ? " (zrobiony)" : ""), b["z"] == 1 ? Rys.ZIELONY : Rys.NIEBIESKI, 0.85);
        } else {
            Rys.tekst(dc, w / 2, h * 0.50, Graphics.FONT_MEDIUM, "Dziś wolne", Graphics.COLOR_WHITE);
        }
        if (b["nast"] != null) {
            Rys.tekst(dc, w / 2, h * 0.74, Graphics.FONT_XTINY, "następna siłka: " + Siec.dzienKrotko(b["nast"] as String),
                Rys.POMARANCZ);
        }
        Rys.strzalka(dc, w / 2, (h * 0.835).toNumber(), 1, Graphics.COLOR_LT_GRAY);
        Rys.tekst(dc, w / 2, h * 0.89, Graphics.FONT_XTINY, "kalendarz", Rys.SZARY);
    }
}

class StartDelegate extends Przyciski {
    private var _v as StartView;

    function initialize(v as StartView) {
        Przyciski.initialize();
        _v = v;
    }

    // swipe z gory na dol albo UP: rekordy
    function onPreviousPage() as Boolean {
        var r = new RekordyView();
        WatchUi.pushView(r, new RekordyDelegate(r), WatchUi.SLIDE_DOWN);
        return true;
    }

    // swipe z dolu do gory albo DOWN: kalendarz najblizszych treningow
    function onNextPage() as Boolean {
        var k = new KalendarzView();
        WatchUi.pushView(k, new KalendarzDelegate(k), WatchUi.SLIDE_UP);
        return true;
    }

    function onSelect() as Boolean {
        if (_v.plan == null || _v.brak != null) {
            _v.pobierz();                            // bez planu / dzis nic do zrobienia: tylko odswiez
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
