import Toybox.Graphics;
import Toybox.Lang;
import Toybox.System;
import Toybox.WatchUi;

// Panel boczny (swipe w lewo) = caly trening; panel gorny (swipe w dol) = biezaca seria / multiseria.
// Wiersz = cwiczenie: kropka stanu (zielona zrobione, pomaranczowa biezace, szara czeka), niebieska kreska =
// multiseria, nazwa, serie x/y i zrobione powtorzenia.
// Dotkniecie wiersza / START na wybranym = szczegoly. UP/DOWN = wybor, swipe gora/dol = przewijanie.
// Wyjscie odwrotnym gestem: panel boczny swipe w prawo, gorny swipe w gore (i zawsze BACK).
// Przeciagniecie wiersza w LEWO: panel boczny - troche (do polowy) = dolacz do multiserii z biezacym cwiczeniem
// (nie do multiserii od Trenera),
// do konca = na koniec treningu; panel gorny = usun z multiserii. BACK / LAP / swipe = powrot (LAP nie robi serii).
// Plynne przewijanie: klatki tylko w trakcie animacji (Rys.zbliz).
class PrzebiegView extends WatchUi.View {
    const WIERSZ = 40;
    const OKNO = 4;
    private var _t as Trening;
    var grupa as Boolean;
    var gora as Number = 0;
    var wybrany as Number = 0;                // pozycja na liscie (nie indeks cw)
    private var _y as Float = -1.0;
    private var _lista as Array<Number> = [];
    private var _y0 as Number = 60;
    // przeciaganie
    var ciagnie as Number = -1;               // pozycja ciagnietego wiersza
    var dx as Number = 0;

    function initialize(t as Trening, g as Boolean) {
        View.initialize();
        _t = t;
        grupa = g;
        lista();
        for (var i = 0; i < _lista.size(); i++) {
            if (_lista[i] == t.cur) {
                wybrany = i;
            }
        }
        gora = wybrany > 0 ? wybrany - 1 : 0;
        przytnij();
    }

    function lista() as Array<Number> {
        _lista = [];
        if (grupa) {
            var g = _t.grupa(_t.cur);
            for (var k = g[0]; k <= g[1]; k++) {
                _lista.add(k);
            }
        } else {
            for (var k = 0; k < _t.cw.size(); k++) {
                _lista.add(k);
            }
        }
        return _lista;
    }

    function trening() as Trening {
        return _t;
    }

    function rozmiar() as Number {
        return _lista.size();
    }

    function indeks(poz as Number) as Number {
        return _lista[poz];
    }

    function przewin(o as Number) as Void {
        gora += o;
        przytnij();
        WatchUi.requestUpdate();
    }

    function wybierz(o as Number) as Void {
        wybrany += o;
        if (wybrany < 0) {
            wybrany = 0;
        }
        if (wybrany >= _lista.size()) {
            wybrany = _lista.size() - 1;
        }
        if (wybrany < gora) {
            gora = wybrany;
        } else if (wybrany >= gora + OKNO) {
            gora = wybrany - OKNO + 1;
        }
        przytnij();
        WatchUi.requestUpdate();
    }

    private function przytnij() as Void {
        var max = _lista.size() - OKNO;
        if (gora > max) {
            gora = max;
        }
        if (gora < 0) {
            gora = 0;
        }
    }

    // pozycja wiersza pod punktem y (-1 = zaden)
    function wierszPod(y as Number) as Number {
        if (y < _y0 || y > _y0 + OKNO * WIERSZ) {
            return -1;
        }
        var poz = ((y - _y0 + (_y < 0 ? gora * WIERSZ : _y)) / WIERSZ).toNumber();
        return poz < _lista.size() ? poz : -1;
    }

    // co zrobi puszczenie wiersza przeciagnietego o dx: null, :multi, :koniec, :usun
    function akcjaPrzeciagniecia(w as Number) as Symbol or Null {
        if (ciagnie < 0) {
            return null;
        }
        var k = _lista[ciagnie];
        if (grupa) {
            return dx > w * 0.25 && _t.moznaUsunac(k) ? :usun : null;
        }
        if (dx > w * 0.55) {
            return _t.zostalo(k) && _t.faza != FAZA_KONIEC ? :koniec : null;
        }
        if (dx > w * 0.18 && _t.moznaDolaczyc(k)) {
            return :multi;
        }
        return null;
    }

