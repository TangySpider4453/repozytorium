import Toybox.Activity;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.System;
import Toybox.WatchUi;

// Ekran treningu. Prawie wszystko da sie dotknac (strefy w _strefy, obsluga w TreningDelegate.onTap):
//   Seria:   nazwa -> szczegoly cwiczenia, powtorzenia / kg -> edytor, tetno -> wykres 30 min.
//   Przerwa: odliczanie (albo tetno do progu), serie do poprawienia ("8 × 60 kg" i "RIR"), karta "dalej" -> szczegoly.
//   Koniec:  podsumowanie -> przebieg, "START zapisz" -> zapis.
class TreningView extends WatchUi.View {
    private var _t as Trening;
    private var _strefy as Array<Array> = [];    // [x0, y0, x1, y1, akcja, a, b]

    function initialize(t as Trening) {
        View.initialize();
        _t = t;
    }

    function onShow() as Void {
        _t.glownyWidoczny = true;
    }

    function onHide() as Void {
        _t.glownyWidoczny = false;
    }

    // dotkniety element -> [akcja, a, b] albo null
    function strefa(x as Number, y as Number) as Array or Null {
        for (var i = _strefy.size() - 1; i >= 0; i--) {
            var z = _strefy[i];
            if (x >= z[0] && x <= z[2] && y >= z[1] && y <= z[3]) {
                return [z[4], z[5], z[6]];
            }
        }
        return null;
    }

    private function dodajStrefe(x as Numeric, y as Numeric, sz as Numeric, wy as Numeric, akcja as Symbol, a, b) as Void {
        _strefy.add([x - sz / 2, y - wy / 2, x + sz / 2, y + wy / 2, akcja, a, b]);
    }

    function onUpdate(dc as Dc) as Void {
        Rys.tlo(dc);
        _strefy = [];
        if (_t.faza == FAZA_KONIEC) {
            rysujKoniec(dc);
        } else if (_t.faza == FAZA_SERIA) {
            rysujSerie(dc);
        } else {
            rysujPrzerwe(dc);
        }
        if (!_t.trwa() && _t.istnieje()) {
            Rys.pastylka(dc, dc.getWidth() / 2, (dc.getHeight() * 0.09).toNumber(), "PAUZA", Graphics.FONT_XTINY,
                Graphics.COLOR_YELLOW, Graphics.COLOR_BLACK);
        }
    }

