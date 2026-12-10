import Toybox.Lang;
import Toybox.Math;
import Toybox.StringUtil;

// Rozpoznawanie celu z tekstu udostepnionego z Google Maps, Apple Maps, Waze albo wpisanego recznie.
// Wynik: {"la"=>Double, "lo"=>Double, "n"=>nazwa or null} albo {"q"=>zapytanie do geokodera, "n"=>...} albo null.
// Bez regexow (Monkey C ich nie ma): zwykle szukanie podciagow i reczne czytanie liczb.
module Cel {
    // kolejnosc = pewnosc: pinezka Google (!3d!4d) jest dokladniejsza niz srodek widoku mapy (@)
    const KLUCZE = ["coordinate=", "destination=", "daddr=", "query=", "q=", "ll=", "sll=", "center=", "@"];
    const GEOHASH = "0123456789bcdefghjkmnpqrstuvwxyz";

    function parsuj(tekst as String or Null) as Dictionary or Null {
        if (tekst == null) {
            return null;
        }
        var t = (tekst as String);
        if (t.length() == 0) {
            return null;
        }
        t = bezZnacznika(t);
        t = rozpakuj(t);
        // trasa: start (source/saddr/origin) to nie cel - wycinamy, zostaje destination
        t = usunParametr(usunParametr(usunParametr(t, "source="), "saddr="), "origin=");
        var dek = odkoduj(t);
        var nazwa = nazwaZ(t, dek);
        var p = wspolrzedne(dek);
        if (p == null) {
            p = waze(t);
        }
        if (p != null) {
            return {"la" => p[0], "lo" => p[1], "n" => nazwa};
        }
        var q = zapytanie(t, dek);
        if (q != null) {
            return {"q" => q, "n" => (nazwa != null ? nazwa : krotka(q as String))};
        }
        return null;
    }

    // Google bez ciasteczek przekierowuje na consent.google.com/ml?continue=<zakodowany prawdziwy link>.
    // Wyciagamy "continue" (raz odkodowany = zwykly link Map) i dopisujemy reszte tekstu (nazwa z Apple itp.).
    function rozpakuj(t as String) as String {
        for (var k = 0; k < 3; k++) {
            var i = t.find("continue=");
            if (i == null || (i > 0 && "?&".find(t.substring(i - 1, i)) == null)) {
                return t;
            }
            var j = i + 9;
            var e = j;
            while (e < t.length() && "&\n ".find(t.substring(e, e + 1)) == null) {
                e++;
            }
            // poczatek linku consent (http...) wycinamy razem z nim
            var start = i;
            while (start > 0 && "\n ".find(t.substring(start - 1, start)) == null) {
                start--;
            }
            var koniec = e;
            while (koniec < t.length() && "\n ".find(t.substring(koniec, koniec + 1)) == null) {
                koniec++;
            }
            t = t.substring(0, start) + odkoduj(t.substring(j, e)) + t.substring(koniec, t.length());
        }
        return t;
    }

    // Skrot dopisuje na koncu "#<data i godzina>", zeby ten sam link wyslany drugi raz byl nowa wiadomoscia.
    // Wszystko od " #" / nowej linii z "#" do konca linii jest pomijane.
    function bezZnacznika(t as String) as String {
        var w = "";
        var linie = podziel(t);
        for (var i = 0; i < linie.size(); i++) {
            var l = linie[i] as String;
            var h = l.find("#");
            // "#" w linku (np. ...#map) zostaje; znacznik to "#" na poczatku linii albo po spacji
            if (h != null && (h == 0 || l.substring(h - 1, h).equals(" "))) {
                l = l.substring(0, h);
            }
            if (Cel.oczysc(l).length() > 0) {
                w = w.length() > 0 ? w + "\n" + l : l;
            }
        }
        return w;
    }

