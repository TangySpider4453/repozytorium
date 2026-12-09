import Toybox.Application;
import Toybox.Communications;
import Toybox.Lang;
import Toybox.Time;
import Toybox.Time.Gregorian;

// Polaczenie z Trenerem przez telefon (Garmin Connect). Adres i token: z ustawien apki (Connect IQ w telefonie, wersja
// ze sklepu), a gdy puste - z Konfig (generowany przy buildzie z USB, poza repo).
// Plan dnia zapisany w Storage, wiec na silowni bez telefonu apka i tak ma plan. Log treningu, ktory sie nie wyslal,
// czeka w kolejce i idzie przy nastepnym uruchomieniu.
module Siec {
    const MAX_KOLEJKA = 5;

    function ustawienie(klucz as String, zapas as String) as String {
        var v = null;
        try {
            v = Application.Properties.getValue(klucz);
        } catch (e) {
            v = null;
        }
        if (v instanceof String) {
            var t = (v as String);
            if (t.length() > 0) {
                // bez spacji na brzegach i bez "/" na koncu adresu (latwo wkleic z telefonu)
                while (t.length() > 0 && (t.substring(t.length() - 1, null).equals("/") || t.substring(t.length() - 1, null).equals(" "))) {
                    t = t.substring(0, t.length() - 1);
                }
                while (t.length() > 0 && t.substring(0, 1).equals(" ")) {
                    t = t.substring(1, null);
                }
                if (t.length() > 0) {
                    return t;
                }
            }
        }
        return zapas;
    }

    function url() as String {
        return ustawienie("url", Konfig.URL);
    }

    function token() as String {
        return ustawienie("token", Konfig.TOKEN);
    }

    function skonfigurowane() as Boolean {
        return url().length() > 0 && token().length() > 0;
    }

    function naglowki(json as Boolean) as Dictionary {
        var h = {"Authorization" => "Bearer " + token()};
        if (json) {
            h["Content-Type"] = Communications.REQUEST_CONTENT_TYPE_JSON;
        }
        return h;
    }

    function dzis() as String {
        var i = Gregorian.info(Time.now(), Time.FORMAT_SHORT);
        return Lang.format("$1$-$2$-$3$", [i.year, (i.month as Number).format("%02d"), i.day.format("%02d")]);
    }

    // plan z pamieci, jesli jest z dzisiaj
    // plan do klikania w symulatorze (build bez adresu Trenera)
    function planDemo() as Dictionary {
        return {"id" => 0, "t" => "Demo: Push", "c" => [
            {"n" => "Rozgrzewka rower", "min" => 5},
            {"n" => "Wyciskanie leżąc", "s" => 4, "r" => 8, "kg" => 60, "p" => 120},
            {"n" => "Wyciskanie hantli skos", "s" => 3, "r" => 10, "kg" => 22.5, "g" => 1, "p" => 90},
            {"n" => "Rozpiętki na wyciągu", "s" => 3, "r" => 12, "kg" => 15, "g" => 1, "p" => 90},
            {"n" => "Wyciskanie nad głowę", "s" => 3, "r" => 8, "kg" => 40, "p" => 120},
            {"n" => "Deska", "s" => 3, "cs" => 45, "p" => 60}
        ]};
    }

    function planZPamieci() as Dictionary or Null {
        var p = Application.Storage.getValue("plan") as Dictionary or Null;
        if (p != null && p["d"] == dzis()) {
            return p;
        }
        return null;
    }

    function pobierzPlan(cb as Method(kod as Number, dane as Dictionary or String or Null) as Void) as Void {
        Communications.makeWebRequest(url() + "/api/zegarek/silka", null, {
            :method => Communications.HTTP_REQUEST_METHOD_GET,
            :headers => naglowki(false),
            :responseType => Communications.HTTP_RESPONSE_CONTENT_TYPE_JSON
        }, cb);
    }

    function pobierzKalendarz(cb as Method(kod as Number, dane as Dictionary or String or Null) as Void) as Void {
        Communications.makeWebRequest(url() + "/api/zegarek/kalendarz", null, {
            :method => Communications.HTTP_REQUEST_METHOD_GET,
            :headers => naglowki(false),
            :responseType => Communications.HTTP_RESPONSE_CONTENT_TYPE_JSON
        }, cb);
    }

    function pobierzTrening(id as Number, cb as Method(kod as Number, dane as Dictionary or String or Null) as Void) as Void {
        Communications.makeWebRequest(url() + "/api/zegarek/trening", {"id" => id}, {
            :method => Communications.HTTP_REQUEST_METHOD_GET,
            :headers => naglowki(false),
            :responseType => Communications.HTTP_RESPONSE_CONTENT_TYPE_JSON
        }, cb);
    }