    // ------------------------------------------------------------ seria
    private function rysujSerie(dc as Dc) as Void {
        var w = dc.getWidth();
        var h = dc.getHeight();
        var c = _t.biezace();
        var sek = _t.sekundyFazy();

        if (_t.naCzas(c)) {
            var limit = ((c["min"] as Numeric) * 60).toNumber();
            var zostalo = limit - sek;
            Rys.pierscien(dc, limit > 0 ? (sek.toFloat() / limit) : 1.0, zostalo < 0 ? Rys.ZIELONY : Rys.NIEBIESKI, Rys.CIEMNY);
            Rys.tekst(dc, w / 2, h * 0.24, Graphics.FONT_XTINY, "NA CZAS", Rys.NIEBIESKI);
            Rys.dopasowany(dc, h * 0.34, Graphics.FONT_SMALL, c["n"] as String, Graphics.COLOR_WHITE, 0.72);
            Rys.tekst(dc, w / 2, h * 0.56, Graphics.FONT_NUMBER_HOT, czas(zostalo < 0 ? -zostalo : zostalo),
                zostalo < 0 ? Rys.ZIELONY : Graphics.COLOR_WHITE);
            Rys.tetno(dc, w / 2, (h * 0.78).toNumber(), hr());
            dodajStrefe(w / 2, h * 0.34, w * 0.8, h * 0.12, :cwiczenie, _t.cur, null);
            dodajStrefe(w / 2, h * 0.78, w * 0.4, h * 0.12, :tetno, null, null);
            return;
        }

        Rys.segmenty(dc, c["s"] as Number, c["d"] as Number);

        // naglowek: seria x/y (+ multiseria) i nazwa
        var grupa = _t.wGrupie(_t.cur);
        var rozg = _t.wRozg && _t.rozg.size() > 0 ? _t.rozg[0] as Array : null;
        if (rozg != null) {
            Rys.tekst(dc, w / 2, h * 0.14, Graphics.FONT_XTINY, "ROZGRZEWKA " + (_t.rozgNr + 1) + "/" + _t.rozgIle, Rys.ZIELONY);
        } else {
            Rys.tekst(dc, w / 2, h * 0.14, Graphics.FONT_XTINY,
                (grupa ? "MULTISERIA  " : "SERIA ") + ((c["d"] as Number) + 1) + "/" + c["s"],
                grupa ? Rys.NIEBIESKI : Rys.POMARANCZ);
        }
        Rys.dopasowany(dc, h * 0.25, Graphics.FONT_TINY, c["n"] as String, Graphics.COLOR_WHITE, 0.74);
        dodajStrefe(w / 2, h * 0.22, w * 0.8, h * 0.18, :cwiczenie, _t.cur, null);
        // ostatnio (z historii w Trenerze): "ost. 26.11: 70×8 70×8 70×7"
        var ost = rozg != null ? "nie liczy się do serii" : ostatnio(c);
        if (ost != null) {
            Rys.dopasowany(dc, h * 0.345, Graphics.FONT_XTINY, ost as String, rozg != null ? Rys.ZIELONY : Rys.SZARY, 0.72);
        }
        if (rozg != null) {
            // rozgrzewka: cel i ciezar z listy, bez licznika i rekordu
            Rys.tekst(dc, w * 0.36, h * 0.52, Graphics.FONT_NUMBER_HOT, rozg[1].toString(), Graphics.COLOR_WHITE);
            Rys.tekst(dc, w * 0.36, h * 0.69, Graphics.FONT_XTINY, "powt.", Rys.SZARY);
            Rys.tekst(dc, w * 0.73, h * 0.50, Graphics.FONT_NUMBER_MILD, kg(rozg[0]), Graphics.COLOR_WHITE);
            Rys.tekst(dc, w * 0.73, h * 0.60, Graphics.FONT_XTINY, "kg", Rys.SZARY);
            Rys.tekst(dc, w * 0.36, h * 0.80, Graphics.FONT_SMALL, czas(sek), Graphics.COLOR_LT_GRAY);
            Rys.tetno(dc, (w * 0.66).toNumber(), (h * 0.80).toNumber(), hr());
            return;
        }

        // powtorzenia: duza liczba (zielona, gdy liczy zegarek), pod spodem cel
        var auto = _t.auto(c);
        var cel = c["r"] != null ? c["r"].toString() : "-";
        if (c["cs"] != null) {
            Rys.tekst(dc, w * 0.36, h * 0.52, Graphics.FONT_NUMBER_HOT, czas((c["cs"] as Number) - sek), Graphics.COLOR_WHITE);
            Rys.tekst(dc, w * 0.36, h * 0.69, Graphics.FONT_XTINY, "zostało", Rys.SZARY);
        } else {
            Rys.tekst(dc, w * 0.36, h * 0.52, Graphics.FONT_NUMBER_HOT,
                auto ? _t.licznik.liczba().toString() : cel, auto ? Rys.ZIELONY : Graphics.COLOR_WHITE);
            Rys.tekst(dc, w * 0.36, h * 0.69, Graphics.FONT_XTINY, auto ? "z " + cel + "  auto" : "powt.", Rys.SZARY);
            dodajStrefe(w * 0.36, h * 0.56, w * 0.36, h * 0.30, :edytuj, -1, EdycjaView.POLE_POWT);
        }

        // ciezar (dotkniecie = edytor; strefa niewidoczna)
        var tkg = kg(c["kg"]);
        var fkg = Graphics.FONT_NUMBER_MILD as Graphics.FontDefinition;
        if (dc.getTextWidthInPixels(tkg, fkg) > w * 0.27) {          // "102.25" nie miesci sie w ramce
            fkg = dc.getTextWidthInPixels(tkg, Graphics.FONT_LARGE) <= w * 0.27 ? Graphics.FONT_LARGE : Graphics.FONT_MEDIUM;
        }
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(w * 0.73, h * 0.50, fkg, tkg, Rys.J);
        Rys.tekst(dc, w * 0.73, h * 0.60, Graphics.FONT_XTINY, "kg", Rys.SZARY);
        // do rekordu z poprzednich treningow (przy biezacych powtorzeniach)
        var rek = _t.doRekordu();
        if (rek != null) {
            var d = rek as Float;
            var tr = d >= 0.05 ? "rekord +" + TreningView.kg((d * 10).toNumber() / 10.0)
                : (d > -0.05 ? "= rekord" : "rek. " + TreningView.kg((d * 10).toNumber() / 10.0));
            Rys.napis(dc, w * 0.73, h * 0.69, Graphics.FONT_XTINY, tr, d > -0.05 ? Rys.ZIELONY : Rys.SZARY, w * 0.36, false);
        }
        dodajStrefe(w * 0.73, h * 0.53, w * 0.32, h * 0.28, :edytuj, -1, EdycjaView.POLE_KG);

        // dol: czas serii i tetno
        Rys.tekst(dc, w * 0.36, h * 0.80, Graphics.FONT_SMALL, czas(sek), Graphics.COLOR_LT_GRAY);
        Rys.tetno(dc, (w * 0.66).toNumber(), (h * 0.80).toNumber(), hr());
        dodajStrefe(w * 0.66, h * 0.80, w * 0.30, h * 0.14, :tetno, null, null);
    }

