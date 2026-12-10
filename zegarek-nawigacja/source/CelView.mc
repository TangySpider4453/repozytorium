import Toybox.Activity;
import Toybox.Attention;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.Timer;
import Toybox.WatchUi;

// Ekran jednego celu: strzalka w strone celu (kompas), odleglosc, nazwa, przycisk NAWIGUJ.
// START / dotkniecie przycisku = nawigacja Garmina. W dol / MENU = opcje (ulubione, nazwa, usun).
class CelView extends WatchUi.View {
    var x as Dictionary;
    var nowy as Boolean;
    private var _timer as Timer.Timer or Null = null;
    var yPrzycisk as Number = 0;
    var hPrzycisk as Number = 0;
    var xOpcje as Number = -1;   // Edge: prawa krawedz przycisku "Opcje" (-1 = brak)

    function initialize(cel as Dictionary, czyNowy as Boolean) {
        View.initialize();
        x = cel;
        nowy = czyNowy;
    }

    function onShow() as Void {
        // po "Usun" w opcjach wracamy od razu do listy
        if (app().poUsunieciu) {
            app().poUsunieciu = false;
            WatchUi.popView(WatchUi.SLIDE_RIGHT);
            return;
        }
        if (nowy) {
            sygnal();
        }
        _timer = new Timer.Timer();
        (_timer as Timer.Timer).start(method(:tik), 1000, true);
    }

    function onHide() as Void {
        if (_timer != null) {
            (_timer as Timer.Timer).stop();
            _timer = null;
        }
    }

    function tik() as Void {
        WatchUi.requestUpdate();
    }

    static function sygnal() as Void {
        if (Attention has :vibrate) {
            Attention.vibrate([new Attention.VibeProfile(80, 250), new Attention.VibeProfile(0, 150), new Attention.VibeProfile(80, 250)]);
        }
        if (Attention has :playTone) {
            try {
                Attention.playTone(Attention.TONE_ALERT_HI);
            } catch (e) {
            }
        }
    }

    // kat strzalki (rad, 0 = w gore ekranu) albo null, gdy brak pozycji
    function kat() as Float or Null {
        var p = Miejsca.pozycja();
        if (p == null) {
            return null;
        }
        var az = Cel.azymut(p[0], p[1], x["la"] as Double, x["lo"] as Double);
        var kurs = 0.0;
        var info = Activity.getActivityInfo();
        if (info != null && info.currentHeading != null) {
            kurs = info.currentHeading as Float;
        }
        return (az - kurs).toFloat();
    }

