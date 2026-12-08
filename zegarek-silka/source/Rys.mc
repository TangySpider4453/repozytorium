import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;

// Wspolne elementy graficzne (ekran okragly 260x260, MIP 64 kolory)
module Rys {
    const J = Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER;
    const POMARANCZ = 0xFF5500;
    const NIEBIESKI = 0x00AAFF;
    const ZIELONY = 0x00FF55;
    const SZARY = 0x555555;
    const CIEMNY = 0x222222;
    const GRUBOSC = 4;      // grubosc pierscienia [px]
    const MARGINES = 5;     // odstep tekstu od pierscienia [px]

    function tlo(dc as Dc) as Void {
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
        dc.clear();
        if (dc has :setAntiAlias) {
            dc.setAntiAlias(true);
        }
    }

    // pierscien wzdluz krawedzi: tlo + postep (0..1) od gory zgodnie z zegarem
    function pierscien(dc as Dc, ulamek as Float, kolor as Number, tloKolor as Number) as Void {
        var cx = dc.getWidth() / 2;
        var cy = dc.getHeight() / 2;
        var r = cx - GRUBOSC / 2 - 1;
        dc.setPenWidth(GRUBOSC);
        // MIP ma 4 poziomy na kanal: 0x222222 wychodzi czarny, wiec tor pierscienia rysujemy szarym
        dc.setColor(tloKolor == CIEMNY ? SZARY : tloKolor, Graphics.COLOR_TRANSPARENT);
        dc.drawCircle(cx, cy, r);
        if (ulamek >= 0.999) {
            dc.setColor(kolor, Graphics.COLOR_TRANSPARENT);
            dc.drawCircle(cx, cy, r);
        } else if (ulamek > 0.005) {
            dc.setColor(kolor, Graphics.COLOR_TRANSPARENT);
            dc.drawArc(cx, cy, r, Graphics.ARC_CLOCKWISE, 90, 90 - (360 * ulamek).toNumber());
        }
        dc.setPenWidth(1);
    }

    // pierscien z segmentow (serie cwiczenia): zrobione / biezaca / zostale
    function segmenty(dc as Dc, ile as Number, zrobione as Number) as Void {
        if (ile < 1) {
            return;
        }
        var cx = dc.getWidth() / 2;
        var cy = dc.getHeight() / 2;
        var r = cx - 6;
        var przerwa = ile > 1 ? 5 : 0;
        var dl = 360.0 / ile;
        dc.setPenWidth(8);
        for (var i = 0; i < ile; i++) {
            var kolor = i < zrobione ? POMARANCZ : (i == zrobione ? Graphics.COLOR_WHITE : SZARY);
            dc.setColor(kolor, Graphics.COLOR_TRANSPARENT);
            var a0 = 90 - (i * dl) - przerwa / 2;
            var a1 = 90 - ((i + 1) * dl) + przerwa / 2;
            if (ile == 1) {
                dc.drawCircle(cx, cy, r);
            } else {
                dc.drawArc(cx, cy, r, Graphics.ARC_CLOCKWISE, a0.toNumber(), a1.toNumber());
            }
        }
        dc.setPenWidth(1);
    }

