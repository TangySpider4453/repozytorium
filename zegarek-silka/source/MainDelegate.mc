import Toybox.Lang;
import Toybox.System;
import Toybox.WatchUi;

// Przyciski jak w natywnych aktywnosciach Garmina:
// START: start / pauza + menu, BACK/LAP: nowa seria (gdy nagrywa) albo wyjscie.
class MainDelegate extends WatchUi.BehaviorDelegate {
    private var _sesja as Sesja;

    function initialize(sesja as Sesja) {
        BehaviorDelegate.initialize();
        _sesja = sesja;
    }

    function onSelect() as Boolean {
        if (_sesja.trwa()) {
            _sesja.pauza();
            pokazMenuPauzy();
        } else {
            _sesja.start();
        }
        WatchUi.requestUpdate();
        return true;
    }

    function onBack() as Boolean {
        if (_sesja.trwa()) {
            _sesja.nastepnaSeria();
            WatchUi.requestUpdate();
            return true;
        }
        if (_sesja.istnieje()) {
            pokazMenuPauzy();
            return true;
        }
        return false; // nic nie nagrywa: wyjscie z apki
    }

    private function pokazMenuPauzy() as Void {
        var menu = new WatchUi.Menu2({:title => "Paused"});
        menu.addItem(new WatchUi.MenuItem("Resume", null, :wznow, null));
        menu.addItem(new WatchUi.MenuItem("Save", null, :zapisz, null));
        menu.addItem(new WatchUi.MenuItem("Discard", null, :odrzuc, null));
        WatchUi.pushView(menu, new MenuPauzyDelegate(_sesja), WatchUi.SLIDE_UP);
    }
}

class MenuPauzyDelegate extends WatchUi.Menu2InputDelegate {
    private var _sesja as Sesja;

    function initialize(sesja as Sesja) {
        Menu2InputDelegate.initialize();
        _sesja = sesja;
    }

    function onSelect(item as WatchUi.MenuItem) as Void {
        var id = item.getId();
        WatchUi.popView(WatchUi.SLIDE_DOWN);
        if (id == :wznow) {
            _sesja.start();
        } else if (id == :zapisz) {
            _sesja.zapisz();
            System.exit();
        } else if (id == :odrzuc) {
            _sesja.odrzuc();
            System.exit();
        }
    }

    function onBack() as Void {
        // BACK w menu = wznow trening
        WatchUi.popView(WatchUi.SLIDE_DOWN);
        _sesja.start();
    }
}
