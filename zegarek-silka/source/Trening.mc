import Toybox.Activity;
import Toybox.ActivityRecording;
import Toybox.Attention;
import Toybox.FitContributor;
import Toybox.Application;
import Toybox.Lang;
import Toybox.Sensor;
import Toybox.System;
import Toybox.Time;
import Toybox.Time.Gregorian;
import Toybox.Timer;
import Toybox.WatchUi;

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
// Superseria = kolejne cwiczenia z tym samym "g": po serii A krotkie przejscie (PRZEJSCIE s) na B, pelna przerwa
// dopiero po rundzie (przerwa = "p" cwiczenia konczacego runde).
// Koniec przerwy: 15 s przed = krotka wibracja + bip, 10 s = dwie krotkie + bip bip, 0 = mocna wibracja i seria
// startuje sama. Czasy w logu z dokladnoscia do ms (System.getTimer), liczone od startu nagrywania.
const PRZEJSCIE = 20;                     // s miedzy cwiczeniami superserii

class Trening {

    var planId as Number or Null = null;
    var tytul as String = "Siłownia";
    var cw as Array<Dictionary> = [];
    var cur as Number = 0;
    var faza as Number = FAZA_PRZERWA;
    var przerwaDo as Number = 0;          // s; 0 = bez odliczania ("Get ready")
    var przejscie as Boolean = false;     // przerwa = przejscie miedzy cwiczeniami superserii
    var log as Array<Dictionary> = [];
    var bezNagrywania as Boolean = false; // testy jednostkowe: logika bez sesji Garmina
    var licznik as LicznikPowtorzen = new LicznikPowtorzen();
    var pytanieRir as Number = -1;        // nr wpisu w logu, o ktory zapytac "ile jeszcze?" (-1 = nie)
    var pytajRir as Boolean = true;       // ustawienia (Storage): pytanie o RIR, surowe dane do Trenera
    var debug as Boolean = false;
    var poZmianie as Method or Null = null; // widok na wierzchu (edytor), gdy seria wystartuje sama

    private var _czujnik as Boolean = false;
    private var _surowe as Array<Array<Number>> = [[], [], []];
    private var _czekaSurowe as Dictionary or Null = null;

