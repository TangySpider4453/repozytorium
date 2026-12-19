import Toybox.Application;
import Toybox.Background;
import Toybox.Communications;
import Toybox.Lang;
import Toybox.System;

// Proces w tle (co 5 min, takze gdy apka jest zamknieta): pobiera ostatnia wiadomosc z kanalu ntfy.
// Nowa -> pytanie na zegarku "Nowy cel - otworzyc?" i tekst do apki (onBackgroundData).
// Malo pamieci w tle (Edge: 32 KB), wiec bez parsowania - tylko porownanie z ostatnio przetworzona.
(:background)
class Tlo extends System.ServiceDelegate {
    function initialize() {
        ServiceDelegate.initialize();
    }

    function wlasciwosc(k as String) as String {
        var v = null;
        try {
            v = Application.Properties.getValue(k);
        } catch (e) {
        }
        return v instanceof String ? v as String : "";
    }

    // wylaczone: zostaje tylko, zeby zdarzenie zarejestrowane przez starsza wersje nie wywalilo apki
    function onTemporalEvent() as Void {
        Background.exit(null);
    }

    function onTemporalEventStare() as Void {
        var k = wlasciwosc("kanal");
        var i = k.find("/");
        while (i != null) {
            k = k.substring(i + 1, k.length());
            i = k.find("/");
        }
        if (k.length() == 0) {
            Background.exit(null);
            return;
        }
        var s = wlasciwosc("serwer");
        if (s.length() == 0) {
            s = "https://ntfy.sh";
        }
        Communications.makeWebRequest(s + "/" + k + "/raw", {"poll" => "1", "since" => "latest"}, {
            :method => Communications.HTTP_REQUEST_METHOD_GET,
            :responseType => Communications.HTTP_RESPONSE_CONTENT_TYPE_TEXT_PLAIN
        }, method(:onKanal));
    }

    function onKanal(kod as Number, dane as Dictionary or String or Null) as Void {
        if (kod != 200 || !(dane instanceof String)) {
            Background.exit(null);
            return;
        }
        var t = dane as String;
        // obciecie bialych znakow z konca (ntfy dodaje \n)
        while (t.length() > 0 && " \n\r".find(t.substring(t.length() - 1, t.length())) != null) {
            t = t.substring(0, t.length() - 1);
        }
        var ost = wlasciwosc("ost");
        var krotki = t.length() > 200 ? t.substring(0, 200) : t;
        if (t.length() == 0 || krotki.equals(ost)) {
            Background.exit(null);
            return;
        }
        // dane do apki: max ~8 KB, link z Map miesci sie z zapasem
        Background.exit(t.length() > 2000 ? t.substring(0, 2000) : t);
    }
}
