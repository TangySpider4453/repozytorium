import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Timer;
import Toybox.WatchUi;

// Ekran "Odbierz z telefonu": co 3 s pyta kanal ntfy (max 3 min). Cel wklejony w ustawieniach przychodzi
// sam (onSettingsChanged w NawApp). Gdy przyjdzie - menu nowego miejsca zastepuje ten ekran.
class CzekamView extends WatchUi.View {
    private var _timer as Timer.Timer or Null = null;
    private var _ile as Number = 0;
    private var _odbior as Odbior or Null = null;
    private var _komunikat as String or Null = null;

    function initialize() {
        View.initialize();
    }

    function onShow() as Void {
        _ile = 0;
        tik();
        _timer = new Timer.Timer();
        (_timer as Timer.Timer).start(method(:tik), 3000, true);
    }

    function onHide() as Void {
        if (_timer != null) {
            (_timer as Timer.Timer).stop();
            _timer = null;
        }
    }

    function tik() as Void {
        _ile++;
        if (_ile > 60) {
            onHide();
            _komunikat = "Nic nie przyszło. Wróć i spróbuj ponownie.";
            WatchUi.requestUpdate();
            return;
        }
        if (_odbior != null && (_odbior as Odbior).trwa) {
            return;
        }
        var o = new Odbior(method(:onOdbior));
        _odbior = o;
        o.sprawdz();
    }

    function onOdbior(x as Dictionary or Null, komunikat as String or Null) as Void {
        _komunikat = komunikat;
        if (x != null) {
            onHide();
            odswiezGlowne();
            WatchUi.switchToView(new MiejsceMenu(x as Dictionary, true), new MiejsceDelegate(x as Dictionary), WatchUi.SLIDE_LEFT);
            return;
        }
        WatchUi.requestUpdate();
    }

    function onUpdate(dc as Dc) as Void {
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_BLACK);
        dc.clear();
        var w = dc.getWidth();
        var h = dc.getHeight();
        var kanal = Odbior.kanal().length() > 0;
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(w / 2, h * 0.22, Graphics.FONT_SMALL, kanal ? "Czekam na cel" : "Brak kanału", Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
        var t;
        if (_komunikat != null) {
            t = _komunikat as String;
        } else if (kanal) {
            t = "W Mapach: Udostępnij > Na Garmina";
        } else {
            t = "Wklej link w Connect IQ: Nawiguj do > Ustawienia > Cel";
        }
        dc.setColor(_komunikat != null ? Graphics.COLOR_ORANGE : Graphics.COLOR_LT_GRAY, Graphics.COLOR_TRANSPARENT);
        Komunikat.tekst(dc, t, h * 0.34, h * 0.48);
        // kropki postepu
        if (kanal && _timer != null) {
            dc.setColor(Graphics.COLOR_BLUE, Graphics.COLOR_TRANSPARENT);
            var n = _ile % 3;
            for (var i = 0; i < 3; i++) {
                var r = (i == n) ? 5 : 3;
                dc.fillCircle(w / 2 - 16 + i * 16, h * 0.88, r);
            }
        }
    }
}

class CzekamDelegate extends WatchUi.BehaviorDelegate {
    function initialize() {
        BehaviorDelegate.initialize();
    }
}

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
