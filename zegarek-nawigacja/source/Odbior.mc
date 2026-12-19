import Toybox.Application;
import Toybox.Communications;
import Toybox.Lang;
import Toybox.Time;
import Toybox.Time.Gregorian;

// Odbior celu z telefonu, bez wlasnego serwera:
//  1) pole "Cel" w ustawieniach apki (Connect IQ w telefonie): wklejasz link / adres / wspolrzedne,
//  2) kanal ntfy (opcjonalny): Skrot na iPhonie albo "Udostepnij -> ntfy" na Androidzie wysyla link,
//     apka pobiera ostatnia wiadomosc (https://<serwer>/<kanal>/raw?poll=1&since=latest).
// Link bez wspolrzednych (np. skrocony Google) -> wyszukanie adresu/nazwy w OpenStreetMap (Nominatim).
// Brak nazwy -> nazwa z OpenStreetMap po wspolrzednych (reverse), a bez internetu "Cel dd.mm gg:mm".
class Odbior {
    // wynik(miejsce or null, komunikat or null)
    private var _wynik as Method;
    private var _nazwa as String or Null = null;
    private var _tekst as String = "";
    var trwa as Boolean = false;

    function initialize(wynik as Method) {
        _wynik = wynik;
    }

    static function ustawienie(klucz as String) as String {
        var v = null;
        try {
            v = Application.Properties.getValue(klucz);
        } catch (e) {
            v = null;
        }
        return v instanceof String ? Cel.oczysc(v as String) : "";
    }

    static function kanal() as String {
        // z telefonu (wersja ze sklepu) albo wpisany na zegarku (wersja z kabla nie dostaje ustawien z telefonu)
        var k = ustawienie("kanal");
        if (k.length() == 0) {
            var z = Application.Storage.getValue("kanal");
            k = z instanceof String ? z as String : "";
            if (k.length() > 0) {
                ustawKanal(k);
            }
        }
        if (k.length() == 0) {
            k = Konfig.KANAL;   // wbudowany przy buildzie (nawiguj.json poza repo)
        }
        // kanal moze byc wklejony jako pelny adres https://ntfy.sh/abc
        var i = Cel.ostatnie(k, "/");
        return i != null ? k.substring(i + 1, k.length()) : k;
    }

    // kanal wpisany na zegarku -> Properties (proces w tle czyta tylko Properties)
    static function ustawKanal(k as String) as Void {
        try {
            Application.Properties.setValue("kanal", k);
        } catch (e) {
        }
        Application.Storage.setValue("kanal", k);
    }

    // ostatnio przetworzona wiadomosc z kanalu: zeby proces w tle nie budzil apki drugi raz tym samym
    static function zapamietaj(t as String) as Void {
        Application.Storage.setValue("ntfyOst", t);
        try {
            Application.Properties.setValue("ost", Cel.skroc(t, 200));
        } catch (e) {
        }
    }

    static function serwer() as String {
        var s = ustawienie("serwer");
        if (s.length() == 0) {
            s = "https://ntfy.sh";
        }
        while (s.length() > 0 && s.substring(s.length() - 1, s.length()).equals("/")) {
            s = s.substring(0, s.length() - 1);
        }
        return s;
    }

    // nowy tekst z ustawien (jeszcze nieprzetworzony) albo null
    static function zUstawien() as String or Null {
        var v = ustawienie("cel");
        if (v.length() == 0 || v.equals(Application.Storage.getValue("celUst"))) {
            return null;
        }
        Application.Storage.setValue("celUst", v);
        return v;
    }

    // sprawdza ustawienia, a potem kanal ntfy; wynik przez callback
    function sprawdz() as Void {
        var t = zUstawien();
        if (t != null) {
            przetworz(t as String);
            return;
        }
        pobierzKanal();
    }

    function pobierzKanal() as Void {
        var k = kanal();
        if (k.length() == 0) {
            _wynik.invoke(null, null);
            return;
        }
        trwa = true;
        Communications.makeWebRequest(serwer() + "/" + k + "/raw", {"poll" => "1", "since" => "latest"}, {
            :method => Communications.HTTP_REQUEST_METHOD_GET,
            :responseType => Communications.HTTP_RESPONSE_CONTENT_TYPE_TEXT_PLAIN
        }, method(:onKanal));
    }

    function onKanal(kod as Number, dane as Dictionary or String or Null) as Void {
        trwa = false;
        // 429 = chwilowy limit ntfy.sh: po cichu, nastepna proba za chwile
        if (kod != 200 || !(dane instanceof String)) {
            _wynik.invoke(null, (kod == 200 || kod == 429) ? null : bladSieci(kod));
            return;
        }
        var t = Cel.oczysc(dane as String);
        if (t.length() == 0 || t.equals(Application.Storage.getValue("ntfyOst"))) {
            _wynik.invoke(null, null);
            return;
        }
        zapamietaj(t);
        przetworz(t);
    }

    static function bladSieci(kod as Number) as String {
        if (kod == Communications.BLE_CONNECTION_UNAVAILABLE || kod == -104) {
            return "Brak połączenia z telefonem";
        }
        if (kod == 404 || kod == 401 || kod == 403) {
            return "Kanał niedostępny (" + kod + ")";
        }
        return "Błąd sieci " + kod;
    }

    function przetworz(t as String) as Void {
        _tekst = t;
        var c = Cel.parsuj(t);
        if (c == null) {
            _wynik.invoke(null, "Nie rozpoznano celu");
            return;
        }
        _nazwa = c["n"] as String or Null;
        if (c["q"] != null) {
            // Google przy zapisanych etykietach ("Dom", "Praca") nie daje adresu - bierzemy miejsce o tej nazwie z zegarka
            var z = Miejsca.poNazwie(c["q"] as String);
            if (z == null && _nazwa != null) {
                z = Miejsca.poNazwie(_nazwa as String);
            }
            if (z != null) {
                var x = z as Dictionary;
                _nazwa = x["n"] as String;
                gotowe(x["la"] as Double, x["lo"] as Double);
                return;
            }
            szukaj(c["q"] as String);
            return;
        }
        gotowe(c["la"] as Double, c["lo"] as Double);
    }