    // ------------------------------------------------------------ przerwa
    // Gora: odliczanie (albo tetno do progu). Srodek: serie do poprawienia (po multiserii cala runda), kazda z dwoma
    // polami: "8 × 60 kg" (powtorzenia/ciezar) i "RIR". Dol: co dalej.
    private function rysujPrzerwe(dc as Dc) as Void {
        var w = dc.getWidth();
        var h = dc.getHeight();
        var sek = _t.sekundyFazy();
        var c = _t.biezace();

        var naglowek = _t.przejscie ? "PRZEJŚCIE" : "PRZERWA";
        if (_t.przerwaTetno > 0) {
            // przerwa do tetna: duze biezace tetno, cel, pierscien = ile juz spadlo
            var teraz = _t.tetno();
            var start = _t.hrStartPrzerwy > _t.przerwaTetno ? _t.hrStartPrzerwy : _t.przerwaTetno + 30;
            var post = teraz > 0 ? (start - teraz).toFloat() / (start - _t.przerwaTetno) : 0.0;
            post = post < 0.0 ? 0.0 : (post > 1.0 ? 1.0 : post);
            var blisko = teraz > 0 && teraz <= _t.przerwaTetno + 8;
            Rys.pierscien(dc, post, blisko ? Rys.ZIELONY : Graphics.COLOR_RED, Rys.CIEMNY);
            Rys.tekst(dc, w / 2, h * 0.13, Graphics.FONT_XTINY, "PRZERWA DO TĘTNA " + _t.przerwaTetno, blisko ? Rys.ZIELONY : Graphics.COLOR_RED);
            Rys.tekst(dc, w * 0.42, h * 0.29, Graphics.FONT_NUMBER_HOT, teraz > 0 ? teraz.toString() : "--",
                blisko ? Rys.ZIELONY : Graphics.COLOR_WHITE);
            Rys.tekst(dc, w * 0.76, h * 0.29, Graphics.FONT_XTINY, czas(sek), Rys.SZARY);
            dodajStrefe(w / 2, h * 0.29, w * 0.6, h * 0.2, :tetno, null, null);
        } else if (_t.przerwaDo > 0) {
            var zostalo = _t.przerwaDo - sek;
            Rys.pierscien(dc, sek.toFloat() / _t.przerwaDo, zostalo <= 5 ? Rys.ZIELONY : Rys.NIEBIESKI, Rys.CIEMNY);
            Rys.tekst(dc, w / 2, h * 0.13, Graphics.FONT_XTINY, naglowek, zostalo <= 5 ? Rys.ZIELONY : Rys.NIEBIESKI);
            Rys.tekst(dc, w / 2, h * 0.29, Graphics.FONT_NUMBER_HOT, czas(zostalo < 0 ? 0 : zostalo),
                zostalo <= 5 ? Rys.ZIELONY : Graphics.COLOR_WHITE);
            Rys.tekst(dc, w * 0.86, h * 0.29, Graphics.FONT_XTINY, "+30", Rys.SZARY);
            dodajStrefe(w / 2, h * 0.29, w * 0.8, h * 0.2, :dluzej, null, null);       // tap = przerwa +30 s
        } else {
            Rys.pierscien(dc, 1.0, Rys.CIEMNY, Rys.CIEMNY);
            Rys.tekst(dc, w / 2, h * 0.13, Graphics.FONT_XTINY, _t.log.size() == 0 ? "PRZYGOTUJ SIĘ" : "NASTĘPNE", Rys.ZIELONY);
            Rys.tekst(dc, w / 2, h * 0.29, Graphics.FONT_NUMBER_MEDIUM, czas(sek), Graphics.COLOR_LT_GRAY);
        }

        if (System.getTimer() < _t.rekordDo) {
            Rys.pastylka(dc, w / 2, (h * 0.13).toNumber(), _t.rekordTekst, Graphics.FONT_XTINY, Rys.POMARANCZ,
                Graphics.COLOR_BLACK);
        }

        var lista = doPoprawki();
        var k = lista.size();
        var y = h * 0.475;
        var krok = h * 0.115;
        for (var i = 0; i < k; i++) {
            wierszSerii(dc, lista[i], y + i * krok, k > 1);
        }

        // co dalej (dotknij = szczegoly cwiczenia)
        var dalejY = k > 1 ? y + k * krok + 2 : h * 0.66;
        var cel = c["cs"] != null ? czas(c["cs"] as Number) : (c["r"] != null ? c["r"].toString() : "-");
        if (k > 1) {
            Rys.dopasowany(dc, dalejY, Graphics.FONT_XTINY, "DALEJ: " + (c["n"] as String), Graphics.COLOR_LT_GRAY, 0.80);
            dodajStrefe(w / 2, dalejY, w * 0.8, h * 0.1, :cwiczenie, _t.cur, null);
        } else if (_t.naCzas(c)) {
            Rys.tekst(dc, w / 2, dalejY - h * 0.05, Graphics.FONT_XTINY, "DALEJ", Rys.SZARY);
            Rys.dopasowany(dc, dalejY + h * 0.04, Graphics.FONT_TINY, (c["n"] as String) + "  " + c["min"] + " min",
                Graphics.COLOR_WHITE, 0.74);
            dodajStrefe(w / 2, dalejY, w * 0.8, h * 0.18, :cwiczenie, _t.cur, null);
        } else if (_t.rozgrzewka().size() > 0) {
            var r0 = _t.rozg[0] as Array;
            Rys.tekst(dc, w / 2, dalejY - h * 0.05, Graphics.FONT_XTINY,
                "DALEJ  ·  ROZGRZEWKA " + (_t.rozgNr + 1) + "/" + _t.rozgIle, Rys.ZIELONY);
            Rys.dopasowany(dc, dalejY + h * 0.04, Graphics.FONT_TINY, c["n"] as String, Graphics.COLOR_WHITE, 0.74);
            Rys.tekst(dc, w / 2, dalejY + h * 0.13, Graphics.FONT_XTINY, r0[1] + " × " + kg(r0[0]) + " kg", Rys.ZIELONY);
            dodajStrefe(w / 2, dalejY + h * 0.04, w * 0.8, h * 0.26, :cwiczenie, _t.cur, null);
        } else {
            Rys.tekst(dc, w / 2, dalejY - h * 0.05, Graphics.FONT_XTINY,
                "DALEJ  ·  SERIA " + ((c["d"] as Number) + 1) + "/" + c["s"] + (_t.wGrupie(_t.cur) ? "  ·  MS" : ""), Rys.SZARY);
            Rys.dopasowany(dc, dalejY + h * 0.04, Graphics.FONT_TINY, c["n"] as String, Graphics.COLOR_WHITE, 0.74);
            Rys.tekst(dc, w / 2, dalejY + h * 0.13, Graphics.FONT_XTINY, cel + " × " + kg(c["kg"]) + " kg", Rys.POMARANCZ);
            dodajStrefe(w / 2, dalejY + h * 0.04, w * 0.8, h * 0.26, :cwiczenie, _t.cur, null);
        }
        if (k <= 1) {
            Rys.tetno(dc, w / 2, (h * 0.91).toNumber(), hr());
            dodajStrefe(w / 2, h * 0.91, w * 0.36, h * 0.12, :tetno, null, null);
        }
    }