    function pusc(w as Number) as Void {
        var a = akcjaPrzeciagniecia(w);
        if (a != null) {
            var k = _lista[ciagnie];
            if (a == :usun) {
                _t.usunZGrupy(k);
            } else if (a == :koniec) {
                _t.naKoniec(k);
            } else {
                _t.dolaczDoBiezacego(k);
            }
            _t.wibruj(40);
        }
        ciagnie = -1;
        dx = 0;
        lista();
        if (_lista.size() == 0 || grupa && _lista.size() <= 1 && a == :usun) {
            WatchUi.popView(WatchUi.SLIDE_UP);
            return;
        }
        wybierz(0);
    }

    function onUpdate(dc as Dc) as Void {
        var w = dc.getWidth();
        var h = dc.getHeight();
        lista();
        Rys.tlo(dc);

        var wszystkie = 0;
        var zrobione = 0;
        for (var i = 0; i < _lista.size(); i++) {
            var c = _t.cw[_lista[i]];
            var s = c["s"] as Number;
            var d = c["d"] as Number;
            wszystkie += s;
            zrobione += d < s ? d : s;
        }
        Rys.pierscien(dc, wszystkie > 0 ? zrobione.toFloat() / wszystkie : 0.0, grupa ? Rys.NIEBIESKI : Rys.POMARANCZ,
            Rys.CIEMNY);
        var tytul = grupa ? (_lista.size() > 1 ? "MULTISERIA" : "SERIA") : "PRZEBIEG";
        Rys.tekst(dc, w / 2, h * 0.10, Graphics.FONT_XTINY, tytul, grupa ? Rys.NIEBIESKI : Rys.POMARANCZ);
        Rys.tekst(dc, w / 2, h * 0.17, Graphics.FONT_XTINY, zrobione + "/" + wszystkie + " serii", Graphics.COLOR_LT_GRAY);

        _y0 = (h * 0.23).toNumber();
        var okno = OKNO * WIERSZ;
        var cel = (gora * WIERSZ).toFloat();
        _y = _y < 0 ? cel : Rys.zbliz(_y, cel);
        var x0 = (w * 0.12).toNumber();
        for (var i = 0; i < OKNO; i++) {
            var lewo = (w / 2 - Rys.polowa(dc, _y0 + i * WIERSZ + 2, _y0 + (i + 1) * WIERSZ - 2)).toNumber();
            if (lewo > x0) {
                x0 = lewo;
            }
        }
        Rys.klip(dc, 0, _y0, w, okno);
        var pierwszy = (_y / WIERSZ).toNumber();
        for (var p = pierwszy; p <= pierwszy + OKNO && p < _lista.size(); p++) {
            var y = (_y0 + p * WIERSZ - _y).toNumber();
            if (p == ciagnie) {
                podklad(dc, y, x0, w);
            }
            if (p == wybrany && ciagnie < 0) {
                dc.setColor(Rys.SZARY, Graphics.COLOR_TRANSPARENT);
                dc.fillRoundedRectangle(x0 - 4, y + 2, w - 2 * x0 + 8, WIERSZ - 4, 8);
            }
            wiersz(dc, p, x0 - (p == ciagnie ? dx : 0), y, w);
        }
        Rys.koniecKlipu(dc);

        if (gora > 0) {
            Rys.strzalka(dc, (w / 2 + Rys.polowa(dc, h * 0.22, h * 0.26) - 12).toNumber(), (h * 0.24).toNumber(), 1, Rys.SZARY);
        }
        if (gora + OKNO < _lista.size()) {
            Rys.strzalka(dc, (w / 2 + Rys.polowa(dc, h * 0.82, h * 0.86) - 12).toNumber(), (h * 0.84).toNumber(), -1, Rys.SZARY);
        }
        if (!grupa && ciagnie < 0 && _t.faza != FAZA_KONIEC) {
            // ETA: ile zostalo i o ktorej koniec (srodek widelek)
            var e = _t.eta();
            var sr = (e[0] + e[1]) / 2;
            var zeg = System.getClockTime();
            var m = zeg.hour * 60 + zeg.min + (sr + 30) / 60;
            Rys.tekst(dc, w / 2, h * 0.875, Graphics.FONT_XTINY, "~" + ((sr + 30) / 60) + " min · " + (m / 60 % 24) + ":"
                + (m % 60).format("%02d"), Rys.ZIELONY);
        }
        if (grupa && _lista.size() > 1 && ciagnie < 0) {
            var k0 = _lista[0];
            Rys.tekst(dc, w / 2, h * 0.89, Graphics.FONT_XTINY,
                _t.moznaUsunac(k0) ? (_t.odTrenera(k0) ? "od Trenera · w lewo = usuń" : "w lewo = usuń") : "od Trenera",
                Rys.SZARY);
        }
    }

