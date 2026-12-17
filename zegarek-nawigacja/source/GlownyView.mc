import Toybox.Application;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.System;
import Toybox.WatchUi;

// Ekran glowny: ulubione, ostatnie cele, "Zapisz to miejsce", "Kanal ntfy".
// Okragly zegarek: karuzela (wybrany wiersz duzy na srodku). Prostokat (Edge, kwadratowy zegarek): lista z paskiem.
class GlownyView extends WatchUi.View {
    var pozycje as Array = [];
    var wybrany as Number = 0;
    private var _gora as Number = 0;      // pierwszy widoczny wiersz (lista prostokatna)
    private var _wiersz as Number = 40;   // wysokosc wiersza (px) ostatnio rysowana
    private var _naglowek as Number = 40;
    var naStronie as Number = 1;
    // :wszystko (Edge: jedna lista), :ulubione / :ostatnie (zegarki: z siatki ikon)
    var tryb as Symbol = :wszystko;

    function initialize(t as Symbol) {
        View.initialize();
        tryb = t;
        odswiez();
    }

    function tytulEkranu() as String {
        if (tryb == :ulubione) {
            return "ZAPISANE";
        }
        if (tryb == :ostatnie) {
            return "OSTATNIE";
        }
        return "NAWIGUJ DO";
    }

    function onShow() as Void {
        odswiez();
    }

    function odswiez() as Void {
        var stary = pozycje.size() > 0 ? pozycje[wybrany] : null;
        var w = [];
        if (tryb != :ostatnie) {
            var u = Miejsca.ulubione();
            for (var i = 0; i < u.size(); i++) {
                w.add({"r" => :gwiazda, "x" => u[i]});
            }
        }
        if (tryb != :ulubione) {
            var o = Miejsca.ostatnie();
            for (var i = 0; i < o.size(); i++) {
                var ul = (o[i] as Dictionary)["u"] == true;
                if (tryb == :ostatnie) {
                    w.add({"r" => ul ? :gwiazda : :zegar, "x" => o[i]});
                } else if (!ul) {
                    w.add({"r" => :pin, "x" => o[i]});
                }
            }
        }
        if (tryb == :wszystko) {
            w.add({"r" => :plus, "t" => "Zapisz to miejsce"});
            w.add({"r" => :kanal, "t" => "Kanał ntfy"});
        }
        pozycje = w;
        // nowy cel na gorze ostatnich -> zaznacz go; inaczej zostan na tym samym
        wybrany = 0;
        if (stary != null && (stary as Dictionary)["x"] == null) {
            for (var i = 0; i < w.size(); i++) {
                if ((w[i] as Dictionary)["r"] == (stary as Dictionary)["r"]) {
                    wybrany = i;
                }
            }
        }
        WatchUi.requestUpdate();
    }

    function tytul(p as Dictionary) as String {
        if (p["x"] != null) {
            return (p["x"] as Dictionary)["n"] as String;
        }
        return p["t"] as String;
    }

    function podpis(p as Dictionary) as String {
        var x = p["x"];
        if (x != null) {
            var d = Miejsca.odleglosc(x as Dictionary);
            var u = (x as Dictionary)["u"] == true;
            return (d != null ? d as String : (u ? "ulubione" : "ostatnie"));
        }
        if (p["r"] == :plus) {
            return "bieżąca pozycja GPS";
        }
        var k = Odbior.kanal();
        return k.length() > 0 ? k : "nie ustawiony";
    }

    function kolor(p as Dictionary) as Number {
        var r = p["r"];
        if (r == :gwiazda) { return Uklad.ZOLTY; }
        if (r == :plus) { return Uklad.ZIELONY; }
        if (r == :kanal) { return Uklad.CIEMNY; }
        return Uklad.AKCENT_CIEMNY;
    }

    // status odbioru: [tekst, kolor kropki]
    function status() as Array {
        var a = app();
        if (a.status != null) {
            return [a.status, Uklad.ZOLTY];
        }
        if (Odbior.kanal().length() == 0) {
            return ["ustaw kanał ntfy", Uklad.ZOLTY];
        }
        return ["czekam na telefon", Uklad.ZIELONY_JASNY];
    }