    // wpisy logu do poprawienia: po przejsciu ostatnia seria, po rundzie multiserii wszystkie jej serie
    private function doPoprawki() as Array<Number> {
        var lista = [] as Array<Number>;
        var n = _t.log.size();
        if (n == 0) {
            return lista;
        }
        var g = _t.cwId(_t.log[n - 1]["x"] as Number)["g"];
        var byly = [] as Array;
        for (var k = n - 1; k >= 0; k--) {
            var x = _t.log[k]["x"];
            if (_t.cwId(x as Number)["g"] != g || byly.indexOf(x) >= 0 || (_t.przejscie && lista.size() > 0)) {
                break;
            }
            byly.add(x);
            if (_t.log[k]["r"] != null || _t.log[k]["cs"] != null) {
                lista.add(k);
            }
        }
        return lista.reverse();
    }

    // jeden wiersz: [nazwa] [8 × 60 kg] [RIR 2]; obrys = mozna dotknac
    private function wierszSerii(dc as Dc, nr as Number, y as Float, zNazwa as Boolean) as Void {
        var w = dc.getWidth();
        var o = _t.log[nr];
        var f = Graphics.FONT_TINY;
        var wartosci = o["r"] != null ? o["r"] + " × " + kg(o["kg"]) + " kg" : czas(o["cs"] as Number);
        var rirTekst = null;
        var rirKolor = Graphics.COLOR_WHITE;
        if (o["r"] != null) {
            if (o["rir"] != null) {
                rirTekst = "RIR " + ((o["rir"] as Number) >= 5 ? "5+" : o["rir"].toString());
            } else if (o["re"] != null) {
                rirTekst = "~RIR " + o["re"];
                rirKolor = Rys.NIEBIESKI;
            } else {
                rirTekst = "RIR ?";
                rirKolor = Rys.SZARY;
            }
        }
        // pola obok siebie z odstepem; z nazwa: grupa do prawej, nazwa w tym, co zostaje z lewej
        if (zNazwa) {
            f = Graphics.FONT_XTINY;
            wartosci = o["r"] != null ? o["r"] + "×" + kg(o["kg"]) : wartosci;
        }
        var fh = dc.getFontHeight(f);
        var sw = dc.getTextWidthInPixels(wartosci, f) + 14;
        var rw = rirTekst != null ? dc.getTextWidthInPixels(rirTekst as String, f) + 14 : 0;
        var odstep = rirTekst != null ? 6 : 0;
        var p = Rys.polowa(dc, y - fh / 2, y + fh / 2);
        var x0 = zNazwa ? w / 2 + p - 4 - (sw + odstep + rw) : w / 2 - (sw + odstep + rw) / 2;
        var xw = x0 + sw / 2;
        Rys.ramka(dc, xw.toNumber(), y.toNumber(), sw, fh + 2, Rys.SZARY);
        Rys.tekst(dc, xw, y, f, wartosci, Graphics.COLOR_YELLOW);
        dodajStrefe(xw, y, sw + odstep, fh + 8, :edytuj, nr, EdycjaView.POLE_POWT);
        if (rirTekst != null) {
            var xr = x0 + sw + odstep + rw / 2;
            Rys.ramka(dc, xr.toNumber(), y.toNumber(), rw, fh + 2, Rys.SZARY);
            Rys.tekst(dc, xr, y, f, rirTekst as String, rirKolor);
            dodajStrefe(xr, y, rw + odstep, fh + 8, :edytuj, nr, EdycjaView.POLE_RIR);
        }
        if (zNazwa) {
            var lewo = w / 2 - p + 2;
            Rys.napis(dc, lewo, y, Graphics.FONT_XTINY, o["n"] as String, Graphics.COLOR_LT_GRAY, x0 - lewo - 6, true);
            var ost = _t.cwId(o["x"] as Number);
            dodajStrefe((lewo + x0) / 2, y, x0 - lewo, fh + 8, :cwiczenie, _t.cw.indexOf(ost), null);
        }
    }