    function serce(dc as Dc, x as Number, y as Number, s as Number) as Void {
        dc.setColor(Graphics.COLOR_RED, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(x - s / 2, y - s / 4, s / 2);
        dc.fillCircle(x + s / 2, y - s / 4, s / 2);
        dc.fillPolygon([[x - s, y - s / 6], [x + s, y - s / 6], [x, y + s]]);
    }

    // tetno z ikonka serca, wysrodkowane w x
    function tetno(dc as Dc, x as Number, y as Number, hr as Number or Null) as Void {
        var tekst = hr != null ? hr.toString() : "--";
        var w = dc.getTextWidthInPixels(tekst, Graphics.FONT_SMALL);
        var lewo = x - (w + 18) / 2;
        serce(dc, lewo + 6, y, 6);
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(lewo + 18, y, Graphics.FONT_SMALL, tekst, Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
    }

    // hantel (ikona startu)
    function hantel(dc as Dc, x as Number, y as Number, kolor as Number) as Void {
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.fillRectangle(x - 16, y - 2, 32, 5);
        dc.setColor(kolor, Graphics.COLOR_TRANSPARENT);
        dc.fillRoundedRectangle(x - 26, y - 13, 9, 27, 2);
        dc.fillRoundedRectangle(x + 17, y - 13, 9, 27, 2);
        dc.fillRoundedRectangle(x - 33, y - 8, 6, 17, 2);
        dc.fillRoundedRectangle(x + 27, y - 8, 6, 17, 2);
    }

    function ptaszek(dc as Dc, x as Number, y as Number, r as Number) as Void {
        dc.setColor(ZIELONY, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(x, y, r);
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(r / 4);
        dc.drawLine(x - r / 2, y, x - r / 8, y + r * 3 / 8);
        dc.drawLine(x - r / 8, y + r * 3 / 8, x + r / 2, y - r / 3);
        dc.setPenWidth(1);
    }

    // trojkat w gore (kierunek 1) albo w dol (-1)
    function strzalka(dc as Dc, x as Number, y as Number, kierunek as Number, kolor as Number) as Void {
        dc.setColor(kolor, Graphics.COLOR_TRANSPARENT);
        dc.fillPolygon([[x - 10, y + 5 * kierunek], [x + 10, y + 5 * kierunek], [x, y - 7 * kierunek]]);
    }

    // "pastylka" z tekstem (np. przycisk START)
    function pastylka(dc as Dc, x as Number, y as Number, tekst as String, czcionka as Graphics.FontType,
            tloKolor as Number, kolor as Number) as Void {
        var w = dc.getTextWidthInPixels(tekst, czcionka) + 24;
        var h = dc.getFontHeight(czcionka) + 2;
        dc.setColor(tloKolor, Graphics.COLOR_TRANSPARENT);
        dc.fillRoundedRectangle(x - w / 2, y - h / 2, w, h, h / 2);
        dc.setColor(kolor, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x, y, czcionka, tekst, J);
    }

    // polowa cieciwy kola wewnatrz pierscienia na wysokosci pasa [y0, y1] (0 = poza kolem)
    function polowa(dc as Dc, y0 as Numeric, y1 as Numeric) as Float {
        var cy = dc.getHeight() / 2.0;
        var ri = dc.getWidth() / 2.0 - GRUBOSC - 1 - MARGINES;
        var d0 = (y0 - cy).abs();
        var d1 = (y1 - cy).abs();
        var dy = d0 > d1 ? d0 : d1;
        if (y0 <= cy && y1 >= cy) {
            dy = 0.0;
        }
        return dy >= ri ? 0.0 : Math.sqrt(ri * ri - dy * dy).toFloat();
    }

    // dostepna szerokosc dla tekstu wysrodkowanego w x na wysokosci y
    function szerokosc(dc as Dc, x as Numeric, y as Numeric, wys as Numeric) as Float {
        var p = polowa(dc, y - wys / 2.0, y + wys / 2.0);
        var cx = dc.getWidth() / 2.0;
        var lewo = x - (cx - p);
        var prawo = (cx + p) - x;
        return 2.0 * (lewo < prawo ? lewo : prawo);
    }

    // tekst wysrodkowany; gdy nie miesci sie w kole: mniejsza czcionka, w ostatecznosci wielokropek
    function tekst(dc as Dc, x as Numeric, y as Numeric, czcionka as Graphics.FontType, t as String, kolor as Number) as Void {
        var f = czcionka as Number;
        var min = f >= Graphics.FONT_NUMBER_MILD && f <= Graphics.FONT_NUMBER_THAI_HOT ? Graphics.FONT_NUMBER_MILD : Graphics.FONT_XTINY;
        while (true) {
            var d = dc.getTextDimensions(t, f as Graphics.FontDefinition);
            var s = szerokosc(dc, x, y, d[1] * 0.8);
            if (d[0] <= s || f <= min) {
                if (d[0] > s && s > 10) {
                    t = Graphics.fitTextToArea(t, f as Graphics.FontDefinition, s, d[1], true);
                }
                break;
            }
            f--;
        }
        dc.setColor(kolor, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x, y, f as Graphics.FontDefinition, t, J);
    }

    // tekst dopasowany do szerokosci (max 2 linie, wielokropek)
    function dopasowany(dc as Dc, y as Numeric, czcionka as Graphics.FontType, t as String, kolor as Number,
            szer as Float) as Void {
        var fh = dc.getFontHeight(czcionka);
        var s = szerokosc(dc, dc.getWidth() / 2, y, fh * 1.6);
        if (s > dc.getWidth() * szer) {
            s = dc.getWidth() * szer;
        }
        dc.setColor(kolor, Graphics.COLOR_TRANSPARENT);
        dc.drawText(dc.getWidth() / 2, y, czcionka, Graphics.fitTextToArea(t, czcionka, s, fh * 2, true), J);
    }
}
