import Toybox.Activity;
import Toybox.ActivityRecording;
import Toybox.Attention;
import Toybox.FitContributor;
import Toybox.Lang;
import Toybox.System;
import Toybox.Time;
import Toybox.Time.Gregorian;

// Fazy treningu
enum {
    FAZA_PRZERWA,   // przerwa / "Get ready": LAP = start serii
    FAZA_SERIA,     // seria trwa: LAP = koniec serii
    FAZA_KONIEC     // wszystko zrobione
}

// Model treningu: kolejnosc serii (z superseriami), przerwy, log dla Trenera, nagrywanie aktywnosci Garmina.
//
// Cwiczenie (z planu Trenera, pola jak w /api/zegarek/silka):
//   "n" nazwa, "s" serie, "r" powt. albo "cs" czas serii [s], "kg", "p" przerwa [s], "i" nr kroku planu,
//   "min" = krok na czas (rozgrzewka/schlodzenie). Dodawane tu: "g" grupa (superseria), "d" zrobione serie.
// Superseria = kolejne cwiczenia z tym samym "g": po serii A od razu B, przerwa dopiero po rundzie
// (przerwa = "p" cwiczenia konczacego runde).
class Trening {
    var planId as Number or Null = null;
    var tytul as String = "Strength";
    var cw as Array<Dictionary> = [];
    var cur as Number = 0;
    var faza as Number = FAZA_PRZERWA;
    var przerwaDo as Number = 0;          // s; 0 = bez odliczania ("Get ready")
    var log as Array<Dictionary> = [];
    var bezNagrywania as Boolean = false; // testy jednostkowe: logika bez sesji Garmina

    private var _sesja as ActivityRecording.Session or Null = null;
    private var _startMs as Number = 0;   // System.getTimer() na starcie fazy
    private var _startSesji as Time.Moment or Null = null;
    private var _nastepnaGrupa as Number = 5000;
    private var _wibrowano as Boolean = false;
    private var _polePowt as FitContributor.Field or Null = null;
    private var _poleKg as FitContributor.Field or Null = null;
    private var _poleCw as FitContributor.Field or Null = null;
    private var _poleSuma as FitContributor.Field or Null = null;

    function initialize(plan as Dictionary) {
        planId = plan["id"] as Number or Null;
        if (plan["t"] != null) {
            tytul = plan["t"] as String;
        }
        var lista = plan["c"] as Array or Null;
        if (lista == null) {
            lista = [] as Array;
        }
        for (var k = 0; k < lista.size(); k++) {
            var c = lista[k] as Dictionary<String, Object or Null>;
            var g = c["g"];
            // superserie z planu: 1..n; pojedyncze dostaja wlasny numer
            c["g"] = g != null ? g : 1000 + k;
            c["d"] = 0;
            if (c["min"] != null) {
                c["s"] = 1;
            } else if (c["s"] == null) {
                c["s"] = 1;
            }
            cw.add(c);
        }
        cur = pierwszaNiezrobiona(0);
        if (cur < 0) {
            faza = FAZA_KONIEC;
            cur = 0;
        }
    }

    // ------------------------------------------------------------ nagrywanie
    function trwa() as Boolean {
        return _sesja != null && (_sesja as ActivityRecording.Session).isRecording();
    }

    function istnieje() as Boolean {
        return _sesja != null;
    }

    function start() as Void {
        if (_sesja == null) {
            var s = ActivityRecording.createSession({
                :name => "Strength",
                :sport => Activity.SPORT_TRAINING,
                :subSport => Activity.SUB_SPORT_STRENGTH_TRAINING
            });
            _polePowt = s.createField("reps", 0, FitContributor.DATA_TYPE_UINT16,
                {:mesgType => FitContributor.MESG_TYPE_LAP, :units => "reps"});
            _poleKg = s.createField("weight", 1, FitContributor.DATA_TYPE_FLOAT,
                {:mesgType => FitContributor.MESG_TYPE_LAP, :units => "kg"});
            _poleCw = s.createField("exercise", 2, FitContributor.DATA_TYPE_UINT8,
                {:mesgType => FitContributor.MESG_TYPE_LAP});
            _poleSuma = s.createField("total_reps", 3, FitContributor.DATA_TYPE_UINT16,
                {:mesgType => FitContributor.MESG_TYPE_SESSION, :units => "reps"});
            _sesja = s;
            _startSesji = Time.now();
            _startMs = System.getTimer();
        }
        (_sesja as ActivityRecording.Session).start();
        wibruj(300);
    }

    function pauza() as Void {
        if (trwa()) {
            (_sesja as ActivityRecording.Session).stop();
            wibruj(300);
        }
    }

