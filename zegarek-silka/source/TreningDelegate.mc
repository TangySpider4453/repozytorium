import Toybox.Lang;
import Toybox.System;
import Toybox.WatchUi;

// Przyciski fenixa w trakcie treningu:
//   START       pauza + menu (Wznow / Zapisz / Odrzuc); na ekranie konca = zapis
//   BACK/LAP    koniec serii / start serii po przerwie (TYLKO fizyczny przycisk, swipe nigdy nie robi LAP)
//   UP / DOWN   powtorzenia +1 / -1 (w serii: cel, w przerwie: ostatnia seria)
//   MENU (przytrzymaj UP)   menu cwiczenia
//   dotyk       seria: edycja planu serii; przerwa: dotknij "8 × 60 kg" albo "RIR" przy serii, ktora chcesz poprawic
//   swipe w lewo  przebieg calego treningu
class TreningDelegate extends WatchUi.BehaviorDelegate {
    private var _t as Trening;
    private var _v as TreningView;
    private var _escMs as Number = -100000;   // kiedy ostatnio fizycznie wcisnieto BACK/LAP

    function initialize(t as Trening, v as TreningView) {
        BehaviorDelegate.initialize();
        _t = t;
        _v = v;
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

    // Na fenixie swipe tez wywoluje zachowanie "Back". Fizyczny przycisk daje wczesniej onKeyPressed,
    // swipe nie, wiec LAP robimy tylko po prawdziwym wcisnieciu.
    function onKeyPressed(evt as WatchUi.KeyEvent) as Boolean {
        var k = evt.getKey();
        if (k == WatchUi.KEY_ESC || k == WatchUi.KEY_LAP) {
            _escMs = System.getTimer();
        }
        return false;
    }

    function onBack() as Boolean {
        if (System.getTimer() - _escMs > 1500) {
            return false;                            // to byl swipe: niech trafi do onSwipe
        }
        _escMs = -100000;
        if (!_t.trwa()) {
            Akcje.menuPauzy(_t);
            return true;
        }
        _t.lap();
        if (_t.pytanieRir >= 0) {
            var nr = _t.pytanieRir;
            _t.pytanieRir = -1;
            Akcje.edytuj(_t, nr, EdycjaView.POLE_RIR, true);
        }
        WatchUi.requestUpdate();
        return true;
    }

    // KEY_ESC, ktory nie przeszedl przez onBack jako LAP (np. swipe w prawo na niektorych zegarkach): nic
    function onKey(evt as WatchUi.KeyEvent) as Boolean {
        var k = evt.getKey();
        return k == WatchUi.KEY_ESC || k == WatchUi.KEY_LAP;
    }

    function onSwipe(evt as WatchUi.SwipeEvent) as Boolean {
        var k = evt.getDirection();
        if (k == WatchUi.SWIPE_LEFT) {
            Akcje.przebieg(_t);
            return true;
        }
        return k == WatchUi.SWIPE_RIGHT;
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
        if (_t.faza == FAZA_SERIA) {
            if (!_t.naCzas(_t.biezace())) {
                Akcje.edytuj(_t, -1, EdycjaView.POLE_KG, false);
            }
        } else if (_t.faza == FAZA_PRZERWA) {
            var xy = evt.getCoordinates();
            var s = _v.strefa(xy[0], xy[1]);
            if (s != null) {
                Akcje.edytuj(_t, s[0], s[1], false);
            }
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
        var m = new WatchUi.Menu2({:title => "Ćwiczenie"});
        m.addItem(new WatchUi.MenuItem("Przebieg treningu", null, :przebieg, null));
        if (t.faza != FAZA_KONIEC) {
            var c = t.biezace();
            if (!t.naCzas(c)) {
                m.addItem(new WatchUi.MenuItem("Edytuj serię", t.faza == FAZA_SERIA ? "plan tej serii" : "ostatnia seria",
                    :edytuj, null));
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
        }
        m.addItem(new WatchUi.MenuItem("Pytaj o RIR", t.pytajRir ? "Wł." : "Wył.", :pytaj, null));
        m.addItem(new WatchUi.MenuItem("Surowe dane", t.debug ? "Wł. (do Trenera)" : "Wył.", :debug, null));
        m.addItem(new WatchUi.MenuItem("Zakończ trening", null, :zakoncz, null));
        WatchUi.pushView(m, new MenuCwiczeniaDelegate(t), WatchUi.SLIDE_UP);
    }

    // edytor serii: nr = wpis w logu (-1 = plan biezacej serii), pole startowe, pytanie = "ile jeszcze?"
    function edytuj(t as Trening, nr as Number, pole as Number, pytanie as Boolean) as Void {
        var v = new EdycjaView(t, nr, pole, pytanie);
        if (v.pola.size() > 0) {
            WatchUi.pushView(v, new EdycjaDelegate(v), WatchUi.SLIDE_UP);
        }
    }

    function przebieg(t as Trening) as Void {
        var v = new PrzebiegView(t);
        WatchUi.pushView(v, new PrzebiegDelegate(v), WatchUi.SLIDE_LEFT);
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
        } else if (id == :edytuj) {
            Akcje.edytuj(_t, _t.faza == FAZA_SERIA ? -1 : _t.log.size() - 1, EdycjaView.POLE_POWT, false);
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
