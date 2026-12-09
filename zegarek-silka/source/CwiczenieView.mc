import Toybox.Graphics;
import Toybox.Lang;
import Toybox.WatchUi;

// Szczegoly cwiczenia (dotkniecie nazwy, wiersza w przebiegu albo karty "DALEJ").
// Strony (swipe gora/dol, UP/DOWN): 0 = jak robic (animowany ludzik) + plan, 1 = miesnie (przod / tyl),
// 2 = zrobione serie, rekord, ostatnio i akcje (Zrob teraz / Na koniec / Usun z multiserii), dalej (gdy sa dane):
// wykres progresu 1RM z historii w Trenerze i talerze dla sztangi. START = menu akcji, BACK = powrot.
// Animacja chodzi tylko na stronie 0 i tylko gdy widok jest na wierzchu (klatka co 100 ms).
class CwiczenieView extends WatchUi.View {
    var strony as Number = 3;                     // + wykres progresu, + talerze dla sztangi
    private var _rodzaje as Array<Symbol> = [:sRuch, :sMiesnie, :sSerie];
    private var _t as Trening;
    private var _id as Number;
    private var _w as Number;                      // wzorzec ruchu (Cwiczenia.WZORCE)
    var strona as Number = 0;
    private var _widoczny as Boolean = false;
    private var _strefy as Array = [];              // [y0, y1, akcja]

    function initialize(t as Trening, k as Number) {
        View.initialize();
        _t = t;
        _id = t.cw[k]["id"] as Number;
        _w = Cwiczenia.wzorzec(t.cw[k]);
        if (t.cw[k]["h"] != null) {
            _rodzaje.add(:sWykres);
        }
        if (sztanga(t.cw[k]["n"] as String)) {
            _rodzaje.add(:sTalerze);
        }
        strony = _rodzaje.size();
    }

    function onShow() as Void {
        _widoczny = true;
    }

    function onHide() as Void {
        _widoczny = false;
    }

    // indeks cwiczenia teraz (kolejnosc moze sie zmienic)
    function k() as Number {
        for (var i = 0; i < _t.cw.size(); i++) {
            if (_t.cw[i]["id"] == _id) {
                return i;
            }
        }
        return 0;
    }

    function przewin(o as Number) as Void {
        strona = (strona + o + strony) % strony;
        WatchUi.requestUpdate();
    }

    // akcje dostepne dla cwiczenia: [symbol, napis]
    function akcje() as Array<Array> {
        var a = [] as Array<Array>;
        var i = k();
        if (_t.faza == FAZA_KONIEC) {
            return a;
        }
        var gk = _t.grupa(i);
        var gc = _t.grupa(_t.cur);
        if (_t.zostalo(i) && gk[0] != gc[0]) {
            a.add([:teraz, "ZRÓB TERAZ"]);
        }
        if (_t.zostalo(i) && gk[1] < _t.cw.size() - 1) {
            a.add([:koniec, "NA KONIEC"]);
        }
        if (_t.moznaUsunac(i)) {
            a.add([:usun, "USUŃ Z MULTISERII"]);
        }
        if (_t.moznaDolaczyc(i)) {
            a.add([:polacz, "DO BIEŻĄCEGO"]);
        }
        return a;
    }

    function wykonaj(akcja as Symbol) as Void {
        var i = k();
        if (akcja == :teraz) {
            _t.zrobTeraz(i);
        } else if (akcja == :koniec) {
            _t.naKoniec(i);
        } else if (akcja == :usun) {
            _t.usunZGrupy(i);
        } else if (akcja == :polacz) {
            _t.dolaczDoBiezacego(i);
        }
    }

    function strefa(y as Number) as Symbol or Null {
        for (var i = 0; i < _strefy.size(); i++) {
            var s = _strefy[i] as Array;
            if (y >= (s[0] as Number) && y <= (s[1] as Number)) {
                return s[2] as Symbol;
            }
        }
        return null;
    }