    function onUpdate(dc as Graphics.Dc) as Void {
        dc.setColor(Graphics.COLOR_WHITE, Uklad.TLO);
        dc.clear();
        var w = dc.getWidth();
        var h = dc.getHeight();
        var typ = Uklad.typ(w, h);
        var okr = typ == Uklad.OKRAGLY;
        var duzy = typ == Uklad.EDGE_DUZY || typ == Uklad.KWADRAT;

        // etykieta na gorze
        var et = nowy ? "NOWY CEL" : (x["u"] == true ? "ULUBIONE" : "CEL");
        var ke = nowy ? Uklad.ZIELONY : (x["u"] == true ? Uklad.ZOLTY : Uklad.AKCENT_CIEMNY);
        var fe = Graphics.FONT_XTINY;
        var ye = okr ? h * 0.12 : h * 0.06;
        var we = dc.getTextWidthInPixels(et, fe) + 18;
        Uklad.przycisk(dc, w / 2, ye, we, dc.getFontHeight(fe) + 4, ke, et, fe);

        // nazwa
        var fn = duzy ? Graphics.FONT_LARGE : Graphics.FONT_MEDIUM;
        var yn = okr ? h * 0.24 : h * 0.17;
        var szer = okr ? Uklad.cieciwa(w, yn) * 2 - 20 : w - 20;
        var nazwa = x["n"] as String;
        if (dc.getTextWidthInPixels(nazwa, fn) > szer) {
            fn = duzy ? Graphics.FONT_MEDIUM : Graphics.FONT_SMALL;
        }
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(w / 2, yn, fn, Uklad.przytnij(dc, nazwa, fn, szer), Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);

        // kompas ze strzalka
        var yk = okr ? h * 0.45 : h * 0.42;
        var rk = okr ? w * 0.13 : (typ == Uklad.KWADRAT ? w * 0.13 : (duzy ? w * 0.2 : w * 0.17));
        dc.setPenWidth(2);
        dc.setColor(Uklad.CIEMNY, Graphics.COLOR_TRANSPARENT);
        dc.drawCircle(w / 2, yk, rk);
        dc.setPenWidth(1);
        var k = kat();
        if (k != null) {
            Uklad.strzalka(dc, w / 2, yk, rk * 0.72, k, Uklad.AKCENT);
        } else {
            dc.setColor(Uklad.SZARY, Graphics.COLOR_TRANSPARENT);
            dc.drawText(w / 2, yk, Graphics.FONT_XTINY, "szukam GPS", Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
        }

        // odleglosc
        var d = Miejsca.odleglosc(x);
        var yd = yk + rk + dc.getFontHeight(Graphics.FONT_MEDIUM) * 0.6;
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(w / 2, yd, duzy ? Graphics.FONT_LARGE : Graphics.FONT_MEDIUM, d != null ? d : "--", Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);

        // przycisk NAWIGUJ
        var fb = duzy ? Graphics.FONT_MEDIUM : Graphics.FONT_SMALL;
        hPrzycisk = dc.getFontHeight(fb) + (duzy ? 16 : 8);
        yPrzycisk = (okr ? h * 0.80 : h - hPrzycisk / 2 - (typ == Uklad.KWADRAT ? h * 0.08 : h * 0.05)).toNumber();
        if (typ == Uklad.EDGE_MALY || typ == Uklad.EDGE_DUZY) {
            // Edge: dwa przyciski obok siebie - Opcje (szary) i NAWIGUJ (zielony)
            var m = duzy ? 14 : 8;
            var wo = ((w - m * 3) * 0.36).toNumber();
            var wn = w - m * 3 - wo;
            xOpcje = m + wo;
            Uklad.przycisk(dc, m + wo / 2, yPrzycisk, wo, hPrzycisk, Uklad.CIEMNY, "Opcje", fb);
            Uklad.przycisk(dc, m * 2 + wo + wn / 2, yPrzycisk, wn, hPrzycisk, Uklad.ZIELONY, "NAWIGUJ", fb);
            return;
        }
        xOpcje = -1;
        var wb = okr ? Uklad.cieciwa(w, yPrzycisk + hPrzycisk / 2) * 2 - 16 : w * 0.8;
        Uklad.przycisk(dc, w / 2, yPrzycisk, wb, hPrzycisk, Uklad.ZIELONY, "NAWIGUJ", fb);

        // podpowiedz opcji
        var yo = okr ? h * 0.93 : yPrzycisk - hPrzycisk / 2 - dc.getFontHeight(Graphics.FONT_XTINY) * 0.7;
        dc.setColor(Uklad.SZARY, Graphics.COLOR_TRANSPARENT);
        if (typ == Uklad.KWADRAT) {
            // kwadratowy zegarek: przytrzymanie = opcje (bez podpisu, brak miejsca)
        } else if (okr) {
            var c = 6;
            dc.fillPolygon([[w / 2 - c, yo - c / 2], [w / 2 + c, yo - c / 2], [w / 2, yo + c / 2]]);
        } else {
            dc.drawText(w / 2, yo, Graphics.FONT_XTINY, Uklad.dotyk() ? "przytrzymaj: opcje" : "MENU: opcje", Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
        }
    }
}

class CelDelegate extends WatchUi.BehaviorDelegate {
    private var _v as CelView;

    function initialize(v as CelView) {
        BehaviorDelegate.initialize();
        _v = v;
    }

    function onKey(evt as WatchUi.KeyEvent) as Boolean {
        if (Wejscie.zatwierdz(evt)) {
            nawiguj();
            return true;
        }
        return false;
    }

    function onSelect() as Boolean {
        if (Uklad.dotyk()) {
            return false;   // dotkniecie -> onTap (przyciski Opcje / NAWIGUJ)
        }
        nawiguj();
        return true;
    }

    function onTap(evt as WatchUi.ClickEvent) as Boolean {
        var xy = evt.getCoordinates();
        var y = xy[1];
        if ((y - _v.yPrzycisk).abs() <= _v.hPrzycisk) {
            if (_v.xOpcje > 0 && xy[0] <= _v.xOpcje) {
                onMenu();
            } else {
                nawiguj();
            }
        }
        return true;
    }

    function onHold(evt as WatchUi.ClickEvent) as Boolean {
        return onMenu();
    }

    function onNextPage() as Boolean {
        return onMenu();
    }

    function onMenu() as Boolean {
        WatchUi.pushView(new OpcjeMenu(_v.x), new OpcjeDelegate(_v.x), WatchUi.SLIDE_UP);
        return true;
    }

    function nawiguj() as Void {
        var blad = Miejsca.nawiguj(_v.x);
        if (blad != null) {
            Komunikat.pokaz(blad as String);
        }
        odswiezGlowne();
    }
}

// Opcje miejsca (natywne menu Garmina)
class OpcjeMenu extends WatchUi.Menu2 {
    function onShow() as Void {
        Menu2.onShow();
        if (app().poUsunieciu) {
            WatchUi.popView(WatchUi.SLIDE_IMMEDIATE);
        }
    }

    function initialize(x as Dictionary) {
        Menu2.initialize({:title => x["n"] as String});
        addItem(new WatchUi.MenuItem(x["u"] == true ? "Usuń z ulubionych" : "Do ulubionych", null, :ulubione, null));
        addItem(new WatchUi.MenuItem("Zmień nazwę", null, :nazwa, null));
        addItem(new WatchUi.MenuItem("Współrzędne", (x["la"] as Double).format("%.5f") + ", " + (x["lo"] as Double).format("%.5f"), :wsp, null));
        addItem(new WatchUi.MenuItem("Usuń", null, :usun, null));
    }
}

class OpcjeDelegate extends WatchUi.Menu2InputDelegate {
    private var _x as Dictionary;

    function initialize(x as Dictionary) {
        Menu2InputDelegate.initialize();
        _x = x;
    }

    function onSelect(it as WatchUi.MenuItem) as Void {
        var id = it.getId();
        if (id == :ulubione) {
            _x["u"] = _x["u"] != true;
            Miejsca.zmien(_x, _x);
            odswiezGlowne();
            WatchUi.popView(WatchUi.SLIDE_DOWN);
        } else if (id == :nazwa) {
            if (WatchUi has :TextPicker) {
                WatchUi.pushView(new WatchUi.TextPicker(_x["n"] as String), new NazwaDelegate(_x), WatchUi.SLIDE_DOWN);
            }
        } else if (id == :usun) {
            WatchUi.pushView(new WatchUi.Confirmation("Usunąć " + (_x["n"] as String) + "?"), new UsunDelegate(_x), WatchUi.SLIDE_UP);
        }
    }
}

class NazwaDelegate extends WatchUi.TextPickerDelegate {
    private var _x as Dictionary;

    function initialize(x as Dictionary) {
        TextPickerDelegate.initialize();
        _x = x;
    }

    function onTextEntered(tekst as String, zmieniony as Boolean) as Boolean {
        var n = Cel.skroc(Cel.oczysc(tekst), 40);
        if (zmieniony && n.length() > 0) {
            Miejsca.usunPunkt(_x["n"] as String);
            _x["n"] = n;
            _x["r"] = true;
            Miejsca.zmien(_x, _x);
            odswiezGlowne();
        }
        return true;
    }
}

class UsunDelegate extends WatchUi.ConfirmationDelegate {
    private var _x as Dictionary;

    function initialize(x as Dictionary) {
        ConfirmationDelegate.initialize();
        _x = x;
    }

    function onResponse(odp as WatchUi.Confirm) as Boolean {
        if (odp == WatchUi.CONFIRM_YES) {
            Miejsca.usun(_x);
            odswiezGlowne();
            app().poUsunieciu = true;
        }
        return true;
    }
}
