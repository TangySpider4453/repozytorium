import Toybox.Lang;
import Toybox.System;
import Toybox.WatchUi;

// Przyciski i gesty w trakcie treningu (rozroznienie przycisk / dotyk: klasa Przyciski):
//   START       pauza + menu (Wznow / Zapisz / Odrzuc); na ekranie konca = zapis
//   BACK/LAP    koniec serii / start serii (tylko fizyczny przycisk)
//   UP / DOWN   powtorzenia +1 / -1 (w serii: cel, w przerwie: ostatnia seria)
//   MENU (przytrzymaj UP)   menu cwiczenia
//   dotyk       prawie wszystko: nazwa -> szczegoly, powt./kg/RIR -> edytor, tetno -> wykres, ... (TreningView)
//   swipe w lewo  przebieg treningu (panel z prawej), swipe w dol  biezaca seria / multiseria (panel z gory)
class TreningDelegate extends Przyciski {
    private var _t as Trening;
    private var _v as TreningView;

    function initialize(t as Trening, v as TreningView) {
        Przyciski.initialize();
        _t = t;
        _v = v;
    }

    function onSelect() as Boolean {
        if (!przycisk(WatchUi.KEY_ENTER)) {
            return false;                            // dotyk: trafi do onTap
        }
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
        if (!przycisk(WatchUi.KEY_ESC) && !przycisk(WatchUi.KEY_LAP)) {
            return false;                            // swipe: trafi do onSwipe
        }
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

    // KEY_ESC, ktory nie byl LAP-em (np. swipe w prawo na niektorych zegarkach): nic
    function onKey(evt as WatchUi.KeyEvent) as Boolean {
        var k = evt.getKey();
        return k == WatchUi.KEY_ESC || k == WatchUi.KEY_LAP;
    }

    function onSwipe(evt as WatchUi.SwipeEvent) as Boolean {
        if (System.getTimer() - Akcje.zamknieto < 700) {
            return true;
        }
        var k = evt.getDirection();
        if (k == WatchUi.SWIPE_LEFT) {
            Akcje.przebieg(_t, false);
        } else if (k == WatchUi.SWIPE_DOWN) {
            if (_t.faza != FAZA_KONIEC) {
                Akcje.przebieg(_t, true);
            }
        }
        return true;
    }

    function onPreviousPage() as Boolean {
        if (!przycisk(WatchUi.KEY_UP)) {
            return false;
        }
        _t.zmienPowt(1);
        WatchUi.requestUpdate();
        return true;
    }

    function onNextPage() as Boolean {
        if (!przycisk(WatchUi.KEY_DOWN)) {
            return false;
        }
        _t.zmienPowt(-1);
        WatchUi.requestUpdate();
        return true;
    }

    function onMenu() as Boolean {
        Akcje.menuCwiczenia(_t);
        return true;
    }

    function onTap(evt as WatchUi.ClickEvent) as Boolean {
        var xy = evt.getCoordinates();
        var s = _v.strefa(xy[0], xy[1]);
        if (s != null) {
            Akcje.wykonaj(_t, s[0] as Symbol, s[1], s[2]);
        }
        return true;
    }
}

// Menu i wspolne akcje
module Akcje {
    var zamknieto as Number = -100000;           // ms zamkniecia panelu: koncowka tego gestu nie otwiera nic nowego