    function przesun(o as Number) as Void {
        var n = pozycje.size();
        if (n == 0) {
            return;
        }
        wybrany = (wybrany + o + n) % n;
        WatchUi.requestUpdate();
    }

    function onUpdate(dc as Graphics.Dc) as Void {
        dc.setColor(Graphics.COLOR_WHITE, Uklad.TLO);
        dc.clear();
        var w = dc.getWidth();
        var h = dc.getHeight();
        if (pozycje.size() == 0) {
            dc.setColor(Uklad.AKCENT, Graphics.COLOR_TRANSPARENT);
            dc.drawText(w / 2, h * 0.3, Graphics.FONT_SMALL, tytulEkranu(), Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
            dc.setColor(Uklad.SZARY, Graphics.COLOR_TRANSPARENT);
            Komunikat.tekst(dc, tryb == :ulubione ? "Pusto. Otwórz cel i w opcjach wybierz Do ulubionych." : "Pusto. Wyślij cel z telefonu.", h * 0.42, h * 0.35);
            return;
        }
        if (Uklad.typ(w, h) == Uklad.OKRAGLY) {
            rysujOkragly(dc, w, h);
        } else {
            rysujListe(dc, w, h);
        }
    }

    // ---------- okragly: karuzela ----------

    function rysujOkragly(dc as Graphics.Dc, w as Number, h as Number) as Void {
        var st = status();
        dc.setColor(Uklad.AKCENT, Graphics.COLOR_TRANSPARENT);
        dc.drawText(w / 2, h * 0.115, Graphics.FONT_XTINY, tytulEkranu(), Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
        var ts = st[0] as String;
        var fx = Graphics.FONT_XTINY;
        var tw = dc.getTextWidthInPixels(ts, fx);
        var ys = h * 0.195;
        dc.setColor(st[1] as Number, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(w / 2 - tw / 2 - 7, ys, 3);
        dc.setColor(Uklad.SZARY, Graphics.COLOR_TRANSPARENT);
        dc.drawText(w / 2 + 3, ys, fx, ts, Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);

        var n = pozycje.size();
        // wybrany: pasek na srodku
        var yc = h * 0.52;
        var fm = Graphics.FONT_MEDIUM;
        var hb = dc.getFontHeight(fm) + dc.getFontHeight(fx) + 6;
        dc.setColor(Uklad.PASEK, Graphics.COLOR_TRANSPARENT);
        dc.fillRectangle(0, yc - hb / 2, w, hb);
        dc.setColor(Uklad.AKCENT, Graphics.COLOR_TRANSPARENT);
        dc.fillRectangle(0, yc - hb / 2, w, 2);
        dc.fillRectangle(0, yc + hb / 2 - 2, w, 2);
        var p = pozycje[wybrany] as Dictionary;
        var r = hb * 0.3;
        var xi = w * 0.13 + r;
        Uklad.ikona(dc, xi, yc, r, p["r"] as Symbol, kolor(p));
        var xt = xi + r + 8;
        var szer = w * 0.92 - xt;
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(xt, yc - hb / 2 + 2, fm, Uklad.przytnij(dc, tytul(p), fm, szer), Graphics.TEXT_JUSTIFY_LEFT);
        dc.setColor(Uklad.SZARY, Graphics.COLOR_TRANSPARENT);
        dc.drawText(xt, yc + hb / 2 - 3 - dc.getFontHeight(fx), fx, Uklad.przytnij(dc, podpis(p), fx, szer), Graphics.TEXT_JUSTIFY_LEFT);

        // sasiedzi: wyzej i nizej, mniejsza czcionka
        var fs = Graphics.FONT_TINY;
        var krok = dc.getFontHeight(fs) + 4;
        for (var k = 1; k <= 2; k++) {
            if (n > k) {
                var yg = yc - hb / 2 - krok * (k - 0.5);
                var yd = yc + hb / 2 + krok * (k - 0.5);
                var kol = k == 1 ? Uklad.SZARY : Uklad.CIEMNY;
                if (k == 1) {
                    sasiad(dc, w, yg, pozycje[(wybrany - k + n * 2) % n] as Dictionary, fs, kol);
                }
                if (n > k + 1 || k == 1) {
                    sasiad(dc, w, yd, pozycje[(wybrany + k) % n] as Dictionary, fs, kol);
                }
            }
        }
        // pasek przewijania po prawej (luk)
        if (n > 1) {
            dc.setPenWidth(3);
            dc.setColor(Uklad.CIEMNY, Graphics.COLOR_TRANSPARENT);
            dc.drawArc(w / 2, h / 2, w / 2 - 4, Graphics.ARC_CLOCKWISE, 30, -30);
            var zakres = 60.0;
            var a0 = 30 - zakres * wybrany / n;
            var a1 = a0 - zakres / n;
            dc.setColor(Uklad.AKCENT, Graphics.COLOR_TRANSPARENT);
            dc.drawArc(w / 2, h / 2, w / 2 - 4, Graphics.ARC_CLOCKWISE, a0, a1 - 1);
            dc.setPenWidth(1);
        }
    }

    function sasiad(dc as Graphics.Dc, w as Number, y as Numeric, p as Dictionary, f as Graphics.FontType, kol as Number) as Void {
        var pol = Uklad.cieciwa(w, y) - 14;
        if (pol < 20) {
            return;
        }
        var r = dc.getFontHeight(f) * 0.3;
        var t = Uklad.przytnij(dc, tytul(p), f, pol * 2 - r * 2 - 10);
        var tw = dc.getTextWidthInPixels(t, f);
        var x0 = w / 2 - (tw + r * 2 + 6) / 2;
        dc.setColor(kol == Uklad.SZARY ? kolor(p) : Uklad.CIEMNY, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(x0 + r, y, r);
        dc.setColor(kol, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x0 + r * 2 + 6, y, f, t, Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
    }

    // ---------- prostokat: lista ----------

    function rysujListe(dc as Graphics.Dc, w as Number, h as Number) as Void {
        var typ = Uklad.typ(w, h);
        // kwadratowy zegarek ma duze fonty systemowe, wiec mniejsze niz duzy Edge
        var duzy = typ == Uklad.EDGE_DUZY;
        var ft = duzy ? Graphics.FONT_MEDIUM : Graphics.FONT_SMALL;
        var fp = duzy ? Graphics.FONT_TINY : Graphics.FONT_XTINY;
        var mx = typ == Uklad.KWADRAT ? (w * 0.06).toNumber() : 6;

        // naglowek; Edge z systemowym paskiem tytulu (dc nizszy niz ekran) - bez drugiego tytulu
        var pasekSys = h < System.getDeviceSettings().screenHeight - 4;
        var hh = (pasekSys ? 0 : dc.getFontHeight(Graphics.FONT_SMALL)) + dc.getFontHeight(Graphics.FONT_XTINY) + 8;
        if (typ == Uklad.KWADRAT) {
            hh += (h * 0.04).toNumber();
        }
        _naglowek = hh;
        dc.setColor(Uklad.AKCENT_CIEMNY, Graphics.COLOR_TRANSPARENT);
        dc.fillRectangle(0, 0, w, hh);
        var yn = hh - 4 - dc.getFontHeight(Graphics.FONT_XTINY) - dc.getFontHeight(Graphics.FONT_SMALL);
        if (!pasekSys) {
            Uklad.strzalka(dc, mx + 12, yn + dc.getFontHeight(Graphics.FONT_SMALL) / 2, 10, 0.6, Graphics.COLOR_WHITE);
            dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
            dc.drawText(mx + 28, yn, Graphics.FONT_SMALL, tryb == :wszystko ? "Nawiguj do" : (tryb == :ulubione ? "Zapisane" : "Ostatnie"), Graphics.TEXT_JUSTIFY_LEFT);
        }
        var st = status();
        var ys = hh - 4 - dc.getFontHeight(Graphics.FONT_XTINY) / 2;
        dc.setColor(st[1] as Number, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(mx + 12, ys, 4);
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        var ts = st[0] as String;
        if (pasekSys && tryb != :wszystko) {
            ts = (tryb == :ulubione ? "Zapisane" : "Ostatnie") + "  ·  " + ts;
        }
        dc.drawText(mx + 28, ys, Graphics.FONT_XTINY, ts, Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);

        // wiersze
        var rh = dc.getFontHeight(ft) + dc.getFontHeight(fp) + (duzy ? 16 : 10);
        _wiersz = rh;
        var dol = typ == Uklad.KWADRAT ? (h * 0.05).toNumber() : 0;
        var ile = (h - hh - dol) / rh;
        if (ile < 1) {
            ile = 1;
        }
        naStronie = ile;
        if (wybrany < _gora) {
            _gora = wybrany;
        }
        if (wybrany >= _gora + ile) {
            _gora = wybrany - ile + 1;
        }
        var r = rh * 0.28;
        for (var i = 0; i < ile && _gora + i < pozycje.size(); i++) {
            var idx = _gora + i;
            var p = pozycje[idx] as Dictionary;
            var y0 = hh + i * rh;
            if (idx == wybrany) {
                dc.setColor(Uklad.PASEK, Graphics.COLOR_TRANSPARENT);
                dc.fillRectangle(0, y0, w, rh);
                dc.setColor(Uklad.AKCENT, Graphics.COLOR_TRANSPARENT);
                dc.fillRectangle(0, y0, 4, rh);
            }
            var xi = mx + 8 + r;
            Uklad.ikona(dc, xi, y0 + rh / 2, r, p["r"] as Symbol, kolor(p));
            var xt = xi + r + 10;
            var szer = w - xt - mx - 10;
            var yt = y0 + (rh - dc.getFontHeight(ft) - dc.getFontHeight(fp)) / 2;
            dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
            dc.drawText(xt, yt, ft, Uklad.przytnij(dc, tytul(p), ft, szer), Graphics.TEXT_JUSTIFY_LEFT);
            dc.setColor(Uklad.SZARY, Graphics.COLOR_TRANSPARENT);
            dc.drawText(xt, yt + dc.getFontHeight(ft), fp, Uklad.przytnij(dc, podpis(p), fp, szer), Graphics.TEXT_JUSTIFY_LEFT);
            if (idx != wybrany && i + 1 < ile) {
                dc.setColor(Uklad.PASEK, Graphics.COLOR_TRANSPARENT);
                dc.fillRectangle(xt, y0 + rh - 1, w - xt, 1);
            }
        }
        // pasek przewijania
        if (pozycje.size() > ile) {
            var hl = h - hh - dol;
            var hp = hl * ile / pozycje.size();
            var yp = hh + hl * _gora / pozycje.size();
            dc.setColor(Uklad.CIEMNY, Graphics.COLOR_TRANSPARENT);
            dc.fillRectangle(w - 4 - mx / 2, hh, 2, hl);
            dc.setColor(Uklad.AKCENT, Graphics.COLOR_TRANSPARENT);
            dc.fillRectangle(w - 5 - mx / 2, yp, 4, hp);
        }
    }

    // dotkniecie: indeks wiersza albo -1 (okragly: -2 = wyzej, -3 = nizej)
    function trafiony(x as Number, y as Number) as Number {
        var ds = System.getDeviceSettings();
        var w = ds.screenWidth;
        var h = ds.screenHeight;
        if (Uklad.typ(w, h) == Uklad.OKRAGLY) {
            if (y < h * 0.38) {
                return -2;
            }
            if (y > h * 0.66) {
                return -3;
            }
            return wybrany;
        }
        if (y < _naglowek) {
            return -1;
        }
        var i = _gora + (y - _naglowek) / _wiersz;
        return i < pozycje.size() ? i : -1;
    }
}

class GlownyDelegate extends WatchUi.BehaviorDelegate {
    private var _v as GlownyView;

    function initialize(v as GlownyView) {
        BehaviorDelegate.initialize();
        _v = v;
    }

    // ekran dotykowy (Edge): przesuniecie palcem przewija o strone; przyciski: o jeden wiersz
    function krok() as Number {
        if (!Uklad.dotyk()) {
            return 1;
        }
        var ds = System.getDeviceSettings();
        return Uklad.typ(ds.screenWidth, ds.screenHeight) == Uklad.OKRAGLY ? 1 : (_v.naStronie > 1 ? _v.naStronie - 1 : 1);
    }

    function onNextPage() as Boolean {
        var k = krok();
        if (k > 1) {
            var n = _v.pozycje.size();
            _v.wybrany = (_v.wybrany + k < n) ? _v.wybrany + k : n - 1;
            WatchUi.requestUpdate();
        } else {
            _v.przesun(1);
        }
        return true;
    }

    function onPreviousPage() as Boolean {
        var k = krok();
        if (k > 1) {
            _v.wybrany = (_v.wybrany - k > 0) ? _v.wybrany - k : 0;
            WatchUi.requestUpdate();
        } else {
            _v.przesun(-1);
        }
        return true;
    }

    function onKey(evt as WatchUi.KeyEvent) as Boolean {
        if (Wejscie.zatwierdz(evt)) {
            wybierz();
            return true;
        }
        return false;
    }

    function onSelect() as Boolean {
        if (Uklad.dotyk()) {
            return false;   // dotkniecie -> onTap ze wspolrzednymi
        }
        wybierz();
        return true;
    }

    function onTap(evt as WatchUi.ClickEvent) as Boolean {
        var xy = evt.getCoordinates();
        var i = _v.trafiony(xy[0], xy[1]);
        if (i == -2) {
            _v.przesun(-1);
        } else if (i == -3) {
            _v.przesun(1);
        } else if (i >= 0) {
            _v.wybrany = i;
            wybierz();
        }
        return true;
    }

    function wybierz() as Void {
        var p = _v.pozycje[_v.wybrany] as Dictionary;
        var r = p["r"];
        if (p["x"] != null) {
            pokazCel(p["x"] as Dictionary, false);
        } else if (r == :plus) {
            zapiszTutaj();
        } else if (r == :kanal) {
            if (WatchUi has :TextPicker) {
                WatchUi.pushView(new WatchUi.TextPicker(Odbior.kanal()), new KanalDelegate(), WatchUi.SLIDE_DOWN);
            }
        }
    }

}

// biezaca pozycja jako nowe miejsce (nazwa z OpenStreetMap, gdy jest telefon)
function zapiszTutaj() as Void {
    var p = Miejsca.pozycja();
    if (p == null) {
        Komunikat.pokaz("Brak pozycji GPS. Wyjdź na zewnątrz i spróbuj za chwilę.");
        return;
    }
    var a = app();
    var o = new Odbior(a.method(:onOdbior));
    a.odbior = o;
    o.gotowe(p[0], p[1]);
}

function pokazCel(x as Dictionary, nowy as Boolean) as Void {
    var v = new CelView(x, nowy);
    WatchUi.pushView(v, new CelDelegate(v), WatchUi.SLIDE_LEFT);
}

function odswiezGlowne() as Void {
    var g = app().glowny;
    if (g != null) {
        (g as GlownyView).odswiez();
    }
    var l = app().lista;
    if (l != null) {
        (l as GlownyView).odswiez();
    }
    WatchUi.requestUpdate();
}

// kanal wpisany na zegarku (wersja z kabla nie dostaje ustawien z telefonu)
class KanalDelegate extends WatchUi.TextPickerDelegate {
    function initialize() {
        TextPickerDelegate.initialize();
    }

    function onTextEntered(tekst as String, zmieniony as Boolean) as Boolean {
        Odbior.ustawKanal(Cel.oczysc(tekst));
        app().status = null;
        odswiezGlowne();
        app().sprawdz();
        return true;
    }
}