    // ------------------------------------------------------------ koniec
    private function rysujKoniec(dc as Dc) as Void {
        var w = dc.getWidth();
        var h = dc.getHeight();
        var serii = 0;
        var powt = 0;
        var tonaz = 0.0;
        for (var k = 0; k < _t.log.size(); k++) {
            var r = _t.log[k]["r"];
            if (r != null) {
                serii++;
                powt += r as Number;
                var kgw = _t.log[k]["kg"];
                if (kgw != null) {
                    tonaz += (r as Number) * (kgw as Numeric).toFloat();
                }
            }
        }
        Rys.pierscien(dc, 1.0, Rys.ZIELONY, Rys.ZIELONY);
        Rys.ptaszek(dc, w / 2, (h * 0.24).toNumber(), 20);
        Rys.tekst(dc, w / 2, h * 0.42, Graphics.FONT_SMALL, "KONIEC TRENINGU", Graphics.COLOR_WHITE);
        Rys.tekst(dc, w * 0.32, h * 0.56, Graphics.FONT_NUMBER_MILD, serii.toString(), Rys.POMARANCZ);
        Rys.tekst(dc, w * 0.68, h * 0.56, Graphics.FONT_NUMBER_MILD, powt.toString(), Rys.POMARANCZ);
        Rys.tekst(dc, w * 0.32, h * 0.65, Graphics.FONT_XTINY, "serii", Rys.SZARY);
        Rys.tekst(dc, w * 0.68, h * 0.65, Graphics.FONT_XTINY, "powt.", Rys.SZARY);
        Rys.tekst(dc, w / 2, h * 0.74, Graphics.FONT_XTINY, (tonaz / 1000).format("%.1f") + " t podniesione", Graphics.COLOR_LT_GRAY);
        dodajStrefe(w / 2, h * 0.6, w * 0.8, h * 0.24, :przebieg, null, null);
        Rys.pastylka(dc, w / 2, (h * 0.86).toNumber(), "START  zapisz", Graphics.FONT_XTINY, Rys.ZIELONY, Graphics.COLOR_BLACK);
        dodajStrefe(w / 2, h * 0.86, w * 0.5, h * 0.12, :zapisz, null, null);
    }