    // ---------- OpenStreetMap ----------

    private var _zapytania as Array = [];

    function szukaj(q as String) as Void {
        _zapytania = Cel.zapytania(q);
        szukajNastepne();
    }

    function szukajNastepne() as Void {
        var q = _zapytania[0] as String;
        _zapytania = _zapytania.slice(1, _zapytania.size());
        trwa = true;
        var par = {"q" => q, "format" => "geojson", "limit" => "1", "accept-language" => "pl"};
        // blisko mnie: ~50 km wokol pozycji; samo slowo bez adresu (np. "Dom", "Biedronka") tylko w tym obszarze
        var p = Miejsca.pozycja();
        if (p != null) {
            par["viewbox"] = (p[1] - 0.7).format("%.4f") + "," + (p[0] + 0.45).format("%.4f") + "," +
                (p[1] + 0.7).format("%.4f") + "," + (p[0] - 0.45).format("%.4f");
            par["bounded"] = q.find(",") == null ? "1" : "0";
        }
        Communications.makeWebRequest("https://nominatim.openstreetmap.org/search",
            par,
            {:method => Communications.HTTP_REQUEST_METHOD_GET,
             :responseType => Communications.HTTP_RESPONSE_CONTENT_TYPE_JSON},
            method(:onSzukaj));
    }

    function onSzukaj(kod as Number, dane as Dictionary or String or Null) as Void {
        trwa = false;
        var f = cecha(kod, dane);
        if (f == null && kod == 200 && _zapytania.size() > 0) {
            szukajNastepne();
            return;
        }
        if (f == null) {
            _wynik.invoke(null, kod == 200 ? "Nie znaleziono: " + Cel.skroc(_tekst, 30) : bladSieci(kod));
            return;
        }
        var g = f["geometry"] as Dictionary;
        var xy = g["coordinates"] as Array;
        if (_nazwa == null) {
            _nazwa = nazwaOsm(f["properties"] as Dictionary or Null);
        }
        gotowe((xy[1] as Numeric).toDouble(), (xy[0] as Numeric).toDouble());
    }

    function gotowe(la as Double, lo as Double) as Void {
        if (_nazwa != null) {
            _wynik.invoke(Miejsca.dodaj(_nazwa as String, la, lo), null);
            return;
        }
        // bez nazwy: zapisz od razu z tymczasowa, potem sprobuj nazwy z OSM
        var x = Miejsca.dodaj(domyslna(), la, lo);
        trwa = true;
        Communications.makeWebRequest("https://nominatim.openstreetmap.org/reverse",
            {"lat" => la.format("%.6f"), "lon" => lo.format("%.6f"), "format" => "geojson", "zoom" => "18", "accept-language" => "pl"},
            {:method => Communications.HTTP_REQUEST_METHOD_GET,
             :responseType => Communications.HTTP_RESPONSE_CONTENT_TYPE_JSON},
            method(:onNazwa));
        _odwrotne = x;
    }

    private var _odwrotne as Dictionary or Null = null;

    function onNazwa(kod as Number, dane as Dictionary or String or Null) as Void {
        trwa = false;
        var x = _odwrotne as Dictionary;
        var f = cecha(kod, dane);
        if (f != null) {
            var n = nazwaOsm(f["properties"] as Dictionary or Null);
            if (n != null) {
                x = Miejsca.dodaj(n as String, x["la"] as Double, x["lo"] as Double);
            }
        }
        _wynik.invoke(x, null);
    }

    static function cecha(kod as Number, dane as Dictionary or String or Null) as Dictionary or Null {
        if (kod != 200 || !(dane instanceof Dictionary)) {
            return null;
        }
        var f = (dane as Dictionary)["features"];
        if (!(f instanceof Array) || (f as Array).size() == 0) {
            return null;
        }
        return (f as Array)[0] as Dictionary;
    }

    // "Biedronka, Prosta 12" / "Prosta 12, Warszawa"
    static function nazwaOsm(p as Dictionary or Null) as String or Null {
        if (p == null) {
            return null;
        }
        var a = p["address"];
        var ulica = null;
        var miasto = null;
        if (a instanceof Dictionary) {
            var d = a as Dictionary;
            ulica = d["road"] != null ? d["road"] : (d["pedestrian"] != null ? d["pedestrian"] : d["path"]);
            if (ulica != null && d["house_number"] != null) {
                ulica = ulica + " " + d["house_number"];
            }
            miasto = d["city"] != null ? d["city"] : (d["town"] != null ? d["town"] : d["village"]);
        }
        var n = p["name"];
        var w = null;
        if (n instanceof String && (n as String).length() > 0) {
            w = n as String;
            if (ulica != null) {
                w = w + ", " + ulica;
            }
        } else if (ulica != null) {
            w = ulica as String;
            if (miasto != null) {
                w = w + ", " + miasto;
            }
        } else if (p["display_name"] instanceof String) {
            w = p["display_name"] as String;
        }
        return w != null ? Cel.skroc(w as String, 40) : null;
    }

    static function domyslna() as String {
        var i = Gregorian.info(Time.now(), Time.FORMAT_SHORT);
        return Lang.format("Cel $1$.$2$ $3$:$4$", [i.day.format("%02d"), (i.month as Number).format("%02d"),
            i.hour.format("%02d"), i.min.format("%02d")]);
    }
}