    // zapisuje aktywnosc; zwraca log dla Trenera (null, gdy nic nie bylo nagrywane)
    function zapisz() as Dictionary or Null {
        if (_sesja == null) {
            return null;
        }
        var s = _sesja as ActivityRecording.Session;
        if (s.isRecording()) {
            s.stop();
        }
        var suma = 0;
        for (var k = 0; k < log.size(); k++) {
            var r = log[k]["r"];
            if (r != null) {
                suma += r as Number;
            }
        }
        if (_poleSuma != null) {
            (_poleSuma as FitContributor.Field).setData(suma);
        }
        s.save();
        _sesja = null;
        return wynik();
    }

    function odrzuc() as Void {
        if (_sesja != null) {
            var s = _sesja as ActivityRecording.Session;
            if (s.isRecording()) {
                s.stop();
            }
            s.discard();
            _sesja = null;
        }
    }

    function wynik() as Dictionary {
        var u = _startSesji != null ? (_startSesji as Time.Moment).value() : Time.now().value();
        return {"u" => u.toString(), "id" => planId, "start" => iso(_startSesji), "koniec" => iso(Time.now()),
            "t" => tytul, "serie" => log};
    }

    // ------------------------------------------------------------ przebieg
    function biezace() as Dictionary {
        return cw[cur];
    }

    function naCzas(c as Dictionary) as Boolean {
        return c["min"] != null;
    }

    // sekundy od poczatku fazy (seria albo przerwa)
    function sekundyFazy() as Number {
        return (System.getTimer() - _startMs) / 1000;
    }

    // LAP: przerwa -> seria, seria -> nastepna seria / przerwa
    function lap() as Void {
        if ((!trwa() && !bezNagrywania) || faza == FAZA_KONIEC) {
            return;
        }
        if (faza == FAZA_PRZERWA) {
            zapiszPolaLap(0, 0.0, 0);
            nowyLap();
            faza = FAZA_SERIA;
            nowaFaza();
            wibruj(100);
            return;
        }
        // koniec serii
        var c = biezace();
        var dl = sekundyFazy();
        var t0 = (_startSesji != null) ? Time.now().value() - (_startSesji as Time.Moment).value() - dl : 0;
        var wpis = {"x" => cur, "i" => c["i"], "n" => c["n"], "t" => t0, "dt" => dl};
        if (!naCzas(c)) {
            wpis["r"] = c["cs"] != null ? null : c["r"];
            wpis["cs"] = c["cs"] != null ? dl : null;
            wpis["kg"] = c["kg"];
            zapiszPolaLap(c["r"] != null ? c["r"] as Number : 0, c["kg"] != null ? (c["kg"] as Numeric).toFloat() : 0.0, cur + 1);
        } else {
            zapiszPolaLap(0, 0.0, cur + 1);
        }
        log.add(wpis);
        nowyLap();
        c["d"] = (c["d"] as Number) + 1;

        var nast = nastepny(cur);
        if (nast[0] < 0) {
            faza = FAZA_KONIEC;
            wibruj(800);
        } else if (nast[1]) {
            cur = nast[0];                   // superseria: od razu nastepne cwiczenie
            faza = FAZA_SERIA;
            wibruj(150);
        } else {
            przerwaDo = naCzas(c) || c["p"] == null ? 0 : c["p"] as Number;
            cur = nast[0];
            faza = FAZA_PRZERWA;
            wibruj(150);
        }
        nowaFaza();
    }

    // wolane co sekunde przez widok: wibracja na koniec przerwy / czasu serii
    function tik() as Void {
        if (_wibrowano || !trwa()) {
            return;
        }
        var limit = 0;
        if (faza == FAZA_PRZERWA) {
            limit = przerwaDo;
        } else if (faza == FAZA_SERIA) {
            var c = biezace();
            limit = naCzas(c) ? ((c["min"] as Numeric) * 60).toNumber() : (c["cs"] != null ? c["cs"] as Number : 0);
        }
        if (limit > 0 && sekundyFazy() >= limit) {
            _wibrowano = true;
            if (Attention has :vibrate) {
                Attention.vibrate([new Attention.VibeProfile(100, 400), new Attention.VibeProfile(0, 200),
                    new Attention.VibeProfile(100, 400)]);
            }
            if (Attention has :playTone) {
                Attention.playTone(Attention.TONE_TIME_ALERT);
            }
        }
    }

    // [indeks, czyWRundzie]; -1 = koniec treningu
    function nastepny(c as Number) as Array {
        var od = c;
        var g = cw[c]["g"];
        while (od > 0 && cw[od - 1]["g"] == g) {
            od--;
        }
        var doo = c;
        while (doo < cw.size() - 1 && cw[doo + 1]["g"] == g) {
            doo++;
        }
        for (var k = c + 1; k <= doo; k++) {
            if (zostalo(k)) {
                return [k, true];
            }
        }
        for (var k = od; k <= doo; k++) {
            if (zostalo(k)) {
                return [k, false];
            }
        }
        return [pierwszaNiezrobiona(doo + 1), false];
    }

    function zostalo(k as Number) as Boolean {
        return (cw[k]["d"] as Number) < (cw[k]["s"] as Number);
    }

