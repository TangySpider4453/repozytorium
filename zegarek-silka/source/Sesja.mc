import Toybox.Activity;
import Toybox.ActivityRecording;
import Toybox.Attention;
import Toybox.Lang;
import Toybox.Time;

// Nagrywanie aktywnosci Garmina: "trening silowy", okrazenie (lap) = seria.
class Sesja {
    private var _sesja as ActivityRecording.Session or Null;
    var seria as Number = 0;

    function initialize() {
    }

    function trwa() as Boolean {
        return _sesja != null && _sesja.isRecording();
    }

    function istnieje() as Boolean {
        return _sesja != null;
    }

    function start() as Void {
        if (_sesja == null) {
            _sesja = ActivityRecording.createSession({
                :name => "Silka",
                :sport => Activity.SPORT_TRAINING,
                :subSport => Activity.SUB_SPORT_STRENGTH_TRAINING
            });
            seria = 1;
        }
        _sesja.start();
        wibruj(300);
    }

    function pauza() as Void {
        if (trwa()) {
            _sesja.stop();
            wibruj(300);
        }
    }

    // BACK/LAP: koniec serii -> nowe okrazenie
    function nastepnaSeria() as Void {
        if (trwa()) {
            _sesja.addLap();
            seria += 1;
            wibruj(150);
        }
    }

    function zapisz() as Void {
        if (_sesja != null) {
            if (_sesja.isRecording()) {
                _sesja.stop();
            }
            _sesja.save();
            _sesja = null;
        }
    }

    function odrzuc() as Void {
        if (_sesja != null) {
            if (_sesja.isRecording()) {
                _sesja.stop();
            }
            _sesja.discard();
            _sesja = null;
        }
    }

    private function wibruj(ms as Number) as Void {
        if (Attention has :vibrate) {
            Attention.vibrate([new Attention.VibeProfile(100, ms)]);
        }
    }
}