    function onUpdate(dc as Dc) as Void {
        var w = dc.getWidth();
        var h = dc.getHeight();
        var c = _t.cw[k()];
        Rys.tlo(dc);
        Rys.pierscien(dc, 0.0, Rys.POMARANCZ, Rys.CIEMNY);
        _strefy = [];
        Rys.dopasowany(dc, h * 0.12, Graphics.FONT_XTINY, c["n"] as String, Rys.POMARANCZ, 1.0);
        if (strona == 0) {
            Rys.dopasowany(dc, h * 0.21, Graphics.FONT_XTINY, plan(c), Graphics.COLOR_LT_GRAY, 1.0);
            Cwiczenia.ludzik(dc, _w, w / 2, (h * 0.53).toNumber(), 1.35);
            Rys.tekst(dc, w / 2, h * 0.80, Graphics.FONT_XTINY, "schemat ruchu", Rys.SZARY);
            if (_widoczny) {
                Rys.dalejZa(100);
            }
        } else if (strona == 1) {
            var gl = Cwiczenia.glowne(_w);
            var po = Cwiczenia.pomocnicze(_w);
            Cwiczenia.sylwetka(dc, (w * 0.34).toNumber(), (h * 0.20).toNumber(), true, gl, po);
            Cwiczenia.sylwetka(dc, (w * 0.66).toNumber(), (h * 0.20).toNumber(), false, gl, po);
            Rys.tekst(dc, w * 0.34, h * 0.67, Graphics.FONT_XTINY, "przód", Rys.SZARY);
            Rys.tekst(dc, w * 0.66, h * 0.67, Graphics.FONT_XTINY, "tył", Rys.SZARY);
            Rys.dopasowany(dc, h * 0.76, Graphics.FONT_XTINY, gl.size() > 0 ? lista(gl) : "całe ciało / kondycja",
                Rys.POMARANCZ, 1.0);
            if (po.size() > 0) {
                Rys.dopasowany(dc, h * 0.84, Graphics.FONT_XTINY, "+ " + lista(po), 0xAA5500, 1.0);
            }
        } else if (strona == 2) {
            serie(dc, c, w, h);
        } else if (_rodzaje[strona] == :sWykres) {
            wykres(dc, c, w, h);
        } else {
            talerze(dc, c, w, h);
        }
        // kropki stron
        for (var i = 0; i < strony; i++) {
            dc.setColor(i == strona ? Graphics.COLOR_WHITE : Rys.SZARY, Graphics.COLOR_TRANSPARENT);
            dc.fillCircle(w / 2 + i * 10 - (strony - 1) * 5, (h * 0.93).toNumber(), 3);
        }
    }

    private function serie(dc as Dc, c as Dictionary, w as Number, h as Number) as Void {
        var wiersze = [] as Array<String>;
        for (var i = 0; i < _t.log.size(); i++) {
            var o = _t.log[i];
            if (o["x"] == _id) {
                var t = (wiersze.size() + 1) + ".  " + (o["r"] != null ? o["r"].toString()
                    : (o["cs"] != null ? TreningView.czas(o["cs"] as Number) : "ok"));
                if (o["kg"] != null) {
                    t += " × " + TreningView.kg(o["kg"]) + "kg";
                }
                if (o["rir"] != null) {
                    t += "  RIR " + o["rir"];
                }
                wiersze.add(t);
            }
        }
        var y = h * 0.22;
        var rek = Rekordy.opis(c["n"] as String);
        if (rek != null) {
            Rys.dopasowany(dc, y, Graphics.FONT_XTINY, "rekord: " + rek, Rys.POMARANCZ, 0.8);
            y += 22;
        }
        var ost = TreningView.ostatnio(c);
        if (ost != null) {
            Rys.dopasowany(dc, y, Graphics.FONT_XTINY, ost as String, Rys.SZARY, 0.8);
            y += 22;
        }
        if (wiersze.size() == 0) {
            Rys.tekst(dc, w / 2, y, Graphics.FONT_XTINY, "jeszcze bez serii", Rys.SZARY);
            y += 22;
        }
        // ostatnie 3 serie (wiecej nie zmiesci sie nad akcjami)
        for (var i = wiersze.size() > 3 ? wiersze.size() - 3 : 0; i < wiersze.size(); i++) {
            Rys.dopasowany(dc, y, Graphics.FONT_XTINY, wiersze[i], Graphics.COLOR_WHITE, 1.0);
            y += 22;
        }
        var a = akcje();
        var ya = h * 0.86 - a.size() * 30;
        if (ya < y) {
            ya = y;
        }
        for (var i = 0; i < a.size(); i++) {
            var yy = (ya + i * 30 + 15).toNumber();
            var kolor = a[i][0] == :usun ? 0xFF0000 : (a[i][0] == :teraz ? Rys.POMARANCZ : Rys.NIEBIESKI);
            Rys.pastylka(dc, w / 2, yy, a[i][1] as String, Graphics.FONT_XTINY, kolor, Graphics.COLOR_WHITE);
            _strefy.add([yy - 14, yy + 14, a[i][0]]);
        }
    }

