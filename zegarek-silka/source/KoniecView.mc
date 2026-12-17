import Toybox.Graphics;
import Toybox.Lang;
import Toybox.System;
import Toybox.WatchUi;

// Po zapisie: aktywnosc jest w zegarku, log idzie do Trenera (z kolejki). BACK/START = wyjscie.
class KoniecView extends WatchUi.View {
    private var _stan as String = "Wysyłam do Trenera...";

    function initialize() {
        View.initialize();
        if (Siec.skonfigurowane()) {
            new Siec.Wysylacz(method(:poWysylce)).start();
        } else {
            _stan = "Brak konfiguracji:\nlog zostaje w zegarku";
        }
    }

    function poWysylce(ok as Number, zle as Number) as Void {
        _stan = zle == 0 ? "Wysłano do Trenera" : "Nie wysłano (telefon?)\nponowię przy starcie";
        WatchUi.requestUpdate();
    }

    function onUpdate(dc as Dc) as Void {
        var w = dc.getWidth();
        var h = dc.getHeight();
        Rys.tlo(dc);
        var ok = _stan.equals("Wysłano do Trenera");
        Rys.pierscien(dc, 1.0, ok ? Rys.ZIELONY : Rys.NIEBIESKI, Rys.CIEMNY);
        Rys.ptaszek(dc, w / 2, (h * 0.30).toNumber(), 26);
        Rys.tekst(dc, w / 2, h * 0.50, Graphics.FONT_MEDIUM, "ZAPISANO", Graphics.COLOR_WHITE);
        Rys.tekst(dc, w / 2, h * 0.65, Graphics.FONT_XTINY, _stan, ok ? Rys.ZIELONY : Graphics.COLOR_LT_GRAY);
        Rys.tekst(dc, w / 2, h * 0.85, Graphics.FONT_XTINY, "BACK  wyjście", Rys.SZARY);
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