    // usuwa parametr klucz=wartosc (po ? albo &) z tekstu
    function usunParametr(t as String, klucz as String) as String {
        var od = 0;
        while (od < t.length()) {
            var f = t.substring(od, t.length()).find(klucz);
            if (f == null) {
                return t;
            }
            var i = od + f;
            if (i > 0 && "?&".find(t.substring(i - 1, i)) != null) {
                var e = i + klucz.length();
                while (e < t.length() && "&#\n ".find(t.substring(e, e + 1)) == null) {
                    e++;
                }
                t = t.substring(0, i) + t.substring(e, t.length());
                od = i;
            } else {
                od = i + klucz.length();
            }
        }
        return t;
    }

    // "Firma - opis, Ulica 1, Miasto" -> "Firma"
    function krotka(n as String) as String {
        var z = oczysc(n);
        var c = z.find(",");
        if (c != null && c >= 3) {
            z = z.substring(0, c);
        }
        c = z.find(" - ");
        if (c != null && c >= 3) {
            z = z.substring(0, c);
        }
        return skroc(oczysc(z), 40);
    }

    // Kolejne zapytania do OSM: pelne, potem bez poczatkowych czlonow ("Firma, Ulica 1, Miasto" -> "Ulica 1, Miasto"),
    // bo nazwa firmy z Google czesto nie wystepuje w OSM, a adres tak.
    function zapytania(q as String) as Array {
        var w = [q];
        var r = q;
        while (true) {
            var i = r.find(",");
            if (i == null) {
                break;
            }
            r = oczysc(r.substring(i + 1, r.length()));
            if (r.find(",") == null && w.size() > 1) {
                break;  // zostal sam ostatni czlon (np. "60-185 Skorzewo") - za malo
            }
            if (r.length() >= 3) {
                w.add(r);
            }
        }
        return w;
    }

    // ---------- wspolrzedne ----------

    function wspolrzedne(s as String) as Array or Null {
        // Google: ...!3d52.2297!4d21.0122 (ostatnia para = wybrane miejsce)
        var i = ostatnie(s, "!3d");
        if (i != null) {
            var la = liczba(s, i + 3);
            var j = s.substring(i, s.length()).find("!4d");
            if (la != null && j != null) {
                var lo = liczba(s, i + j + 3);
                if (lo != null && dobre(la[0], lo[0])) {
                    return [la[0], lo[0]];
                }
            }
        }
        for (var k = 0; k < KLUCZE.size(); k++) {
            var p = paraPo(s, KLUCZE[k] as String);
            if (p != null) {
                return p;
            }
        }
        return luzne(s);
    }

    // klucz=lat,lon (przecinek po odkodowaniu %2C); kazde wystapienie klucza, pierwsze poprawne
    function paraPo(s as String, klucz as String) as Array or Null {
        var od = 0;
        while (od < s.length()) {
            var f = s.substring(od, s.length()).find(klucz);
            if (f == null) {
                return null;
            }
            var i = od + f + klucz.length();
            // "q=" nie moze byc koncowka innego klucza (np. "daddr=" ma swoj wpis, "sq=" nie istnieje, ale "faq=" itp.)
            var poczatekOk = true;
            if (klucz.length() > 1 && od + f > 0) {
                var przed = s.substring(od + f - 1, od + f);
                poczatekOk = przed.equals("?") || przed.equals("&") || przed.equals("/") || przed.equals(" ") || przed.equals("\n");
            }
            if (poczatekOk) {
                var p = paraOd(s, i);
                if (p != null) {
                    return p;
                }
            }
            od = i;
        }
        return null;
    }

    // "52.1, 21.2" / "52.1,21.2" / "52.1 21.2" od pozycji i
    function paraOd(s as String, i as Number) as Array or Null {
        var a = liczba(s, i);
        if (a == null) {
            return null;
        }
        var j = a[1] as Number;
        var przecinek = false;
        while (j < s.length()) {
            var c = s.substring(j, j + 1);
            if (c.equals(",")) {
                if (przecinek) {
                    break;
                }
                przecinek = true;
            } else if (!c.equals(" ")) {
                break;
            }
            j++;
        }
        if (j == a[1]) {
            return null;
        }
        var b = liczba(s, j);
        if (b == null || !dobre(a[0], b[0])) {
            return null;
        }
        return [a[0], b[0]];
    }