    // progres 1RM: kolejne treningi z historii (Trener) + dzisiejsza najlepsza seria, kropka rekordu
    private function wykres(dc as Dc, c as Dictionary, w as Number, h as Number) as Void {
        var pkt = [] as Array<Array>;
        var hist = c["h"] as Array or Null;
        if (hist != null) {
            pkt.addAll(hist);
        }
        var dzis = 0.0;
        for (var i = 0; i < _t.log.size(); i++) {
            var o = _t.log[i];
            if (o["x"] == _id && o["r"] != null && o["kg"] != null && (o["kg"] as Numeric).toFloat() > 0.0) {
                var e = Trening.e1rm(o["r"] as Number, (o["kg"] as Numeric).toFloat());
                dzis = e > dzis ? e : dzis;
            }
        }
        if (dzis > 0.0) {
            pkt.add(["dziś", dzis]);
        }
        Rys.tekst(dc, w / 2, h * 0.21, Graphics.FONT_XTINY, "PROGRES · 1RM (szac.)", Rys.POMARANCZ);
        if (pkt.size() == 0) {
            Rys.tekst(dc, w / 2, h * 0.5, Graphics.FONT_XTINY, "brak historii", Rys.SZARY);
            return;
        }
        var mn = 9999.0;
        var mx = 0.0;
        var iMx = 0;
        for (var i = 0; i < pkt.size(); i++) {
            var v = ((pkt[i] as Array)[1] as Numeric).toFloat();
            mn = v < mn ? v : mn;
            if (v >= mx) {
                mx = v;
                iMx = i;
            }
        }
        var zakres = mx - mn < 5.0 ? 5.0 : mx - mn;
        var x0 = w * 0.16;
        var x1 = w * 0.84;
        var y0 = h * 0.32;
        var y1 = h * 0.68;
        dc.setColor(Rys.SZARY, Graphics.COLOR_TRANSPARENT);
        dc.drawLine(x0, y1, x1, y1);
        var px = null;
        var py = null;
        dc.setPenWidth(2);
        for (var i = 0; i < pkt.size(); i++) {
            var v = ((pkt[i] as Array)[1] as Numeric).toFloat();
            var x = pkt.size() > 1 ? x0 + (x1 - x0) * i / (pkt.size() - 1) : (x0 + x1) / 2;
            var y = y1 - (y1 - y0) * (v - mn) / zakres;
            dc.setColor(Rys.POMARANCZ, Graphics.COLOR_TRANSPARENT);
            if (px != null) {
                dc.drawLine(px as Numeric, py as Numeric, x, y);
            }
            var biez = "dziś".equals((pkt[i] as Array)[0]);
            dc.setColor(i == iMx ? Rys.ZIELONY : (biez ? Graphics.COLOR_WHITE : Rys.POMARANCZ), Graphics.COLOR_TRANSPARENT);
            dc.fillCircle(x, y, i == iMx || biez ? 5 : 3);
            px = x;
            py = y;
        }
        dc.setPenWidth(1);
        Rys.tekst(dc, w / 2, h * 0.74, Graphics.FONT_XTINY, (pkt[0] as Array)[0] + "  –  " + (pkt[pkt.size() - 1] as Array)[0],
            Rys.SZARY);
        Rys.tekst(dc, w / 2, h * 0.82, Graphics.FONT_XTINY, "najlepiej ~" + mx.format("%.0f") + " kg · " + (pkt[iMx] as Array)[0],
            Rys.ZIELONY);
    }

    static function sztanga(n as String) as Boolean {
        var t = n.toLower();
        return t.find("sztang") != null || t.find("martwy") != null && t.find("hantl") == null;
    }

