import Toybox.Lang;
import Toybox.System;
import Toybox.WatchUi;

// Przyciski fenixa w trakcie treningu:
//   START       pauza + menu (Resume / Save / Discard); na ekranie "done" = zapis
//   BACK/LAP    koniec serii / start serii po przerwie
//   UP / DOWN   powtorzenia +1 / -1 (w serii: cel, w przerwie: ostatnia seria); swipe tak samo
//   MENU (przytrzymaj UP)   menu cwiczenia: ciezar, seria wiecej, pomin, polacz/rozlacz superserie, zakoncz
//   dotyk (tap)  edycja ciezaru
//   swipe w lewo  przebieg calego treningu (swipe w prawo nic nie robi, zeby przypadkiem nie bylo LAP)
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
        if (_t.pytanieRir >= 0) {
            Akcje.pytajRir(_t);
        }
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

    function onSwipe(evt as WatchUi.SwipeEvent) as Boolean {
        var k = evt.getDirection();
        if (k == WatchUi.SWIPE_LEFT) {
            Akcje.przebieg(_t);
            return true;
        }
        return k == WatchUi.SWIPE_RIGHT;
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
        var m = new WatchUi.Menu2({:title => "Pauza"});
        m.addItem(new WatchUi.MenuItem("Wznów", null, :wznow, null));
        m.addItem(new WatchUi.MenuItem("Zapisz", null, :zapisz, null));
        m.addItem(new WatchUi.MenuItem("Odrzuć", null, :odrzuc, null));
        WatchUi.pushView(m, new MenuPauzyDelegate(t), WatchUi.SLIDE_UP);
    }

    function menuCwiczenia(t as Trening) as Void {
        if (t.faza == FAZA_KONIEC) {
            return;
        }
        var c = t.biezace();
        var m = new WatchUi.Menu2({:title => "Ćwiczenie"});
        m.addItem(new WatchUi.MenuItem("Przebieg treningu", null, :przebieg, null));
        if (!t.naCzas(c)) {
            m.addItem(new WatchUi.MenuItem("Ciężar", TreningView.kg(t.ciezarDoEdycji()) + " kg", :ciezar, null));
            m.addItem(new WatchUi.MenuItem("Dodaj serię", null, :seria, null));
            if (c["cs"] == null) {
                m.addItem(new WatchUi.MenuItem("Auto powtórzenia", t.auto(c) ? "Wł. (akcelerometr)" : "Wył. (ręcznie)", :auto, null));
            }
            if (t.moznaPolaczyc()) {
                m.addItem(new WatchUi.MenuItem("Połącz z następnym", "superseria", :polacz, null));
            }
            if (t.wGrupie(t.cur)) {
                m.addItem(new WatchUi.MenuItem("Rozłącz", "wyjdź z superserii", :rozlacz, null));
            }
        }
        m.addItem(new WatchUi.MenuItem("Pomiń ćwiczenie", null, :pomin, null));
        m.addItem(new WatchUi.MenuItem("Pytaj o RIR", t.pytajRir ? "Wł." : "Wył.", :pytaj, null));
        m.addItem(new WatchUi.MenuItem("Surowe dane", t.debug ? "Wł. (do Trenera)" : "Wył.", :debug, null));
        m.addItem(new WatchUi.MenuItem("Zakończ trening", null, :zakoncz, null));
        WatchUi.pushView(m, new MenuCwiczeniaDelegate(t), WatchUi.SLIDE_UP);
    }

    // "ile jeszcze bys zrobil?" 0..5+; podswietlony szacunek z ruchu (albo 2)
    function pytajRir(t as Trening) as Void {
        var nr = t.pytanieRir;
        t.pytanieRir = -1;
        var re = t.log[nr]["re"];
        var m = new WatchUi.Menu2({:title => "Ile jeszcze?", :focus => re != null ? re as Number : 2});
        for (var i = 0; i <= 5; i++) {
            m.addItem(new WatchUi.MenuItem(i == 5 ? "5+" : i.toString(),
                re != null && re == i ? "szacunek" : null, i, null));
        }
        WatchUi.pushView(m, new RirDelegate(t, nr), WatchUi.SLIDE_UP);
    }

    function przebieg(t as Trening) as Void {
        var v = new PrzebiegView(t);
        WatchUi.pushView(v, new PrzebiegDelegate(v), WatchUi.SLIDE_LEFT);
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
            WatchUi.pushView(new WatchUi.Confirmation("Odrzucić trening?"), new OdrzucDelegate(_t), WatchUi.SLIDE_UP);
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

class RirDelegate extends WatchUi.Menu2InputDelegate {
    private var _t as Trening;
    private var _nr as Number;

    function initialize(t as Trening, nr as Number) {
        Menu2InputDelegate.initialize();
        _t = t;
        _nr = nr;
    }

    function onSelect(item as WatchUi.MenuItem) as Void {
        _t.ustawRir(_nr, item.getId() as Number);
        WatchUi.popView(WatchUi.SLIDE_DOWN);
    }

    function onBack() as Void {
        WatchUi.popView(WatchUi.SLIDE_DOWN);         // bez odpowiedzi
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
        if (id == :przebieg) {
            Akcje.przebieg(_t);
        } else if (id == :ciezar) {
            Akcje.edytujCiezar(_t);
        } else if (id == :seria) {
            _t.dodajSerie();
        } else if (id == :polacz) {
            _t.polaczZNastepnym();
        } else if (id == :rozlacz) {
            _t.rozlacz();
        } else if (id == :auto) {
            _t.przelaczAuto();
        } else if (id == :pytaj) {
            _t.przelaczPytajRir();
        } else if (id == :debug) {
            _t.przelaczDebug();
        } else if (id == :pomin) {
            _t.pominCwiczenie();
        } else if (id == :zakoncz) {
            Akcje.zapisz(_t);
        }
        WatchUi.requestUpdate();
    }
}