    // akcja ze strefy dotyku
    function wykonaj(t as Trening, akcja as Symbol, a, b) as Void {
        if (akcja == :edytuj) {
            edytuj(t, a as Number, b as Number, false);
        } else if (akcja == :cwiczenie) {
            if (a != null && (a as Number) >= 0) {
                var v = new CwiczenieView(t, a as Number);
                WatchUi.pushView(v, new CwiczenieDelegate(v), WatchUi.SLIDE_UP);
            }
        } else if (akcja == :tetno) {
            var v = new TetnoView(t);
            WatchUi.pushView(v, new ZamknijDelegate(), WatchUi.SLIDE_UP);
        } else if (akcja == :dluzej) {
            t.wydluzPrzerwe(30);
            WatchUi.requestUpdate();
        } else if (akcja == :przebieg) {
            przebieg(t, false);
        } else if (akcja == :zapisz) {
            zapisz(t);
        }
    }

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
            m.addItem(new WatchUi.MenuItem("Szczegóły", c["n"] as String, :szczegoly, null));
            if (!t.naCzas(c)) {
                m.addItem(new WatchUi.MenuItem("Edytuj serię", t.faza == FAZA_SERIA ? "plan tej serii" : "ostatnia seria",
                    :edytuj, null));
                m.addItem(new WatchUi.MenuItem("Dodaj serię", null, :seria, null));
                if (c["cs"] == null) {
                    m.addItem(new WatchUi.MenuItem("Auto powtórzenia", t.auto(c) ? "Wł. (czujniki)" : "Wył. (ręcznie)", :auto, null));
                }
                if (t.moznaPolaczyc()) {
                    m.addItem(new WatchUi.MenuItem("Połącz z następnym", "multiseria", :polacz, null));
                }
                if (t.moznaUsunac(t.cur)) {
                    m.addItem(new WatchUi.MenuItem("Rozłącz", "wyjdź z multiserii", :rozlacz, null));
                }
            }
            if (t.wRozg || t.rozgrzewka().size() > 0) {
                m.addItem(new WatchUi.MenuItem("Pomiń rozgrzewkę", "od razu serie robocze", :bezRozg, null));
            }
            m.addItem(new WatchUi.MenuItem("Rozgrzewka auto", t.rozgWl ? "Wł. (boje ze sztangą)" : "Wył.", :rozgWl, null));
            m.addItem(new WatchUi.MenuItem("Pomiń ćwiczenie", null, :pomin, null));
        }
        m.addItem(new WatchUi.MenuItem("Wykres tętna", "ostatnie 30 min", :tetno, null));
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

    // panel z prawej: caly trening; panel z gory (grupa = true): biezaca seria / multiseria
    function przebieg(t as Trening, grupa as Boolean) as Void {
        var v = new PrzebiegView(t, grupa);
        WatchUi.pushView(v, new PrzebiegDelegate(v), grupa ? WatchUi.SLIDE_DOWN : WatchUi.SLIDE_LEFT);
    }

    // zapis aktywnosci + log do kolejki, potem ekran wysylki
    function zapisz(t as Trening) as Void {
        var w = t.zapisz();
        app().trening = null;
        if (w != null) {
            Siec.doKolejki(w);
        }
        var v = new PodsumowanieView(t);
        WatchUi.switchToView(v, new PodsumowanieDelegate(v), WatchUi.SLIDE_UP);
    }
}

// prosty ekran: BACK, swipe w prawo albo dotyk zamyka
class ZamknijDelegate extends WatchUi.BehaviorDelegate {
    function initialize() {
        BehaviorDelegate.initialize();
    }

    function onBack() as Boolean {
        WatchUi.popView(WatchUi.SLIDE_DOWN);
        return true;
    }

    function onSelect() as Boolean {
        return onBack();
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
            Akcje.przebieg(_t, false);
        } else if (id == :szczegoly) {
            Akcje.wykonaj(_t, :cwiczenie, _t.cur, null);
        } else if (id == :tetno) {
            Akcje.wykonaj(_t, :tetno, null, null);
        } else if (id == :edytuj) {
            Akcje.edytuj(_t, _t.faza == FAZA_SERIA ? -1 : _t.log.size() - 1, EdycjaView.POLE_POWT, false);
        } else if (id == :seria) {
            _t.dodajSerie();
        } else if (id == :polacz) {
            _t.polaczZNastepnym();
        } else if (id == :rozlacz) {
            _t.usunZGrupy(_t.cur);
        } else if (id == :auto) {
            _t.przelaczAuto();
        } else if (id == :pytaj) {
            _t.przelaczPytajRir();
        } else if (id == :debug) {
            _t.przelaczDebug();
        } else if (id == :bezRozg) {
            _t.pominRozgrzewke();
        } else if (id == :rozgWl) {
            _t.przelaczRozgrzewke();
        } else if (id == :pomin) {
            _t.pominCwiczenie();
        } else if (id == :zakoncz) {
            Akcje.zapisz(_t);
        }
        WatchUi.requestUpdate();
    }
}
