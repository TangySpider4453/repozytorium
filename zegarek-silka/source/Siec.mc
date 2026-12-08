import Toybox.Application;
import Toybox.Communications;
import Toybox.Lang;
import Toybox.Time;
import Toybox.Time.Gregorian;

// Polaczenie z Trenerem przez telefon (Garmin Connect). Adres i token z Konfig (generowany przy buildzie, poza repo).
// Plan dnia zapisany w Storage, wiec na silowni bez telefonu apka i tak ma plan. Log treningu, ktory sie nie wyslal,
// czeka w kolejce i idzie przy nastepnym uruchomieniu.
module Siec {
    const MAX_KOLEJKA = 5;

    function skonfigurowane() as Boolean {
        return Konfig.URL.length() > 0 && Konfig.TOKEN.length() > 0;
    }

    function naglowki(json as Boolean) as Dictionary {
        var h = {"Authorization" => "Bearer " + Konfig.TOKEN};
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
        Communications.makeWebRequest(Konfig.URL + "/api/zegarek/silka", null, {
            :method => Communications.HTTP_REQUEST_METHOD_GET,
            :headers => naglowki(false),
            :responseType => Communications.HTTP_RESPONSE_CONTENT_TYPE_JSON
        }, cb);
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
        Communications.makeWebRequest(Konfig.URL + "/api/zegarek/wynik", w, {
            :method => Communications.HTTP_REQUEST_METHOD_POST,
            :headers => naglowki(true),
            :responseType => Communications.HTTP_RESPONSE_CONTENT_TYPE_JSON
        }, cb);
    }

    // surowe dane akcelerometru jednej serii (tryb debug, do strojenia na komputerze); bledy pomijane
    function wyslijSurowe(s as Dictionary) as Void {
        Communications.makeWebRequest(Konfig.URL + "/api/zegarek/surowe", s, {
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