    function pobierzRekordy(cb as Method(kod as Number, dane as Dictionary or String or Null) as Void) as Void {
        Communications.makeWebRequest(url() + "/api/zegarek/rekordy", null, {
            :method => Communications.HTTP_REQUEST_METHOD_GET,
            :headers => naglowki(false),
            :responseType => Communications.HTTP_RESPONSE_CONTENT_TYPE_JSON
        }, cb);
    }

    // plan zrobiony na tym zegarku dzisiaj (zapis treningu): [dzien, [id...]]
    function oznaczZrobiony(id as Number) as Void {
        var z = Application.Storage.getValue("zrobione") as Array or Null;
        var ids = z != null && z[0] == dzis() ? z[1] as Array : [];
        if (ids.indexOf(id) < 0) {
            ids.add(id);
        }
        Application.Storage.setValue("zrobione", [dzis(), ids]);
    }

    function zrobionyDzis(id as Number or Null) as Boolean {
        var z = Application.Storage.getValue("zrobione") as Array or Null;
        return id != null && z != null && z[0] == dzis() && (z[1] as Array).indexOf(id) >= 0;
    }

    // "2026-12-09" -> "śr 09.12"
    const DNI = ["nd", "pn", "wt", "śr", "cz", "pt", "sb"];

    function dzienKrotko(d as String or Null) as String {
        if (d == null || (d as String).length() < 10) {
            return "";
        }
        var t = d as String;
        var r = t.substring(0, 4).toNumber();
        var m = t.substring(5, 7).toNumber();
        var dd = t.substring(8, 10).toNumber();
        if (r == null || m == null || dd == null) {
            return t;
        }
        var i = Gregorian.info(Gregorian.moment({:year => r, :month => m, :day => dd, :hour => 12}), Time.FORMAT_SHORT);
        return DNI[(i.day_of_week as Number) - 1] + " " + t.substring(8, 10) + "." + t.substring(5, 7);
    }

    function zapamietajPlan(p as Dictionary) as Void {
        Application.Storage.setValue("plan", p);
    }

    // ------------------------------------------------------------ wysylka logu
    function doKolejki(w as Dictionary) as Void {
        var k = Application.Storage.getValue("kolejka") as Array or Null;
        if (k == null) {
            k = [];
        }
        k.add(w);
        while (k.size() > MAX_KOLEJKA) {
            k = k.slice(1, null);
        }
        Application.Storage.setValue("kolejka", k);
    }

    function kolejka() as Array {
        var k = Application.Storage.getValue("kolejka") as Array or Null;
        return k != null ? k : [];
    }

    function wyslij(w as Dictionary, cb as Method(kod as Number, dane as Dictionary or String or Null) as Void) as Void {
        Communications.makeWebRequest(url() + "/api/zegarek/wynik", w, {
            :method => Communications.HTTP_REQUEST_METHOD_POST,
            :headers => naglowki(true),
            :responseType => Communications.HTTP_RESPONSE_CONTENT_TYPE_JSON
        }, cb);
    }

    // surowe dane akcelerometru jednej serii (tryb debug, do strojenia na komputerze); bledy pomijane
    function wyslijSurowe(s as Dictionary) as Void {
        Communications.makeWebRequest(url() + "/api/zegarek/surowe", s, {
            :method => Communications.HTTP_REQUEST_METHOD_POST,
            :headers => naglowki(true),
            :responseType => Communications.HTTP_RESPONSE_CONTENT_TYPE_JSON
        }, new Method(Siec, :ignoruj));
    }

    function ignoruj(kod as Number, dane as Dictionary or String or Null) as Void {
    }

    // wysyla po kolei wszystko z kolejki (przy starcie apki); bledy zostawiaja wpis w kolejce
    class Wysylacz {
        private var _cb as Method(ok as Number, zle as Number) as Void or Null;
        private var _ok as Number = 0;
        private var _zle as Number = 0;

        function initialize(cb as Method(ok as Number, zle as Number) as Void or Null) {
            _cb = cb;
        }

        function start() as Void {
            var k = kolejka();
            if (k.size() == 0 || !skonfigurowane()) {
                koniec();
                return;
            }
            wyslij(k[0] as Dictionary, method(:odpowiedz));
        }

        function odpowiedz(kod as Number, dane as Dictionary or String or Null) as Void {
            var k = kolejka();
            if (kod == 200 && k.size() > 0) {
                Application.Storage.setValue("kolejka", k.slice(1, null));
                _ok++;
                start();
            } else {
                _zle = k.size();
                koniec();
            }
        }

        private function koniec() as Void {
            if (_cb != null) {
                (_cb as Method(ok as Number, zle as Number) as Void).invoke(_ok, _zle);
            }
        }
    }
}
