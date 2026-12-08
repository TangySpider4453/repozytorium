import Toybox.Application;
import Toybox.Lang;
import Toybox.WatchUi;

// Apka silowa na fenixa (MVP, etap 3): plan z Trenera, serie, przerwy, superserie, nagrywanie, log do Trenera.
class SilkaApp extends Application.AppBase {
    var trening as Trening or Null = null;

    function initialize() {
        AppBase.initialize();
    }

    function onStop(state as Dictionary?) as Void {
        // apka zamykana w trakcie: zapisz aktywnosc i log (pojdzie przy nastepnym starcie)
        if (trening != null && (trening as Trening).istnieje()) {
            var w = (trening as Trening).zapisz();
            if (w != null) {
                Siec.doKolejki(w);
            }
        }
    }

    function getInitialView() as [Views] or [Views, InputDelegates] {
        var v = new StartView();
        return [v, new StartDelegate(v)];
    }
}

function app() as SilkaApp {
    return Application.getApp() as SilkaApp;
}