    // para liczb z kropka dziesietna gdziekolwiek w tekscie ("52.2297, 21.0122")
    function luzne(s as String) as Array or Null {
        var n = s.length();
        for (var i = 0; i < n; i++) {
            var c = s.substring(i, i + 1);
            if (cyfra(c) || c.equals("-")) {
                if (i > 0 && (cyfra(s.substring(i - 1, i)) || s.substring(i - 1, i).equals("."))) {
                    continue;
                }
                var p = paraOd(s, i);
                if (p != null && maKropke(s, i)) {
                    return p;
                }
            }
        }
        return null;
    }

    function maKropke(s as String, i as Number) as Boolean {
        var a = liczba(s, i);
        return a != null && s.substring(i, a[1] as Number).find(".") != null;
    }

    // liczba ze znakiem od pozycji i: [Double, indeks za liczba] albo null
    function liczba(s as String, i as Number) as Array or Null {
        var n = s.length();
        var j = i;
        if (j < n && (s.substring(j, j + 1).equals("-") || s.substring(j, j + 1).equals("+"))) {
            j++;
        }
        var cyfry = 0;
        var kropka = false;
        while (j < n) {
            var c = s.substring(j, j + 1);
            if (cyfra(c)) {
                cyfry++;
            } else if (c.equals(".") && !kropka) {
                kropka = true;
            } else {
                break;
            }
            j++;
        }
        if (cyfry == 0) {
            return null;
        }
        var v = s.substring(i, j).toDouble();
        if (v == null) {
            return null;
        }
        return [v, j];
    }

    function cyfra(c as String) as Boolean {
        return "0123456789".find(c) != null && c.length() == 1;
    }

    function dobre(la as Double, lo as Double) as Boolean {
        return la >= -90 && la <= 90 && lo >= -180 && lo <= 180 && !(la == 0 && lo == 0);
    }

    function ostatnie(s as String, co as String) as Number or Null {
        var wynik = null;
        var od = 0;
        while (true) {
            var f = s.substring(od, s.length()).find(co);
            if (f == null) {
                return wynik;
            }
            wynik = od + f;
            od = od + f + co.length();
        }
        return wynik;
    }

    // Waze: https://waze.com/ul/hu3qcxyz  (h + geohash)
    function waze(s as String) as Array or Null {
        var i = s.find("/ul/h");
        if (i == null) {
            return null;
        }
        var j = i + 5;
        var h = "";
        while (j < s.length()) {
            var c = s.substring(j, j + 1);
            if (GEOHASH.find(c) == null) {
                break;
            }
            h += c;
            j++;
        }
        if (h.length() < 5) {
            return null;
        }
        return geohash(h);
    }

    function geohash(h as String) as Array {
        var la0 = -90.0d, la1 = 90.0d, lo0 = -180.0d, lo1 = 180.0d;
        var parzysty = true;
        for (var i = 0; i < h.length(); i++) {
            var v = GEOHASH.find(h.substring(i, i + 1)) as Number;
            for (var b = 4; b >= 0; b--) {
                var bit = (v >> b) & 1;
                if (parzysty) {
                    var m = (lo0 + lo1) / 2;
                    if (bit == 1) { lo0 = m; } else { lo1 = m; }
                } else {
                    var m2 = (la0 + la1) / 2;
                    if (bit == 1) { la0 = m2; } else { la1 = m2; }
                }
                parzysty = !parzysty;
            }
        }
        return [(la0 + la1) / 2, (lo0 + lo1) / 2];
    }

    // ---------- nazwa i zapytanie ----------

