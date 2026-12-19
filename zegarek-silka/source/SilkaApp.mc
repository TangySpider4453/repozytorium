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

    var start as StartView or Null = null;

    function getInitialView() as [Views] or [Views, InputDelegates] {
        var v = new StartView();
        start = v;
        return [v, new StartDelegate(v)];
    }

    // adres / token zmienione w telefonie: przed treningiem pobierz plan od nowa
    function onSettingsChanged() as Void {
        if (start != null && (trening == null || !(trening as Trening).istnieje())) {
            (start as StartView).demo = false;
            (start as StartView).pobierz();
            WatchUi.requestUpdate();
        }
    }
}

function app() as SilkaApp {
    return Application.getApp() as SilkaApp;
}
