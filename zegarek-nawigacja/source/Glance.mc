import Toybox.Application;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.WatchUi;

// Glance (lista widzetow na fenixie / Edge 540+): ostatni cel i czy kanal jest ustawiony.
(:glance)
class Glance extends WatchUi.GlanceView {
    function initialize() {
        GlanceView.initialize();
    }

    function onUpdate(dc as Graphics.Dc) as Void {
        var h = dc.getHeight();
        dc.setColor(Graphics.COLOR_TRANSPARENT, Graphics.COLOR_TRANSPARENT);
        dc.clear();
        // ikona strzalki
        var r = h * 0.32;
        var x = r + 2;
        var y = h / 2;
        dc.setColor(0x0055AA, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(x, y, r);
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        var s = r * 0.62;
        dc.fillPolygon([[x + s * 0.55, y - s * 0.8], [x + s * 0.2, y + s * 0.95], [x - s * 0.05, y + s * 0.2], [x - s * 0.85, y + s * 0.05]]);

        var ost = ostatni();
        var xt = x + r + 8;
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(xt, y - 1, Graphics.FONT_GLANCE, "NAWIGUJ DO", Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER | 0);
        var pod = ost != null ? ost : "wyślij cel z telefonu";
        dc.setColor(0xAAAAAA, Graphics.COLOR_TRANSPARENT);
        var fh = dc.getFontHeight(Graphics.FONT_GLANCE);
        dc.drawText(xt, y + fh * 0.85, Graphics.FONT_GLANCE, pod, Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
    }

    // nazwa ostatnio uzytego celu
    function ostatni() as String or Null {
        var m = Application.Storage.getValue("miejsca");
        if (!(m instanceof Array)) {
            return null;
        }
        var naj = null;
        var a = m as Array;
        for (var i = 0; i < a.size(); i++) {
            var d = a[i] as Dictionary;
            if (naj == null || (d["t"] as Number) > (naj["t"] as Number)) {
                naj = d;
            }
        }
        return naj != null ? naj["n"] as String : null;
    }
}
