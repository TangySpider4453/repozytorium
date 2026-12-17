import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.System;

// Wlasne rysunki do szczegolow cwiczenia: wzorzec ruchu (animowany ludzik z boku) i mapa miesni (przod / tyl).
// Wzorzec z kategorii Garmina ("k" z planu Trenera) albo ze slow w nazwie. To proste schematy, nie instrukcja.
module Cwiczenia {
    // miesnie
    enum { KLATKA, BARKI, BICEPS, TRICEPS, PRZEDRAMIONA, BRZUCH, PLECY, KAPTUR, LEDZWIA, POSLADKI, CZWOROGLOWE,
        DWUGLOWE, LYDKI }
    const NAZWY = ["klatka", "barki", "biceps", "triceps", "przedramiona", "brzuch", "plecy (najszersze)", "kaptury",
        "lędźwie", "pośladki", "czworogłowe", "dwugłowe uda", "łydki"];

    // wzorce: [slowa w nazwie / kategorii, glowne miesnie, pomocnicze]
    const WZORCE = [
        ["rozpi|fly", [KLATKA], [BARKI]],
        ["wyciskanie nad|nad g|ohp|overhead|shoulder_press|żołnier|zolnier|arnold|military", [BARKI], [TRICEPS, KAPTUR]],
        ["wyciskanie|bench|pomp|push_up|press|dip", [KLATKA], [TRICEPS, BARKI]],
        ["martw|deadlift|rdl|hip_thrust|hip thrust|unoszenie bioder|hip_raise|leg_curl|uginanie nóg|uginanie nog", [DWUGLOWE, POSLADKI], [LEDZWIA, PRZEDRAMIONA]],
        ["przysiad|squat|wykrok|lunge|prasa|leg_press|bułgar|bulgar|prostowanie nóg|prostowanie nog|leg_extension", [CZWOROGLOWE, POSLADKI], [DWUGLOWE]],
        ["ściąg|sciag|podciąg|podciag|pull_up|pull up|lat_pull|lat pull|chin", [PLECY], [BICEPS, PRZEDRAMIONA]],
        ["wiosł|wiosl|row", [PLECY], [BICEPS, KAPTUR]],
        ["uginanie|curl|biceps", [BICEPS], [PRZEDRAMIONA]],
        ["prostowanie|triceps|francus|pushdown|extension", [TRICEPS], []],
        ["bokiem|lateral|wznosy|front_raise|rear_delt", [BARKI], [KAPTUR]],
        ["łydk|lydk|calf|calf_raise", [LYDKI], []],
        ["deska|plank", [BRZUCH], [BARKI, LEDZWIA]],
        ["brzuch|spięcia|spiecia|crunch|sit_up|nożyc|nozyc|core|unoszenie nóg|unoszenie nog|leg_raise", [BRZUCH], []],
        ["rower|bieżnia|bieznia|orbitrek|ergometr|cardio|bike|run", [], []]
    ];

    // pozy A i B: [glowa x,y, bark, lokiec, dlon, biodro, kolano, stopa] w polu 100 x 70 (y w dol), twarz w prawo;
    // rekwizyt: 0 nic, 1 sztanga/hantel w dloni, 2 lawka, 3 drazek nad glowa
    const POZY = [
        [[24, 42, 30, 46, 20, 50, 14, 44, 62, 46, 78, 42, 84, 64], [24, 42, 30, 46, 30, 34, 31, 24, 62, 46, 78, 42, 84, 64], 2],
        [[50, 12, 50, 20, 58, 26, 55, 17, 50, 42, 50, 54, 50, 66], [50, 12, 50, 20, 55, 9, 52, 0, 50, 42, 50, 54, 50, 66], 1],
        [[24, 42, 30, 46, 24, 50, 31, 40, 62, 46, 78, 42, 84, 64], [24, 42, 30, 46, 31, 32, 31, 20, 62, 46, 78, 42, 84, 64], 1],
        [[66, 26, 60, 30, 66, 34, 62, 28, 40, 36, 48, 50, 48, 66], [50, 12, 50, 20, 56, 24, 52, 18, 50, 42, 50, 54, 50, 66], 1],
        [[50, 12, 50, 20, 44, 26, 48, 19, 50, 42, 52, 54, 50, 66], [48, 26, 46, 32, 40, 38, 44, 31, 38, 50, 56, 52, 50, 66], 1],
        [[49, 18, 48, 26, 52, 10, 54, 0, 46, 48, 64, 48, 64, 66], [49, 18, 48, 26, 42, 36, 52, 26, 46, 48, 64, 48, 64, 66], 3],
        [[68, 24, 62, 28, 62, 40, 62, 52, 40, 34, 46, 50, 44, 66], [68, 24, 62, 28, 52, 26, 58, 38, 40, 34, 46, 50, 44, 66], 1],
        [[50, 12, 50, 20, 52, 32, 56, 44, 50, 42, 50, 54, 50, 66], [50, 12, 50, 20, 52, 32, 58, 22, 50, 42, 50, 54, 50, 66], 1],
        [[50, 12, 50, 20, 54, 32, 62, 26, 50, 42, 50, 54, 50, 66], [50, 12, 50, 20, 54, 32, 56, 44, 50, 42, 50, 54, 50, 66], 1],
        [[50, 12, 50, 20, 52, 30, 52, 40, 50, 42, 50, 54, 50, 66], [50, 12, 50, 20, 60, 22, 70, 20, 50, 42, 50, 54, 50, 66], 1],
        [[50, 12, 50, 20, 50, 31, 51, 41, 50, 42, 50, 54, 50, 66], [50, 7, 50, 15, 50, 26, 51, 36, 50, 37, 51, 50, 52, 66], 1],
        [[78, 40, 70, 44, 70, 56, 78, 56, 44, 47, 28, 51, 14, 56], [78, 39, 70, 43, 70, 56, 78, 56, 44, 44, 28, 50, 14, 56], 0],
        [[24, 54, 32, 56, 28, 50, 24, 48, 54, 58, 64, 46, 76, 62], [32, 44, 38, 48, 34, 42, 32, 40, 54, 58, 64, 46, 76, 62], 0],
        [[52, 12, 50, 20, 56, 30, 62, 26, 48, 42, 58, 52, 54, 66], [52, 12, 50, 20, 44, 30, 40, 36, 48, 42, 42, 54, 38, 64], 0]
    ];
    const DOMYSLNY = 2;

