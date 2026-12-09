import Toybox.Application;
import Toybox.Lang;
import Toybox.Math;

// Liczenie powtorzen z akcelerometru (25 Hz, mg). Ten sam algorytm jest w narzedzia/strojenie.py (strojenie
// na nagranych seriach) - zmiany wprowadzaj w obu miejscach.
//
// 1. grawitacja: filtr dolnoprzepustowy (EMA, ALFA_G) na kazdej osi; ruch = probka - grawitacja
// 2. wygladzanie: srednia z OKNO probek
// 3. na kazdej osi osobny detektor z histereza: spadek ponizej -prog, potem wzrost powyzej +prog = 1 powtorzenie,
//    prog = max(MIN_PROG, K * odchylenie std. tej osi w serii), min. odstep MIN_ODSTEP probek miedzy powtorzeniami
// 4. wynik = os o najwiekszej wariancji (os dominujaca) albo kanal nauczony dla cwiczenia (PowtNauka)
// Kanaly: 0-2 akcelerometr x/y/z [mg], 3-5 zyroskop x/y/z [deg/s] (gdy zegarek go daje). Os dominujaca wybierana
// tylko z akcelerometru (rozne jednostki); zyroskop wchodzi do gry, gdy nauka pokaze, ze dla cwiczenia liczy lepiej.
// Dla RIR kazde powtorzenie ma: czas [s], amplitude [mg], szarpanie (srednia |zmiana| [mg/probke]) i "predkosc"
// v = amplituda/2 * 9.81e-3 * czas / (2 pi) [m/s] (przyblizenie sinusem).
class LicznikPowtorzen {
    static const HZ = 25;
    var alfaG as Float = 0.04;
    var okno as Number = 4;
    var k as Float = 0.55;
    var minProg as Float = 35.0;
    var minOdstep as Number = 15;
    var kanal as Number = -1;                           // -1 = os dominujaca akcelerometru, 0..5 = nauczony kanal
    static const KANALY = 6;

    var n as Number = 0;                                 // probek w serii
    private var _ile as Number = 3;                     // aktywnych kanalow (3 albo 6)
    private var _g as Array<Float> = [];
    private var _bufor as Array<Array<Float>> = [];
    private var _sumaB as Array<Float> = [];
    private var _s1 as Array<Float> = [];
    private var _s2 as Array<Float> = [];
    private var _det as Array<Detektor> = [];

    function initialize() {
        reset();
    }

    function reset() as Void {
        n = 0;
        _ile = 3;
        _g = new [KANALY] as Array<Float>;
        _bufor = new [KANALY] as Array<Array<Float>>;
        _sumaB = new [KANALY] as Array<Float>;
        _s1 = new [KANALY] as Array<Float>;
        _s2 = new [KANALY] as Array<Float>;
        _det = new [KANALY] as Array<Detektor>;
        for (var o = 0; o < KANALY; o++) {
            _g[o] = 0.0;
            _sumaB[o] = 0.0;
            _s1[o] = 0.0;
            _s2[o] = 0.0;
            _det[o] = new Detektor();
            var b = new [okno] as Array<Float>;
            for (var j = 0; j < okno; j++) {
                b[j] = 0.0;
            }
            _bufor[o] = b;
        }
    }

    // parametry nauczone dla cwiczenia: [kanal, k, minOdstep] albo null = domyslne
    function ustaw(p as Array or Null) as Void {
        kanal = -1;
        k = 0.55;
        minOdstep = 15;
        if (p != null) {
            kanal = p[0] as Number;
            k = (p[1] as Numeric).toFloat();
            minOdstep = p[2] as Number;
        }
        reset();
    }

    // probki z jednego odczytu czujnika: osie[kanal] = tablica probek (3 akcelerometr, opcjonalnie 3 zyroskop)
    function dodaj(x as Array<Number>, y as Array<Number>, z as Array<Number>) as Void {
        dodajKanaly([x, y, z]);
    }

