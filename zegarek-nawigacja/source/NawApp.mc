import Toybox.Application;
import Toybox.Background;
import Toybox.Lang;
import Toybox.Position;
import Toybox.System;
import Toybox.Time;
import Toybox.Timer;
import Toybox.WatchUi;

// "Nawiguj do": cel z Google Maps / Apple Maps / Waze trafia z telefonu na zegarek lub Edge'a, zapisuje sie
// w pamieci (ulubione, ostatnie - dzialaja bez telefonu) i odpala natywna nawigacje Garmina.
// Odbior: apka otwarta -> co 6 s (ntfy.sh pozwala ~1 zapytanie / 5 s); apka zamknieta -> proces w tle co 5 min i pytanie "otworzyc?".
(:background)
class NawApp extends Application.AppBase {
    var glowny as GlownyView or Null = null;
    var odbior as Odbior or Null = null;
    var status as String or Null = null;
    var poUsunieciu as Boolean = false;
    private var _timer as Timer.Timer or Null = null;
    private var _zTla as String or Null = null;

    function initialize() {
        AppBase.initialize();
    }

    function getServiceDelegate() as [System.ServiceDelegate] {
        return [new Tlo()];
    }

    // proces w tle znalazl nowa wiadomosc na kanale (dziala tez, gdy apka byla zamknieta)
    function onBackgroundData(dane as Application.PersistableType) as Void {
        if (dane instanceof String) {
            _zTla = dane as String;
            if (glowny != null) {
                przetworzZTla();
            }
        }
    }

    (:typecheck(disableBackgroundCheck))
    function przetworzZTla() as Void {
        var t = _zTla;
        _zTla = null;
        if (t == null || (t as String).equals(Application.Storage.getValue("ntfyOst"))) {
            return;
        }
        Odbior.zapamietaj(t as String);
        var o = new Odbior(method(:onOdbior));
        odbior = o;
        o.przetworz(t as String);
    }

    // onStart/onStop wolane sa tez w procesie w tle - tam GPS jest zabroniony, wiec GPS tylko z interfejsem
    private var _ui as Boolean = false;

    (:typecheck(disableBackgroundCheck))
    function onStop(state as Dictionary?) as Void {
        if (!_ui) {
            return;
        }
        if (_timer != null) {
            (_timer as Timer.Timer).stop();
        }
        try {
            Position.enableLocationEvents(Position.LOCATION_DISABLE, method(:onPozycja));
        } catch (e) {
        }
    }

    (:typecheck(disableBackgroundCheck))
    function onPozycja(info as Position.Info) as Void {
        WatchUi.requestUpdate();
    }

    (:typecheck(disableBackgroundCheck))
    function getInitialView() as [Views] or [Views, InputDelegates] {
        // kanal ustawiony -> sprawdzaj w tle co 5 min (Garmin nie pozwala czesciej)
        if (Toybox has :Background) {
            try {
                if (Odbior.kanal().length() > 0) {
                    Background.registerForTemporalEvent(new Time.Duration(5 * 60));
                } else {
                    Background.deleteTemporalEvent();
                }
            } catch (e) {
            }
        }
        _ui = true;
        try {
            Position.enableLocationEvents(Position.LOCATION_CONTINUOUS, method(:onPozycja));
        } catch (e) {
        }
        var v = new GlownyView();
        glowny = v;
        if (_zTla != null) {
            przetworzZTla();
        } else {
            sprawdz();
        }
        _timer = new Timer.Timer();
        (_timer as Timer.Timer).start(method(:tik), 6000, true);
        return [v, new GlownyDelegate(v)];
    }

    (:glance)
    function getGlanceView() as [WatchUi.GlanceView] or [WatchUi.GlanceView, WatchUi.GlanceViewDelegate] or Null {
        return [new Glance()];
    }

    // co 6 s, gdy apka jest otwarta
    (:typecheck(disableBackgroundCheck))
    function tik() as Void {
        if (Odbior.kanal().length() > 0) {
            sprawdz();
        }
    }

    (:typecheck(disableBackgroundCheck))
    function sprawdz() as Void {
        if (odbior != null && (odbior as Odbior).trwa) {
            return;
        }
        var o = new Odbior(method(:onOdbior));
        odbior = o;
        o.sprawdz();
    }

    (:typecheck(disableBackgroundCheck))
    function onOdbior(x as Dictionary or Null, komunikat as String or Null) as Void {
        var stary = status;
        status = komunikat;
        if (x != null) {
            status = null;
            odswiezGlowne();
            pokazCel(x as Dictionary, true);
        } else if (stary != status) {
            WatchUi.requestUpdate();
        }
    }

    // cel wklejony w ustawieniach apki w telefonie / zmieniony kanal
    (:typecheck(disableBackgroundCheck))
    function onSettingsChanged() as Void {
        sprawdz();
        WatchUi.requestUpdate();
    }
}

(:typecheck(disableBackgroundCheck))
function app() as NawApp {
    return Application.getApp() as NawApp;
}
