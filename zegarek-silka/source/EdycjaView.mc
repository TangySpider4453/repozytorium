import Toybox.Graphics;
import Toybox.Lang;
import Toybox.System;
import Toybox.WatchUi;

// Edytor serii (zamiast menu Garmina): jedno pole na ekranie, po kolei: powtorzenia -> kg setki -> dziesiatki ->
// jednosci -> po przecinku (co 0,25) -> RIR. Na dole skrot calosci ("10 × 22.25 kg · RIR 2").
//   UP/DOWN albo swipe gora/dol: zmiana (plynnie), START albo swipe w lewo albo tap na skrocie: nastepne pole (w kolko),
//   BACK/LAP albo "OK" na dole albo swipe w prawo: zapis. Tap w gornej polowie liczby +, w dolnej -.
// Uzywany do: poprawek serii z logu, planu biezacej serii (w trakcie serii) i pytania "ile jeszcze?" (RIR).
// Gdy przerwa sama sie skonczy i seria wystartuje, edytor zapisuje to, co jest, i sie zamyka.
class EdycjaView extends WatchUi.View {
    static const POLE_POWT = 0;
    static const POLE_KG = 1;
    static const POLE_RIR = 2;
    static const POLE_KGU = 3;               // kg po przecinku (0 / .25 / .5 / .75)
    static const POLE_KG100 = 4;             // kg setki
    static const POLE_KG10 = 5;              // kg dziesiatki (POLE_KG = jednosci)

    var pola as Array<Number> = [];
    private var _t as Trening;
    private var _nr as Number;                // wpis w logu albo -1 = plan biezacej serii
    private var _pytanie as Boolean;
    private var _wyb as Number = 0;           // indeks w pola
    private var _r as Number = 0;
    private var _kgC as Number = 0;           // kg: czesc calkowita
    private var _kgU as Number = 0;           // kg: cwiartki (0..3)
    private var _rir as Number = 2;
    private var _rirPotw as Boolean = false;  // RIR potwierdzony (wybrany albo zmieniony)
    private var _rirSzac as Boolean = false;  // RIR pokazany z szacunku zegarka
    private var _rirRuszony as Boolean = false; // uzytkownik zmienil RIR albo potwierdzil OK
    private var _faza0 as Number;
    private var _dx as Float = 0.0;           // animacja przejscia na kolejne pole
    private var _dy as Float = 0.0;           // animacja zmiany liczby

    function initialize(t as Trening, nr as Number, pole as Number, pytanie as Boolean) {
        View.initialize();
        _t = t;
        _nr = nr;
        _pytanie = pytanie;
        _faza0 = t.faza;
        var d = nr >= 0 ? t.log[nr] : t.biezace();
        if (nr < 0 && t.naCzas(d) || nr >= 0 && d["r"] == null && d["cs"] == null) {
            return;                           // rozgrzewka na czas: nie ma czego edytowac
        }
        if (d["r"] != null) {
            pola.add(POLE_POWT);
            _r = d["r"] as Number;
        }
        pola.add(POLE_KG100);
        pola.add(POLE_KG10);
        pola.add(POLE_KG);
        pola.add(POLE_KGU);
        var kg = d["kg"] != null ? (d["kg"] as Numeric).toFloat() : 0.0;
        var q = (kg * 4 + 0.5).toNumber();    // do najblizszej 0,25
        _kgC = q / 4;
        _kgU = q % 4;
        if (nr >= 0 && d["r"] != null) {
            pola.add(POLE_RIR);
            if (d["rir"] != null) {
                _rir = d["rir"] as Number;
                _rirPotw = true;
            } else if (d["re"] != null) {
                _rir = d["re"] as Number;
                _rirSzac = true;
            }
        }
        _wyb = pola.indexOf(pole == POLE_KG ? POLE_KG10 : pole);   // tap na kg: od dziesiatek
        if (_wyb < 0) {
            _wyb = 0;
        }
        if (pola[_wyb] == POLE_RIR) {
            _rirPotw = true;
        }
    }

