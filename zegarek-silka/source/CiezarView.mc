import Toybox.Graphics;
import Toybox.Lang;
import Toybox.WatchUi;

// Edycja ciezaru: UP/DOWN (albo swipe) +/- krok, START/tap = OK, BACK = anuluj.
// Krok: 0,5 kg ponizej 10 kg, 1 kg do 20 kg, wyzej 2,5 kg.
class CiezarView extends WatchUi.View {
    var kg as Float;

    function initialize(start as Float) {
        View.initialize();
        kg = start;
    }

    function zmien(kierunek as Number) as Void {
        var baza = kierunek > 0 ? kg : kg - 0.01;
        var krok = baza < 10.0 ? 0.5 : (baza < 20.0 ? 1.0 : 2.5);
        kg = kg + kierunek * krok;
        if (kg < 0.0) {
            kg = 0.0;
        }
        WatchUi.requestUpdate();
    }

    function onUpdate(dc as Dc) as Void {
        var w = dc.getWidth();
        var h = dc.getHeight();
        var j = Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER;
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
        dc.clear();
        dc.setColor(Graphics.COLOR_ORANGE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(w / 2, h * 0.17, Graphics.FONT_SMALL, "WEIGHT", j);
        dc.setColor(Graphics.COLOR_LT_GRAY, Graphics.COLOR_TRANSPARENT);
        dc.drawText(w / 2, h * 0.32, Graphics.FONT_SMALL, "+", j);
        dc.drawText(w / 2, h * 0.70, Graphics.FONT_SMALL, "-", j);
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(w / 2, h * 0.51, Graphics.FONT_NUMBER_HOT, kg == 0.0 ? "-" : TreningView.kg(kg), j);
        dc.setColor(Graphics.COLOR_DK_GRAY, Graphics.COLOR_TRANSPARENT);
        dc.drawText(w / 2, h * 0.88, Graphics.FONT_XTINY, "START: OK", j);
    }
}

class CiezarDelegate extends WatchUi.BehaviorDelegate {
    private var _v as CiezarView;
    private var _t as Trening;

    function initialize(v as CiezarView, t as Trening) {
        BehaviorDelegate.initialize();
        _v = v;
        _t = t;
    }

    function onPreviousPage() as Boolean {
        _v.zmien(1);
        return true;
    }

    function onNextPage() as Boolean {
        _v.zmien(-1);
        return true;
    }

    function onSelect() as Boolean {
        _t.ustawCiezar(_v.kg);
        WatchUi.popView(WatchUi.SLIDE_DOWN);
        return true;
    }

    function onTap(evt as WatchUi.ClickEvent) as Boolean {
        return onSelect();
    }

    function onBack() as Boolean {
        WatchUi.popView(WatchUi.SLIDE_DOWN);
        return true;
    }
}
