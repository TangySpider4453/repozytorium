import Toybox.Graphics;
import Toybox.Lang;
import Toybox.System;
import Toybox.WatchUi;

// Edytor serii (zamiast menu Garmina): powtorzenia, ciezar i RIR w jednym ekranie.
//   UP/DOWN albo swipe gora/dol: zmiana wybranego pola (plynnie), START: nastepne pole (w kolko),
//   BACK/LAP albo "OK" na dole albo swipe w prawo: zapis. Dotyk: wybor kolumny, na wybranej gorna polowa +, dolna -.
// Uzywany do: poprawek serii z logu, planu biezacej serii (w trakcie serii) i pytania "ile jeszcze?" (RIR).
// Gdy przerwa sama sie skonczy i seria wystartuje, edytor zapisuje to, co jest, i sie zamyka.
class EdycjaView extends WatchUi.View {
    static const POLE_POWT = 0;
    static const POLE_KG = 1;
    static const POLE_RIR = 2;

    var pola as Array<Number> = [];
    private var _t as Trening;
    private var _nr as Number;                // wpis w logu albo -1 = plan biezacej serii
    private var _pytanie as Boolean;
    private var _wyb as Number = 0;           // indeks w pola
    private var _r as Number = 0;
    private var _kg as Float = 0.0;
    private var _rir as Number = 2;
    private var _rirPotw as Boolean = false;  // RIR potwierdzony (wybrany albo zmieniony)
    private var _rirSzac as Boolean = false;  // RIR pokazany z szacunku zegarka
    private var _rirRuszony as Boolean = false; // uzytkownik zmienil RIR albo potwierdzil OK
    private var _faza0 as Number;
    private var _xWyb as Float = -1.0;        // animacja podkreslenia
    private var _dy as Float = 0.0;           // animacja zmiany liczby
    private var _xs as Array<Float> = [];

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
        pola.add(POLE_KG);
        _kg = d["kg"] != null ? (d["kg"] as Numeric).toFloat() : 0.0;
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
        _wyb = pola.indexOf(pole);
        if (_wyb < 0) {
            _wyb = 0;
        }
        if (pola[_wyb] == POLE_RIR) {
            _rirPotw = true;
        }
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
        } else if (p == POLE_KG) {
            var baza = o > 0 ? _kg : _kg - 0.01;
            var krok = baza < 10.0 ? 0.5 : (baza < 20.0 ? 1.0 : 2.5);
            _kg = _kg + o * krok;
            if (_kg < 0.0) {
                _kg = 0.0;
            }
        } else {
            _rir = ogranicz(_rir + o, 0, 5);
            _rirPotw = true;
            _rirRuszony = true;
            _rirSzac = false;
        }
        _dy = o > 0 ? 16.0 : -16.0;           // liczba wjezdza z gory / z dolu
        WatchUi.requestUpdate();
    }

    function wybierz(i as Number) as Void {
        _wyb = i;
        if (pola[i] == POLE_RIR) {
            _rirPotw = true;
        }
        WatchUi.requestUpdate();
    }

    // START: nastepne pole (w kolko)
    function dalej() as Void {
        wybierz((_wyb + 1) % pola.size());
    }

    function dotyk(x as Number, y as Number, h as Number) as Void {
        if (y > h * 0.83) {
            if (pola[_wyb] == POLE_RIR) {
                _rirRuszony = true;
            }
            zapisz();
            return;
        }
        var najb = 0;
        for (var i = 1; i < _xs.size(); i++) {
            if ((_xs[i] - x).abs() < (_xs[najb] - x).abs()) {
                najb = i;
            }
        }
        if (najb != _wyb) {
            wybierz(najb);
        } else if (y < h * 0.47) {
            zmien(1);
        } else if (y > h * 0.61) {
            zmien(-1);
        }
    }

    function zapisz() as Void {
        if (_nr >= 0) {
            _t.poprawSerie(_nr, pola.indexOf(POLE_POWT) >= 0 ? _r : null, _kg);
            if (pola.indexOf(POLE_RIR) >= 0 && _rirPotw) {
                _t.ustawRir(_nr, _rir);
            }
        } else {
            var c = _t.biezace();
            if (pola.indexOf(POLE_POWT) >= 0) {
                c["r"] = _r;
            }
            c["kg"] = _kg > 0.0 ? _kg : null;
        }
        WatchUi.popView(WatchUi.SLIDE_DOWN);
    }

    // ------------------------------------------------------------ rysowanie
    function onUpdate(dc as Dc) as Void {
        var w = dc.getWidth();
        var h = dc.getHeight();
        Rys.tlo(dc);
        Rys.pierscien(dc, 1.0, _pytanie ? Rys.NIEBIESKI : Rys.POMARANCZ, Rys.CIEMNY);

        var d = _nr >= 0 ? _t.log[_nr] : _t.biezace();
        var naglowek = _pytanie ? "ILE JESZCZE?" : (_nr < 0 ? "PLAN SERII" : "SERIA " + numerSerii());
        Rys.tekst(dc, w / 2, h * 0.14, Graphics.FONT_XTINY, naglowek, _pytanie ? Rys.NIEBIESKI : Rys.POMARANCZ);
        Rys.dopasowany(dc, h * 0.25, Graphics.FONT_TINY, d["n"] as String, Graphics.COLOR_WHITE, 0.80);

        var n = pola.size();
        _xs = n == 3 ? [w * 0.23, w * 0.50, w * 0.77] : (n == 2 ? [w * 0.34, w * 0.66] : [w * 0.50]);
        _xWyb = _xWyb < 0 ? _xs[_wyb] : Rys.zbliz(_xWyb, _xs[_wyb]);
        _dy = Rys.zbliz(_dy, 0.0);

        // podkreslenie wybranej kolumny (plynnie przesuwane)
        dc.setColor(_pytanie ? Rys.NIEBIESKI : Rys.POMARANCZ, Graphics.COLOR_TRANSPARENT);
        dc.fillRoundedRectangle((_xWyb - 26).toNumber(), (h * 0.665).toNumber(), 52, 4, 2);

        for (var i = 0; i < n; i++) {
            var p = pola[i];
            var x = _xs[i];
            var wyb = i == _wyb;
            var wart = p == POLE_POWT ? _r.toString() : (p == POLE_KG ? (_kg == 0.0 ? "-" : TreningView.kg(_kg))
                : (_rir >= 5 ? "5+" : _rir.toString()));
            var kolor = wyb ? Graphics.COLOR_WHITE : Graphics.COLOR_LT_GRAY;
            if (p == POLE_RIR && _rirSzac) {
                kolor = wyb ? Rys.NIEBIESKI : Rys.SZARY;
            }
            if (wyb) {
                Rys.strzalka(dc, x.toNumber(), (h * 0.40).toNumber(), 1, Graphics.COLOR_WHITE);
                Rys.strzalka(dc, x.toNumber(), (h * 0.73).toNumber(), -1, Graphics.COLOR_WHITE);
            }
            // liczba wybranej kolumny wjezdza po zmianie
            // "22.5" nie miesci sie w kolumnie cyframi NUMBER_MILD: wtedy mniejsza czcionka (bez nachodzenia na sasiadow)
            var kol = n == 3 ? w * 0.25 : w * 0.30;
            var f = Graphics.FONT_NUMBER_MILD as Graphics.FontDefinition;
            if (dc.getTextWidthInPixels(wart, f) > kol) {
                f = Graphics.FONT_LARGE;
                if (dc.getTextWidthInPixels(wart, f) > kol) {
                    f = Graphics.FONT_MEDIUM;
                }
            }
            Rys.klip(dc, (x - kol / 2).toNumber(), (h * 0.44).toNumber(), kol.toNumber(), (h * 0.21).toNumber());
            dc.setColor(kolor, Graphics.COLOR_TRANSPARENT);
            dc.drawText(x, h * 0.545 + (wyb ? _dy : 0.0), f, wart, Rys.J);
            Rys.koniecKlipu(dc);
            var opis = p == POLE_POWT ? "powt." : (p == POLE_KG ? "kg" : (_rirSzac ? "RIR ~" : "RIR"));
            Rys.tekst(dc, x, h * 0.79, Graphics.FONT_XTINY, opis, wyb ? Graphics.COLOR_LT_GRAY : Rys.SZARY);
        }
        // nauka RIR: ile odpowiedzi ma model tego cwiczenia
        if (pola.indexOf(POLE_RIR) >= 0 && pola[_wyb] == POLE_RIR) {
            var ile = Rir.pary(d["n"] as String).size();
            Rys.tekst(dc, w / 2, h * 0.32 + 4, Graphics.FONT_XTINY,
                Rir.nauczony(d["n"] as String) ? "zegarek zna to ćwiczenie" : "uczę się " + (ile < Rir.UCZY_SIE ? ile : Rir.UCZY_SIE) + "/" + Rir.UCZY_SIE,
                Rys.SZARY);
        }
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
