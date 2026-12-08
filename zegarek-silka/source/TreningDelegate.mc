import Toybox.Lang;
import Toybox.System;
import Toybox.WatchUi;

// Przyciski fenixa w trakcie treningu:
//   START       pauza + menu (Resume / Save / Discard); na ekranie "done" = zapis
//   BACK/LAP    koniec serii / start serii po przerwie
//   UP / DOWN   powtorzenia +1 / -1 (w serii: cel, w przerwie: ostatnia seria); swipe tak samo
//   MENU (przytrzymaj UP)   menu cwiczenia: ciezar, seria wiecej, pomin, polacz/rozlacz superserie, zakoncz
//   dotyk (tap)  edycja ciezaru
class TreningDelegate extends WatchUi.BehaviorDelegate {
    private var _t as Trening;

    function initialize(t as Trening) {
        BehaviorDelegate.initialize();
        _t = t;
    }

    function onSelect() as Boolean {
        if (_t.faza == FAZA_KONIEC) {
            Akcje.zapisz(_t);
            return true;
        }
        if (_t.trwa()) {
            _t.pauza();
        }
        Akcje.menuPauzy(_t);
        return true;
    }

    function onBack() as Boolean {
        if (!_t.trwa()) {
            Akcje.menuPauzy(_t);
            return true;
        }
        _t.lap();
        WatchUi.requestUpdate();
        return true;
    }

    function onPreviousPage() as Boolean {
        _t.zmienPowt(1);
        WatchUi.requestUpdate();
        return true;
    }

    function onNextPage() as Boolean {
        _t.zmienPowt(-1);
        WatchUi.requestUpdate();
        return true;
    }

    function onMenu() as Boolean {
        Akcje.menuCwiczenia(_t);
        return true;
    }

    function onTap(evt as WatchUi.ClickEvent) as Boolean {
        if (_t.faza != FAZA_KONIEC && !_t.naCzas(_t.biezace())) {
            Akcje.edytujCiezar(_t);
        }
        return true;
    }
}

// Menu i wspolne akcje
module Akcje {
    function menuPauzy(t as Trening) as Void {
        var m = new WatchUi.Menu2({:title => "Paused"});
        m.addItem(new WatchUi.MenuItem("Resume", null, :wznow, null));
        m.addItem(new WatchUi.MenuItem("Save", null, :zapisz, null));
        m.addItem(new WatchUi.MenuItem("Discard", null, :odrzuc, null));
        WatchUi.pushView(m, new MenuPauzyDelegate(t), WatchUi.SLIDE_UP);
    }

    function menuCwiczenia(t as Trening) as Void {
        if (t.faza == FAZA_KONIEC) {
            return;
        }
        var c = t.biezace();
        var m = new WatchUi.Menu2({:title => "Exercise"});
        if (!t.naCzas(c)) {
            m.addItem(new WatchUi.MenuItem("Weight", TreningView.kg(t.ciezarDoEdycji()) + " kg", :ciezar, null));
            m.addItem(new WatchUi.MenuItem("Add set", null, :seria, null));
            if (t.moznaPolaczyc()) {
                m.addItem(new WatchUi.MenuItem("Link with next", "superset", :polacz, null));
            }
            if (t.wGrupie(t.cur)) {
                m.addItem(new WatchUi.MenuItem("Unlink", "leave superset", :rozlacz, null));
            }
        }
        m.addItem(new WatchUi.MenuItem("Skip exercise", null, :pomin, null));
        m.addItem(new WatchUi.MenuItem("Finish workout", null, :zakoncz, null));
        WatchUi.pushView(m, new MenuCwiczeniaDelegate(t), WatchUi.SLIDE_UP);
    }

    function edytujCiezar(t as Trening) as Void {
        var v = new CiezarView(t.ciezarDoEdycji());
        WatchUi.pushView(v, new CiezarDelegate(v, t), WatchUi.SLIDE_UP);
    }

    // zapis aktywnosci + log do kolejki, potem ekran wysylki
    function zapisz(t as Trening) as Void {
        var w = t.zapisz();
        app().trening = null;
        if (w != null) {
            Siec.doKolejki(w);
        }
        var v = new KoniecView();
        WatchUi.switchToView(v, new KoniecDelegate(), WatchUi.SLIDE_UP);
    }
}

class MenuPauzyDelegate extends WatchUi.Menu2InputDelegate {
    private var _t as Trening;

    function initialize(t as Trening) {
        Menu2InputDelegate.initialize();
        _t = t;
    }

    function onSelect(item as WatchUi.MenuItem) as Void {
        var id = item.getId();
        if (id == :wznow) {
            WatchUi.popView(WatchUi.SLIDE_DOWN);
            _t.start();
        } else if (id == :zapisz) {
            WatchUi.popView(WatchUi.SLIDE_IMMEDIATE);
            Akcje.zapisz(_t);
        } else if (id == :odrzuc) {
            WatchUi.pushView(new WatchUi.Confirmation("Discard workout?"), new OdrzucDelegate(_t), WatchUi.SLIDE_UP);
        }
    }

    function onBack() as Void {
        WatchUi.popView(WatchUi.SLIDE_DOWN);
        _t.start();
    }
}

class OdrzucDelegate extends WatchUi.ConfirmationDelegate {
    private var _t as Trening;

    function initialize(t as Trening) {
        ConfirmationDelegate.initialize();
        _t = t;
    }

    function onResponse(r as WatchUi.Confirm) as Boolean {
        if (r == WatchUi.CONFIRM_YES) {
            _t.odrzuc();
            app().trening = null;
            System.exit();
        }
        return true;
    }
}

class MenuCwiczeniaDelegate extends WatchUi.Menu2InputDelegate {
    private var _t as Trening;

    function initialize(t as Trening) {
        Menu2InputDelegate.initialize();
        _t = t;
    }

    function onSelect(item as WatchUi.MenuItem) as Void {
        var id = item.getId();
        WatchUi.popView(WatchUi.SLIDE_IMMEDIATE);
        if (id == :ciezar) {
            Akcje.edytujCiezar(_t);
        } else if (id == :seria) {
            _t.dodajSerie();
        } else if (id == :polacz) {
            _t.polaczZNastepnym();
        } else if (id == :rozlacz) {
            _t.rozlacz();
        } else if (id == :pomin) {
            _t.pominCwiczenie();
        } else if (id == :zakoncz) {
            Akcje.zapisz(_t);
        }
        WatchUi.requestUpdate();
    }
}