    // indeks wzorca dla cwiczenia (kategoria Garmina ma pierwszenstwo, potem nazwa)
    function wzorzec(c as Dictionary) as Number {
        var teksty = [] as Array<String>;
        if (c["k"] != null) {
            teksty.add((c["k"] as String).toLower());
        }
        teksty.add((c["n"] as String).toLower());
        // najdluzsze pasujace slowo wygrywa ("leg_press" przed "press", "calf_raise" przed "raise")
        for (var t = 0; t < teksty.size(); t++) {
            var najlepszy = -1;
            var dl = 0;
            for (var i = 0; i < WZORCE.size(); i++) {
                var slowa = (WZORCE[i] as Array)[0] as String;
                var od = 0;
                while (od <= slowa.length()) {
                    var kon = slowa.substring(od, slowa.length()).find("|");
                    var slowo = kon == null ? slowa.substring(od, slowa.length()) : slowa.substring(od, od + (kon as Number));
                    if (slowo.length() > dl && teksty[t].find(slowo) != null) {
                        najlepszy = i;
                        dl = slowo.length();
                    }
                    if (kon == null) {
                        break;
                    }
                    od += (kon as Number) + 1;
                }
            }
            if (najlepszy >= 0) {
                return najlepszy;
            }
        }
        return DOMYSLNY;
    }

    function glowne(w as Number) as Array<Number> {
        return (WZORCE[w] as Array)[1] as Array<Number>;
    }

    function pomocnicze(w as Number) as Array<Number> {
        return (WZORCE[w] as Array)[2] as Array<Number>;
    }