    function dodajKanaly(osie as Array<Array<Number>>) as Void {
        var kan = osie.size() < KANALY ? osie.size() : KANALY;
        if (kan > _ile) {
            _ile = kan;
        }
        var ile = osie[0].size();
        for (var o = 1; o < kan; o++) {
            if (osie[o].size() < ile) { ile = osie[o].size(); }
        }
        for (var i = 0; i < ile; i++) {
            for (var o = 0; o < kan; o++) {
                var a = (osie[o][i] as Numeric).toFloat();
                if (n == 0) {
                    _g[o] = a;                           // start filtra = pierwsza probka
                }
                _g[o] = _g[o] + alfaG * (a - _g[o]);
                // srednia kroczaca z OKNO probek (bufor cykliczny)
                var poz = n % okno;
                var dyn = a - _g[o];
                _sumaB[o] = _sumaB[o] - _bufor[o][poz] + dyn;
                _bufor[o][poz] = dyn;
                var v = _sumaB[o] / (n + 1 < okno ? n + 1 : okno);
                _s1[o] += v;
                _s2[o] += v * v;
                var m = _s1[o] / (n + 1);
                var war = _s2[o] / (n + 1) - m * m;
                _det[o].probka(v, n, K_prog(war), minOdstep);
            }
            n++;
        }
    }

    private function K_prog(war as Float) as Float {
        var sd = war > 0.0 ? Math.sqrt(war).toFloat() : 0.0;
        var p = k * sd;
        return p > minProg ? p : minProg;
    }

    function dominujaca() as Number {
        var naj = 0;
        var najW = -1.0;
        for (var o = 0; o < 3; o++) {
            var m = n > 0 ? _s1[o] / n : 0.0;
            var w = n > 0 ? _s2[o] / n - m * m : 0.0;
            if (w > najW) {
                najW = w;
                naj = o;
            }
        }
        return naj;
    }

    function liczba() as Number {
        return _det[kanal >= 0 && kanal < _ile ? kanal : dominujaca()].liczba;
    }

    // liczba z konkretnego kanalu (do nauki: co by bylo na innym kanale)
    function liczbaKanalu(o as Number) as Number {
        return o < _ile ? _det[o].liczba : 0;
    }

    // cechy ruchu serii (os dominujaca): null, gdy < 4 powtorzenia
    // vl = spadek "predkosci" (ostatnie 2 vs pierwsze 2), dr = wydluzenie powtorzen, jr = zmiana szarpania
    function cechy() as Dictionary or Null {
        var d = _det[dominujaca()];
        var ile = d.czasy.size();
        if (ile < 4) {
            return null;
        }
        var v = [] as Array<Float>;
        for (var i = 0; i < ile; i++) {
            v.add((d.amplitudy[i] / 2.0) * 0.00981 * (d.czasy[i].toFloat() / HZ) / (2.0 * Math.PI));
        }
        var v1 = (v[0] + v[1]) / 2.0;
        var v2 = (v[ile - 2] + v[ile - 1]) / 2.0;
        var c1 = (d.czasy[0] + d.czasy[1]).toFloat();
        var c2 = (d.czasy[ile - 2] + d.czasy[ile - 1]).toFloat();
        var j1 = (d.szarpania[0] + d.szarpania[1]) / 2.0;
        var j2 = (d.szarpania[ile - 2] + d.szarpania[ile - 1]) / 2.0;
        return {
            "vl" => v1 > 0.0 ? zaokr(1.0 - v2 / v1) : null,
            "dr" => c1 > 0.0 ? zaokr(c2 / c1) : null,
            "jr" => j1 > 0.0 ? zaokr(j2 / j1) : null,
            "v1" => zaokr(v1),
            "n" => ile
        };
    }

    static function zaokr(x as Float) as Float {
        return Math.round(x * 1000.0).toFloat() / 1000.0;
    }
}

// Nauka liczenia dla cwiczenia: gdy poprawisz powtorzenia, zegarek przelicza zapisana serie z innymi parametrami
// (kanal, k, minOdstep) i zapamietuje pierwsze, ktore daja Twoja liczbe (najblizsze obecnym). Storage "powt".
module PowtNauka {
    const K = [0.55, 0.45, 0.7, 0.35, 0.9];
    const ODSTEP = [15, 11, 20, 27];

