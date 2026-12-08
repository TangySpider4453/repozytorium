import Toybox.Application;
import Toybox.Lang;
import Toybox.Math;

// Szacunek RIR (ile powtorzen do upadku) ze spadku "predkosci" w serii (zasada VBT), osobno dla kazdego cwiczenia.
// Model liniowy RIR = a + b * vl. Start: a = 5.5, b = -13 (z grubsza: spadek 10% ~ RIR 4, 30% ~ 1,5, 40% ~ 0,5).
// Kazda odpowiedz na "ile jeszcze?" to para (vl, RIR) w pamieci zegarka (max 20 na cwiczenie); od 4 par model
// dopasowuje sie metoda najmniejszych kwadratow, mieszany z modelem startowym wagą n / (n + 4).
module Rir {
    const A0 = 5.5;
    const B0 = -13.0;
    const MAX_PAR = 20;

    function pary(nazwa as String) as Array {
        var wszystko = Application.Storage.getValue("rir") as Dictionary or Null;
        if (wszystko == null || wszystko[nazwa] == null) {
            return [];
        }
        return wszystko[nazwa] as Array;
    }

    function model(nazwa as String) as Array<Float> {
        var p = pary(nazwa);
        var n = p.size();
        if (n < 4) {
            return [A0, B0];
        }
        var sx = 0.0, sy = 0.0, sxx = 0.0, sxy = 0.0;
        for (var i = 0; i < n; i++) {
            var x = ((p[i] as Array)[0] as Numeric).toFloat();
            var y = ((p[i] as Array)[1] as Numeric).toFloat();
            sx += x; sy += y; sxx += x * x; sxy += x * y;
        }
        var mx = sx / n;
        var my = sy / n;
        var wx = sxx / n - mx * mx;
        var b = B0;
        if (wx > 0.0004) {                              // vl musi sie roznic, inaczej tylko przesuniecie
            b = (sxy / n - mx * my) / wx;
            if (b > 0.0) {
                b = 0.0;                                // wiekszy spadek nigdy nie daje wiecej zapasu
            }
        }
        var a = my - b * mx;
        var w = n.toFloat() / (n + 4);
        return [w * a + (1 - w) * A0, w * b + (1 - w) * B0];
    }

    // Model "nauczony": >= 6 odpowiedzi dla cwiczenia i sredni blad modelu na nich <= 0,8.
    // Wtedy pytanie tylko kontrolnie (po ostatniej serii cwiczenia), w pozostalych seriach widac sam szacunek.
    const UCZY_SIE = 6;

    function nauczony(nazwa as String) as Boolean {
        var p = pary(nazwa);
        if (p.size() < UCZY_SIE) {
            return false;
        }
        var m = model(nazwa);
        var blad = 0.0;
        for (var i = 0; i < p.size(); i++) {
            var e = m[0] + m[1] * ((p[i] as Array)[0] as Numeric).toFloat() - ((p[i] as Array)[1] as Numeric).toFloat();
            blad += e.abs();
        }
        return blad / p.size() <= 0.8;
    }

    function pytac(nazwa as String, ostatniaSeria as Boolean) as Boolean {
        return ostatniaSeria || !nauczony(nazwa);
    }

    // -> 0..5 albo null (za malo powtorzen, zeby policzyc spadek)
    function szacuj(nazwa as String, cechy as Dictionary or Null) as Number or Null {
        if (cechy == null || cechy["vl"] == null) {
            return null;
        }
        var m = model(nazwa);
        var r = Math.round(m[0] + m[1] * (cechy["vl"] as Float)).toNumber();
        return r < 0 ? 0 : (r > 5 ? 5 : r);
    }

    function zapamietaj(nazwa as String, vl as Float, rir as Number) as Void {
        var wszystko = Application.Storage.getValue("rir") as Dictionary or Null;
        if (wszystko == null) {
            wszystko = {};
        }
        var p = wszystko[nazwa] as Array or Null;
        if (p == null) {
            p = [];
        }
        p.add([vl, rir]);
        if (p.size() > MAX_PAR) {
            p = p.slice(p.size() - MAX_PAR, null);
        }
        wszystko[nazwa] = p;
        Application.Storage.setValue("rir", wszystko);
    }
}