    // ------------------------------------------------------------ animowany ludzik
    // (cx, cy) srodek pola, s = skala (1 = 100 x 70 px); faza z zegara, ~2,4 s na powtorzenie
    function ludzik(dc as Dc, w as Number, cx as Number, cy as Number, s as Float) as Void {
        var p = POZY[w] as Array;
        var a = p[0] as Array<Number>;
        var b = p[1] as Array<Number>;
        var f = (System.getTimer() % 2400) / 2400.0;
        var t = (1.0 - Math.cos(2 * Math.PI * f)) / 2.0;
        var q = new [14] as Array<Float>;
        for (var i = 0; i < 14; i++) {
            var v = a[i] + (b[i] - a[i]) * t;
            q[i] = i % 2 == 0 ? cx + (v - 50) * s : cy + (v - 35) * s;
        }
        var rekw = p[2] as Number;
        dc.setColor(Rys.SZARY, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(2);
        dc.drawLine(cx - 50 * s, cy + 32 * s, cx + 50 * s, cy + 32 * s);          // podloga
        if (rekw == 2) {                                                         // lawka
            dc.setPenWidth(4);
            dc.drawLine(cx - 34 * s, cy + 14 * s, cx + 16 * s, cy + 14 * s);
            dc.setPenWidth(2);
            dc.drawLine(cx - 28 * s, cy + 14 * s, cx - 28 * s, cy + 32 * s);
            dc.drawLine(cx + 10 * s, cy + 14 * s, cx + 10 * s, cy + 32 * s);
        } else if (rekw == 3) {                                                  // drazek / wyciag
            dc.drawLine(cx - 10 * s, cy - 35 * s, cx + 30 * s, cy - 35 * s);
        }
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        var gr = (5 * s).toNumber();
        dc.setPenWidth(gr < 3 ? 3 : gr);
        dc.drawLine(q[2], q[3], q[8], q[9]);         // tulow
        dc.drawLine(q[8], q[9], q[10], q[11]);       // udo
        dc.drawLine(q[10], q[11], q[12], q[13]);     // podudzie
        dc.setColor(Rys.POMARANCZ, Graphics.COLOR_TRANSPARENT);
        dc.drawLine(q[2], q[3], q[4], q[5]);         // ramie (pracujace)
        dc.drawLine(q[4], q[5], q[6], q[7]);         // przedramie
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(q[0], q[1], (6 * s).toNumber());
        if (rekw == 1 || rekw == 2 && w != 0) {
            dc.setColor(Graphics.COLOR_LT_GRAY, Graphics.COLOR_TRANSPARENT);
            dc.fillCircle(q[6], q[7], (5 * s).toNumber());
        }
        dc.setPenWidth(1);
    }

    // ------------------------------------------------------------ mapa miesni
    // ksztalty w polu 60 x 110 (srodek x = 0): [miesien, przod?, typ (0 prostokat x0,y0,x1,y1 lustrzany / 1 kolo x,y,r
    // lustrzane / 2 prostokat bez lustra)]
    const KSZTALTY = [
        [KLATKA, true, 0, 1, 20, 13, 34], [BARKI, true, 1, 16, 22, 6], [BICEPS, true, 0, 17, 28, 23, 44],
        [PRZEDRAMIONA, true, 0, 19, 46, 25, 62], [BRZUCH, true, 2, -7, 36, 7, 58], [BRZUCH, true, 0, 9, 38, 12, 56],
        [CZWOROGLOWE, true, 0, 2, 62, 12, 88], [LYDKI, true, 0, 4, 92, 10, 106],
        [KAPTUR, false, 2, -9, 15, 9, 26], [BARKI, false, 1, 16, 22, 6], [PLECY, false, 0, 4, 27, 14, 46],
        [TRICEPS, false, 0, 17, 28, 23, 44], [PRZEDRAMIONA, false, 0, 19, 46, 25, 62], [LEDZWIA, false, 2, -4, 40, 4, 56],
        [POSLADKI, false, 1, 6, 64, 7], [DWUGLOWE, false, 0, 2, 72, 12, 90], [LYDKI, false, 0, 3, 92, 11, 106]
    ];

    function sylwetka(dc as Dc, cx as Number, gora as Number, przod as Boolean, glowne as Array<Number>,
            pomoc as Array<Number>) as Void {
        dc.setColor(Rys.SZARY, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(cx, gora + 8, 7);                                           // glowa
        for (var i = 0; i < KSZTALTY.size(); i++) {
            var k = KSZTALTY[i] as Array;
            if (k[1] != przod) {
                continue;
            }
            var m = k[0] as Number;
            dc.setColor(glowne.indexOf(m) >= 0 ? Rys.POMARANCZ : (pomoc.indexOf(m) >= 0 ? 0xAA5500 : Rys.SZARY),
                Graphics.COLOR_TRANSPARENT);
            var typ = k[2] as Number;
            if (typ == 1) {
                dc.fillCircle(cx - (k[3] as Number), gora + (k[4] as Number), k[5] as Number);
                dc.fillCircle(cx + (k[3] as Number), gora + (k[4] as Number), k[5] as Number);
            } else {
                var x0 = k[3] as Number;
                var y0 = k[4] as Number;
                var x1 = k[5] as Number;
                var y1 = k[6] as Number;
                dc.fillRoundedRectangle(cx + x0, gora + y0, x1 - x0, y1 - y0, 3);
                if (typ == 0) {
                    dc.fillRoundedRectangle(cx - x1, gora + y0, x1 - x0, y1 - y0, 3);
                }
            }
        }
    }

    // ile talerzy na strone sztangi (gryf 20 kg): [[waga, kolor]...], reszta (nie da sie dolozyc)
    const TALERZE = [25.0, 20.0, 15.0, 10.0, 5.0, 2.5, 1.25];
    const KOLORY_T = [0xFF0000, 0x0055FF, 0xFFFF00, 0x00AA00, Graphics.COLOR_WHITE, 0xFF0000, Graphics.COLOR_LT_GRAY];
    const GRYF = 20.0;

    function naStrone(kg as Float) as Array<Number> {
        var zostalo = (kg - GRYF) / 2.0;
        var wyn = [] as Array<Number>;
        for (var i = 0; i < TALERZE.size() && zostalo > 0.01; i++) {
            while (zostalo >= TALERZE[i] - 0.001 && wyn.size() < 8) {
                wyn.add(i);
                zostalo -= TALERZE[i];
            }
        }
        return wyn;
    }
}
