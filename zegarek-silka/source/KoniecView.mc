import Toybox.Graphics;
import Toybox.Lang;
import Toybox.System;
import Toybox.WatchUi;

// Po zapisie: aktywnosc jest w zegarku, log idzie do Trenera (z kolejki). BACK/START = wyjscie.
class KoniecView extends WatchUi.View {
    private var _stan as String = "Sending to Trener...";

    function initialize() {
        View.initialize();
        if (Siec.skonfigurowane()) {
            new Siec.Wysylacz(method(:poWysylce)).start();
        } else {
            _stan = "No config:\nlog kept on watch";
        }
    }

    function poWysylce(ok as Number, zle as Number) as Void {
        _stan = zle == 0 ? "Sent to Trener" : "Not sent (no phone?)\nwill retry next start";
        WatchUi.requestUpdate();
    }

    function onUpdate(dc as Dc) as Void {
        var w = dc.getWidth();
        var h = dc.getHeight();
        var j = Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER;
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
        dc.clear();
        dc.setColor(Graphics.COLOR_GREEN, Graphics.COLOR_TRANSPARENT);
        dc.drawText(w / 2, h * 0.25, Graphics.FONT_MEDIUM, "SAVED", j);
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(w / 2, h * 0.52, Graphics.FONT_TINY, _stan, j);
        dc.setColor(Graphics.COLOR_DK_GRAY, Graphics.COLOR_TRANSPARENT);
        dc.drawText(w / 2, h * 0.85, Graphics.FONT_XTINY, "BACK: exit", j);
    }
}

class KoniecDelegate extends WatchUi.BehaviorDelegate {
    function initialize() {
        BehaviorDelegate.initialize();
    }

    function onBack() as Boolean {
        System.exit();
    }

    function onSelect() as Boolean {
        System.exit();
    }
}