    // ------------------------------------------------------------ pomocnicze
    private function hr() as Number or Null {
        var t = _t.tetno();
        return t > 0 ? t : null;
    }

    static function czas(s as Number) as String {
        var m = (s < 0 ? -s : s);
        return (s < 0 ? "-" : "") + (m / 60) + ":" + (m % 60).format("%02d");
    }

    // "ost. 26.11: 70×8 70×8 70×7" z planu (Trener dokleja historie) albo null
    static function ostatnio(c as Dictionary) as String or Null {
        var o = c["o"] as Array or Null;
        if (o == null || o.size() == 0) {
            return null;
        }
        var t = "ost." + (c["od"] != null ? " " + c["od"] : "") + ":";
        for (var i = 0; i < o.size(); i++) {
            var s = o[i] as Array;
            t += " " + ((s[0] as Numeric).toFloat() > 0.0 ? kg(s[0]) + "×" : "") + s[1];
        }
        return t;
    }

    static function kg(v) as String {
        if (v == null) {
            return "-";
        }
        var f = (v as Numeric).toFloat();
        if (f == f.toNumber().toFloat()) {
            return f.toNumber().toString();
        }
        var p = f * 2;                                   // 22.5 -> "22.5", 22.25 -> "22.25"
        return p == p.toNumber().toFloat() ? f.format("%.1f") : f.format("%.2f");
    }
}
