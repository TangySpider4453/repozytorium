import Toybox.Lang;
import Toybox.Math;
import Toybox.Test;

// Testy parsera celu (.\zbuduj.ps1 -Testy)
(:test)
class TPom {
    static function blisko(c as Dictionary or Null, la as Double, lo as Double, log as Test.Logger, opis as String) as Boolean {
        if (c == null || c["la"] == null) {
            log.error(opis + ": brak wspolrzednych, wynik " + c);
            return false;
        }
        var ok = ((c["la"] as Double) - la).abs() < 0.0005 && ((c["lo"] as Double) - lo).abs() < 0.0005;
        if (!ok) {
            log.error(opis + ": " + c["la"] + "," + c["lo"] + " (oczekiwano " + la + "," + lo + ")");
        }
        return ok;
    }

    static function nazwa(c as Dictionary or Null, n as String or Null, log as Test.Logger, opis as String) as Boolean {
        var w = c != null ? c["n"] : null;
        var ok = (n == null && w == null) || (n != null && w != null && (w as String).equals(n));
        if (!ok) {
            log.error(opis + ": nazwa '" + w + "' (oczekiwano '" + n + "')");
        }
        return ok;
    }
}

(:test)
function testGoogle(log as Test.Logger) as Boolean {
    var c = Cel.parsuj("https://www.google.com/maps/place/Pa%C5%82ac+Kultury+i+Nauki/@52.2318,21.0060,17z/data=!3m1!4b1!4m6!3m5!1s0x0:0x0!8m2!3d52.231838!4d21.005995!16s");
    var ok = TPom.blisko(c, 52.231838d, 21.005995d, log, "google place");
    ok = TPom.nazwa(c, "Pałac Kultury i Nauki", log, "google nazwa") && ok;
    var d = Cel.parsuj("https://www.google.com/maps/dir/?api=1&destination=50.0614%2C19.9366&travelmode=driving");
    ok = TPom.blisko(d, 50.0614d, 19.9366d, log, "google dir") && ok;
    var e = Cel.parsuj("https://maps.google.com/?q=54.3520,18.6466");
    ok = TPom.blisko(e, 54.352d, 18.6466d, log, "google q") && ok;
    // skrocony link z nazwa i adresem (iPhone: Udostepnij) -> zapytanie do OSM
    var f = Cel.parsuj("Biedronka\nul. Prosta 12, 00-850 Warszawa\nhttps://maps.app.goo.gl/AbCdEf123");
    if (f == null || f["q"] == null || (f["q"] as String).find("Prosta 12") == null) {
        log.error("skrocony google: " + f);
        ok = false;
    }
    ok = TPom.nazwa(f, "Biedronka", log, "skrocony nazwa") && ok;
    return ok;
}

(:test)
function testApple(log as Test.Logger) as Boolean {
    var a = Cel.parsuj("https://maps.apple.com/place?coordinate=52.4064,16.9252&name=Stary%20Rynek&address=Pozna%C5%84");
    var ok = TPom.blisko(a, 52.4064d, 16.9252d, log, "apple nowy");
    ok = TPom.nazwa(a, "Stary Rynek", log, "apple nazwa") && ok;
    var b = Cel.parsuj("http://maps.apple.com/?ll=51.1079,17.0385&q=Rynek");
    ok = TPom.blisko(b, 51.1079d, 17.0385d, log, "apple ll") && ok;
    ok = TPom.nazwa(b, "Rynek", log, "apple q") && ok;
    var c = Cel.parsuj("http://maps.apple.com/?address=Marsza%C5%82kowska+1,Warszawa");
    if (c == null || c["q"] == null || (c["q"] as String).find("Marszałkowska") == null) {
        log.error("apple adres: " + c);
        ok = false;
    }
    return ok;
}

(:test)
function testWazeITekst(log as Test.Logger) as Boolean {
    var a = Cel.parsuj("https://ul.waze.com/ul?ll=50.06143%2C19.93658&navigate=yes&zoom=17");
    var ok = TPom.blisko(a, 50.06143d, 19.93658d, log, "waze ll");
    // geohash u2yhvdp = okolice Krakowa (50.06, 19.94)
    var b = Cel.parsuj("Jedź ze mną: https://waze.com/ul/hu2yhvdpyz");
    if (b == null || b["la"] == null || ((b["la"] as Double) - 50.06).abs() > 0.05 || ((b["lo"] as Double) - 19.94).abs() > 0.05) {
        log.error("waze geohash: " + b);
        ok = false;
    }
    var c = Cel.parsuj("Dom | 52.2297, 21.0122");
    ok = TPom.blisko(c, 52.2297d, 21.0122d, log, "tekst") && ok;
    ok = TPom.nazwa(c, "Dom", log, "tekst nazwa") && ok;
    var d = Cel.parsuj("-33.8568 151.2153");
    ok = TPom.blisko(d, -33.8568d, 151.2153d, log, "ujemne") && ok;
    ok = TPom.nazwa(d, null, log, "bez nazwy") && ok;
    // kod pocztowy i numer domu to nie wspolrzedne
    var e = Cel.parsuj("ul. Prosta 12, 00-850 Warszawa");
    if (e == null || e["la"] != null || e["q"] == null) {
        log.error("adres jako wsp: " + e);
        ok = false;
    }
    if (Cel.parsuj("") != null || Cel.parsuj("https://maps.app.goo.gl/x") != null) {
        log.error("pusty / sam skrocony link powinien dac null");
        ok = false;
    }
    return ok;
}

