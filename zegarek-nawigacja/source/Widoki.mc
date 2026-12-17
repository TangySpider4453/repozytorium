import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Timer;
import Toybox.WatchUi;

// Komunikat na caly ekran (BACK / dowolny przycisk zamyka)
class Komunikat extends WatchUi.View {
    private var _t as String;

    function initialize(t as String) {
        View.initialize();
        _t = t;
    }

    static function pokaz(t as String) as Void {
        WatchUi.pushView(new Komunikat(t), new KomunikatDelegate(), WatchUi.SLIDE_UP);
    }

    function onUpdate(dc as Dc) as Void {
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_BLACK);
        dc.clear();
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        Komunikat.tekst(dc, _t, dc.getHeight() * 0.2, dc.getHeight() * 0.6);
    }

    // tekst zawijany w prostokacie (na okraglym ekranie wezszy)
    static function tekst(dc as Dc, t as String, y as Numeric, wys as Numeric) as Void {
        var w = dc.getWidth();
        var szer = (w * 0.8).toNumber();
        var f = Graphics.FONT_SMALL;
        // najwiekszy font, w ktorym tekst miesci sie bez ucinania; ostatecznie najmniejszy z ucieciem
        var fonty = [Graphics.FONT_SMALL, Graphics.FONT_TINY, Graphics.FONT_XTINY];
        var z = null;
        for (var i = 0; i < fonty.size() && z == null; i++) {
            f = fonty[i];
            z = Graphics.fitTextToArea(t, f, szer, wys.toNumber(), false);
        }
        if (z == null) {
            z = Graphics.fitTextToArea(t, f, szer, wys.toNumber(), true);
        }
        dc.drawText(w / 2, y + wys / 2, f, z != null ? z : t, Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
    }
}

class KomunikatDelegate extends WatchUi.BehaviorDelegate {
    function initialize() {
        BehaviorDelegate.initialize();
    }

    function onSelect() as Boolean {
        WatchUi.popView(WatchUi.SLIDE_DOWN);
        return true;
    }
}
