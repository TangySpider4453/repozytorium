import Toybox.Lang;
import Toybox.WatchUi;

module Wejscie {
    // przycisk zatwierdzenia: ENTER (fenix, Edge 530/840) albo START (Edge 1040/1050)
    function zatwierdz(evt as WatchUi.KeyEvent) as Boolean {
        if (evt.getType() != WatchUi.PRESS_TYPE_ACTION) {
            return false;
        }
        var k = evt.getKey();
        return k == WatchUi.KEY_ENTER || k == WatchUi.KEY_START;
    }
}