    function parametry(nazwa as String) as Array or Null {
        var w = Application.Storage.getValue("powt") as Dictionary or Null;
        return w != null ? w[nazwa] as Array or Null : null;
    }

    function zapisz(nazwa as String, p as Array) as Void {
        var w = Application.Storage.getValue("powt") as Dictionary or Null;
        if (w == null) {
            w = {};
        }
        w[nazwa] = p;
        Application.Storage.setValue("powt", w);
    }

    // kandydat nr i: [kanal, k, minOdstep]; kanaly od nauczonego/dominujacego, potem reszta
    function kandydat(i as Number, kanaly as Array<Number>) as Array or Null {
        var nK = K.size() * ODSTEP.size();
        if (i >= nK * kanaly.size()) {
            return null;
        }
        var kp = i % nK;
        return [kanaly[i / nK], K[kp / ODSTEP.size()], ODSTEP[kp % ODSTEP.size()]];
    }

    // liczba powtorzen jednego kanalu dla parametrow (ten sam algorytm, co LicznikPowtorzen)
    function licz(probki as Array<Number>, k as Float, minOdstep as Number) as Number {
        var l = new LicznikPowtorzen();
        l.k = k;
        l.minOdstep = minOdstep;
        l.dodajKanaly([probki]);
        return l.liczbaKanalu(0);
    }
}

// Detektor jednej osi: przejscia przez -prog / +prog w obu kierunkach (pol-cykle). Powtorzenie = 2 pol-cykle,
// liczba = (pol + 1) / 2, wiec nie zalezy od tego, czy ruch zaczyna sie w gore, czy w dol. Na koncu kazdego pelnego
// cyklu zapisuje czas, amplitude i szarpanie powtorzenia.
class Detektor {
    var liczba as Number = 0;
    var czasy as Array<Number> = [];        // probek na powtorzenie
    var amplitudy as Array<Float> = [];     // max - min [mg]
    var szarpania as Array<Float> = [];     // srednia |dv| [mg/probke]
    private var _pol as Number = 0;         // pol-cykle
    private var _stan as Number = 0;        // 0 = nic, 1 = ostatnio nad +prog, -1 = pod -prog
    private var _ostatnie as Number = -1000;    // probka ostatniego przejscia
    private var _granica as Number = -1;        // probka konca ostatniego pelnego cyklu
    private var _min as Float = 0.0;
    private var _max as Float = 0.0;
    private var _sumaJ as Float = 0.0;
    private var _poprz as Float = 0.0;
    private var _probek as Number = 0;

    function initialize() {
    }

    function probka(v as Float, i as Number, prog as Float, minOdstep as Number) as Void {
        if (_probek > 0) {
            var dv = v - _poprz;
            _sumaJ += dv < 0.0 ? -dv : dv;
        }
        _poprz = v;
        _probek++;
        if (v < _min) { _min = v; }
        if (v > _max) { _max = v; }
        var nowy = v > prog ? 1 : (v < -prog ? -1 : 0);
        if (nowy == 0 || nowy == _stan || i - _ostatnie < minOdstep / 2) {
            return;
        }
        if (_stan != 0) {
            _pol++;
            liczba = (_pol + 1) / 2;
            if (_pol % 2 == 0) {                 // pelny cykl
                if (_granica >= 0) {
                    czasy.add(i - _granica);
                    amplitudy.add(_max - _min);
                    szarpania.add(_probek > 0 ? _sumaJ / _probek : 0.0);
                }
                _granica = i;
                _min = v;
                _max = v;
                _sumaJ = 0.0;
                _probek = 0;
            }
        } else {
            _pol = 1;                            // pierwsze wyjscie poza prog = polowa pierwszego powtorzenia
            liczba = 1;
        }
        _stan = nowy;
        _ostatnie = i;
    }
}
