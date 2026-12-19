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
//   "min" = krok na czas (rozgrzewka/schlodzenie), "ph" = przerwa do spadku tetna do ph bpm (wtedy "p" = maks.),
//   "k" = kategoria Garmina (np. BENCH_PRESS). Dodawane tu: "g" grupa (superseria/multiseria), "d" zrobione serie,
//   "id" staly numer (log "x" = id, bo kolejnosc cwiczen mozna zmieniac w trakcie).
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
    var przerwaTetno as Number = 0;       // > 0: przerwa konczy sie, gdy tetno spadnie do tej wartosci
    var hrStartPrzerwy as Number = 0;
    var hrHist as Array<Number> = [];     // [sekunda, tetno, ...] co 5 s z treningu (zapas, gdy brak historii zegarka)
    var log as Array<Dictionary> = [];
    var bezNagrywania as Boolean = false; // testy jednostkowe: logika bez sesji Garmina
    var licznik as LicznikPowtorzen = new LicznikPowtorzen();
    var pytanieRir as Number = -1;        // nr wpisu w logu, o ktory zapytac "ile jeszcze?" (-1 = nie)
    var pytajRir as Boolean = true;       // ustawienia (Storage): pytanie o RIR, surowe dane do Trenera
    var debug as Boolean = false;
    // serie rozgrzewkowe (przed pierwsza seria ciezkiego boju ze sztanga): osobno od logu serii roboczych
    var rozg as Array = [];                 // czekajace [[kg, powt.], ...] dla biezacego cwiczenia
    var wRozg as Boolean = false;           // biezaca seria jest rozgrzewkowa
    var rozgNr as Number = 0;
    var rozgIle as Number = 0;
    var rozgLog as Array = [];              // zrobione rozgrzewki (do Trenera jako "rozg")
    var rozgWl as Boolean = true;           // MENU: rozgrzewka auto
    private var _rozgDla as Number = -1;
    private var _hrrNr as Number = -1;      // wpis logu, ktoremu po 60 s przerwy zapisac spadek tetna ("hrr")
    var pt as Dictionary or Null = null;    // poprzedni podobny trening z Trenera (do podsumowania)
    var pobite as Array = [];               // rekordy pobite w tym treningu (po zapisie)
    var rekordDo as Number = 0;            // ms: do kiedy pokazac "REKORD" w przerwie
    var rekordTekst as String = "";
    var poZmianie as Method or Null = null; // widok na wierzchu (edytor), gdy seria wystartuje sama
    var glownyWidoczny as Boolean = false;  // ekran treningu na wierzchu (TreningView.onShow/onHide)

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
    private var _hrPonizej as Number = 0;  // kolejne odczyty tetna <= progu przerwy
    private var _hrOstatni as Number = 0;  // s ostatniego wpisu do hrHist
    private var _surowe6 as Array<Array<Number>> = [];   // probki biezacej serii (6 kanalow, do nauki liczenia)
    private var _probkiSerii as Dictionary = {};          // nr wpisu w logu -> probki (ostatnie 4 serie)
    private var _nauka as Array or Null = null;           // [nr, cel, kanaly, i, nazwa] przeliczanie w tle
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
            if (g != null) {
                c["gt"] = true;                         // multiseria od Trenera
            }
            c["d"] = 0;
            c["id"] = k;
            if (c["min"] != null) {
                c["s"] = 1;
            } else if (c["s"] == null) {
                c["s"] = 1;
            }
            cw.add(c);
        }
        var u = Application.Storage.getValue("pytaj_rir");
        pytajRir = u == null ? true : u as Boolean;
        u = Application.Storage.getValue("rozgrzewka");
        rozgWl = u == null ? true : u as Boolean;
        pt = plan["pt"] as Dictionary or Null;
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
        if (faza == FAZA_SERIA) {
            wlaczCzujnik();                              // wznowienie w trakcie serii
        }
        wibruj(300);
    }

    // ------------------------------------------------------------ akcelerometr (25 Hz, tylko w trakcie serii)
    function wlaczCzujnik() as Void {
        if (_czujnik || bezNagrywania || !(Sensor has :registerSensorDataListener)) {
            return;
        }
        try {
            Sensor.registerSensorDataListener(method(:daneCzujnika), {
                :period => 1,
                :accelerometer => {:enabled => true, :sampleRate => LicznikPowtorzen.HZ},
                :gyroscope => {:enabled => true, :sampleRate => LicznikPowtorzen.HZ}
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
        var osie = [x, y, z] as Array<Array<Number>>;
        var gy = d has :gyroscopeData ? d.gyroscopeData : null;
        if (gy != null && gy.x != null && gy.y != null && gy.z != null) {
            osie.addAll([gy.x as Array<Number>, gy.y as Array<Number>, gy.z as Array<Number>]);
        }
        licznik.dodajKanaly(osie);
        if (_surowe6.size() == 0) {
            for (var o = 0; o < osie.size(); o++) {
                _surowe6.add([] as Array<Number>);
            }
        }
        if (_surowe6[0].size() < 1500) {                 // do 60 s serii do nauki liczenia
            for (var o = 0; o < osie.size() && o < _surowe6.size(); o++) {
                _surowe6[o].addAll(osie[o]);
            }
        }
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
        zapiszRekordy();
        if (planId != null) {
            Siec.oznaczZrobiony(planId as Number);       // offline: zapisany plan nie pozwoli zaczac drugi raz
        }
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
        var w = {"u" => u.toString(), "id" => planId, "start" => iso(_startSesji), "koniec" => iso(Time.now()),
            "t" => tytul, "serie" => log};
        if (rozgLog.size() > 0) {
            w["rozg"] = rozgLog;
        }
        var pp = progresja();
        if (pp.size() > 0) {
            w["pp"] = pp;
        }
        return w;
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
            wRozg = rozgrzewka().size() > 0;
            faza = FAZA_SERIA;
            przejscie = false;
            nowaFaza();
            wlaczCzujnik();                          // akcelerometr i zyroskop tylko w trakcie serii (bateria)
            if (!auto) {
                wibruj(100);
            }
            return;
        }
        // koniec serii: czasy z dokladnoscia do ms od startu nagrywania
        var c = biezace();
        var teraz = System.getTimer();
        var dl = sekundy(teraz - _startMs);
        if (wRozg && rozg.size() > 0) {
            // seria rozgrzewkowa: osobny log, krotka przerwa, to samo cwiczenie dalej
            var r0 = rozg[0] as Array;
            var wr = {"x" => c["id"], "n" => c["n"], "kg" => r0[0], "r" => r0[1], "t" => sekundy(_startMs - _t0Ms), "dt" => dl};
            if (_hrN > 0) {
                wr["hr"] = _hrSuma / _hrN;
            }
            rozgLog.add(wr);
            zapiszPolaLap(r0[1] as Number, (r0[0] as Numeric).toFloat(), 0, 255);
            rozg = rozg.slice(1, null);
            rozgNr++;
            wRozg = false;
            nowyLap();
            wylaczCzujnik();
            przejscie = false;
            przerwaTetno = 0;
            przerwaDo = rozg.size() > 0 ? 45 : 90;
            hrStartPrzerwy = tetno();
            _hrrNr = -1;
            faza = FAZA_PRZERWA;
            wibruj(150);
            nowaFaza();
            return;
        }
        var wpis = {"x" => c["id"], "i" => c["i"], "n" => c["n"], "t" => sekundy(_startMs - _t0Ms), "dt" => dl};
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
        sprawdzRekord(log.size() - 1);
        if (_surowe6.size() > 0 && wpis["ra"] != null) {
            _probkiSerii[log.size() - 1] = [_surowe6, licznik.kanal >= 0 ? licznik.kanal : licznik.dominujaca()];
            _probkiSerii.remove(log.size() - 5);
        }
        nowyLap();
        wylaczCzujnik();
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
            przerwaTetno = !przejscie && c["ph"] != null ? c["ph"] as Number : 0;
            if (przerwaTetno > 0 && przerwaDo == 0) {
                przerwaDo = 300;                 // przerwa do tetna: najwyzej 5 min, gdy plan nie podal
            }
            hrStartPrzerwy = tetno();
            _hrrNr = wpis["r"] != null || wpis["cs"] != null ? log.size() - 1 : -1;
            cur = nast[0];
            faza = FAZA_PRZERWA;
            wibruj(150);
        }
        nowaFaza();
    }

    // co 0,5 s (timer od start()): sygnaly konca przerwy, automatyczny start serii, tetno w serii, odswiezenie ekranu
    function tik() as Void {
        krokNauki();
        var hrTeraz = tetno();
        var sek = System.getTimer() / 1000;
        if (hrTeraz > 0 && sek - _hrOstatni >= 5) {
            _hrOstatni = sek;
            hrHist.addAll([sek, hrTeraz]);
            if (hrHist.size() > 720) {
                hrHist = hrHist.slice(2, null);
            }
        }
        if (trwa()) {
            // tetno regeneracji: o ile spadlo w 60 s przerwy po serii
            if (faza == FAZA_PRZERWA && _hrrNr >= 0 && sekundyFazy() >= 60) {
                if (hrTeraz > 0 && hrStartPrzerwy > 0 && _hrrNr < log.size()) {
                    log[_hrrNr]["hrr"] = hrStartPrzerwy - hrTeraz;
                }
                _hrrNr = -1;
            }
            if (faza == FAZA_PRZERWA && przerwaTetno > 0 && sekundyFazy() >= 30) {
                // przerwa do tetna: koniec, gdy tetno <= prog przez 2 odczyty (1 s); blisko progu krotki sygnal
                _hrPonizej = hrTeraz > 0 && hrTeraz <= przerwaTetno ? _hrPonizej + 1 : 0;
                if (_hrPonizej >= 2 && _sygnal < 3) {
                    _sygnal = 3;
                    sygnal(3);
                }
                if (_hrPonizej >= 2 && autoStartMozliwy()) {
                    lap();
                    if (poZmianie != null) {
                        (poZmianie as Method).invoke();
                    }
                    WatchUi.requestUpdate();
                    return;
                }
                if (_sygnal < 1 && hrTeraz > 0 && hrTeraz <= przerwaTetno + 8) {
                    _sygnal = 1;
                    sygnal(1);
                }
            }
            if (faza == FAZA_PRZERWA && przerwaDo > 0) {
                var zostalo = przerwaDo * 1000 - (System.getTimer() - _startMs);
                if (zostalo <= 0 && _sygnal < 3) {
                    _sygnal = 3;
                    sygnal(3);
                }
                if (zostalo <= 0 && autoStartMozliwy()) {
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
        if (glownyWidoczny) {                                // inne ekrany odswiezaja sie same, gdy cos sie zmienia
            WatchUi.requestUpdate();
        }
    }

    // seria startuje sama tylko z ekranu treningu (albo z edytora, ktory wtedy zapisuje i sie zamyka);
    // w panelach (przebieg, szczegoly, wykres) czeka na powrot
    private function autoStartMozliwy() as Boolean {
        return glownyWidoczny || poZmianie != null;
    }

    function tetno() as Number {
        var info = Activity.getActivityInfo();
        var hr = info != null ? info.currentHeartRate : null;
        return hr != null ? hr : 0;
    }

    // ------------------------------------------------------------ nauka liczenia powtorzen
    // Po poprawce powtorzen: przeliczaj zapisane probki serii z kolejnymi parametrami (1 zestaw na tik, zeby nie
    // blokowac zegarka), pierwszy dajacy Twoja liczbe zostaje zapamietany dla cwiczenia.
    function naucz(nr as Number, cel as Number) as Void {
        var p = _probkiSerii[nr] as Array or Null;
        if (p == null) {
            return;
        }
        var probki = p[0] as Array<Array<Number>>;
        var kanaly = [p[1] as Number] as Array<Number>;
        for (var o = 0; o < probki.size(); o++) {
            if (kanaly.indexOf(o) < 0) {
                kanaly.add(o);
            }
        }
        _nauka = [nr, cel, kanaly, 0, log[nr]["n"]];
    }

    function krokNauki() as Void {
        if (_nauka == null) {
            return;
        }
        var z = _nauka as Array;
        var p = _probkiSerii[z[0]] as Array or Null;
        var kand = PowtNauka.kandydat(z[3] as Number, z[2] as Array<Number>);
        if (p == null || kand == null) {
            _nauka = null;                                // nic nie pasuje: zostaja stare parametry
            return;
        }
        z[3] = (z[3] as Number) + 1;
        var probki = (p[0] as Array<Array<Number>>)[kand[0] as Number];
        if (PowtNauka.licz(probki, kand[1] as Float, kand[2] as Number) == z[1]) {
            PowtNauka.zapisz(z[4] as String, kand);
            _nauka = null;
        }
    }

    function uczySie() as Boolean {
        return _nauka != null;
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
            cwId(w["x"] as Number)["kg"] = v;
        } else {
            biezace()["kg"] = v;
        }
    }

    // edytor serii: powtorzenia i ciezar wpisu w logu; nowy ciezar idzie tez do dalszych serii cwiczenia
    function poprawSerie(nr as Number, r as Number or Null, kg as Float or Null) as Void {
        var w = log[nr];
        if (w["r"] != null && r != null && w["r"] != r) {
            w["r"] = r;
            if (w["ra"] != null && w["ra"] != r) {
                naucz(nr, r);
            }
        }
        var v = kg != null && kg > 0.0 ? kg : null;
        if (w["kg"] != v) {
            w["kg"] = v;
            cwId(w["x"] as Number)["kg"] = v;
        }
        if (nr == log.size() - 1) {
            rekordDo = 0;
            sprawdzRekord(nr);                           // po poprawce ostatniej serii rekord liczy sie od nowa
        }
    }

    // tap na czasie przerwy: +s (sygnaly 15/10/5 s przyjda jeszcze raz przed nowym koncem)
    function wydluzPrzerwe(s as Number) as Void {
        if (faza == FAZA_PRZERWA && przerwaDo > 0 && przerwaTetno == 0) {
            przerwaDo += s;
            _sygnal = 0;
            wibruj(30);
        }
    }

    // ------------------------------------------------------------ rozgrzewka
    // ciezki boj ze sztanga (>= 40 kg), pierwsza seria, nie w multiserii: ~40/60/80% x 8/5/3 (co 2,5 kg, min. gryf)
    function rozgrzewkaDla(k as Number) as Array {
        var c = cw[k];
        var wyn = [] as Array;
        if (!rozgWl || naCzas(c) || c["cs"] != null || c["kg"] == null || (c["d"] as Number) > 0 || wGrupie(k)
                || !CwiczenieView.sztanga(c["n"] as String)) {
            return wyn;
        }
        var kg = (c["kg"] as Numeric).toFloat();
        if (kg < 40.0) {
            return wyn;
        }
        var proc = [0.4, 0.6, 0.8];
        var powt = [8, 5, 3];
        for (var i = 0; i < 3; i++) {
            var w = ((kg * proc[i] / 2.5) + 0.5).toNumber() * 2.5;
            if (w < 20.0) {
                w = 20.0;
            }
            if (w < kg - 0.01 && (wyn.size() == 0 || w > ((wyn[wyn.size() - 1] as Array)[0] as Float) + 0.01)) {
                wyn.add([w, powt[i]]);
            }
        }
        return wyn;
    }

    // czekajace rozgrzewki biezacego cwiczenia (liczone raz na cwiczenie, potem schodza po jednej)
    function rozgrzewka() as Array {
        var id = cw[cur]["id"] as Number;
        if (_rozgDla != id) {
            _rozgDla = id;
            rozg = faza == FAZA_KONIEC ? [] : rozgrzewkaDla(cur);
            rozgNr = 0;
            rozgIle = rozg.size();
        }
        return rozg;
    }

    function pominRozgrzewke() as Void {
        rozgrzewka();
        rozg = [];
        wRozg = false;
    }

    function przelaczRozgrzewke() as Void {
        rozgWl = !rozgWl;
        Application.Storage.setValue("rozgrzewka", rozgWl);
        if (!rozgWl) {
            pominRozgrzewke();
        }
    }

    // ------------------------------------------------------------ progresja i podsumowanie
    // cwiczenie z wszystkimi seriami na celu i RIR >= 2 w kazdej (odpowiedz albo szacunek): +2,5 kg (ponizej 20 kg
    // +1 kg), bez ciezaru +1 powt.
    function progresja() as Array {
        var wyn = [] as Array;
        for (var k = 0; k < cw.size(); k++) {
            var c = cw[k];
            if (naCzas(c) || c["cs"] != null || c["r"] == null) {
                continue;
            }
            var ile = 0;
            var ok = true;
            var kg = null;
            for (var i = 0; i < log.size(); i++) {
                var o = log[i];
                if (o["x"] != c["id"] || o["r"] == null) {
                    continue;
                }
                ile++;
                var rir = o["rir"] != null ? o["rir"] : o["re"];
                if ((o["r"] as Number) < (c["r"] as Number) || rir == null || (rir as Number) < 2) {
                    ok = false;
                }
                kg = o["kg"];
            }
            if (!ok || ile == 0 || ile < (c["s"] as Number)) {
                continue;
            }
            if (kg != null && (kg as Numeric).toFloat() > 0.0) {
                var f = (kg as Numeric).toFloat();
                wyn.add({"n" => c["n"], "kg" => f + (f < 20.0 ? 1.0 : 2.5), "r" => c["r"]});
            } else {
                wyn.add({"n" => c["n"], "r" => (c["r"] as Number) + 1});
            }
        }
        return wyn;
    }

    function tonaz() as Float {
        var t = 0.0;
        for (var i = 0; i < log.size(); i++) {
            if (log[i]["r"] != null && log[i]["kg"] != null) {
                t += (log[i]["kg"] as Numeric).toFloat() * (log[i]["r"] as Number);
            }
        }
        return t;
    }

    function serieRobocze() as Number {
        var n = 0;
        for (var i = 0; i < log.size(); i++) {
            if (log[i]["r"] != null || log[i]["cs"] != null) {
                n++;
            }
        }
        return n;
    }

    function czasTreningu() as Number {
        return (System.getTimer() - _t0Ms) / 1000;
    }

    // srednie tetno regeneracji (spadek w 60 s po serii) albo null
    function hrrSrednio() as Number or Null {
        var s = 0;
        var n = 0;
        for (var i = 0; i < log.size(); i++) {
            if (log[i]["hrr"] != null) {
                s += log[i]["hrr"] as Number;
                n++;
            }
        }
        return n > 0 ? s / n : null;
    }

    // ------------------------------------------------------------ ETA
    // [min, max] sekund do konca: zostale serie x (czas serii + przerwa), czas serii z dotychczasowych (domyslnie 40 s),
    // przerwa z planu (do tetna ~2 min, multiseria: przejscie), rozgrzewki; widelki -10% / +15%
    function eta() as Array<Number> {
        var sr = 40.0;
        var suma = 0.0;
        var n = 0;
        for (var i = 0; i < log.size(); i++) {
            if (log[i]["dt"] != null && log[i]["r"] != null) {
                suma += (log[i]["dt"] as Numeric).toFloat();
                n++;
            }
        }
        if (n >= 2) {
            sr = suma / n;
        }
        var t = 0.0;
        for (var k = 0; k < cw.size(); k++) {
            var c = cw[k];
            var zost = (c["s"] as Number) - (c["d"] as Number);
            if (zost <= 0) {
                continue;
            }
            if (naCzas(c)) {
                t += (c["min"] as Numeric).toFloat() * 60;
                continue;
            }
            var dl = c["cs"] != null ? (c["cs"] as Number).toFloat() : sr;
            var p = c["ph"] != null ? 120.0 : (c["p"] != null ? (c["p"] as Number).toFloat() : 90.0);
            var g = grupa(k);
            if (k < g[1]) {
                p = PRZEJSCIE.toFloat();
            }
            t += zost * (dl + p);
            if (k == cur && faza == FAZA_SERIA) {
                var s = sekundyFazy().toFloat();
                t -= s < dl ? s : dl;
            }
            var r = k == cur ? rozgrzewka() : rozgrzewkaDla(k);
            t += r.size() * (30.0 + 45.0);
        }
        if (faza == FAZA_PRZERWA && przerwaDo > 0) {
            var z = przerwaDo - sekundyFazy();
            t += z > 0 ? z : 0;
        }
        return [(t * 0.9).toNumber(), (t * 1.15).toNumber()];
    }

    // ------------------------------------------------------------ rekordy (szacowany 1RM, wzor Epleya)
    static function e1rm(r as Number, kg as Float) as Float {
        var rr = r > 15 ? 15 : r;
        return kg * (1.0 + rr / 30.0);
    }

    private function e1rmWpisu(o as Dictionary) as Float {
        var r = o["r"];
        var kg = o["kg"];
        if (r == null || kg == null || (r as Number) < 1 || (kg as Numeric).toFloat() <= 0.0) {
            return 0.0;
        }
        return e1rm(r as Number, (kg as Numeric).toFloat());
    }

    // seria nr lepsza niz wszystko wczesniej (poprzednie treningi z Storage + inne serie dzis): komunikat + wibracja.
    // Bez historii cwiczenia (pierwszy raz) nie ma rekordu. Zapis do Storage dopiero przy zapisie treningu (po poprawkach).
    function sprawdzRekord(nr as Number) as Boolean {
        var o = log[nr];
        var e = e1rmWpisu(o);
        if (e <= 0.0 || o["x"] == null) {
            return false;
        }
        var b = Rekordy.e1rm(cwId(o["x"] as Number)["n"] as String);
        if (b == null) {
            return false;
        }
        var ref = b as Float;
        for (var i = 0; i < log.size(); i++) {
            if (i != nr && log[i]["x"] == o["x"]) {
                var e2 = e1rmWpisu(log[i]);
                if (e2 > ref) {
                    ref = e2;
                }
            }
        }
        if (e > ref + 0.05) {
            rekordDo = System.getTimer() + 10000;
            rekordTekst = "REKORD  1RM ~" + e.format("%.1f") + " kg";
            sygnal(3);
            return true;
        }
        return false;
    }

    function zapiszRekordy() as Void {
        pobite = [];
        for (var i = 0; i < log.size(); i++) {
            var e = e1rmWpisu(log[i]);
            if (e > 0.0 && log[i]["x"] != null) {
                var n = cwId(log[i]["x"] as Number)["n"] as String;
                var b = Rekordy.e1rm(n);
                if (b == null || e > (b as Float) + 0.05) {
                    if (b != null && pobite.indexOf(n) < 0) {
                        pobite.add(n);
                    }
                    Rekordy.zapisz(n, e, (log[i]["kg"] as Numeric).toFloat(), log[i]["r"] as Number, tytul);
                }
            }
        }
    }

    // ekran serii: ile kg ponad / ponizej rekordu przy biezacych powt. (licznik, gdy liczy wiecej niz plan); null = brak
    function doRekordu() as Float or Null {
        var c = cw[cur];
        if (c["kg"] == null || c["cs"] != null || naCzas(c)) {
            return null;
        }
        var r = c["r"] != null ? c["r"] as Number : 1;
        if (auto(c) && licznik.liczba() > r) {
            r = licznik.liczba();
        }
        var sesja = 0.0;
        for (var i = 0; i < log.size(); i++) {
            if (log[i]["x"] == c["id"]) {
                var e = e1rmWpisu(log[i]);
                sesja = e > sesja ? e : sesja;
            }
        }
        return Rekordy.roznica(c["n"] as String, (c["kg"] as Numeric).toFloat(), r, sesja);
    }

    // ------------------------------------------------------------ kolejnosc i multiserie (z przebiegu treningu)
    function cwId(id as Number) as Dictionary {
        for (var k = 0; k < cw.size(); k++) {
            if (cw[k]["id"] == id) {
                return cw[k];
            }
        }
        return cw[0];
    }

    // [od, do] grupy cwiczenia k
    function grupa(k as Number) as Array<Number> {
        var g = cw[k]["g"];
        var od = k;
        while (od > 0 && cw[od - 1]["g"] == g) {
            od--;
        }
        var doo = k;
        while (doo < cw.size() - 1 && cw[doo + 1]["g"] == g) {
            doo++;
        }
        return [od, doo];
    }

    // przenies grupe [od, do] tak, zeby zaczynala sie na pozycji na (indeks w liscie bez tej grupy)
    private function przenies(od as Number, doo as Number, na as Number) as Void {
        var idCur = cw[cur]["id"];
        var blok = cw.slice(od, doo + 1);
        var reszta = cw.slice(0, od);
        reszta.addAll(cw.slice(doo + 1, null));
        if (na > reszta.size()) {
            na = reszta.size();
        }
        var nowa = reszta.slice(0, na);
        nowa.addAll(blok);
        nowa.addAll(reszta.slice(na, null));
        cw = nowa;
        for (var k = 0; k < cw.size(); k++) {
            if (cw[k]["id"] == idCur) {
                cur = k;
            }
        }
    }

    // "Zrob teraz": w przerwie to cwiczenie (z multiseria) idzie przed biezace i staje sie nastepne;
    // w trakcie serii idzie zaraz po biezacej grupie
    function zrobTeraz(k as Number) as Void {
        if (faza == FAZA_KONIEC || !zostalo(k)) {
            return;
        }
        var gk = grupa(k);
        var gc = grupa(cur);
        if (gk[0] == gc[0]) {
            return;
        }
        if (faza == FAZA_SERIA) {
            var za = gc[1] + 1 - (gk[0] < gc[0] ? gk[1] - gk[0] + 1 : 0);
            przenies(gk[0], gk[1], za);
        } else {
            var przed = gc[0] - (gk[0] < gc[0] ? gk[1] - gk[0] + 1 : 0);
            przenies(gk[0], gk[1], przed);
            cur = przed;
            przejscie = false;
            przerwaDo = 0;
            przerwaTetno = 0;
        }
    }

    // "Na koniec": cwiczenie (z multiseria) idzie na koniec treningu
    function naKoniec(k as Number) as Void {
        var gk = grupa(k);
        var biezaca = cur >= gk[0] && cur <= gk[1];
        przenies(gk[0], gk[1], cw.size());
        if (biezaca && faza == FAZA_PRZERWA) {
            var n = pierwszaNiezrobiona(0);
            cur = n >= 0 ? n : cur;
            przejscie = false;
            przerwaDo = 0;
            przerwaTetno = 0;
        }
    }

    // multiseria ulozona przez Trenera (g z planu): nie da sie do niej dolaczac
    function odTrenera(k as Number) as Boolean {
        var g = grupa(k);
        for (var j = g[0]; j <= g[1]; j++) {
            if (cw[j]["gt"] == true) {
                return true;
            }
        }
        return false;
    }

    // czy grupa cwiczenia k juz ruszyla (jest zrobiona seria albo wlasnie trwa)
    function grupaRuszyla(k as Number) as Boolean {
        var g = grupa(k);
        for (var j = g[0]; j <= g[1]; j++) {
            if ((cw[j]["d"] as Number) > 0 || faza == FAZA_SERIA && j == cur) {
                return true;
            }
        }
        return false;
    }

    // przeciagniecie w lewo "troche": cwiczenie k dolacza do multiserii z BIEZACYM cwiczeniem (staje za jego grupa)
    function moznaDolaczyc(k as Number) as Boolean {
        if (faza == FAZA_KONIEC || !zostalo(k) || naCzas(cw[k]) || naCzas(cw[cur])) {
            return false;
        }
        var gc = grupa(cur);
        if (k >= gc[0] && k <= gc[1] || odTrenera(cur)) {
            return false;
        }
        return !wGrupie(k) || moznaUsunac(k);
    }

    function dolaczDoBiezacego(k as Number) as Boolean {
        if (!moznaDolaczyc(k)) {
            return false;
        }
        var gc = grupa(cur);
        cw[k]["g"] = cw[cur]["g"];
        cw[k].remove("gt");
        przenies(k, k, k < gc[0] ? gc[1] : gc[1] + 1);
        return true;
    }

    // usuniecie z multiserii: wlasna dowolnie, od Trenera tylko zanim ruszy
    function moznaUsunac(k as Number) as Boolean {
        return wGrupie(k) && (!odTrenera(k) || !grupaRuszyla(k));
    }

    // cwiczenie dostaje wlasna grupe i staje za nia (grupa zostaje ciagla)
    function usunZGrupy(k as Number) as Void {
        if (!moznaUsunac(k)) {
            return;
        }
        var gk = grupa(k);
        cw[k]["g"] = _nastepnaGrupa;
        cw[k].remove("gt");
        _nastepnaGrupa++;
        przenies(k, k, gk[1]);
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
            przerwaTetno = 0;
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
        return doo < cw.size() - 1 && !naCzas(cw[cur]) && !naCzas(cw[doo + 1]) && !odTrenera(cur)
            && !odTrenera(doo + 1);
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
        _hrPonizej = 0;
        if (faza == FAZA_SERIA) {
            _hrSuma = 0;
            _hrN = 0;
            _hrMax = 0;
            _surowe6 = [];
            licznik.ustaw(auto(biezace()) ? PowtNauka.parametry(biezace()["n"] as String) : null);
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
