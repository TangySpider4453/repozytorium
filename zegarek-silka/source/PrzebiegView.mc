import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.WatchUi;

// Przebieg calego treningu (swipe w lewo z ekranu treningu albo menu "Workout overview").
// Wiersz = cwiczenie: kropka stanu (zielona zrobione, pomaranczowa biezace, szara czeka),
// niebieska kreska = superseria, nazwa, serie x/y i zrobione powtorzenia.
// UP/DOWN (swipe gora/dol) przewija, BACK albo swipe w prawo = powrot.
class PrzebiegView extends WatchUi.View {
    const WIERSZ = 40;
    private var _t as Trening;
    var gora as Number = 0;

    function initialize(t as Trening) {
        View.initialize();
        _t = t;
        gora = t.cur > 0 ? t.cur - 1 : 0;
        przytnij();
    }

    function przewin(o as Number) as Void {
        gora += o;
        przytnij();
        WatchUi.requestUpdate();
    }

    private function przytnij() as Void {
        var max = _t.cw.size() - 4;
        if (gora > max) {
            gora = max;
        }
        if (gora < 0) {
            gora = 0;
        }
    }

    function onUpdate(dc as Dc) as Void {
        var w = dc.getWidth();
        var h = dc.getHeight();
        Rys.tlo(dc);

        // postep calosci: zrobione serie / wszystkie
        var wszystkie = 0;
        var zrobione = 0;
        for (var k = 0; k < _t.cw.size(); k++) {
            var s = _t.cw[k]["s"] as Number;
            var d = _t.cw[k]["d"] as Number;
            wszystkie += s;
            zrobione += d < s ? d : s;
        }
        Rys.pierscien(dc, wszystkie > 0 ? zrobione.toFloat() / wszystkie : 0.0, Rys.POMARANCZ, Rys.CIEMNY);
        Rys.tekst(dc, w / 2, h * 0.10, Graphics.FONT_XTINY, "PRZEBIEG", Rys.POMARANCZ);
        Rys.tekst(dc, w / 2, h * 0.17, Graphics.FONT_XTINY, zrobione + "/" + wszystkie + " serii", Graphics.COLOR_LT_GRAY);

        var y0 = (h * 0.23).toNumber();
        // wspolna lewa krawedz: najwezszy z widocznych wierszy (gorny albo dolny) miesci sie w kole
        var x0 = (w * 0.12).toNumber();
        for (var i = 0; i < 4; i++) {
            var lewo = (w / 2 - Rys.polowa(dc, y0 + i * WIERSZ + 2, y0 + (i + 1) * WIERSZ - 2)).toNumber();
            if (lewo > x0) {
                x0 = lewo;
            }
        }
        for (var i = 0; i < 4; i++) {
            var k = gora + i;
            if (k >= _t.cw.size()) {
                break;
            }
            wiersz(dc, k, x0, y0 + i * WIERSZ, w);
        }

        // strzalki przewijania
        if (gora > 0) {
            Rys.strzalka(dc, (w / 2 + Rys.polowa(dc, h * 0.22, h * 0.26) - 12).toNumber(), (h * 0.24).toNumber(), 1, Rys.SZARY);
        }
        if (gora + 4 < _t.cw.size()) {
            Rys.strzalka(dc, (w / 2 + Rys.polowa(dc, h * 0.82, h * 0.86) - 12).toNumber(), (h * 0.84).toNumber(), -1, Rys.SZARY);
        }
    }

    private function wiersz(dc as Dc, k as Number, x as Number, y as Number, w as Number) as Void {
        var c = _t.cw[k];
        var s = c["s"] as Number;
        var d = c["d"] as Number;
        var biezace = k == _t.cur && _t.faza != FAZA_KONIEC;
        var gotowe = d >= s;

        // superseria: kreska laczaca wiersze z tym samym "g"
        if (_t.wGrupie(k)) {
            var g = c["g"];
            var gorny = k > 0 && _t.cw[k - 1]["g"] == g;
            var dolny = k < _t.cw.size() - 1 && _t.cw[k + 1]["g"] == g;
            dc.setColor(Rys.NIEBIESKI, Graphics.COLOR_TRANSPARENT);
            dc.fillRectangle(x - 2, gorny ? y : y + 8, 3, WIERSZ - (gorny ? 0 : 8) - (dolny ? 0 : 8));
        }
        // kropka stanu
        var kolor = gotowe ? Rys.ZIELONY : (biezace ? Rys.POMARANCZ : Rys.SZARY);
        dc.setColor(kolor, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(x + 9, y + WIERSZ / 2, 5);

        // szerokosc z cieciwy kola na wysokosci wiersza
        var p = Rys.polowa(dc, y + 2, y + WIERSZ - 2);
        var szer = (w / 2 + p - x - 22 - 14).toNumber();
        var nazwa = Graphics.fitTextToArea(c["n"] as String, Graphics.FONT_XTINY, szer, dc.getFontHeight(Graphics.FONT_XTINY), true);
        dc.setColor(gotowe ? Graphics.COLOR_LT_GRAY : Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x + 22, y + 11, Graphics.FONT_XTINY, nazwa, Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);

        dc.setColor(biezace ? Rys.POMARANCZ : Rys.SZARY, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x + 22, y + 30, Graphics.FONT_XTINY,
            Graphics.fitTextToArea(opis(k, c), Graphics.FONT_XTINY, szer, dc.getFontHeight(Graphics.FONT_XTINY), true),
            Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
    }

    // "2/4  10 10 8  60kg" albo plan "4×10  60kg"; na czas: "5 min"
    private function opis(k as Number, c as Dictionary) as String {
        if (c["min"] != null) {
            return c["min"] + " min" + ((c["d"] as Number) > 0 ? "  zrobione" : "");
        }
        var powt = "";
        var kg = null;
        for (var i = 0; i < _t.log.size(); i++) {
            var o = _t.log[i];
            if (o["x"] == k) {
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

class PrzebiegDelegate extends WatchUi.BehaviorDelegate {
    private var _v as PrzebiegView;

    function initialize(v as PrzebiegView) {
        BehaviorDelegate.initialize();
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

    function onSwipe(evt as WatchUi.SwipeEvent) as Boolean {
        if (evt.getDirection() == WatchUi.SWIPE_RIGHT) {
            return onBack();
        }
        return false;
    }

    function onBack() as Boolean {
        WatchUi.popView(WatchUi.SLIDE_RIGHT);
        return true;
    }

    function onSelect() as Boolean {
        return onBack();
    }
}
