import Toybox.Activity;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Timer;
import Toybox.WatchUi;

class MainView extends WatchUi.View {
    private var _sesja as Sesja;
    private var _timer as Timer.Timer;

    function initialize(sesja as Sesja) {
        View.initialize();
        _sesja = sesja;
        _timer = new Timer.Timer();
    }

    function onShow() as Void {
        _timer.start(method(:odswiez), 1000, true);
    }

    function onHide() as Void {
        _timer.stop();
    }

    function odswiez() as Void {
        WatchUi.requestUpdate();
    }

    function onUpdate(dc as Dc) as Void {
        var w = dc.getWidth();
        var h = dc.getHeight();
        var cx = w / 2;
        var j = Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER;

        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
        dc.clear();

        var info = Activity.getActivityInfo();
        var hr = info != null ? info.currentHeartRate : null;
        var czas = info != null && info.timerTime != null ? info.timerTime / 1000 : 0;

        dc.setColor(Graphics.COLOR_ORANGE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, h * 0.17, Graphics.FONT_SMALL, "STRENGTH", j);

        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, h * 0.38, Graphics.FONT_NUMBER_MEDIUM,
            Lang.format("$1$:$2$", [(czas / 60).format("%d"), (czas % 60).format("%02d")]), j);

        dc.drawText(w * 0.32, h * 0.60, Graphics.FONT_MEDIUM, _sesja.istnieje() ? "Set " + _sesja.seria : "-", j);
        dc.setColor(Graphics.COLOR_RED, Graphics.COLOR_TRANSPARENT);
        dc.drawText(w * 0.70, h * 0.60, Graphics.FONT_MEDIUM, (hr != null ? hr.toString() : "--") + " bpm", j);

        dc.setColor(Graphics.COLOR_LT_GRAY, Graphics.COLOR_TRANSPARENT);
        var podpowiedz = !_sesja.istnieje() ? "START: begin"
            : (_sesja.trwa() ? "LAP: next set" : "PAUSED");
        dc.drawText(cx, h * 0.80, Graphics.FONT_XTINY, podpowiedz, j);
    }
}