    function nazwaZ(t as String, dek as String) as String or Null {
        // Google: /maps/place/Nazwa+Miejsca/@...
        var n = segmentD(t, "/place/");
        if (n == null) {
            n = parametrD(t, "name=");
        }
        if (n == null) {
            var q = parametrD(t, "q=");
            if (q != null && luzne(q) == null) {
                n = q;
            }
        }
        if (n == null) {
            n = linia(t);
        }
        if (n == null) {
            return null;
        }
        return krotka(n as String);
    }

    // do geokodera, gdy w tekscie nie ma wspolrzednych (np. skrocony link Google z nazwa i adresem w tresci)
    function zapytanie(t as String, dek as String) as String or Null {
        var q = parametrD(t, "address=");
        if (q == null) {
            q = parametrD(t, "daddr=");
        }
        if (q == null) {
            q = parametrD(t, "destination=");
        }
        if (q == null) {
            q = parametrD(t, "q=");
        }
        if (q == null) {
            q = segmentD(t, "/place/");
        }
        if (q == null) {
            q = segmentD(t, "/search/");
        }
        if (q == null) {
            // tekst bez linkow: wszystkie linie poza adresami www (nazwa + adres)
            var w = "";
            var linie = podziel(t);
            for (var i = 0; i < linie.size(); i++) {
                var l = oczysc(linie[i] as String);
                if (l.length() > 0 && l.find("http") == null && l.find("www.") == null) {
                    w = w.length() > 0 ? w + ", " + l : l;
                }
            }
            q = w.length() > 0 ? w : null;
        }
        if (q == null) {
            return null;
        }
        var z = oczysc(q as String);
        return z.length() >= 3 ? skroc(z, 120) : null;
    }

    function parametrD(t as String, klucz as String) as String or Null {
        var v = parametr(t, klucz);
        return v != null ? odkoduj(v as String) : null;
    }

    function segmentD(t as String, znacznik as String) as String or Null {
        var v = segment(t, znacznik);
        return v != null ? odkoduj(v as String) : null;
    }

    function parametr(s as String, klucz as String) as String or Null {
        var od = 0;
        while (od < s.length()) {
            var f = s.substring(od, s.length()).find(klucz);
            if (f == null) {
                return null;
            }
            var i = od + f;
            var ok = i == 0 || "?&".find(s.substring(i - 1, i)) != null;
            if (ok) {
                var j = i + klucz.length();
                var k = j;
                while (k < s.length() && "&#\n ".find(s.substring(k, k + 1)) == null) {
                    k++;
                }
                var v = s.substring(j, k);
                return v.length() > 0 ? v : null;
            }
            od = i + klucz.length();
        }
        return null;
    }

    function segment(s as String, znacznik as String) as String or Null {
        var i = s.find(znacznik);
        if (i == null) {
            return null;
        }
        var j = i + znacznik.length();
        var k = j;
        while (k < s.length() && "/?&#\n".find(s.substring(k, k + 1)) == null) {
            k++;
        }
        var v = s.substring(j, k);
        return (v.length() > 0 && !v.substring(0, 1).equals("@")) ? v : null;
    }

    // pierwsza linia tekstu, ktora nie jest linkiem ani samymi wspolrzednymi
    function linia(t as String) as String or Null {
        var linie = podziel(t);
        for (var i = 0; i < linie.size(); i++) {
            var l = oczysc(linie[i] as String);
            if (l.length() > 0 && l.find("http") == null && l.find("www.") == null && luzne(l) == null) {
                return l;
            }
        }
        return null;
    }

    function podziel(t as String) as Array {
        var wynik = [];
        var od = 0;
        var tt = zamien(t, "|", "\n");
        while (od <= tt.length()) {
            var f = tt.substring(od, tt.length()).find("\n");
            if (f == null) {
                wynik.add(tt.substring(od, tt.length()));
                break;
            }
            wynik.add(tt.substring(od, od + f));
            od = od + f + 1;
        }
        return wynik;
    }

