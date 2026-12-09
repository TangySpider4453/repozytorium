import Toybox.Application;
import Toybox.Lang;
import Toybox.Position;
import Toybox.WatchUi;

// Menu glowne: odbior z telefonu, ulubione, zapisz to miejsce, ostatnie cele (od razu na liscie).
class GlownyMenu extends WatchUi.Menu2 {
    var ilosc as Number = 0;

    function initialize() {
        Menu2.initialize({:title => "Nawiguj do"});
        odswiez();
    }

    function odswiez() as Void {
        for (var i = ilosc - 1; i >= 0; i--) {
            deleteItem(i);
        }
        ilosc = 0;
        var s = app().status;
        if (s == null) {
            s = Odbior.kanal().length() > 0 ? "Udostępnij z Map" : "link z Connect IQ";
        }
        dodaj(new WatchUi.MenuItem("Odbierz z telefonu", s, :odbierz, null));
        var u = Miejsca.ulubione();
        dodaj(new WatchUi.MenuItem("Ulubione", u.size() > 0 ? miejsc(u.size()) : "brak", :ulubione, null));
        dodaj(new WatchUi.MenuItem("Zapisz to miejsce", "bieżąca pozycja", :tutaj, null));
        var o = Miejsca.ostatnie();
        for (var i = 0; i < o.size(); i++) {
            var x = o[i] as Dictionary;
            dodaj(new WatchUi.MenuItem(x["n"] as String, podpis(x), x, null));
        }
        var k = Odbior.kanal();
        dodaj(new WatchUi.MenuItem("Kanał ntfy", k.length() > 0 ? k : "nie ustawiony", :kanal, null));
    }

    private function dodaj(it as WatchUi.MenuItem) as Void {
        addItem(it);
        ilosc++;
    }

    static function miejsc(n as Number) as String {
        if (n == 1) {
            return "1 miejsce";
        }
        var j = n % 10;
        var d = n % 100;
        return n + ((j >= 2 && j <= 4 && (d < 12 || d > 14)) ? " miejsca" : " miejsc");
    }

    static function podpis(x as Dictionary) as String {
        var d = Miejsca.odleglosc(x);
        var w = x["u"] == true ? "ulubione · " : "";
        return w + (d != null ? d as String : "ostatnie");
    }
}

class GlownyDelegate extends WatchUi.Menu2InputDelegate {
    function initialize(m as GlownyMenu) {
        Menu2InputDelegate.initialize();
    }

    function onSelect(it as WatchUi.MenuItem) as Void {
        var id = it.getId();
        if (id == :odbierz) {
            WatchUi.pushView(new CzekamView(), new CzekamDelegate(), WatchUi.SLIDE_LEFT);
        } else if (id == :ulubione) {
            var u = Miejsca.ulubione();
            if (u.size() == 0) {
                Komunikat.pokaz("Brak ulubionych. Otwórz miejsce i wybierz Do ulubionych.");
                return;
            }
            var m = new WatchUi.Menu2({:title => "Ulubione"});
            for (var i = 0; i < u.size(); i++) {
                var x = u[i] as Dictionary;
                m.addItem(new WatchUi.MenuItem(x["n"] as String, GlownyMenu.podpis(x), x, null));
            }
            WatchUi.pushView(m, new ListaDelegate(), WatchUi.SLIDE_LEFT);
        } else if (id == :tutaj) {
            zapiszTutaj();
        } else if (id == :kanal) {
            if (WatchUi has :TextPicker) {
                WatchUi.pushView(new WatchUi.TextPicker(Odbior.kanal()), new KanalDelegate(), WatchUi.SLIDE_DOWN);
            }
        } else if (id instanceof Dictionary) {
            WatchUi.pushView(new MiejsceMenu(id as Dictionary, false), new MiejsceDelegate(id as Dictionary), WatchUi.SLIDE_LEFT);
        }
    }

    function zapiszTutaj() as Void {
        var p = Miejsca.pozycja();
        if (p == null) {
            Komunikat.pokaz("Brak pozycji GPS. Wyjdź na zewnątrz i spróbuj za chwilę.");
            return;
        }
        var a = app();
        var o = new Odbior(a.method(:onOdbior));
        a.odbior = o;
        // bez nazwy -> nazwa z OpenStreetMap (gdy jest telefon), inaczej "Cel dd.mm gg:mm"
        o.gotowe(p[0], p[1]);
    }
}

// kanal wpisany na zegarku (gdy w telefonie pusty)
class KanalDelegate extends WatchUi.TextPickerDelegate {
    function initialize() {
        TextPickerDelegate.initialize();
    }