    function kg() as Float {
        return _kgC + _kgU * 0.25;
    }

    function onShow() as Void {
        _t.poZmianie = method(:poZmianieFazy);
    }

    function onHide() as Void {
        _t.poZmianie = null;
    }

    // przerwa skonczyla sie sama: zapisz i zamknij
    function poZmianieFazy() as Void {
        if (_t.faza != _faza0) {
            _rirPotw = _rirRuszony;           // bez odpowiedzi nie zgadujemy RIR za uzytkownika
            zapisz();
        }
    }

    // ------------------------------------------------------------ zmiany
    function zmien(o as Number) as Void {
        var p = pola[_wyb];
        if (p == POLE_POWT) {
            _r = ogranicz(_r + o, 0, 99);
        } else if (p == POLE_KG || p == POLE_KG10 || p == POLE_KG100) {
            // jedna cyfra, bez przenoszenia (9 -> 0 w kolko; setki 0..5)
            var m = p == POLE_KG ? 1 : (p == POLE_KG10 ? 10 : 100);
            var c = (_kgC / m) % 10;
            var max = m == 100 ? 5 : 9;
            var n = c + o;
            n = n > max ? 0 : (n < 0 ? max : n);
            _kgC += (n - c) * m;
        } else if (p == POLE_KGU) {
            _kgU += o;
            if (_kgU > 3) {                   // .75 -> .0 i +1 kg
                _kgU = 0;
                _kgC = ogranicz(_kgC + 1, 0, 500);
            } else if (_kgU < 0) {
                if (_kgC > 0) {
                    _kgU = 3;
                    _kgC--;
                } else {
                    _kgU = 0;
                }
            }
        } else {
            _rir = ogranicz(_rir + o, 0, 5);
            _rirPotw = true;
            _rirRuszony = true;
            _rirSzac = false;
        }
        _dy = o > 0 ? 18.0 : -18.0;           // liczba wjezdza z gory / z dolu
        WatchUi.requestUpdate();
    }

    function wybierz(i as Number) as Void {
        _dx = i > _wyb || i == 0 && _wyb != 0 ? 40.0 : -40.0;
        _wyb = i;
        if (pola[i] == POLE_RIR) {
            _rirPotw = true;
        }
        WatchUi.requestUpdate();
    }

    // START / swipe w lewo: nastepne pole (w kolko)
    function dalej() as Void {
        wybierz((_wyb + 1) % pola.size());
    }

    function dotyk(x as Number, y as Number, h as Number) as Void {
        if (y > h * 0.84) {
            if (pola[_wyb] == POLE_RIR) {
                _rirRuszony = true;
            }
            zapisz();
        } else if (y > h * 0.72) {
            dalej();
        } else if (y > h * 0.36 && y < h * 0.55) {
            zmien(1);
        } else if (y >= h * 0.55) {
            zmien(-1);
        }
    }

    function zapisz() as Void {
        var kg = kg();
        if (_nr >= 0) {
            _t.poprawSerie(_nr, pola.indexOf(POLE_POWT) >= 0 ? _r : null, kg);
            if (pola.indexOf(POLE_RIR) >= 0 && _rirPotw) {
                _t.ustawRir(_nr, _rir);
            }
        } else {
            var c = _t.biezace();
            if (pola.indexOf(POLE_POWT) >= 0) {
                c["r"] = _r;
            }
            c["kg"] = kg > 0.0 ? kg : null;
        }
        WatchUi.popView(WatchUi.SLIDE_DOWN);
    }

