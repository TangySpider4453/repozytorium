import Toybox.Graphics;
import Toybox.Lang;
import Toybox.WatchUi;

// Szczegoly cwiczenia (dotkniecie nazwy, wiersza w przebiegu albo karty "DALEJ").
// Strony (swipe gora/dol, UP/DOWN): 0 = jak robic (animowany ludzik) + plan, 1 = miesnie (przod / tyl),
// 2 = zrobione serie i akcje (Zrob teraz / Na koniec / Usun z multiserii). START = menu akcji, BACK = powrot.
// Animacja chodzi tylko na stronie 0 i tylko gdy widok jest na wierzchu (klatka co 100 ms).
class CwiczenieView extends WatchUi.View {
    const STRONY = 3;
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
        strona = (strona + o + STRONY) % STRONY;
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
        if (_t.wGrupie(i)) {
            a.add([:usun, "USUŃ Z MULTISERII"]);
        } else if (i > 0 && !_t.naCzas(_t.cw[i]) && !_t.naCzas(_t.cw[i - 1])) {
            a.add([:polacz, "POŁĄCZ Z POPRZ."]);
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
            _t.dolaczDoPoprzedniego(i);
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
        } else {
            serie(dc, c, w, h);
        }
        // kropki stron
        for (var i = 0; i < STRONY; i++) {
            dc.setColor(i == strona ? Graphics.COLOR_WHITE : Rys.SZARY, Graphics.COLOR_TRANSPARENT);
            dc.fillCircle(w / 2 + (i - 1) * 10, (h * 0.93).toNumber(), 3);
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