    function onTextEntered(tekst as String, zmieniony as Boolean) as Boolean {
        Application.Storage.setValue("kanal", Cel.oczysc(tekst));
        app().status = null;
        odswiezGlowne();
        return true;
    }
}

class ListaDelegate extends WatchUi.Menu2InputDelegate {
    function initialize() {
        Menu2InputDelegate.initialize();
    }

    function onSelect(it as WatchUi.MenuItem) as Void {
        var x = it.getId();
        if (x instanceof Dictionary) {
            WatchUi.pushView(new MiejsceMenu(x as Dictionary, false), new MiejsceDelegate(x as Dictionary), WatchUi.SLIDE_LEFT);
        }
    }
}

// Jedno miejsce: Nawiguj (Garmin), ulubione, zmiana nazwy, usun.
class MiejsceMenu extends WatchUi.Menu2 {
    function initialize(x as Dictionary, nowy as Boolean) {
        Menu2.initialize({:title => (nowy ? "NOWY: " : "") + (x["n"] as String)});
        var d = Miejsca.odleglosc(x);
        addItem(new WatchUi.MenuItem("Nawiguj", d != null ? d + " stąd" : "nawigacja Garmina", :nawiguj, null));
        addItem(new WatchUi.MenuItem(x["u"] == true ? "Usuń z ulubionych" : "Do ulubionych", null, :ulubione, null));
        addItem(new WatchUi.MenuItem("Zmień nazwę", Cel.skroc(x["n"] as String, 24), :nazwa, null));
        addItem(new WatchUi.MenuItem("Współrzędne", (x["la"] as Double).format("%.5f") + ", " + (x["lo"] as Double).format("%.5f"), :wsp, null));
        addItem(new WatchUi.MenuItem("Usuń", null, :usun, null));
    }
}

class MiejsceDelegate extends WatchUi.Menu2InputDelegate {
    private var _x as Dictionary;

    function initialize(x as Dictionary) {
        Menu2InputDelegate.initialize();
        _x = x;
    }

    function onSelect(it as WatchUi.MenuItem) as Void {
        var id = it.getId();
        if (id == :nawiguj) {
            var blad = Miejsca.nawiguj(_x);
            if (blad != null) {
                Komunikat.pokaz(blad as String);
            }
            odswiezGlowne();
        } else if (id == :ulubione) {
            _x["u"] = _x["u"] != true;
            Miejsca.zmien(_x, _x);
            it.setLabel(_x["u"] == true ? "Usuń z ulubionych" : "Do ulubionych");
            odswiezGlowne();
        } else if (id == :nazwa) {
            if (WatchUi has :TextPicker) {
                WatchUi.pushView(new WatchUi.TextPicker(_x["n"] as String), new NazwaDelegate(_x), WatchUi.SLIDE_DOWN);
            }
        } else if (id == :usun) {
            WatchUi.pushView(new WatchUi.Confirmation("Usunąć " + (_x["n"] as String) + "?"), new UsunDelegate(_x), WatchUi.SLIDE_UP);
        }
    }
}

function odswiezGlowne() as Void {
    var m = app().menu;
    if (m != null) {
        (m as GlownyMenu).odswiez();
    }
}

class NazwaDelegate extends WatchUi.TextPickerDelegate {
    private var _x as Dictionary;

    function initialize(x as Dictionary) {
        TextPickerDelegate.initialize();
        _x = x;
    }

    function onTextEntered(tekst as String, zmieniony as Boolean) as Boolean {
        var n = Cel.skroc(Cel.oczysc(tekst), 40);
        if (zmieniony && n.length() > 0) {
            Miejsca.usunPunkt(_x["n"] as String);
            _x["n"] = n;
            _x["r"] = true;
            Miejsca.zmien(_x, _x);
            odswiezGlowne();
            // menu miejsca ma stara nazwe w tytule: zamknij je (wracamy do listy)
            WatchUi.popView(WatchUi.SLIDE_IMMEDIATE);
        }
        return true;
    }
}

class UsunDelegate extends WatchUi.ConfirmationDelegate {
    private var _x as Dictionary;

    function initialize(x as Dictionary) {
        ConfirmationDelegate.initialize();
        _x = x;
    }

    function onResponse(odp as WatchUi.Confirm) as Boolean {
        if (odp == WatchUi.CONFIRM_YES) {
            Miejsca.usun(_x);
            odswiezGlowne();
            // po potwierdzeniu wroc do listy (zamknij menu miejsca)
            WatchUi.popView(WatchUi.SLIDE_IMMEDIATE);
        }
        return true;
    }
}
