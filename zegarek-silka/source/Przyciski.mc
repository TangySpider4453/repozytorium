import Toybox.Lang;
import Toybox.System;
import Toybox.WatchUi;

// Na fenixie dotyk i swipe tez wywoluja "zachowania" przyciskow: tap = Select (START), swipe w prawo = Back (LAP),
// swipe gora/dol = Previous/Next page (UP/DOWN). Prawdziwy przycisk daje wczesniej onKeyPressed, wiec delegaty
// dziedziczace z Przyciski sprawdzaja przycisk(KEY_...) i dla dotyku zwracaja false: wtedy system wola onTap / onSwipe.
// Przeciagniecia (onDrag) tez koncza sie swipe'em, wiec po obsluzonym przeciagnieciu swipe jest ignorowany.
class Przyciski extends WatchUi.BehaviorDelegate {
    private var _klawisz as Number = -1;
    private var _ms as Number = -100000;
    private var _bezSwipeDo as Number = 0;

    function initialize() {
        BehaviorDelegate.initialize();
    }

    function onKeyPressed(evt as WatchUi.KeyEvent) as Boolean {
        _klawisz = evt.getKey();
        _ms = System.getTimer();
        return false;
    }

    // czy zachowanie przyszlo z fizycznego przycisku k (UP/DOWN maja tez KEY_MENU przy przytrzymaniu)
    function przycisk(k as Number) as Boolean {
        var ok = _klawisz == k && System.getTimer() - _ms < 1500;
        if (ok) {
            _ms = -100000;
        }
        return ok;
    }

    function przeciagnieto() as Void {
        _bezSwipeDo = System.getTimer() + 500;
    }

    function swipeZablokowany() as Boolean {
        return System.getTimer() < _bezSwipeDo;
    }
}
