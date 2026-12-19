import Toybox.Graphics;
import Toybox.Lang;
import Toybox.System;
import Toybox.WatchUi;

// Ekran glowny na zegarkach: 6 ikon w 2 rzedach po 3, bez dlugich napisow (podpis tylko pod wybrana).
// Zapisane, Ostatnie, Ostatni cel / Zapisz tu, Odbierz teraz, Kanal.
class SiatkaView extends WatchUi.View {
    // [ikona, kolor, podpis, akcja]
    const KAFLE = [
        [:gwiazda, 0xFFAA00, "Zapisane", :ulubione],
        [:zegar, 0x0055AA, "Ostatnie", :ostatnie],
        [:nawiguj, 0x00AA55, "Ostatni cel", :ostatni],
        [:plus, 0x00AAAA, "Zapisz tu", :tutaj],
        [:telefon, 0x5555FF, "Odbierz teraz", :odbierz],
        [:kanal, 0x555555, "Kanał ntfy", :kanal]
    ];
    var wybrany as Number = 0;
    private var _xy as Array = [];
    private var _r as Number = 20;

    function initialize() {
        View.initialize();
    }

    function przesun(o as Number) as Void {
        wybrany = (wybrany + o + 6) % 6;
        WatchUi.requestUpdate();
    }

    function licznik(akcja as Symbol) as String or Null {
        if (akcja == :ulubione) {
            var n = Miejsca.ulubione().size();
            return n > 0 ? n.toString() : null;
        }
        if (akcja == :ostatnie) {
            var n = Miejsca.ostatnie().size();
            return n > 0 ? n.toString() : null;
        }
        return null;
    }

    private var _karty as Array = [];   // Edge: prostokaty kart [x, y, w, h]

