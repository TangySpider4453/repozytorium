import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.System;
import Toybox.Timer;
import Toybox.WatchUi;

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
        var r = cx - GRUBOSC / 2 - 1;
        var przerwa = ile > 1 ? 5 : 0;
        var dl = 360.0 / ile;
        dc.setPenWidth(GRUBOSC);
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

    // ------------------------------------------------------------ tekst
    // Tekst w kole. Za szeroki: najpierw o jeden stopien mniejsza czcionka (liczby nawet do NUMBER_MILD),
    // potem przewijanie: 2 s stoi, jedzie powoli do konca, 1,5 s stoi, wraca na poczatek.
    function tekst(dc as Dc, x as Numeric, y as Numeric, czcionka as Graphics.FontType, t as String, kolor as Number) as Void {
        napis(dc, x, y, czcionka, t, kolor, 999, false);
    }

    // maxSzer: dodatkowy limit szerokosci; lewo: x to lewa krawedz (inaczej srodek)
    function napis(dc as Dc, x as Numeric, y as Numeric, czcionka as Graphics.FontType, t as String, kolor as Number,
            maxSzer as Numeric, lewo as Boolean) as Void {
        var f = czcionka as Number;
        var liczby = f >= Graphics.FONT_NUMBER_MILD && f <= Graphics.FONT_NUMBER_THAI_HOT;
        var min = liczby ? Graphics.FONT_NUMBER_MILD : (f > Graphics.FONT_XTINY ? f - 1 : f);
        var d = dc.getTextDimensions(t, f as Graphics.FontDefinition);
        var s = 0.0;
        while (true) {
            if (lewo) {
                s = (dc.getWidth() / 2.0 + polowa(dc, y - d[1] * 0.4, y + d[1] * 0.4)) - x;
            } else {
                s = szerokosc(dc, x, y, d[1] * 0.8);
            }
            if (s > maxSzer) {
                s = maxSzer.toFloat();
            }
            if (d[0] <= s || f <= min) {
                break;
            }
            f--;
            d = dc.getTextDimensions(t, f as Graphics.FontDefinition);
        }
        var font = f as Graphics.FontDefinition;
        dc.setColor(kolor, Graphics.COLOR_TRANSPARENT);
        if (d[0] <= s || s < 10) {
            dc.drawText(x, y, font, t, lewo ? Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER : J);
            return;
        }
        // przewijanie (marquee) w oknie [x0, x0 + s]
        var x0 = lewo ? x : x - s / 2;
        var przes = d[0] - s;
        dc.setClip(x0.toNumber(), (y - d[1] / 2).toNumber(), s.toNumber(), d[1]);
        dc.drawText(x0 - przesuniecie(t, przes), y, font, t, Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
        bezKlipu(dc);
    }

    // przyciecie calego obszaru (np. przewijana lista); przewijany tekst wraca do niego zamiast kasowac przyciecie
    var _klip as Array<Number> or Null = null;

    function klip(dc as Dc, x as Number, y as Number, w as Number, h as Number) as Void {
        _klip = [x, y, w, h];
        dc.setClip(x, y, w, h);
    }

    function bezKlipu(dc as Dc) as Void {
        if (_klip != null) {
            var k = _klip as Array<Number>;
            dc.setClip(k[0], k[1], k[2], k[3]);
        } else {
            dc.clearClip();
        }
    }

    function koniecKlipu(dc as Dc) as Void {
        _klip = null;
        dc.clearClip();
    }

    // jedna linia na srodku ekranu, najwyzej ulamek szer szerokosci ekranu
    function dopasowany(dc as Dc, y as Numeric, czcionka as Graphics.FontType, t as String, kolor as Number,
            szer as Float) as Void {
        napis(dc, dc.getWidth() / 2, y, czcionka, t, kolor, dc.getWidth() * szer, false);
    }

    const STOI = 2000;      // ms na poczatku
    const KONIEC = 1500;    // ms na koncu
    const PAUZA = 5000;     // ms postoju przed kolejnymi przejazdami
    const PX_S = 28;        // predkosc przewijania [px/s]
    var _start as Dictionary = {};

    // przesuniecie tekstu w px wg czasu od pierwszego pokazania tego tekstu
    function przesuniecie(t as String, przes as Numeric) as Number {
        var teraz = System.getTimer();
        if (_start[t] == null) {
            if (_start.size() > 16) {
                _start = {};
            }
            _start[t] = teraz;
        }
        var jazda = (przes * 1000 / PX_S).toNumber();
        var od = teraz - (_start[t] as Number);
        // pierwszy przejazd po 2 s postoju, kolejne po 5 s
        var postoj = STOI;
        var faza = od;
        if (od >= STOI + jazda + KONIEC) {
            postoj = PAUZA;
            faza = (od - STOI - jazda - KONIEC) % (PAUZA + jazda + KONIEC);
        }
        // tekst stoi: jedna klatka na koniec postoju zamiast 20 kl./s (bateria)
        if (faza < postoj) {
            dalejZa(postoj - faza);
            return 0;
        }
        faza -= postoj;
        if (faza >= jazda) {
            dalejZa(KONIEC - (faza - jazda));
            return przes.toNumber();
        }
        dalej();
        return faza * PX_S / 1000;
    }

    // ------------------------------------------------------------ animacje
    // Kod rysujacy, ktory potrzebuje nastepnej klatki (przewijanie, plynne przejscia), wola dalej():
    // jeden wspolny timer jednorazowy (~20 kl./s) odswieza ekran, wiec nic nie liczy w tle, gdy nic sie nie rusza.
    const KLATKA = 50;
    var _timer as Timer.Timer or Null = null;
    var _czeka as Boolean = false;

    var _czekaDo as Number = 0;

    function dalej() as Void {
        dalejZa(KLATKA);
    }

    // nastepna klatka za ms (wygrywa najwczesniejsza z zamowionych)
    function dalejZa(ms as Number) as Void {
        if (ms < KLATKA) {
            ms = KLATKA;
        }
        var kiedy = System.getTimer() + ms;
        if (_czeka && kiedy >= _czekaDo) {
            return;
        }
        if (_timer == null) {
            _timer = new Timer.Timer();
        }
        if (_czeka) {
            (_timer as Timer.Timer).stop();
        }
        _czeka = true;
        _czekaDo = kiedy;
        (_timer as Timer.Timer).start(new Lang.Method(Rys, :klatka), ms, false);
    }

    function klatka() as Void {
        _czeka = false;
        WatchUi.requestUpdate();
    }

    // wartosc dazaca plynnie do celu (wywolywane co klatke): zwraca nowa wartosc
    function zbliz(v as Float, cel as Float) as Float {
        var r = cel - v;
        if (r.abs() < 0.6) {
            return cel;
        }
        dalej();
        return v + r * 0.35;
    }

    // obrys "pastylki": element, ktory mozna dotknac
    function ramka(dc as Dc, x as Number, y as Number, w as Number, h as Number, kolor as Number) as Void {
        dc.setColor(kolor, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(2);
        dc.drawRoundedRectangle(x - w / 2, y - h / 2, w, h, h / 2);
        dc.setPenWidth(1);
    }
}
