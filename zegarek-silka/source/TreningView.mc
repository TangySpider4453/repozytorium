import Toybox.Activity;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.WatchUi;

// Ekran treningu.
//   Seria:   pierscien = serie cwiczenia (pomaranczowe zrobione, biala biezaca), nazwa, duze powtorzenia
//            (zielone = liczy akcelerometr), ciezar, czas serii, tetno.
//   Przerwa: pierscien = uplyw przerwy (niebieski, zielony po czasie), duzy czas, ostatnia seria, karta "Next".
//   Koniec:  podsumowanie.
class TreningView extends WatchUi.View {
    private var _t as Trening;
    private var _strefy as Array<Array> = [];    // przerwa: [y0, y1, xPodzial, nrLogu, czyRir] do dotyku

    function initialize(t as Trening) {
        View.initialize();
        _t = t;
    }

    // dotkniety element przerwy -> [nr wpisu w logu, pole edytora] albo null
    function strefa(x as Number, y as Number) as Array or Null {
        for (var i = 0; i < _strefy.size(); i++) {
            var z = _strefy[i];
            if (y >= z[0] && y <= z[1]) {
                var rir = z[4] && x >= z[2];
                return [z[3], rir ? EdycjaView.POLE_RIR : EdycjaView.POLE_POWT];
            }
        }
        return null;
    }

    function onUpdate(dc as Dc) as Void {
        Rys.tlo(dc);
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
            return;
        }

        Rys.segmenty(dc, c["s"] as Number, c["d"] as Number);

        // naglowek: seria x/y (+ superseria) i nazwa
        var grupa = _t.wGrupie(_t.cur);
        Rys.tekst(dc, w / 2, h * 0.14, Graphics.FONT_XTINY,
            "SERIA " + ((c["d"] as Number) + 1) + "/" + c["s"] + (grupa ? "  ·  SUPERSERIA" : ""),
            grupa ? Rys.NIEBIESKI : Rys.POMARANCZ);
        Rys.dopasowany(dc, h * 0.27, Graphics.FONT_TINY, c["n"] as String, Graphics.COLOR_WHITE, 0.74);

        // powtorzenia: duza liczba (zielona, gdy liczy akcelerometr), pod spodem cel
        var auto = _t.auto(c);
        var cel = c["r"] != null ? c["r"].toString() : "-";
        if (c["cs"] != null) {
            Rys.tekst(dc, w * 0.36, h * 0.52, Graphics.FONT_NUMBER_HOT, czas((c["cs"] as Number) - sek), Graphics.COLOR_WHITE);
            Rys.tekst(dc, w * 0.36, h * 0.69, Graphics.FONT_XTINY, "zostało", Rys.SZARY);
        } else {
            Rys.tekst(dc, w * 0.36, h * 0.52, Graphics.FONT_NUMBER_HOT,
                auto ? _t.licznik.liczba().toString() : cel, auto ? Rys.ZIELONY : Graphics.COLOR_WHITE);
            Rys.tekst(dc, w * 0.36, h * 0.69, Graphics.FONT_XTINY, auto ? "z " + cel + "  auto" : "powt.", Rys.SZARY);
        }

        // ciezar
        dc.setColor(Rys.CIEMNY, Graphics.COLOR_TRANSPARENT);
        dc.fillRoundedRectangle((w * 0.58).toNumber(), (h * 0.42).toNumber(), (w * 0.30).toNumber(), (h * 0.22).toNumber(), 10);
        Rys.tekst(dc, w * 0.73, h * 0.50, Graphics.FONT_NUMBER_MILD, kg(c["kg"]), Graphics.COLOR_WHITE);
        Rys.tekst(dc, w * 0.73, h * 0.60, Graphics.FONT_XTINY, "kg", Rys.SZARY);

