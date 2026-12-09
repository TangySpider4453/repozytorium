import Toybox.Application;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Time;
import Toybox.Time.Gregorian;
import Toybox.WatchUi;

// Rekordy cwiczen na zegarku (Storage "rekordy"): nazwa -> [e1RM, kg, powt., "dd.mm.rrrr", trening]
// (starszy zapis: sama liczba e1RM). e1RM = szacowany ciezar na 1 powtorzenie (wzor Epleya), wiec 60 kg x 10
// i 70 kg x 5 da sie porownac. Zapis przy zapisie treningu (po poprawkach serii). Synchronizacja z Trenerem
// (GET /api/zegarek/rekordy: rekordy z calej historii serii w Garminie) przy starcie apki: lepszy wygrywa.
module Rekordy {
    function wszystkie() as Dictionary {
        var r = Application.Storage.getValue("rekordy") as Dictionary or Null;
        return r != null ? r : {};
    }

    // najlepszy e1RM cwiczenia albo null (pierwszy raz)
    function e1rm(nazwa as String) as Float or Null {
        var v = wszystkie()[nazwa];
        if (v == null) {
            return null;
        }
        if (v instanceof Array) {
            return ((v as Array)[0] as Numeric).toFloat();
        }
        return (v as Numeric).toFloat();
    }

    function zapisz(nazwa as String, e as Float, kg as Float, r as Number, trening as String) as Void {
        var w = wszystkie();
        var i = Gregorian.info(Time.now(), Time.FORMAT_SHORT);
        w[nazwa] = [(e * 10).toNumber() / 10.0, kg, r,
            Lang.format("$1$.$2$.$3$", [i.day.format("%02d"), (i.month as Number).format("%02d"), i.year]), trening];
        Application.Storage.setValue("rekordy", w);
    }

    // rekordy z Trenera: biore te lepsze od moich (moje lepsze zostaja i i tak pojda do Trenera z logiem treningu)
    function polacz(z as Dictionary) as Number {
        var w = wszystkie();
        var k = z.keys();
        var ile = 0;
        for (var i = 0; i < k.size(); i++) {
            var n = k[i] as String;
            var v = z[n];
            if (!(v instanceof Array) || (v as Array).size() < 4) {
                continue;
            }
            var e = ((v as Array)[0] as Numeric).toFloat();
            var moj = e1rm(n);
            if (moj == null || e > (moj as Float) + 0.05) {
                w[n] = v;
                ile++;
            }
        }
        if (ile > 0) {
            Application.Storage.setValue("rekordy", w);
        }
        return ile;
    }

    // jeden wiersz do szczegolow cwiczenia: "70 kg × 8 · 10.11.2026" albo null
    function opis(nazwa as String) as String or Null {
        var v = wszystkie()[nazwa];
        if (!(v instanceof Array)) {
            return null;
        }
        var a = v as Array;
        return TreningView.kg(a[1]) + " kg × " + a[2] + " · " + a[3];
    }

    // ile kg ponad (+) / ponizej (-) rekordu przy r powtorzeniach; null = brak rekordu
    function roznica(nazwa as String, kg as Float, r as Number, sesja as Float) as Float or Null {
        var b = e1rm(nazwa);
        if (b == null) {
            return null;
        }
        var ref = sesja > (b as Float) ? sesja : b as Float;
        var rr = r > 15 ? 15 : (r < 1 ? 1 : r);
        return kg - ref / (1.0 + rr / 30.0);
    }
}

// Lista rekordow (swipe z gory na dol na ekranie startu): od najmocniejszego, nazwa + "kg x powt. · 1RM · data".
// Swipe w gore przewija, na dole listy zamyka (odwrotny gest); BACK zamyka.
class RekordyView extends WatchUi.View {
    const WIERSZ = 40;
    const OKNO = 4;
    var gora as Number = 0;
    private var _lista as Array<Array> = [];     // [nazwa, e1RM, opis]
    private var _y as Float = -1.0;

    function initialize() {
        View.initialize();
        var w = Rekordy.wszystkie();
        var k = w.keys();
        for (var i = 0; i < k.size(); i++) {
            var n = k[i] as String;
            var v = w[n];
            var e = 0.0;
            var opis = "";
            if (v instanceof Array) {
                var a = v as Array;
                e = (a[0] as Numeric).toFloat();
                opis = TreningView.kg(a[1]) + " kg × " + a[2] + " · 1RM " + e.format("%.0f") + " · " + a[3]
                    + (a.size() > 4 && a[4] != null && !"".equals(a[4]) ? " · " + a[4] : "");
            } else if (v != null) {
                e = (v as Numeric).toFloat();
                opis = "1RM ~" + e.format("%.0f") + " kg";
            }
            // wstawianie wg e1RM malejaco
            var p = 0;
            while (p < _lista.size() && ((_lista[p] as Array)[1] as Float) >= e) {
                p++;
            }
            var nowa = _lista.slice(0, p);
            nowa.add([n, e, opis]);
            nowa.addAll(_lista.slice(p, null));
            _lista = nowa;
        }
    }