    function onUpdate(dc as Graphics.Dc) as Void {
        dc.setColor(Graphics.COLOR_WHITE, Uklad.TLO);
        dc.clear();
        var w = dc.getWidth();
        var h = dc.getHeight();
        var typ = Uklad.typ(w, h);
        if (typ == Uklad.EDGE_MALY || typ == Uklad.EDGE_DUZY) {
            rysujKarty(dc, w, h, typ == Uklad.EDGE_DUZY);
            return;
        }
        _karty = [];
        var okr = typ == Uklad.OKRAGLY;
        var m = w < h ? w : h;

        // naglowek: tytul + status odbioru
        dc.setColor(Uklad.AKCENT, Graphics.COLOR_TRANSPARENT);
        dc.drawText(w / 2, h * (okr ? 0.13 : 0.09), Graphics.FONT_XTINY, "NAWIGUJ DO", Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
        var st = statusOdbioru();
        var fx = Graphics.FONT_XTINY;
        var ys = h * (okr ? 0.205 : 0.155);
        var tw = dc.getTextWidthInPixels(st[0] as String, fx);
        dc.setColor(st[1] as Number, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(w / 2 - tw / 2 - 7, ys, 3);
        dc.setColor(Uklad.SZARY, Graphics.COLOR_TRANSPARENT);
        dc.drawText(w / 2 + 3, ys, fx, st[0] as String, Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);

        // siatka 3 x 2
        var r = (m * (okr ? 0.095 : 0.105)).toNumber();
        _r = r;
        var kx = okr ? [0.27, 0.5, 0.73] : [0.2, 0.5, 0.8];
        var ky = okr ? [0.41, 0.645] : [0.39, 0.66];
        var brak = Miejsca.ostatnie().size() == 0;
        _xy = [];
        for (var i = 0; i < 6; i++) {
            var k = KAFLE[i] as Array;
            var x = w * (kx[i % 3] as Float);
            var y = h * (ky[i / 3] as Float);
            _xy.add([x, y]);
            var kol = k[1] as Number;
            if (k[3] == :ostatni && brak) {
                kol = Uklad.PASEK;
            }
            if (i == wybrany) {
                dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
                dc.fillCircle(x, y, r + 4);
                dc.setColor(Uklad.TLO, Graphics.COLOR_TRANSPARENT);
                dc.fillCircle(x, y, r + 2);
            }
            Uklad.ikona(dc, x, y, r, k[0] as Symbol, kol);
            var l = licznik(k[3] as Symbol);
            if (l != null) {
                var fb = Graphics.FONT_XTINY;
                var bw = dc.getTextWidthInPixels(l, fb) + 8;
                var bh = dc.getFontHeight(fb) - 2;
                var bx = x + r * 0.7;
                var by = y - r * 0.7;
                dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
                dc.fillRoundedRectangle(bx - bw / 2, by - bh / 2, bw, bh, bh / 2);
                dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_TRANSPARENT);
                dc.drawText(bx, by, fb, l, Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
            }
        }

        // podpis wybranej ikony
        var kw = KAFLE[wybrany] as Array;
        var pod = kw[2] as String;
        if (kw[3] == :ostatni && !brak) {
            pod = (Miejsca.ostatnie()[0] as Dictionary)["n"] as String;
        }
        var yp = h * (okr ? 0.835 : 0.87);
        var szer = okr ? Uklad.cieciwa(w, yp) * 2 - 24 : w - 30;
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(w / 2, yp, Graphics.FONT_SMALL, Uklad.przytnij(dc, pod, Graphics.FONT_SMALL, szer), Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
    }

    // Edge: pasek statusu + 6 duzych kart (2 kolumny x 3 rzedy) z ikona, podpisem i licznikiem
    function rysujKarty(dc as Graphics.Dc, w as Number, h as Number, duzy as Boolean) as Void {
        var fx = Graphics.FONT_XTINY;
        var fl = duzy ? Graphics.FONT_MEDIUM : Graphics.FONT_SMALL;
        // status
        var st = statusOdbioru();
        var hs = dc.getFontHeight(fx) + (duzy ? 14 : 8);
        dc.setColor(Uklad.PASEK, Graphics.COLOR_TRANSPARENT);
        dc.fillRectangle(0, 0, w, hs);
        dc.setColor(st[1] as Number, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(14, hs / 2, duzy ? 6 : 4);
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(28, hs / 2, fx, st[0] as String, Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
        if (h >= System.getDeviceSettings().screenHeight - 4) {
            // bez systemowego paska (Edge 530/830/540/840/1030): tytul po prawej
            dc.setColor(Uklad.AKCENT, Graphics.COLOR_TRANSPARENT);
            dc.drawText(w - 10, hs / 2, fx, "NAWIGUJ DO", Graphics.TEXT_JUSTIFY_RIGHT | Graphics.TEXT_JUSTIFY_VCENTER);
        }

        var m = duzy ? 12 : 6;
        var kw = (w - m * 3) / 2;
        var kh = (h - hs - m * 4) / 3;
        var brak = Miejsca.ostatnie().size() == 0;
        _karty = [];
        for (var i = 0; i < 6; i++) {
            var k = KAFLE[i] as Array;
            var x = m + (i % 2) * (kw + m);
            var y = hs + m + (i / 2) * (kh + m);
            _karty.add([x, y, kw, kh]);
            var kol = k[1] as Number;
            if (k[3] == :ostatni && brak) {
                kol = Uklad.CIEMNY;
            }
            dc.setColor(Uklad.PASEK, Graphics.COLOR_TRANSPARENT);
            dc.fillRoundedRectangle(x, y, kw, kh, duzy ? 16 : 8);
            // pasek koloru u gory karty
            dc.setColor(kol, Graphics.COLOR_TRANSPARENT);
            dc.fillRoundedRectangle(x, y, kw, duzy ? 8 : 5, 4);
            if (i == wybrany && !Uklad.dotyk()) {
                dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
                dc.setPenWidth(3);
                dc.drawRoundedRectangle(x + 1, y + 1, kw - 2, kh - 2, duzy ? 16 : 8);
                dc.setPenWidth(1);
            }
            var hl = dc.getFontHeight(fl);
            var r = ((kh - hl) * 0.3).toNumber();
            if (r > kw * 0.22) {
                r = (kw * 0.22).toNumber();
            }
            var yi = y + (kh - hl) * 0.48;
            Uklad.ikona(dc, x + kw / 2, yi, r, k[0] as Symbol, kol);
            var pod = k[2] as String;
            if (k[3] == :ostatni && !brak) {
                pod = (Miejsca.ostatnie()[0] as Dictionary)["n"] as String;
            }
            dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
            dc.drawText(x + kw / 2, y + kh - hl * 0.6 - (duzy ? 6 : 2), fl, Uklad.przytnij(dc, pod, fl, kw - 12), Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
            var l = licznik(k[3] as Symbol);
            if (l != null) {
                var bw = dc.getTextWidthInPixels(l, fx) + 12;
                var bh = dc.getFontHeight(fx);
                dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
                dc.fillRoundedRectangle(x + kw - bw - 8, y + 12, bw, bh, bh / 2);
                dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_TRANSPARENT);
                dc.drawText(x + kw - 8 - bw / 2, y + 12 + bh / 2, fx, l, Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
            }
        }
    }

    static function statusOdbioru() as Array {
        var a = app();
        if (a.status != null) {
            return [a.status, Uklad.ZOLTY];
        }
        if (Odbior.kanal().length() == 0) {
            return ["ustaw kanał ntfy", Uklad.ZOLTY];
        }
        return ["czekam na telefon", Uklad.ZIELONY_JASNY];
    }

    // indeks ikony pod palcem albo -1
    function trafiona(x as Number, y as Number) as Number {
        for (var i = 0; i < _karty.size(); i++) {
            var k = _karty[i] as Array;
            if (x >= (k[0] as Number) && x <= (k[0] as Number) + (k[2] as Number) && y >= (k[1] as Number) && y <= (k[1] as Number) + (k[3] as Number)) {
                return i;
            }
        }
        if (_karty.size() > 0) {
            return -1;
        }
        for (var i = 0; i < _xy.size(); i++) {
            var p = _xy[i] as Array;
            var dx = x - (p[0] as Numeric);
            var dy = y - (p[1] as Numeric);
            if (dx * dx + dy * dy <= _r * _r * 2.6) {
                return i;
            }
        }
        return -1;
    }

    function akcja() as Symbol {
        return (KAFLE[wybrany] as Array)[3] as Symbol;
    }
}

class SiatkaDelegate extends WatchUi.BehaviorDelegate {
    private var _v as SiatkaView;

    function initialize(v as SiatkaView) {
        BehaviorDelegate.initialize();
        _v = v;
    }

    function onNextPage() as Boolean {
        _v.przesun(1);
        return true;
    }

    function onPreviousPage() as Boolean {
        _v.przesun(-1);
        return true;
    }

    // Dotyk: system zamienia dotkniecie na onSelect, a dopiero gdy onSelect zwroci false, wola onTap
    // ze wspolrzednymi (wzgledem widoku). Dlatego: przycisk START/ENTER przez onKey, dotkniecie przez onTap.
    function onKey(evt as WatchUi.KeyEvent) as Boolean {
        if (Wejscie.zatwierdz(evt)) {
            wykonaj();
            return true;
        }
        return false;
    }

    function onSelect() as Boolean {
        if (Uklad.dotyk()) {
            return false;
        }
        wykonaj();
        return true;
    }

    function onTap(evt as WatchUi.ClickEvent) as Boolean {
        var xy = evt.getCoordinates();
        var i = _v.trafiona(xy[0], xy[1]);
        if (i >= 0) {
            _v.wybrany = i;
            WatchUi.requestUpdate();
            wykonaj();
        }
        return true;
    }

    function wykonaj() as Void {
        var a = _v.akcja();
        if (a == :ulubione || a == :ostatnie) {
            var l = new GlownyView(a);
            app().lista = l;
            WatchUi.pushView(l, new GlownyDelegate(l), WatchUi.SLIDE_LEFT);
        } else if (a == :ostatni) {
            var o = Miejsca.ostatnie();
            if (o.size() > 0) {
                pokazCel(o[0] as Dictionary, false);
            }
        } else if (a == :tutaj) {
            zapiszTutaj();
        } else if (a == :odbierz) {
            if (Odbior.kanal().length() == 0) {
                Komunikat.pokaz("Najpierw ustaw kanał ntfy (ostatnia ikona).");
                return;
            }
            app().status = "sprawdzam…";
            WatchUi.requestUpdate();
            app().sprawdz();
        } else if (a == :kanal) {
            if (WatchUi has :TextPicker) {
                WatchUi.pushView(new WatchUi.TextPicker(Odbior.kanal()), new KanalDelegate(), WatchUi.SLIDE_DOWN);
            }
        }
    }
}