    // napis pod ciagnietym wierszem: co sie stanie po puszczeniu
    private function podklad(dc as Dc, y as Number, x0 as Number, w as Number) as Void {
        var a = akcjaPrzeciagniecia(w);
        var t = grupa ? "USUŃ" : (dx > w * 0.55 ? "NA KONIEC" : "DO BIEŻĄCEGO");
        var kolor = a == null ? Rys.SZARY : (a == :usun ? 0xFF0000 : (a == :koniec ? Rys.POMARANCZ : Rys.NIEBIESKI));
        dc.setColor(kolor, Graphics.COLOR_TRANSPARENT);
        var x = w - x0 - dx;                    // prawa krawedz przesunietego wiersza
        dc.fillRectangle(x + 4, y + 2, w - x - 4, WIERSZ - 4);
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x + 10, y + WIERSZ / 2, Graphics.FONT_XTINY, t,
            Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
    }

    private function wiersz(dc as Dc, p as Number, x as Number, y as Number, w as Number) as Void {
        var k = _lista[p];
        var c = _t.cw[k];
        var s = c["s"] as Number;
        var d = c["d"] as Number;
        var biezace = k == _t.cur && _t.faza != FAZA_KONIEC;
        var gotowe = d >= s;

        if (_t.wGrupie(k)) {
            var g = c["g"];
            var gorny = k > 0 && _t.cw[k - 1]["g"] == g;
            var dolny = k < _t.cw.size() - 1 && _t.cw[k + 1]["g"] == g;
            dc.setColor(Rys.NIEBIESKI, Graphics.COLOR_TRANSPARENT);
            dc.fillRectangle(x - 2, gorny ? y : y + 8, 3, WIERSZ - (gorny ? 0 : 8) - (dolny ? 0 : 8));
        }
        dc.setColor(gotowe ? Rys.ZIELONY : (biezace ? Rys.POMARANCZ : Rys.CIEMNY), Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(x + 9, y + WIERSZ / 2, 5);
        if (!gotowe && !biezace) {
            dc.setColor(Graphics.COLOR_LT_GRAY, Graphics.COLOR_TRANSPARENT);
            dc.drawCircle(x + 9, y + WIERSZ / 2, 5);
        }

        var pol = Rys.polowa(dc, y + 2, y + WIERSZ - 2);
        var szer = (w / 2 + pol - x - 22 - 14).toNumber();
        Rys.napis(dc, x + 22, y + 11, Graphics.FONT_XTINY, c["n"] as String,
            gotowe ? Graphics.COLOR_LT_GRAY : Graphics.COLOR_WHITE, szer, true);
        Rys.napis(dc, x + 22, y + 30, Graphics.FONT_XTINY, opis(c), biezace ? Rys.POMARANCZ : Graphics.COLOR_LT_GRAY,
            szer, true);
    }

    // "2/4  10 10 8  60kg" albo plan "4×10  60kg"; na czas: "5 min"
    private function opis(c as Dictionary) as String {
        if (c["min"] != null) {
            return c["min"] + " min" + ((c["d"] as Number) > 0 ? "  zrobione" : "");
        }
        var powt = "";
        var kg = null;
        for (var i = 0; i < _t.log.size(); i++) {
            var o = _t.log[i];
            if (o["x"] == c["id"]) {
                powt += (powt.equals("") ? "" : " ") + (o["r"] != null ? o["r"].toString()
                    : (o["cs"] != null ? TreningView.czas(o["cs"] as Number) : "ok"));
                if (o["kg"] != null) {
                    kg = o["kg"];
                }
            }
        }
        if (kg == null) {
            kg = c["kg"];
        }
        var cel = c["cs"] != null ? TreningView.czas(c["cs"] as Number) : (c["r"] != null ? c["r"].toString() : "-");
        var t = powt.equals("") ? c["s"] + "×" + cel : c["d"] + "/" + c["s"] + "  " + powt;
        return t + (kg != null ? "  " + TreningView.kg(kg) + "kg" : "");
    }
}

class PrzebiegDelegate extends Przyciski {
    private var _v as PrzebiegView;
    private var _x0 as Number = 0;
    private var _yStart as Number = 0;
    private var _gora0 as Number = 0;
    private var _tryb as Number = 0;          // 0 nic, 1 poziomo (wiersz), 2 pionowo (przewijanie)
    private var _poz as Number = -1;

