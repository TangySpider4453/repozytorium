import Toybox.Application;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.WatchUi;

// Kalendarz najblizszych treningow (7 dni z Trenera), swipe z dolu do gory na ekranie startu.
// Wiersz: dzien + data, kropka sportu (siłka pomaranczowa, rower niebieski, bieg zielony, wolne szara), tytul,
// zrobione = ptaszek. Tap na wierszu = szczegoly treningu (KalTreningView). Bez telefonu: ostatnio pobrany kalendarz. Swipe/UP/DOWN przewija, BACK / swipe w dol
// na gorze listy / swipe w prawo = powrot. Rysowanie tylko po zmianie (plynne przewijanie przez Rys.zbliz).
class KalendarzView extends WatchUi.View {
    const WIERSZ = 40;
    const OKNO = 4;
    var lista as Array = [];
    var stan as String = "Ładowanie...";
    var gora as Number = 0;
    private var _y as Float = -1.0;
    private var _y0 as Number = 60;

    function initialize() {
        View.initialize();
        var k = Application.Storage.getValue("kal") as Array or Null;
        if (k != null) {
            lista = k;
            stan = "";
        }
        if (Siec.skonfigurowane()) {
            Siec.pobierzKalendarz(method(:odpowiedz));
        } else if (k == null) {
            stan = "Brak adresu Trenera";
        }
    }

    function odpowiedz(kod as Number, dane as Dictionary or String or Null) as Void {
        if (kod == 200 && dane instanceof Dictionary && (dane as Dictionary)["k"] instanceof Array) {
            lista = (dane as Dictionary)["k"] as Array;
            Application.Storage.setValue("kal", lista);
            stan = lista.size() == 0 ? "Brak treningów w planie" : "";
        } else if (lista.size() == 0) {
            stan = kod == 401 ? "Zły token" : "Brak połączenia (" + kod + ")";
        }
        WatchUi.requestUpdate();
    }

    // wiersz pod punktem y (-1 = zaden)
    function wierszPod(y as Number) as Number {
        if (y < _y0 || y > _y0 + OKNO * WIERSZ) {
            return -1;
        }
        var p = ((y - _y0 + (_y < 0 ? gora * WIERSZ : _y)) / WIERSZ).toNumber();
        return p < lista.size() ? p : -1;
    }

    // false = juz na gorze (swipe w dol zamyka)
    function przewin(o as Number) as Boolean {
        var max = lista.size() - OKNO;
        var n = gora + o;
        if (n > max) {
            n = max;
        }
        if (n < 0) {
            n = 0;
        }
        var ruch = n != gora;
        gora = n;
        WatchUi.requestUpdate();
        return ruch;
    }

    function onUpdate(dc as Dc) as Void {
        var w = dc.getWidth();
        var h = dc.getHeight();
        Rys.tlo(dc);
        Rys.pierscien(dc, 0.0, Rys.POMARANCZ, Rys.CIEMNY);
        Rys.tekst(dc, w / 2, h * 0.10, Graphics.FONT_XTINY, "KALENDARZ", Rys.POMARANCZ);
        Rys.tekst(dc, w / 2, h * 0.17, Graphics.FONT_XTINY, "najbliższe 7 dni", Graphics.COLOR_LT_GRAY);
        if (lista.size() == 0) {
            Rys.tekst(dc, w / 2, h * 0.5, Graphics.FONT_TINY, stan, Graphics.COLOR_WHITE);
            return;
        }
        var y0 = (h * 0.23).toNumber();
        _y0 = y0;
        var cel = (gora * WIERSZ).toFloat();
        _y = _y < 0 ? cel : Rys.zbliz(_y, cel);
        var x0 = (w * 0.12).toNumber();
        for (var i = 0; i < OKNO; i++) {
            var lewo = (w / 2 - Rys.polowa(dc, y0 + i * WIERSZ + 2, y0 + (i + 1) * WIERSZ - 2)).toNumber();
            if (lewo > x0) {
                x0 = lewo;
            }
        }
        Rys.klip(dc, 0, y0, w, OKNO * WIERSZ);
        var pierwszy = (_y / WIERSZ).toNumber();
        for (var p = pierwszy; p <= pierwszy + OKNO && p < lista.size(); p++) {
            wiersz(dc, lista[p] as Dictionary, x0, (y0 + p * WIERSZ - _y).toNumber(), w);
        }
        Rys.koniecKlipu(dc);
        if (gora > 0) {
            Rys.strzalka(dc, (w / 2 + Rys.polowa(dc, h * 0.22, h * 0.26) - 12).toNumber(), (h * 0.24).toNumber(), 1, Rys.SZARY);
        }
        if (gora + OKNO < lista.size()) {
            Rys.strzalka(dc, (w / 2 + Rys.polowa(dc, h * 0.82, h * 0.86) - 12).toNumber(), (h * 0.84).toNumber(), -1, Rys.SZARY);
        }
    }

    private function wiersz(dc as Dc, e as Dictionary, x as Number, y as Number, w as Number) as Void {
        var s = e["s"];
        var kolor = "silka".equals(s) ? Rys.POMARANCZ : ("rower".equals(s) ? Rys.NIEBIESKI
            : ("bieg".equals(s) ? Rys.ZIELONY : Rys.SZARY));
        var zrob = e["z"] == 1;
        if (zrob) {
            Rys.ptaszek(dc, x + 9, y + WIERSZ / 2, 7);
        } else {
            dc.setColor(kolor, Graphics.COLOR_TRANSPARENT);
            dc.fillCircle(x + 9, y + WIERSZ / 2, 5);
        }
        var dzis = "dziś".equals(e["w"]);
        var pol = Rys.polowa(dc, y + 2, y + WIERSZ - 2);
        var szer = (w / 2 + pol - x - 22 - 10).toNumber();
        Rys.napis(dc, x + 22, y + 11, Graphics.FONT_XTINY, e["w"] + "  " + e["d"], dzis ? Rys.POMARANCZ : Rys.SZARY,
            szer, true);
        Rys.napis(dc, x + 22, y + 30, Graphics.FONT_XTINY, e["t"] as String,
            zrob ? Graphics.COLOR_LT_GRAY : Graphics.COLOR_WHITE, szer, true);
    }
}

class KalendarzDelegate extends Przyciski {
    private var _v as KalendarzView;

    function initialize(v as KalendarzView) {
        Przyciski.initialize();
        _v = v;
    }

    function onNextPage() as Boolean {
        _v.przewin(1);
        return true;
    }

    // swipe w dol / UP: przewija w gore, a na samej gorze zamyka (odwrotny gest do otwarcia)
    function onPreviousPage() as Boolean {
        if (!_v.przewin(-1) && !przycisk(WatchUi.KEY_UP)) {
            return onBack();
        }
        return true;
    }

    function onBack() as Boolean {
        WatchUi.popView(WatchUi.SLIDE_DOWN);
        return true;
    }

    function onSelect() as Boolean {
        return !przycisk(WatchUi.KEY_ENTER) ? false : true;
    }

    function onTap(evt as WatchUi.ClickEvent) as Boolean {
        var p = _v.wierszPod(evt.getCoordinates()[1]);
        if (p >= 0) {
            var d = new KalTreningView(_v.lista[p] as Dictionary);
            WatchUi.pushView(d, new KalTreningDelegate(d), WatchUi.SLIDE_LEFT);
        }
        return true;
    }
}
