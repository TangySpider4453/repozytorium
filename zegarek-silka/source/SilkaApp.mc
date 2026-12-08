import Toybox.Application;
import Toybox.Lang;
import Toybox.WatchUi;

// Apka silowa na fenixa: szkielet (etap 1).
// START = start / pauza z menu (Resume, Save, Discard), BACK/LAP = nowa seria (okrazenie).
class SilkaApp extends Application.AppBase {
    var sesja as Sesja;

    function initialize() {
        AppBase.initialize();
        sesja = new Sesja();
    }

    function onStop(state as Dictionary?) as Void {
        // apka zamykana w trakcie: nie gub treningu
        sesja.zapisz();
    }

    function getInitialView() as [Views] or [Views, InputDelegates] {
        var view = new MainView(sesja);
        return [view, new MainDelegate(sesja)];
    }
}