    // ------------------------------------------------------------ rysowanie
    function onUpdate(dc as Dc) as Void {
        var w = dc.getWidth();
        var h = dc.getHeight();
        var akcent = _pytanie ? Rys.NIEBIESKI : Rys.POMARANCZ;
        Rys.tlo(dc);
        Rys.pierscien(dc, (_wyb + 1).toFloat() / pola.size(), akcent, Rys.CIEMNY);

        var d = _nr >= 0 ? _t.log[_nr] : _t.biezace();
        var naglowek = _pytanie ? "ILE JESZCZE?" : (_nr < 0 ? "PLAN SERII" : "SERIA " + numerSerii());
        Rys.tekst(dc, w / 2, h * 0.12, Graphics.FONT_XTINY, naglowek, akcent);
        Rys.dopasowany(dc, h * 0.21, Graphics.FONT_TINY, d["n"] as String, Graphics.COLOR_WHITE, 0.80);

        _dx = Rys.zbliz(_dx, 0.0);
        _dy = Rys.zbliz(_dy, 0.0);
        var p = pola[_wyb];
        var x = w / 2 + _dx;
        var opis = p == POLE_POWT ? "POWTÓRZENIA" : (p == POLE_KG100 ? "KG · setki" : (p == POLE_KG10 ? "KG · dziesiątki"
            : (p == POLE_KG ? "KG · jedności" : (p == POLE_KGU ? "KG · po przecinku"
            : "RIR" + (_rirSzac ? " ~zegarek" : "") + " · " + (Rir.nauczony(d["n"] as String) ? "zna ćwiczenie"
            : "uczę się " + (Rir.pary(d["n"] as String).size() < Rir.UCZY_SIE ? Rir.pary(d["n"] as String).size() : Rir.UCZY_SIE)
            + "/" + Rir.UCZY_SIE)))));
        Rys.tekst(dc, x, h * 0.31, Graphics.FONT_XTINY, opis, Graphics.COLOR_LT_GRAY);
        Rys.strzalka(dc, w / 2, (h * 0.385).toNumber(), 1, Graphics.COLOR_WHITE);
        Rys.strzalka(dc, w / 2, (h * 0.71).toNumber(), -1, Graphics.COLOR_WHITE);

        var y = h * 0.545;
        Rys.klip(dc, (w * 0.10).toNumber(), (h * 0.41).toNumber(), (w * 0.80).toNumber(), (h * 0.27).toNumber());
        if (p == POLE_KG || p == POLE_KGU || p == POLE_KG10 || p == POLE_KG100) {
            // trzy cyfry i czesc po przecinku osobno: edytowana biala i podkreslona, reszta szara (zera z przodu ciemniej)
            var fC = Graphics.FONT_NUMBER_HOT;
            var fU = Graphics.FONT_NUMBER_MEDIUM;
            var cyfry = [(_kgC / 100) % 10, (_kgC / 10) % 10, _kgC % 10];
            var aktywna = p == POLE_KG100 ? 0 : (p == POLE_KG10 ? 1 : (p == POLE_KG ? 2 : -1));
            var tU = [".0", ".25", ".5", ".75"][_kgU] as String;
            var wD = dc.getTextWidthInPixels("0", fC);
            var wU = dc.getTextWidthInPixels(tU, fU);
            var x0 = x - (3 * wD + wU) / 2;
            for (var i = 0; i < 3; i++) {
                var wiodace = i < 2 && cyfry[i] == 0 && (i == 0 || cyfry[0] == 0);
                dc.setColor(i == aktywna ? Graphics.COLOR_WHITE : (wiodace ? Rys.CIEMNY : Rys.SZARY), Graphics.COLOR_TRANSPARENT);
                dc.drawText(x0 + i * wD + wD / 2, y + (i == aktywna ? _dy : 0.0), fC, cyfry[i].toString(), Rys.J);
            }
            dc.setColor(p == POLE_KGU ? Graphics.COLOR_WHITE : Rys.SZARY, Graphics.COLOR_TRANSPARENT);
            var yU = y + dc.getFontHeight(fC) * 0.18;
            dc.drawText(x0 + 3 * wD, yU + (p == POLE_KGU ? _dy : 0.0), fU, tU,
                Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
            Rys.koniecKlipu(dc);
            dc.setColor(akcent, Graphics.COLOR_TRANSPARENT);
            if (aktywna >= 0) {
                dc.fillRoundedRectangle((x0 + aktywna * wD + 2).toNumber(), (h * 0.665).toNumber(), (wD - 4).toNumber(), 4, 2);
            } else {
                dc.fillRoundedRectangle((x0 + 3 * wD).toNumber(), (h * 0.665).toNumber(), wU.toNumber(), 4, 2);
            }
        } else {
            var wart = p == POLE_POWT ? _r.toString() : (_rir >= 5 ? "5+" : _rir.toString());
            var kolor = p == POLE_RIR && _rirSzac ? Rys.NIEBIESKI : Graphics.COLOR_WHITE;
            dc.setColor(kolor, Graphics.COLOR_TRANSPARENT);
            dc.drawText(x, y + _dy, Graphics.FONT_NUMBER_HOT, wart, Rys.J);
            Rys.koniecKlipu(dc);
        }

        // skrot calosci (tap = nastepne pole)
        var sk = (pola.indexOf(POLE_POWT) >= 0 ? _r + " × " : "") + (kg() > 0.0 ? TreningView.kg(kg()) + " kg" : "bez kg")
            + (pola.indexOf(POLE_RIR) >= 0 ? " · RIR " + (_rir >= 5 ? "5+" : _rir.toString()) : "");
        Rys.dopasowany(dc, h * 0.78, Graphics.FONT_XTINY, sk, akcent, 0.8);
        Rys.pastylka(dc, w / 2, (h * 0.90).toNumber(), "BACK  OK", Graphics.FONT_XTINY, Rys.ZIELONY, Graphics.COLOR_BLACK);
    }

    private function numerSerii() as Number {
        var x = _t.log[_nr]["x"];
        var k = 0;
        for (var i = 0; i <= _nr; i++) {
            if (_t.log[i]["x"] == x) {
                k++;
            }
        }
        return k;
    }

    private function ogranicz(v as Number, a as Number, b as Number) as Number {
        return v < a ? a : (v > b ? b : v);
    }
}

class EdycjaDelegate extends Przyciski {
    private var _v as EdycjaView;