    private function talerze(dc as Dc, c as Dictionary, w as Number, h as Number) as Void {
        var kg = c["kg"] != null ? (c["kg"] as Numeric).toFloat() : 0.0;
        Rys.tekst(dc, w / 2, h * 0.21, Graphics.FONT_XTINY, "TALERZE · " + TreningView.kg(kg) + " kg", Rys.POMARANCZ);
        if (kg <= Cwiczenia.GRYF) {
            Rys.tekst(dc, w / 2, h * 0.5, Graphics.FONT_SMALL, kg > 0.0 ? "sam gryf" : "brak ciężaru", Graphics.COLOR_WHITE);
            return;
        }
        var t = Cwiczenia.naStrone(kg);
        // gryf od lewej, talerze od tulei na prawo (wysokosc wg wagi)
        var y = (h * 0.47).toNumber();
        var x = (w * 0.30).toNumber();
        dc.setColor(Graphics.COLOR_LT_GRAY, Graphics.COLOR_TRANSPARENT);
        dc.fillRectangle((w * 0.12).toNumber(), y - 3, x - (w * 0.12).toNumber(), 6);
        dc.fillRectangle(x - 4, y - 12, 4, 24);
        var opis = "";
        var suma = 0.0;
        for (var i = 0; i < t.size(); i++) {
            var p = t[i];
            var wys = (16 + (Cwiczenia.TALERZE.size() - p) * 9).toNumber();
            var szer = p < 4 ? 9 : 6;
            dc.setColor(Cwiczenia.KOLORY_T[p], Graphics.COLOR_TRANSPARENT);
            dc.fillRoundedRectangle(x, y - wys / 2, szer, wys, 2);
            x += szer + 2;
            opis += (i > 0 ? " + " : "") + TreningView.kg(Cwiczenia.TALERZE[p]);
            suma += Cwiczenia.TALERZE[p];
        }
        dc.setColor(Graphics.COLOR_LT_GRAY, Graphics.COLOR_TRANSPARENT);
        dc.fillRectangle(x, y - 3, (w * 0.86).toNumber() - x, 6);
        Rys.dopasowany(dc, h * 0.71, Graphics.FONT_TINY, opis, Graphics.COLOR_WHITE, 0.85);
        var reszta = kg - Cwiczenia.GRYF - 2 * suma;
        Rys.tekst(dc, w / 2, h * 0.80, Graphics.FONT_XTINY, reszta > 0.01
            ? "na stronę · brakuje " + TreningView.kg(reszta) : "na stronę · gryf 20 kg", Rys.SZARY);
    }

    // "4×10 · 60kg · przerwa 2:00" / "do tętna 110"
    private function plan(c as Dictionary) as String {
        if (c["min"] != null) {
            return c["min"] + " min";
        }
        var cel = c["cs"] != null ? TreningView.czas(c["cs"] as Number) : (c["r"] != null ? c["r"].toString() : "-");
        var t = c["s"] + "×" + cel;
        if (c["kg"] != null) {
            t += " · " + TreningView.kg(c["kg"]) + "kg";
        }
        if (c["ph"] != null && (c["ph"] as Number) > 0) {
            t += " · odpocz. do " + c["ph"] + " bpm";
        } else if (c["p"] != null) {
            t += " · przerwa " + TreningView.czas(c["p"] as Number);
        }
        return t;
    }

    private function lista(m as Array<Number>) as String {
        var t = "";
        for (var i = 0; i < m.size(); i++) {
            t += (i > 0 ? ", " : "") + Cwiczenia.NAZWY[m[i]];
        }
        return t;
    }
}

class CwiczenieDelegate extends Przyciski {
    private var _v as CwiczenieView;

    function initialize(v as CwiczenieView) {
        Przyciski.initialize();
        _v = v;
    }

    function onPreviousPage() as Boolean {
        _v.przewin(-1);
        return true;
    }

    function onNextPage() as Boolean {
        _v.przewin(1);
        return true;
    }

    function onBack() as Boolean {
        WatchUi.popView(WatchUi.SLIDE_DOWN);
        return true;
    }

    function onKey(evt as WatchUi.KeyEvent) as Boolean {
        return evt.getKey() == WatchUi.KEY_LAP;     // LAP tu nic nie robi
    }

    function onSelect() as Boolean {
        if (!przycisk(WatchUi.KEY_ENTER)) {
            return false;
        }
        var a = _v.akcje();
        if (a.size() == 0) {
            return true;
        }
        var m = new WatchUi.Menu2({:title => "Akcje"});
        for (var i = 0; i < a.size(); i++) {
            m.addItem(new WatchUi.MenuItem(a[i][1] as String, null, a[i][0], null));
        }
        WatchUi.pushView(m, new CwiczenieMenuDelegate(_v), WatchUi.SLIDE_UP);
        return true;
    }

    function onTap(evt as WatchUi.ClickEvent) as Boolean {
        var a = _v.strona == 2 ? _v.strefa(evt.getCoordinates()[1]) : null;
        if (a != null) {
            _v.wykonaj(a as Symbol);
            WatchUi.popView(WatchUi.SLIDE_DOWN);
        } else {
            _v.przewin(1);
        }
        return true;
    }
}

class CwiczenieMenuDelegate extends WatchUi.Menu2InputDelegate {
    private var _v as CwiczenieView;

    function initialize(v as CwiczenieView) {
        Menu2InputDelegate.initialize();
        _v = v;
    }

    function onSelect(item as WatchUi.MenuItem) as Void {
        _v.wykonaj(item.getId() as Symbol);
        WatchUi.popView(WatchUi.SLIDE_IMMEDIATE);
        WatchUi.popView(WatchUi.SLIDE_DOWN);
    }
}