(:test)
function testDystans(log as Test.Logger) as Boolean {
    // Warszawa - Krakow ~252 km
    var d = Cel.dystans(52.2297d, 21.0122d, 50.0614d, 19.9366d);
    var ok = d > 250000 && d < 254000;
    if (!ok) {
        log.error("dystans " + d);
    }
    if (!Cel.dystansTekst(456.0d).equals("450 m") || !Cel.dystansTekst(3240.0d).equals("3.2 km")) {
        log.error("tekst " + Cel.dystansTekst(456.0d) + " / " + Cel.dystansTekst(3240.0d));
        ok = false;
    }
    return ok;
}

// Google na iPhonie: rozwiniety link konczy na stronie zgody (consent.google.com/ml?continue=...)
(:test)
function testGoogleZgoda(log as Test.Logger) as Boolean {
    var t = "https://consent.google.com/ml?continue=https://maps.google.com/maps?q%3DKawiarnia%2BTestowa%2B-%2BNajlepsza%2Bkawa,%2BMarsza%25C5%2582kowska%2B10,%2B00-001%2BWarszawa%26ftid%3D0x0:0x1%26entry%3Dgps&gl=PL&m=0&hl=pl&src=1";
    var c = Cel.parsuj(t);
    var ok = true;
    if (c == null || c["q"] == null || (c["q"] as String).find("Marszałkowska 10") == null) {
        log.error("zgoda q: " + c);
        ok = false;
    }
    ok = TPom.nazwa(c, "Kawiarnia Testowa", log, "zgoda nazwa") && ok;
    var z = Cel.zapytania("Kawiarnia Testowa - Najlepsza kawa, Marszałkowska 10, 00-001 Warszawa");
    if (z.size() != 2 || !(z[1] as String).equals("Marszałkowska 10, 00-001 Warszawa")) {
        log.error("zapytania: " + z);
        ok = false;
    }
    // z danymi wejsciowymi z Apple (tekst) w pierwszej linii
    var a = Cel.parsuj("Stary Rynek
https://maps.apple.com/place?coordinate=52.4064,16.9252&name=Stary%20Rynek");
    ok = TPom.blisko(a, 52.4064d, 16.9252d, log, "apple z tekstem") && ok;
    return ok;
}

// Apple Maps "trasa": cel to destination (adres), nie source (moja pozycja)
(:test)
function testAppleTrasa(log as Test.Logger) as Boolean {
    var c = Cel.parsuj("https://maps.apple.com/directions?destination=Jawornicka,%2060-161%20Pozna%C5%84,%20Polska&mode=driving&source=52.396959,16.753381");
    var ok = true;
    if (c == null || c["la"] != null || c["q"] == null || (c["q"] as String).find("Jawornicka") == null) {
        log.error("apple trasa: " + c);
        ok = false;
    }
    ok = TPom.nazwa(c, "Jawornicka", log, "apple trasa nazwa") && ok;
    var d = Cel.parsuj("https://maps.apple.com/directions?destination=52.40,16.92&source=52.39,16.75");
    ok = TPom.blisko(d, 52.40d, 16.92d, log, "apple trasa wsp") && ok;
    var g = Cel.parsuj("https://www.google.com/maps/dir/?api=1&origin=52.39,16.75&destination=Rynek%2C+Pozna%C5%84");
    if (g == null || g["la"] != null || g["q"] == null) {
        log.error("google trasa: " + g);
        ok = false;
    }
    // kierunek: na wschod = 90 st
    var a = Cel.azymut(52.0d, 16.0d, 52.0d, 17.0d) * 180 / Math.PI;
    if ((a - 90).abs() > 1) {
        log.error("azymut " + a);
        ok = false;
    }
    return ok;
}

// znacznik czasu ze Skrotu (#data) nie psuje celu
(:test)
function testZnacznik(log as Test.Logger) as Boolean {
    var c = Cel.parsuj("Dom | 52.2297, 21.0122\n#10.12.2026, 13:45:12");
    var ok = TPom.blisko(c, 52.2297d, 21.0122d, log, "znacznik linia");
    ok = TPom.nazwa(c, "Dom", log, "znacznik nazwa") && ok;
    var d = Cel.parsuj("https://maps.apple.com/place?coordinate=52.4064,16.9252&name=Rynek #10 gru 2026 13:45");
    ok = TPom.blisko(d, 52.4064d, 16.9252d, log, "znacznik spacja") && ok;
    // sama etykieta Google z data -> zapytanie "Dom" (bez daty)
    var g = Cel.parsuj("https://maps.google.com/maps?q=Dom&ftid=0x1:0x2\n#10.12.2026 13:45");
    if (g == null || g["q"] == null || !(g["q"] as String).equals("Dom")) {
        log.error("google dom: " + g);
        ok = false;
    }
    return ok;
}