    function initialize(v as EdycjaView) {
        Przyciski.initialize();
        _v = v;
    }

    function onPreviousPage() as Boolean {
        if (!przycisk(WatchUi.KEY_UP)) {
            return false;                            // swipe: onSwipe
        }
        _v.zmien(1);
        return true;
    }

    function onNextPage() as Boolean {
        if (!przycisk(WatchUi.KEY_DOWN)) {
            return false;
        }
        _v.zmien(-1);
        return true;
    }

    function onSwipe(evt as WatchUi.SwipeEvent) as Boolean {
        var k = evt.getDirection();
        if (k == WatchUi.SWIPE_UP) {
            _v.zmien(1);
        } else if (k == WatchUi.SWIPE_DOWN) {
            _v.zmien(-1);
        } else if (k == WatchUi.SWIPE_RIGHT) {
            _v.zapisz();
        } else if (k == WatchUi.SWIPE_LEFT) {
            _v.dalej();
        }
        return true;
    }

    function onSelect() as Boolean {
        if (!przycisk(WatchUi.KEY_ENTER)) {
            return false;                            // dotyk: onTap
        }
        _v.dalej();
        return true;
    }

    function onTap(evt as WatchUi.ClickEvent) as Boolean {
        var xy = evt.getCoordinates();
        _v.dotyk(xy[0], xy[1], System.getDeviceSettings().screenHeight);
        return true;
    }

    function onBack() as Boolean {
        if (!przycisk(WatchUi.KEY_ESC) && !przycisk(WatchUi.KEY_LAP)) {
            return false;                            // swipe w prawo: onSwipe
        }
        _v.zapisz();
        return true;
    }
}