    // false = juz na dole (swipe w gore zamyka)
    function przewin(o as Number) as Boolean {
        var max = _lista.size() - OKNO;
        var n = gora + o;
        if (n > max) {
            n = max;
        }
        if (n < 0) {
            n = 0;
        }
        var ruch = n != gora;
        gora = n;
        WatchUi.requestUpdate();
        return ruch;
    }

    function onUpdate(dc as Dc) as Void {
        var w = dc.getWidth();
        var h = dc.getHeight();
        Rys.tlo(dc);
        Rys.pierscien(dc, 0.0, Rys.POMARANCZ, Rys.CIEMNY);
        Rys.tekst(dc, w / 2, h * 0.10, Graphics.FONT_XTINY, "REKORDY", Rys.POMARANCZ);
        Rys.tekst(dc, w / 2, h * 0.17, Graphics.FONT_XTINY, _lista.size() + " ćwiczeń", Graphics.COLOR_LT_GRAY);
        if (_lista.size() == 0) {
            Rys.tekst(dc, w / 2, h * 0.50, Graphics.FONT_TINY, "Jeszcze brak", Graphics.COLOR_WHITE);
            Rys.tekst(dc, w / 2, h * 0.60, Graphics.FONT_XTINY, "zapisują się po treningu", Rys.SZARY);
            return;
        }
        var y0 = (h * 0.23).toNumber();
        var cel = (gora * WIERSZ).toFloat();
        _y = _y < 0 ? cel : Rys.zbliz(_y, cel);
        var x0 = (w * 0.12).toNumber();
        for (var i = 0; i < OKNO; i++) {
            var lewo = (w / 2 - Rys.polowa(dc, y0 + i * WIERSZ + 2, y0 + (i + 1) * WIERSZ - 2)).toNumber();
            if (lewo > x0) {
                x0 = lewo;
            }
        }
        Rys.klip(dc, 0, y0, w, OKNO * WIERSZ);
        var pierwszy = (_y / WIERSZ).toNumber();
        for (var p = pierwszy; p <= pierwszy + OKNO && p < _lista.size(); p++) {
            var y = (y0 + p * WIERSZ - _y).toNumber();
            var pol = Rys.polowa(dc, y + 2, y + WIERSZ - 2);
            var szer = (w / 2 + pol - x0 - 8).toNumber();
            var e = _lista[p] as Array;
            Rys.napis(dc, x0 + 4, y + 11, Graphics.FONT_XTINY, e[0] as String, Graphics.COLOR_WHITE, szer, true);
            Rys.napis(dc, x0 + 4, y + 30, Graphics.FONT_XTINY, e[2] as String, Rys.POMARANCZ, szer, true);
        }
        Rys.koniecKlipu(dc);
        if (gora > 0) {
            Rys.strzalka(dc, (w / 2 + Rys.polowa(dc, h * 0.22, h * 0.26) - 12).toNumber(), (h * 0.24).toNumber(), 1, Rys.SZARY);
        }
        if (gora + OKNO < _lista.size()) {
            Rys.strzalka(dc, (w / 2 + Rys.polowa(dc, h * 0.82, h * 0.86) - 12).toNumber(), (h * 0.84).toNumber(), -1, Rys.SZARY);
        }
    }
}

class RekordyDelegate extends Przyciski {
    private var _v as RekordyView;

    function initialize(v as RekordyView) {
        Przyciski.initialize();
        _v = v;
    }

    // swipe w gore / DOWN: przewija, a na dole listy swipe zamyka (odwrotny gest do otwarcia)
    function onNextPage() as Boolean {
        if (!_v.przewin(1) && !przycisk(WatchUi.KEY_DOWN)) {
            return onBack();
        }
        return true;
    }

    function onPreviousPage() as Boolean {
        _v.przewin(-1);
        return true;
    }

    function onBack() as Boolean {
        WatchUi.popView(WatchUi.SLIDE_UP);
        return true;
    }

    function onSelect() as Boolean {
        return true;
    }
}