    function pierwszaNiezrobiona(od as Number) as Number {
        for (var k = od; k < cw.size(); k++) {
            if (zostalo(k)) {
                return k;
            }
        }
        for (var k = 0; k < od && k < cw.size(); k++) {
            if (zostalo(k)) {
                return k;
            }
        }
        return -1;
    }

    // czy biezace cwiczenie jest w superserii (i ktore w niej: A1, A2...)
    function wGrupie(k as Number) as Boolean {
        var g = cw[k]["g"];
        return (k > 0 && cw[k - 1]["g"] == g) || (k < cw.size() - 1 && cw[k + 1]["g"] == g);
    }

    // ------------------------------------------------------------ poprawki
    // UP/DOWN: w serii = cel powtorzen, w przerwie / na koncu = ostatnia zrobiona seria
    function zmienPowt(o as Number) as Void {
        if (faza == FAZA_SERIA) {
            var c = biezace();
            if (c["r"] != null) {
                c["r"] = max0((c["r"] as Number) + o);
            }
        } else if (log.size() > 0) {
            var w = log[log.size() - 1];
            if (w["r"] != null) {
                w["r"] = max0((w["r"] as Number) + o);
            }
        }
    }

    // ciezar, ktory edytujemy: w przerwie ostatniej serii (i dalszych serii tego cwiczenia), w serii biezacy
    function ciezarDoEdycji() as Float {
        var kg = null;
        if (faza != FAZA_SERIA && log.size() > 0) {
            kg = log[log.size() - 1]["kg"];
        } else {
            kg = biezace()["kg"];
        }
        return kg != null ? (kg as Numeric).toFloat() : 0.0;
    }

    function ustawCiezar(kg as Float) as Void {
        var v = kg <= 0.0 ? null : kg;
        if (faza != FAZA_SERIA && log.size() > 0) {
            var w = log[log.size() - 1];
            w["kg"] = v;
            cw[w["x"] as Number]["kg"] = v;
        } else {
            biezace()["kg"] = v;
        }
    }

    function dodajSerie() as Void {
        var c = biezace();
        c["s"] = (c["s"] as Number) + 1;
    }

    function pominCwiczenie() as Void {
        var c = biezace();
        c["d"] = c["s"];
        var n = pierwszaNiezrobiona(cur + 1);
        if (n < 0) {
            faza = FAZA_KONIEC;
        } else {
            cur = n;
            faza = FAZA_PRZERWA;
            przerwaDo = 0;
        }
        nowaFaza();
    }

    function moznaPolaczyc() as Boolean {
        // jest nastepne cwiczenie (poza biezaca grupa) i oba to cwiczenia (nie kroki na czas)
        var doo = cur;
        var g = cw[cur]["g"];
        while (doo < cw.size() - 1 && cw[doo + 1]["g"] == g) {
            doo++;
        }
        return doo < cw.size() - 1 && !naCzas(cw[cur]) && !naCzas(cw[doo + 1]);
    }

    // "Link with next": nastepna grupa (albo cwiczenie) dolacza do grupy biezacego
    function polaczZNastepnym() as Void {
        if (!moznaPolaczyc()) {
            return;
        }
        var g = cw[cur]["g"];
        var k = cur;
        while (k < cw.size() - 1 && cw[k + 1]["g"] == g) {
            k++;
        }
        var stara = cw[k + 1]["g"];
        for (var j = k + 1; j < cw.size() && cw[j]["g"] == stara; j++) {
            cw[j]["g"] = g;
        }
    }

    // "Unlink": biezace cwiczenie wychodzi z superserii
    function rozlacz() as Void {
        cw[cur]["g"] = _nastepnaGrupa;
        _nastepnaGrupa++;
    }

    // ------------------------------------------------------------ pomocnicze
    private function nowaFaza() as Void {
        _startMs = System.getTimer();
        _wibrowano = false;
    }

    private function nowyLap() as Void {
        if (trwa()) {
            (_sesja as ActivityRecording.Session).addLap();
        }
    }

    private function zapiszPolaLap(powt as Number, kg as Float, nr as Number) as Void {
        if (_polePowt != null) {
            (_polePowt as FitContributor.Field).setData(powt);
            (_poleKg as FitContributor.Field).setData(kg);
            (_poleCw as FitContributor.Field).setData(nr);
        }
    }

    private function max0(x as Number) as Number {
        return x < 0 ? 0 : x;
    }

    function wibruj(ms as Number) as Void {
        if (Attention has :vibrate) {
            Attention.vibrate([new Attention.VibeProfile(100, ms)]);
        }
    }

    static function iso(m as Time.Moment or Null) as String {
        if (m == null) {
            return "";
        }
        var i = Gregorian.utcInfo(m as Time.Moment, Time.FORMAT_SHORT);
        return Lang.format("$1$-$2$-$3$T$4$:$5$:$6$Z", [i.year, (i.month as Number).format("%02d"),
            i.day.format("%02d"), i.hour.format("%02d"), i.min.format("%02d"), i.sec.format("%02d")]);
    }
}