    function initialize(v as PrzebiegView) {
        Przyciski.initialize();
        _v = v;
    }

    private var _zamkniete as Boolean = false;

    // jedno zamkniecie na gest (drag i swipe tego samego ruchu nie zdejma dwoch ekranow)
    private function zamknij() as Boolean {
        if (_zamkniete) {
            return true;
        }
        _zamkniete = true;
        Akcje.zamknieto = System.getTimer();
        WatchUi.popView(_v.grupa ? WatchUi.SLIDE_UP : WatchUi.SLIDE_RIGHT);
        return true;
    }

    function onPreviousPage() as Boolean {
        if (przycisk(WatchUi.KEY_UP)) {
            _v.wybierz(-1);
        } else if (!swipeZablokowany()) {
            _v.przewin(-1);
        }
        return true;
    }

    function onNextPage() as Boolean {
        if (przycisk(WatchUi.KEY_DOWN)) {
            _v.wybierz(1);
        } else if (swipeZablokowany()) {
            return true;
        } else if (_v.grupa) {
            return zamknij();                   // panel gorny: swipe w gore chowa go
        } else {
            _v.przewin(1);
        }
        return true;
    }

    // BACK, LAP i swipe w prawo: powrot (nigdy seria)
    function onBack() as Boolean {
        if (swipeZablokowany()) {
            return true;
        }
        return zamknij();
    }

    function onKey(evt as WatchUi.KeyEvent) as Boolean {
        return evt.getKey() == WatchUi.KEY_LAP ? zamknij() : false;
    }

    function onSelect() as Boolean {
        if (!przycisk(WatchUi.KEY_ENTER)) {
            return false;
        }
        szczegoly(_v.wybrany);
        return true;
    }

    private function szczegoly(poz as Number) as Void {
        if (poz < 0 || poz >= _v.rozmiar()) {
            return;
        }
        var cv = new CwiczenieView(_v.trening(), _v.indeks(poz));
        WatchUi.pushView(cv, new CwiczenieDelegate(cv), WatchUi.SLIDE_UP);
    }

    function onTap(evt as WatchUi.ClickEvent) as Boolean {
        if (swipeZablokowany()) {
            return true;
        }
        var poz = _v.wierszPod(evt.getCoordinates()[1]);
        if (poz >= 0) {
            _v.wybrany = poz;
            szczegoly(poz);
        }
        return true;
    }

    function onDrag(evt as WatchUi.DragEvent) as Boolean {
        var xy = evt.getCoordinates();
        var typ = evt.getType();
        if (typ == WatchUi.DRAG_TYPE_START) {
            _x0 = xy[0];
            _yStart = xy[1];
            _gora0 = _v.gora;
            _tryb = 0;
            _poz = _v.wierszPod(xy[1]);
            return true;
        }
        var ddx = xy[0] - _x0;
        var ddy = xy[1] - _yStart;
        if (_tryb == 0 && (ddx.abs() > 12 || ddy.abs() > 12)) {
            // poziomo w lewo po wierszu = przeciaganie wiersza, poziomo w prawo = wyjscie, pionowo = przewijanie
            _tryb = ddx.abs() > ddy.abs() ? (ddx < 0 && _poz >= 0 ? 1 : 3) : 2;
        }
        if (_tryb == 1) {
            _v.ciagnie = _poz;
            _v.dx = ddx < 0 ? -ddx : 0;
        } else if (_tryb == 2 && !_v.grupa) {
            _v.gora = _gora0;
            _v.przewin((-ddy / 40.0).toNumber());
        }
        if (typ == WatchUi.DRAG_TYPE_STOP) {
            var t = _tryb;
            _tryb = 0;
            if (t == 3 && ddx > 40 || t == 2 && _v.grupa && ddy < -40) {
                return zamknij();                   // odwrotny gest do otwarcia
            }
            if (t != 0) {
                przeciagnieto();
            }
            if (t == 1) {
                _v.pusc(System.getDeviceSettings().screenWidth);
            }
        }
        WatchUi.requestUpdate();
        return true;
    }
}
