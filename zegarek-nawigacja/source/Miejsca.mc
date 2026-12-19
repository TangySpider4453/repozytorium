import Toybox.Application;
import Toybox.Lang;
import Toybox.PersistedContent;
import Toybox.Position;
import Toybox.System;
import Toybox.Time;

// Lista miejsc w pamieci apki (dziala bez telefonu) + przekazanie celu do nawigacji Garmina.
// Miejsce: {"n"=>nazwa, "la"=>Double, "lo"=>Double, "u"=>ulubione, "t"=>ostatnie uzycie (s), "d"=>dodano (s)}
module Miejsca {
    const MAX = 40;          // tyle miejsc trzymamy (ulubione nie wypadaja)
    const MAX_OSTATNIE = 15;

    function wszystkie() as Array {
        var m = Application.Storage.getValue("miejsca");
        return m instanceof Array ? m as Array : [];
    }

    function zapiszListe(m as Array) as Void {
        Application.Storage.setValue("miejsca", m);
    }

    function ulubione() as Array {
        var w = [];
        var m = wszystkie();
        for (var i = 0; i < m.size(); i++) {
            if ((m[i] as Dictionary)["u"] == true) {
                w.add(m[i]);
            }
        }
        return sortuj(w, "n");
    }

    // ostatnio uzyte i ostatnio dodane (nowe z telefonu tez), najnowsze pierwsze
    function ostatnie() as Array {
        var w = sortuj(wszystkie(), "t");
        return w.size() > MAX_OSTATNIE ? w.slice(0, MAX_OSTATNIE) : w;
    }

    // "n" rosnaco (alfabet), "t" malejaco (najnowsze)
    function sortuj(a as Array, klucz as String) as Array {
        var w = a.slice(0, a.size());
        for (var i = 1; i < w.size(); i++) {
            var x = w[i];
            var j = i - 1;
            while (j >= 0 && przed(x as Dictionary, w[j] as Dictionary, klucz)) {
                w[j + 1] = w[j];
                j--;
            }
            w[j + 1] = x;
        }
        return w;
    }

    function przed(a as Dictionary, b as Dictionary, klucz as String) as Boolean {
        if (klucz.equals("t")) {
            return (a["t"] as Number) > (b["t"] as Number);
        }
        return (a["n"] as String).toLower().compareTo((b["n"] as String).toLower()) < 0;
    }

    function teraz() as Number {
        return Time.now().value();
    }

    // indeks miejsca o tych wspolrzednych (do ~25 m) albo -1
    function indeks(la as Double, lo as Double) as Number {
        var m = wszystkie();
        for (var i = 0; i < m.size(); i++) {
            var x = m[i] as Dictionary;
            if (Cel.dystans(la, lo, x["la"] as Double, x["lo"] as Double) < 25) {
                return i;
            }
        }
        return -1;
    }

    // miejsce o tej nazwie (bez wielkosci liter) albo null
    function poNazwie(n as String) as Dictionary or Null {
        var szukana = Cel.oczysc(n).toLower();
        if (szukana.length() == 0) {
            return null;
        }
        var m = wszystkie();
        for (var i = 0; i < m.size(); i++) {
            var x = m[i] as Dictionary;
            if ((x["n"] as String).toLower().equals(szukana)) {
                return x;
            }
        }
        return null;
    }

    // dodaje albo odswieza miejsce; zwraca zapisane miejsce
    function dodaj(n as String, la as Double, lo as Double) as Dictionary {
        var m = wszystkie();
        var i = indeks(la, lo);
        var x;
        if (i >= 0) {
            x = m[i] as Dictionary;
            m.remove(x);
            // reczna nazwa (zmieniona na zegarku) wygrywa z automatyczna
            if (x["r"] != true) {
                x["n"] = n;
            }
        } else {
            x = {"n" => n, "la" => la, "lo" => lo, "u" => false, "d" => teraz()};
        }
        x["t"] = teraz();
        m.add(x);
        przytnij(m);
        zapiszListe(m);
        return x;
    }

    // za duzo miejsc: wypadaja najstarsze nie-ulubione
    function przytnij(m as Array) as Void {
        while (m.size() > MAX) {
            var najstarszy = null;
            for (var i = 0; i < m.size(); i++) {
                var x = m[i] as Dictionary;
                if (x["u"] != true && (najstarszy == null || (x["t"] as Number) < (najstarszy["t"] as Number))) {
                    najstarszy = x;
                }
            }
            if (najstarszy == null) {
                return;
            }
            m.remove(najstarszy);
        }
    }