    function zamien(s as String, co as String, na as String) as String {
        var w = "";
        var od = 0;
        while (true) {
            var f = s.substring(od, s.length()).find(co);
            if (f == null) {
                return w + s.substring(od, s.length());
            }
            w += s.substring(od, od + f) + na;
            od = od + f + co.length();
        }
        return w;
    }

    function oczysc(s as String) as String {
        var t = zamien(zamien(zamien(s, "+", " "), "\r", ""), "\t", " ");
        while (t.length() > 0 && " ,-:\"".find(t.substring(0, 1)) != null) {
            t = t.substring(1, t.length());
        }
        while (t.length() > 0 && " ,-:\"".find(t.substring(t.length() - 1, t.length())) != null) {
            t = t.substring(0, t.length() - 1);
        }
        return t;
    }

    function skroc(s as String, n as Number) as String {
        return s.length() > n ? s.substring(0, n) : s;
    }

    // %XX (UTF-8) -> znaki; "+" zostaje (zamieniany na spacje dopiero w nazwach, bo w liczbach to znak)
    function odkoduj(s as String) as String {
        if (s.find("%") == null) {
            return s;
        }
        var b = StringUtil.convertEncodedString(s, {
            :fromRepresentation => StringUtil.REPRESENTATION_STRING_PLAIN_TEXT,
            :toRepresentation => StringUtil.REPRESENTATION_BYTE_ARRAY
        }) as ByteArray;
        var w = []b;
        var i = 0;
        var n = b.size();
        while (i < n) {
            var c = b[i];
            if (c == 37 && i + 2 < n) {
                var h = hex(b[i + 1]) * 16 + hex(b[i + 2]);
                if (hex(b[i + 1]) >= 0 && hex(b[i + 2]) >= 0) {
                    w.add(h);
                    i += 3;
                    continue;
                }
            }
            w.add(c);
            i++;
        }
        var z = StringUtil.convertEncodedString(w, {
            :fromRepresentation => StringUtil.REPRESENTATION_BYTE_ARRAY,
            :toRepresentation => StringUtil.REPRESENTATION_STRING_PLAIN_TEXT
        });
        return z instanceof String ? z as String : s;
    }

    function hex(c as Number) as Number {
        if (c >= 48 && c <= 57) { return c - 48; }
        if (c >= 65 && c <= 70) { return c - 55; }
        if (c >= 97 && c <= 102) { return c - 87; }
        return -100;
    }

    // ---------- odleglosc i kierunek ----------

    // azymut z punktu 1 do 2 w radianach (0 = polnoc, zgodnie z zegarem)
    function azymut(la1 as Double, lo1 as Double, la2 as Double, lo2 as Double) as Double {
        var r = Math.PI / 180;
        var y = Math.sin((lo2 - lo1) * r) * Math.cos(la2 * r);
        var x = Math.cos(la1 * r) * Math.sin(la2 * r) - Math.sin(la1 * r) * Math.cos(la2 * r) * Math.cos((lo2 - lo1) * r);
        return Math.atan2(y, x).toDouble();
    }

    // metry po kole wielkim
    function dystans(la1 as Double, lo1 as Double, la2 as Double, lo2 as Double) as Double {
        var r = Math.PI / 180;
        var dla = (la2 - la1) * r;
        var dlo = (lo2 - lo1) * r;
        var a = Math.sin(dla / 2) * Math.sin(dla / 2) + Math.cos(la1 * r) * Math.cos(la2 * r) * Math.sin(dlo / 2) * Math.sin(dlo / 2);
        return 6371000.0d * 2 * Math.atan2(Math.sqrt(a), Math.sqrt(1 - a));
    }

    function dystansTekst(m as Double) as String {
        if (m < 1000) {
            return (m.toNumber() / 10 * 10).toString() + " m";
        }
        if (m < 100000) {
            return (m / 1000).format("%.1f") + " km";
        }
        return (m / 1000).toNumber().toString() + " km";
    }
}