    private var _sesja as ActivityRecording.Session or Null = null;
    private var _startMs as Number = 0;   // System.getTimer() na starcie fazy
    private var _startSesji as Time.Moment or Null = null;
    private var _nastepnaGrupa as Number = 5000;
    private var _wibrowano as Boolean = false;
    private var _t0Ms as Number = 0;      // System.getTimer() na starcie nagrywania
    private var _timer as Timer.Timer or Null = null;
    private var _sygnal as Number = 0;    // 0 nic, 1 po sygnale 15 s, 2 po sygnale 10 s
    private var _przerwaS as Double or Null = null;   // faktyczna przerwa przed biezaca seria [s]
    private var _hrSuma as Number = 0;
    private var _hrN as Number = 0;
    private var _hrMax as Number = 0;
    private var _polePowt as FitContributor.Field or Null = null;
    private var _poleKg as FitContributor.Field or Null = null;
    private var _poleCw as FitContributor.Field or Null = null;
    private var _poleSuma as FitContributor.Field or Null = null;
    private var _poleRir as FitContributor.Field or Null = null;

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
        var u = Application.Storage.getValue("pytaj_rir");
        pytajRir = u == null ? true : u as Boolean;
        u = Application.Storage.getValue("debug");
        debug = u == null ? false : u as Boolean;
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
            _poleRir = s.createField("rir_est", 4, FitContributor.DATA_TYPE_UINT8,
                {:mesgType => FitContributor.MESG_TYPE_LAP});
            _sesja = s;
            _startSesji = Time.now();
            _startMs = System.getTimer();
            _t0Ms = _startMs;
        }
        (_sesja as ActivityRecording.Session).start();
        if (_timer == null) {
            _timer = new Timer.Timer();
            (_timer as Timer.Timer).start(method(:tik), 500, true);
        }
        wlaczCzujnik();
        wibruj(300);
    }

    // ------------------------------------------------------------ akcelerometr (25 Hz, tylko w trakcie serii)
    function wlaczCzujnik() as Void {
        if (_czujnik || !(Sensor has :registerSensorDataListener)) {
            return;
        }
        try {
            Sensor.registerSensorDataListener(method(:daneCzujnika), {
                :period => 1,
                :accelerometer => {:enabled => true, :sampleRate => LicznikPowtorzen.HZ}
            });
            _czujnik = true;
        } catch (e) {
            _czujnik = false;
        }
    }

    function wylaczCzujnik() as Void {
        if (_czujnik) {
            Sensor.unregisterSensorDataListener();
            _czujnik = false;
        }
    }

    function daneCzujnika(d as Sensor.SensorData) as Void {
        var a = d.accelerometerData;
        if (a == null || faza != FAZA_SERIA || naCzas(biezace())) {
            return;
        }
        var x = a.x as Array<Number>;
        var y = a.y as Array<Number>;
        var z = a.z as Array<Number>;
        if (x == null || y == null || z == null) {
            return;
        }
        licznik.dodaj(x, y, z);
        if (debug && _surowe[0].size() < 3000) {      // max 2 min serii
            _surowe[0].addAll(x);
            _surowe[1].addAll(y);
            _surowe[2].addAll(z);
        }
    }

    // czy powtorzenia tego cwiczenia liczy akcelerometr (wylaczane recznie np. dla maszyn na nogi)
    function auto(c as Dictionary) as Boolean {
        if (naCzas(c) || c["cs"] != null) {
            return false;
        }
        var r = Application.Storage.getValue("reczne") as Dictionary or Null;
        return r == null || r[c["n"]] == null;
    }

    function przelaczAuto() as Void {
        var c = biezace();
        var r = Application.Storage.getValue("reczne") as Dictionary or Null;
        if (r == null) {
            r = {};
        }
        if (r[c["n"]] == null) {
            r[c["n"]] = true;
        } else {
            r.remove(c["n"]);
        }
        Application.Storage.setValue("reczne", r);
    }

    function przelaczPytajRir() as Void {
        pytajRir = !pytajRir;
        Application.Storage.setValue("pytaj_rir", pytajRir);
    }

    function przelaczDebug() as Void {
        debug = !debug;
        Application.Storage.setValue("debug", debug);
    }

    // odpowiedz na "ile jeszcze?": do logu + para do kalibracji modelu RIR tego cwiczenia
    function ustawRir(nr as Number, rir as Number) as Void {
        if (nr < 0 || nr >= log.size()) {
            return;
        }
        var w = log[nr];
        w["rir"] = rir;
        var f = w["f"] as Dictionary or Null;
        if (f != null && f["vl"] != null) {
            Rir.zapamietaj(w["n"] as String, f["vl"] as Float, rir);
        }
    }

    // surowe dane serii (tryb debug) ida do Trenera, gdy zaczyna sie nastepna seria (powt. juz poprawione)
    private function wyslijSurowe() as Void {
        var s = _czekaSurowe;
        _czekaSurowe = null;
        if (s == null || !Siec.skonfigurowane()) {
            return;
        }
        var nr = s["x"] as Number;
        if (nr < log.size()) {
            s["r"] = log[nr]["r"];
            s["rir"] = log[nr]["rir"];
        }
        Siec.wyslijSurowe(s);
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
        zatrzymajTimer();
        wylaczCzujnik();
        wyslijSurowe();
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
            zatrzymajTimer();
            wylaczCzujnik();
        }
    }

    private function zatrzymajTimer() as Void {
        if (_timer != null) {
            (_timer as Timer.Timer).stop();
            _timer = null;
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
            zapiszPolaLap(0, 0.0, 0, 255);
            nowyLap();
            wyslijSurowe();
            _przerwaS = log.size() > 0 ? sekundy(System.getTimer() - _startMs) : null;
            var auto = _sygnal == 3;                 // start z konca przerwy: mocna wibracja juz byla
            faza = FAZA_SERIA;
            przejscie = false;
            nowaFaza();
            if (!auto) {
                wibruj(100);
            }
            return;
        }
        // koniec serii: czasy z dokladnoscia do ms od startu nagrywania
        var c = biezace();
        var teraz = System.getTimer();
        var dl = sekundy(teraz - _startMs);
        var wpis = {"x" => cur, "i" => c["i"], "n" => c["n"], "t" => sekundy(_startMs - _t0Ms), "dt" => dl};
        if (_przerwaS != null) {
            wpis["pr"] = _przerwaS;
        }
        if (_hrN > 0) {
            wpis["hr"] = _hrSuma / _hrN;
            wpis["hrx"] = _hrMax;
        }
        pytanieRir = -1;
        if (!naCzas(c)) {
            var powt = c["r"];
            if (c["cs"] != null) {
                powt = null;
                wpis["cs"] = ((teraz - _startMs + 500) / 1000).toNumber();
            } else {
                // akcelerometr: liczy, gdy wykryl >= 2 powt.; inaczej (maszyny, brak ruchu nadgarstka) cel z planu
                var ra = licznik.liczba();
                wpis["ra"] = ra;
                if (auto(c) && ra >= 2) {
                    powt = ra;
                }
                var f = licznik.cechy();
                if (f != null) {
                    wpis["f"] = f;
                    var re = Rir.szacuj(c["n"] as String, f);
                    if (re != null) {
                        wpis["re"] = re;
                    }
                }
            }
            wpis["r"] = powt;
            wpis["kg"] = c["kg"];
            zapiszPolaLap(powt != null ? powt as Number : 0, c["kg"] != null ? (c["kg"] as Numeric).toFloat() : 0.0,
                cur + 1, wpis["re"] != null ? wpis["re"] as Number : 255);
            if (debug && licznik.n > 0) {
                _czekaSurowe = {"u" => wynik()["u"], "x" => log.size(), "n" => c["n"], "hz" => LicznikPowtorzen.HZ,
                    "ra" => licznik.liczba(), "cel" => c["r"], "ax" => _surowe[0], "ay" => _surowe[1], "az" => _surowe[2]};
            }
        } else {
            zapiszPolaLap(0, 0.0, cur + 1, 255);
        }
        log.add(wpis);
        nowyLap();
        c["d"] = (c["d"] as Number) + 1;

        // "ile jeszcze?": dopoki model RIR tego cwiczenia sie uczy po kazdej serii, potem kontrolnie po ostatniej
        if (pytajRir && wpis["r"] != null && Rir.pytac(c["n"] as String, !zostalo(cur))) {
            pytanieRir = log.size() - 1;
        }
        var nast = nastepny(cur);
        if (nast[0] < 0) {
            faza = FAZA_KONIEC;
            wibruj(800);
        } else {
            przejscie = nast[1] as Boolean;  // superseria: krotkie przejscie na nastepne cwiczenie
            przerwaDo = przejscie ? PRZEJSCIE : (naCzas(c) || c["p"] == null ? 0 : c["p"] as Number);
            cur = nast[0];
            faza = FAZA_PRZERWA;
            wibruj(150);
        }
        nowaFaza();
    }

    // co 0,5 s (timer od start()): sygnaly konca przerwy, automatyczny start serii, tetno w serii, odswiezenie ekranu
    function tik() as Void {
        if (trwa()) {
            if (faza == FAZA_PRZERWA && przerwaDo > 0) {
                var zostalo = przerwaDo * 1000 - (System.getTimer() - _startMs);
                if (zostalo <= 0) {
                    _sygnal = 3;
                    sygnal(3);
                    lap();                                   // przerwa minela: seria startuje sama
                    if (poZmianie != null) {
                        (poZmianie as Method).invoke();
                    }
                } else if (zostalo <= 10000 && _sygnal < 2 && przerwaDo > 10) {
                    _sygnal = 2;
                    sygnal(2);
                } else if (zostalo <= 15000 && _sygnal < 1 && przerwaDo > 15 && !przejscie) {
                    _sygnal = 1;
                    sygnal(1);
                }
            } else if (faza == FAZA_SERIA) {
                var info = Activity.getActivityInfo();
                var hr = info != null ? info.currentHeartRate : null;
                if (hr != null && hr > 0) {
                    _hrSuma += hr;
                    _hrN++;
                    if (hr > _hrMax) {
                        _hrMax = hr;
                    }
                }
                var c = biezace();
                var limit = naCzas(c) ? ((c["min"] as Numeric) * 60).toNumber() : (c["cs"] != null ? c["cs"] as Number : 0);
                if (!_wibrowano && limit > 0 && sekundyFazy() >= limit) {
                    _wibrowano = true;
                    sygnal(3);
                }
            }
        }
        WatchUi.requestUpdate();
    }

    // 1: krotka wibracja + bip, 2: dwie krotkie + bip bip, 3: mocna dluga wibracja
    function sygnal(n as Number) as Void {
        if (Attention has :vibrate) {
            var v = n == 3 ? [new Attention.VibeProfile(100, 900)]
                : (n == 2 ? [new Attention.VibeProfile(60, 90), new Attention.VibeProfile(0, 90), new Attention.VibeProfile(60, 90)]
                : [new Attention.VibeProfile(60, 150)]);
            Attention.vibrate(v);
        }
        if (n < 3 && Attention has :playTone && Attention has :ToneProfile) {
            var t = n == 2 ? [new Attention.ToneProfile(2800, 80), new Attention.ToneProfile(0, 80),
                new Attention.ToneProfile(2800, 80)] : [new Attention.ToneProfile(2800, 120)];
            Attention.playTone({:toneProfile => t});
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

    // edytor serii: powtorzenia i ciezar wpisu w logu; nowy ciezar idzie tez do dalszych serii cwiczenia
    function poprawSerie(nr as Number, r as Number or Null, kg as Float or Null) as Void {
        var w = log[nr];
        if (w["r"] != null && r != null) {
            w["r"] = r;
        }
        var v = kg != null && kg > 0.0 ? kg : null;
        if (w["kg"] != v) {
            w["kg"] = v;
            cw[w["x"] as Number]["kg"] = v;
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
            przejscie = false;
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
        _sygnal = 0;
        if (faza == FAZA_SERIA) {
            _hrSuma = 0;
            _hrN = 0;
            _hrMax = 0;
            licznik.reset();
            _surowe = [[], [], []];
        }
    }

    private function nowyLap() as Void {
        if (trwa()) {
            (_sesja as ActivityRecording.Session).addLap();
        }
    }

    private function zapiszPolaLap(powt as Number, kg as Float, nr as Number, rir as Number) as Void {
        if (_polePowt != null) {
            (_polePowt as FitContributor.Field).setData(powt);
            (_poleKg as FitContributor.Field).setData(kg);
            (_poleCw as FitContributor.Field).setData(nr);
            (_poleRir as FitContributor.Field).setData(rir);
        }
    }

    // ms -> s (Double, do logu)
    private function sekundy(ms as Number) as Double {
        return ms.toDouble() / 1000;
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