        // dol: czas serii i tetno
        Rys.tekst(dc, w * 0.36, h * 0.80, Graphics.FONT_SMALL, czas(sek), Graphics.COLOR_LT_GRAY);
        Rys.tetno(dc, (w * 0.66).toNumber(), (h * 0.80).toNumber(), hr());
    }

    // ------------------------------------------------------------ przerwa
    // Gora: odliczanie. Srodek: serie do poprawienia (po superserii cala runda), kazda z dwoma polami do dotkniecia:
    // "8 × 60 kg" (powtorzenia/ciezar) i "RIR". Dol: co dalej.
    private function rysujPrzerwe(dc as Dc) as Void {
        var w = dc.getWidth();
        var h = dc.getHeight();
        var sek = _t.sekundyFazy();
        var c = _t.biezace();
        _strefy = [];

        var naglowek = _t.przejscie ? "PRZEJŚCIE" : "PRZERWA";
        if (_t.przerwaDo > 0) {
            var zostalo = _t.przerwaDo - sek;
            Rys.pierscien(dc, sek.toFloat() / _t.przerwaDo, zostalo <= 5 ? Rys.ZIELONY : Rys.NIEBIESKI, Rys.CIEMNY);
            Rys.tekst(dc, w / 2, h * 0.13, Graphics.FONT_XTINY, naglowek, zostalo <= 5 ? Rys.ZIELONY : Rys.NIEBIESKI);
            Rys.tekst(dc, w / 2, h * 0.29, Graphics.FONT_NUMBER_HOT, czas(zostalo < 0 ? 0 : zostalo),
                zostalo <= 5 ? Rys.ZIELONY : Graphics.COLOR_WHITE);
        } else {
            Rys.pierscien(dc, 1.0, Rys.CIEMNY, Rys.CIEMNY);
            Rys.tekst(dc, w / 2, h * 0.13, Graphics.FONT_XTINY, _t.log.size() == 0 ? "PRZYGOTUJ SIĘ" : "NASTĘPNE", Rys.ZIELONY);
            Rys.tekst(dc, w / 2, h * 0.29, Graphics.FONT_NUMBER_MEDIUM, czas(sek), Graphics.COLOR_LT_GRAY);
        }

        var lista = doPoprawki();
        var k = lista.size();
        var y = h * 0.475;
        var krok = h * 0.115;
        for (var i = 0; i < k; i++) {
            wierszSerii(dc, lista[i], y + i * krok, k > 1);
        }

        // co dalej
        var dalejY = k > 1 ? y + k * krok + 2 : h * 0.66;
        var cel = c["cs"] != null ? czas(c["cs"] as Number) : (c["r"] != null ? c["r"].toString() : "-");
        if (k > 1) {
            Rys.dopasowany(dc, dalejY, Graphics.FONT_XTINY, "DALEJ: " + (c["n"] as String), Graphics.COLOR_LT_GRAY, 0.80);
        } else if (_t.naCzas(c)) {
            Rys.tekst(dc, w / 2, dalejY - h * 0.05, Graphics.FONT_XTINY, "DALEJ", Rys.SZARY);
            Rys.dopasowany(dc, dalejY + h * 0.04, Graphics.FONT_TINY, (c["n"] as String) + "  " + c["min"] + " min",
                Graphics.COLOR_WHITE, 0.74);
        } else {
            Rys.tekst(dc, w / 2, dalejY - h * 0.05, Graphics.FONT_XTINY,
                "DALEJ  ·  SERIA " + ((c["d"] as Number) + 1) + "/" + c["s"] + (_t.wGrupie(_t.cur) ? "  ·  SS" : ""), Rys.SZARY);
            Rys.dopasowany(dc, dalejY + h * 0.04, Graphics.FONT_TINY, c["n"] as String, Graphics.COLOR_WHITE, 0.74);
            Rys.tekst(dc, w / 2, dalejY + h * 0.13, Graphics.FONT_XTINY, cel + " × " + kg(c["kg"]) + " kg", Rys.POMARANCZ);
        }
        if (k <= 1) {
            Rys.tetno(dc, w / 2, (h * 0.91).toNumber(), hr());
        }
    }

    // wpisy logu do poprawienia: po przejsciu ostatnia seria, po rundzie superserii wszystkie jej serie
    private function doPoprawki() as Array<Number> {
        var lista = [] as Array<Number>;
        var n = _t.log.size();
        if (n == 0) {
            return lista;
        }
        var g = _t.cw[_t.log[n - 1]["x"] as Number]["g"];
        var byly = [] as Array;
        for (var k = n - 1; k >= 0; k--) {
            var x = _t.log[k]["x"];
            if (_t.cw[x as Number]["g"] != g || byly.indexOf(x) >= 0 || (_t.przejscie && lista.size() > 0)) {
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
        var podzial = w;
        if (rirTekst != null) {
            var xr = x0 + sw + odstep + rw / 2;
            Rys.ramka(dc, xr.toNumber(), y.toNumber(), rw, fh + 2, Rys.SZARY);
            Rys.tekst(dc, xr, y, f, rirTekst as String, rirKolor);
            podzial = (x0 + sw + odstep / 2).toNumber();
        }
        if (zNazwa) {
            var lewo = w / 2 - p + 2;
            Rys.napis(dc, lewo, y, Graphics.FONT_XTINY, o["n"] as String, Graphics.COLOR_LT_GRAY, x0 - lewo - 6, true);
        }
        _strefy.add([y - fh / 2 - 4, y + fh / 2 + 4, podzial, nr, rirTekst != null]);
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
        Rys.pastylka(dc, w / 2, (h * 0.86).toNumber(), "START  zapisz", Graphics.FONT_XTINY, Rys.ZIELONY, Graphics.COLOR_BLACK);
    }

    // ------------------------------------------------------------ pomocnicze
    private function hr() as Number or Null {
        var info = Activity.getActivityInfo();
        return info != null ? info.currentHeartRate : null;
    }

    static function czas(s as Number) as String {
        var m = (s < 0 ? -s : s);
        return (s < 0 ? "-" : "") + (m / 60) + ":" + (m % 60).format("%02d");
    }

    static function kg(v) as String {
        if (v == null) {
            return "-";
        }
        var f = (v as Numeric).toFloat();
        return f == f.toNumber().toFloat() ? f.toNumber().toString() : f.format("%.1f");
    }
}
