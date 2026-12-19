import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.System;

// Wyglad: typ ekranu (okragly zegarek, kwadratowy zegarek, maly Edge, duzy Edge), kolory i rysowane ikony.
// Kolory z palety MIP (wielokrotnosci 0x55), wiec wygladaja tak samo na fenixie i Edge'ach.
module Uklad {
    enum {
        OKRAGLY,
        KWADRAT,
        EDGE_MALY,
        EDGE_DUZY
    }

    const TLO = 0x000000;
    const AKCENT = 0x00AAFF;      // niebieski
    const AKCENT_CIEMNY = 0x0055AA;
    const ZIELONY = 0x00AA55;
    const ZIELONY_JASNY = 0x55FF55;
    const ZOLTY = 0xFFAA00;
    const SZARY = 0xAAAAAA;
    const CIEMNY = 0x555555;
    const PASEK = 0x222222;

    function typ(w as Number, h as Number) as Number {
        var ks = System.getDeviceSettings().screenShape;
        if (ks == System.SCREEN_SHAPE_ROUND || ks == System.SCREEN_SHAPE_SEMI_ROUND) {
            return OKRAGLY;
        }
        if (h < w * 1.2) {
            return KWADRAT;
        }
        return h < 400 ? EDGE_MALY : EDGE_DUZY;
    }

    // ile pikseli nad widokiem zajmuje systemowy pasek (Edge 1040/1050); dotyk podaje wspolrzedne calego ekranu
    function przesuniecie(dc as Graphics.Dc) as Number {
        var d = System.getDeviceSettings().screenHeight - dc.getHeight();
        return d > 4 ? d : 0;
    }

    function dotyk() as Boolean {
        return System.getDeviceSettings().isTouchScreen;
    }

    // ---------- ikony ----------

    // kolko z symbolem: :pin, :gwiazda, :plus, :kanal
    function ikona(dc as Graphics.Dc, x as Numeric, y as Numeric, r as Numeric, rodzaj as Symbol, kolor as Number) as Void {
        dc.setColor(kolor, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(x, y, r);
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        var s = r * 0.55;
        if (rodzaj == :gwiazda) {
            gwiazda(dc, x, y, s * 1.15);
        } else if (rodzaj == :plus) {
            var g = (r * 0.16).toNumber() + 1;
            dc.fillRectangle(x - s, y - g / 2, s * 2, g);
            dc.fillRectangle(x - g / 2, y - s, g, s * 2);
        } else if (rodzaj == :zegar) {
            var g = (r * 0.13).toNumber() + 1;
            dc.setPenWidth(g);
            dc.drawCircle(x, y, s);
            dc.drawLine(x, y, x, y - s * 0.65);
            dc.drawLine(x, y, x + s * 0.5, y + s * 0.15);
            dc.setPenWidth(1);
        } else if (rodzaj == :telefon) {
            var g = (r * 0.12).toNumber() + 1;
            dc.fillRoundedRectangle(x - s * 0.55, y - s, s * 1.1, s * 2, s * 0.25);
            dc.setColor(kolor, Graphics.COLOR_TRANSPARENT);
            dc.fillRectangle(x - s * 0.4, y - s * 0.75, s * 0.8, s * 1.35);
            dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
            dc.fillCircle(x, y + s * 0.8, g);
        } else if (rodzaj == :nawiguj) {
            strzalka(dc, x, y, s * 1.05, 0.6, Graphics.COLOR_WHITE);
        } else if (rodzaj == :kanal) {
            // fale radiowe
            dc.setPenWidth((r * 0.14).toNumber() + 1);
            dc.fillCircle(x - s * 0.6, y + s * 0.6, r * 0.16 + 1);
            dc.drawArc(x - s * 0.6, y + s * 0.6, s * 0.8, Graphics.ARC_COUNTER_CLOCKWISE, 0, 90);
            dc.drawArc(x - s * 0.6, y + s * 0.6, s * 1.45, Graphics.ARC_COUNTER_CLOCKWISE, 0, 90);
            dc.setPenWidth(1);
        } else {
            // pinezka: kolko + szpic w dol
            var rp = s * 0.62;
            dc.fillCircle(x, y - s * 0.25, rp);
            dc.fillPolygon([[x - rp * 0.85, y - s * 0.05], [x + rp * 0.85, y - s * 0.05], [x, y + s * 0.95]]);
            dc.setColor(kolor, Graphics.COLOR_TRANSPARENT);
            dc.fillCircle(x, y - s * 0.25, rp * 0.42);
        }
    }

    function gwiazda(dc as Graphics.Dc, x as Numeric, y as Numeric, r as Numeric) as Void {
        var p = [];
        for (var i = 0; i < 10; i++) {
            var a = -Math.PI / 2 + i * Math.PI / 5;
            var rr = (i % 2 == 0) ? r : r * 0.45;
            p.add([x + rr * Math.cos(a), y + rr * Math.sin(a)]);
        }
        dc.fillPolygon(p);
    }

    // strzalka nawigacji obrocona o kat (rad, 0 = w gore)
    function strzalka(dc as Graphics.Dc, x as Numeric, y as Numeric, r as Numeric, kat as Numeric, kolor as Number) as Void {
        var pkt = [[0, -1.0], [0.62, 0.78], [0, 0.42], [-0.62, 0.78]];
        var c = Math.cos(kat);
        var s = Math.sin(kat);
        var p = [];
        for (var i = 0; i < pkt.size(); i++) {
            var px = (pkt[i] as Array)[0] as Float;
            var py = (pkt[i] as Array)[1] as Float;
            p.add([x + r * (px * c - py * s), y + r * (px * s + py * c)]);
        }
        dc.setColor(kolor, Graphics.COLOR_TRANSPARENT);
        dc.fillPolygon(p);
    }

    // zaokraglony przycisk z napisem
    function przycisk(dc as Graphics.Dc, cx as Numeric, cy as Numeric, w as Numeric, h as Numeric, kolor as Number, tekst as String, font as Graphics.FontType) as Void {
        dc.setColor(kolor, Graphics.COLOR_TRANSPARENT);
        dc.fillRoundedRectangle(cx - w / 2, cy - h / 2, w, h, h / 2);
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, cy, font, tekst, Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
    }

    // tekst przyciety do szerokosci (z "…")
    function przytnij(dc as Graphics.Dc, t as String, font as Graphics.FontType, szer as Numeric) as String {
        if (dc.getTextWidthInPixels(t, font) <= szer) {
            return t;
        }
        var n = t.length();
        while (n > 1 && dc.getTextWidthInPixels(t.substring(0, n) + "…", font) > szer) {
            n--;
        }
        return t.substring(0, n) + "…";
    }

    // polowa szerokosci okregu na wysokosci y (do dopasowania tekstu na okraglym ekranie)
    function cieciwa(w as Numeric, y as Numeric) as Float {
        var r = w / 2.0;
        var d = (y - r).abs();
        return d >= r ? 0.0 : Math.sqrt(r * r - d * d).toFloat();
    }
}