    function zmien(stary as Dictionary, nowy as Dictionary) as Void {
        var m = wszystkie();
        var i = indeks(stary["la"] as Double, stary["lo"] as Double);
        if (i >= 0) {
            m[i] = nowy;
            zapiszListe(m);
        }
    }

    function usun(x as Dictionary) as Void {
        var m = wszystkie();
        var i = indeks(x["la"] as Double, x["lo"] as Double);
        if (i >= 0) {
            m.remove(m[i]);
            zapiszListe(m);
        }
        usunPunkt(x["n"] as String);
    }

    // ---------- nawigacja Garmina ----------

    // Zapisuje miejsce w "Zapisanych lokalizacjach" zegarka/Edge'a i otwiera je w natywnej nawigacji
    // (Garmin pyta o potwierdzenie, a potem o aktywnosc: bieg, rower, marsz...). Zwraca null albo tekst bledu.
    function nawiguj(x as Dictionary) as String or Null {
        var n = x["n"] as String;
        x["t"] = teraz();
        zmien(x, x);
        if (!(Toybox has :PersistedContent) || !(PersistedContent has :saveWaypoint)) {
            return "To urządzenie nie obsługuje zapisu lokalizacji";
        }
        // stary punkt o tej nazwie (np. inne wspolrzedne) usuwamy, zeby lista Garmina sie nie dublowala
        usunPunkt(n);
        try {
            var loc = new Position.Location({:latitude => x["la"], :longitude => x["lo"], :format => :degrees});
            PersistedContent.saveWaypoint(loc, {:name => n});
        } catch (e) {
            return "Nie udało się zapisać lokalizacji";
        }
        var p = punkt(n);
        if (p == null) {
            return "Zapisano. Wybierz: Nawigacja > Zapisane lokalizacje";
        }
        try {
            System.exitTo(p.toIntent());
        } catch (e) {
            return "Zapisano. Wybierz: Nawigacja > Zapisane lokalizacje";
        }
        return null;
    }

    function punkt(n as String) as PersistedContent.Waypoint or Null {
        if (!(PersistedContent has :getAppWaypoints)) {
            return null;
        }
        var it = PersistedContent.getAppWaypoints();
        var w = it.next();
        var znaleziony = null;
        while (w != null) {
            if (taSama((w as PersistedContent.Waypoint).getName(), n)) {
                znaleziony = w;  // ostatni = najnowszy
            }
            w = it.next();
        }
        return znaleziony as PersistedContent.Waypoint or Null;
    }

    // Garmin przycina nazwy punktow (fenix: 15 znakow), wiec porownujemy poczatek
    function taSama(punktu as String, n as String) as Boolean {
        if (punktu.equals(n)) {
            return true;
        }
        var k = punktu.length();
        return k >= 8 && k < n.length() && n.substring(0, k).equals(punktu);
    }

    function usunPunkt(n as String) as Void {
        if (!(Toybox has :PersistedContent) || !(PersistedContent has :getAppWaypoints)) {
            return;
        }
        try {
            var it = PersistedContent.getAppWaypoints();
            var w = it.next();
            var doUsuniecia = [];
            while (w != null) {
                if (taSama((w as PersistedContent.Waypoint).getName(), n)) {
                    doUsuniecia.add(w);
                }
                w = it.next();
            }
            for (var i = 0; i < doUsuniecia.size(); i++) {
                (doUsuniecia[i] as PersistedContent.Waypoint).remove();
            }
        } catch (e) {
        }
    }

    // ---------- pozycja ----------

    // ostatnia znana pozycja (bez wlaczania GPS) albo null
    function pozycja() as Array or Null {
        var i = Position.getInfo();
        if (i == null || i.position == null || i.accuracy == Position.QUALITY_NOT_AVAILABLE) {
            return null;
        }
        var d = (i.position as Position.Location).toDegrees();
        if (d[0] == 0 && d[1] == 0) {
            return null;
        }
        return [d[0].toDouble(), d[1].toDouble()];
    }

    function odleglosc(x as Dictionary) as String or Null {
        var p = pozycja();
        if (p == null) {
            return null;
        }
        return Cel.dystansTekst(Cel.dystans(p[0], p[1], x["la"] as Double, x["lo"] as Double));
    }
}
