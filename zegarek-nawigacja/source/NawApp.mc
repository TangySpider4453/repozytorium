import Toybox.Application;
import Toybox.Lang;
import Toybox.Position;
import Toybox.WatchUi;

// "Nawiguj do": cel z Google Maps / Apple Maps / Waze trafia z telefonu na zegarek lub Edge'a, zapisuje sie
// w pamieci (ulubione, ostatnie - dzialaja bez telefonu) i odpala natywna nawigacje Garmina (mapy Garmina/OSM,
// wybor aktywnosci: bieg, rower, marsz...). Bez wlasnego serwera.
class NawApp extends Application.AppBase {
    var menu as GlownyMenu or Null = null;
    var odbior as Odbior or Null = null;
    var status as String or Null = null;

    function initialize() {
        AppBase.initialize();
    }

    function onStart(state as Dictionary?) as Void {
        // jedna pozycja GPS do odleglosci na liscie i "Zapisz to miejsce"
        try {
            Position.enableLocationEvents(Position.LOCATION_ONE_SHOT, method(:onPozycja));
        } catch (e) {
        }
    }

    function onStop(state as Dictionary?) as Void {
        try {
            Position.enableLocationEvents(Position.LOCATION_DISABLE, method(:onPozycja));
        } catch (e) {
        }
    }

    function onPozycja(info as Position.Info) as Void {
        if (menu != null) {
            (menu as GlownyMenu).odswiez();
        }
        WatchUi.requestUpdate();
    }

    function getInitialView() as [Views] or [Views, InputDelegates] {
        var m = new GlownyMenu();
        menu = m;
        sprawdz();
        return [m, new GlownyDelegate(m)];
    }

    // nowy cel z ustawien albo z kanalu
    function sprawdz() as Void {
        if (odbior != null && (odbior as Odbior).trwa) {
            return;
        }
        var o = new Odbior(method(:onOdbior));
        odbior = o;
        status = Odbior.kanal().length() > 0 ? "sprawdzam…" : null;
        o.sprawdz();
    }

    function onOdbior(x as Dictionary or Null, komunikat as String or Null) as Void {
        status = komunikat;
        if (menu != null) {
            (menu as GlownyMenu).odswiez();
        }
        if (x != null) {
            WatchUi.pushView(new MiejsceMenu(x as Dictionary, true), new MiejsceDelegate(x as Dictionary), WatchUi.SLIDE_LEFT);
        }
        WatchUi.requestUpdate();
    }

    // cel wklejony w ustawieniach apki w telefonie
    function onSettingsChanged() as Void {
        sprawdz();
    }
}

function app() as NawApp {
    return Application.getApp() as NawApp;
}
