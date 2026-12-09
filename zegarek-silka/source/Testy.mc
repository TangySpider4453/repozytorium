import Toybox.Application;
import Toybox.Lang;
import Toybox.Math;
import Toybox.Test;

// Testy logiki treningu (tylko w buildzie testowym: .\zbuduj.ps1 -Testy)

// pomocnicze (klasa z :test nie trafia do zwyklego builda)
(:test)
class Pom {
static function planTestowy() as Dictionary {
    return {"id" => 1, "t" => "Test", "c" => [
        {"i" => 0, "n" => "Warm-up", "min" => 5},
        {"i" => 1, "n" => "A", "s" => 2, "r" => 10, "kg" => 20, "p" => 60, "g" => 1, "j" => 0},
        {"i" => 1, "n" => "B", "s" => 2, "r" => 12, "kg" => 10, "p" => 90, "g" => 1, "j" => 1},
        {"i" => 2, "n" => "C", "s" => 1, "r" => 8, "kg" => 50, "p" => 120},
        {"i" => 3, "n" => "D", "s" => 1, "r" => 15, "p" => 45}
    ]};
}

static function krok(t as Trening, faza as Number, cur as Number, log as Test.Logger, opis as String) as Boolean {
    var ok = t.faza == faza && (faza == FAZA_KONIEC || t.cur == cur);
    if (!ok) {
        log.error(opis + ": faza " + t.faza + " cur " + t.cur + " (oczekiwano " + faza + "/" + cur + ")");
    }
    return ok;
}
}

// superseria A+B: po A przejscie (PRZEJSCIE s) na B, przerwa po rundzie = p ostatniego (B, 90 s)
(:test)
function testSuperseria(log as Test.Logger) as Boolean {
    var t = new Trening(Pom.planTestowy());
    t.bezNagrywania = true;
    var ok = Pom.krok(t, FAZA_PRZERWA, 0, log, "start");
    t.lap(); ok = ok && Pom.krok(t, FAZA_SERIA, 0, log, "rozgrzewka");
    t.lap(); ok = ok && Pom.krok(t, FAZA_PRZERWA, 1, log, "po rozgrzewce") && t.przerwaDo == 0;
    t.lap(); ok = ok && Pom.krok(t, FAZA_SERIA, 1, log, "A1");
    t.lap(); ok = ok && Pom.krok(t, FAZA_PRZERWA, 2, log, "przejscie na B1") && t.przejscie && t.przerwaDo == PRZEJSCIE;
    t.lap(); ok = ok && Pom.krok(t, FAZA_SERIA, 2, log, "B1") && !t.przejscie;
    t.lap(); ok = ok && Pom.krok(t, FAZA_PRZERWA, 1, log, "przerwa po rundzie");
    ok = ok && t.przerwaDo == 90 && !t.przejscie;
    t.lap(); t.lap(); t.lap(); t.lap();  // A2, przejscie, B2 -> przerwa przed C
    ok = ok && Pom.krok(t, FAZA_PRZERWA, 3, log, "przed C");
    t.lap(); t.lap(); ok = ok && Pom.krok(t, FAZA_PRZERWA, 4, log, "przed D") && t.przerwaDo == 120;
    t.lap(); t.lap(); ok = ok && Pom.krok(t, FAZA_KONIEC, 0, log, "koniec");
    ok = ok && t.log.size() == 7;        // rozgrzewka + 4 superserii + C + D
    if (t.log.size() != 7) {
        log.error("log: " + t.log.size());
    }
    t.odrzuc();
    return ok;
}

// laczenie C z D w trakcie, potem rozlaczenie
(:test)
function testLaczenie(log as Test.Logger) as Boolean {
    var t = new Trening(Pom.planTestowy());
    t.bezNagrywania = true;
    t.cur = 3;
    var ok = !t.wGrupie(3) && t.moznaPolaczyc();
    t.polaczZNastepnym();
    ok = ok && t.wGrupie(3) && t.wGrupie(4);
    var n = t.nastepny(3);
    ok = ok && n[0] == 4 && n[1] == true;
    t.rozlacz();
    ok = ok && !t.wGrupie(3) && !t.wGrupie(4);
    // superseria A+B: B wychodzi z grupy -> po A przerwa
    t.cur = 2;
    t.rozlacz();
    n = t.nastepny(1);
    ok = ok && n[0] == 1 && n[1] == false;
    t.odrzuc();
    if (!ok) {
        log.error("laczenie/rozlaczanie");
    }
    return ok;
}

// poprawki: UP/DOWN w przerwie zmieniaja ostatnia serie, ciezar idzie tez do dalszych serii
(:test)
function testPoprawki(log as Test.Logger) as Boolean {
    var t = new Trening(Pom.planTestowy());
    t.bezNagrywania = true;
    t.pominCwiczenie();                  // bez rozgrzewki
    var ok = Pom.krok(t, FAZA_PRZERWA, 1, log, "po pominieciu");
    t.lap(); t.zmienPowt(-2);            // cel A: 8
    t.lap(); t.lap(); t.lap();           // A1 (8), przejscie, B1 -> przerwa
    t.zmienPowt(1);                      // B1: 13
    t.ustawCiezar(12.5);                 // B1 i dalsze B: 12,5
    var a1 = t.log[0];
    var b1 = t.log[1];
    // czasy z ms i edytor serii (poprawSerie): powtorzenia + ciezar do dalszych serii
    ok = ok && a1["t"] instanceof Double && a1["dt"] instanceof Double;
    t.poprawSerie(0, 9, 22.5);
    ok = ok && a1["r"] == 9 && t.cw[1]["kg"] == 22.5;
    t.poprawSerie(0, 8, 20.0);
    ok = ok && a1["r"] == 8 && b1["r"] == 13 && b1["kg"] == 12.5 && t.cw[2]["kg"] == 12.5;
    if (!ok) {
        log.error("A1 " + a1["r"] + ", B1 " + b1["r"] + " x " + b1["kg"]);
    }
    t.dodajSerie();                      // biezace = A: 3 serie
    ok = ok && t.cw[1]["s"] == 3;
    t.odrzuc();
    return ok;
}

// licznik: 10 powtorzen (okres 2 s) na osi Y, grawitacja na Z, szum; potem spowalnianie i slabszy ruch -> vl > 0
(:test)
function testLicznik(log as Test.Logger) as Boolean {
    var l = new LicznikPowtorzen();
    var x = [] as Array<Number>;
    var y = [] as Array<Number>;
    var z = [] as Array<Number>;
    var faza = 0.0;
    for (var i = 0; i < 25 * 24; i++) {
        var post = i.toFloat() / (25 * 24);                 // 0..1 przez serie
        var okres = 2.0 + 1.2 * post;                       // powtorzenia coraz wolniejsze
        var amp = 300.0 * (2.0 / okres) * (2.0 / okres);    // staly zakres ruchu: wolniej = mniejsze przyspieszenie
        faza += 2 * Math.PI / (okres * 25);
        if (faza > 2 * Math.PI * 10) {
            faza = 2 * Math.PI * 10;                        // po 10 powt. stoi
        }
        var szum = ((i * 7919) % 41) - 20;
        x.add(szum / 2);
        y.add((amp * Math.sin(faza) + szum).toNumber());
        z.add(1000 + szum);
    }
    // jak z czujnika: paczki po 25 probek
    for (var i = 0; i < x.size(); i += 25) {
        l.dodaj(x.slice(i, i + 25), y.slice(i, i + 25), z.slice(i, i + 25));
    }
    var f = l.cechy();
    var ok = l.liczba() >= 9 && l.liczba() <= 11 && l.dominujaca() == 1 && f != null && (f["vl"] as Float) > 0.15;
    if (!ok) {
        log.error("powt " + l.liczba() + " os " + l.dominujaca() + " cechy " + f);
    }
    return ok;
}

// bez ruchu (maszyna na nogi): 0 powtorzen
(:test)
function testBezRuchu(log as Test.Logger) as Boolean {
    var l = new LicznikPowtorzen();
    var x = [] as Array<Number>;
    for (var i = 0; i < 25 * 30; i++) {
        x.add(((i * 7919) % 41) - 20);
    }
    l.dodaj(x, x, x);
    if (l.liczba() != 0) {
        log.error("powt " + l.liczba());
    }
    return l.liczba() == 0;
}

// RIR: model startowy i dopasowanie z odpowiedzi
(:test)
function testRir(log as Test.Logger) as Boolean {
    var n = "_test_rir_";
    var w = Application.Storage.getValue("rir") as Dictionary or Null;
    if (w != null) {
        w.remove(n);
        Application.Storage.setValue("rir", w);
    }
    var ok = Rir.szacuj(n, {"vl" => 0.1}) == 4 && Rir.szacuj(n, {"vl" => 0.4}) == 0 && Rir.szacuj(n, null) == null;
    // Antek ma wiecej zapasu niz model startowy: przy vl 0.3 mowi 4
    for (var i = 0; i < 8; i++) {
        Rir.zapamietaj(n, 0.1 + 0.03 * (i % 4), 5 - (i % 4) / 2);
    }
    var po = Rir.szacuj(n, {"vl" => 0.3});
    ok = ok && po != null && (po as Number) >= 2;
    w = Application.Storage.getValue("rir") as Dictionary;
    w.remove(n);
    Application.Storage.setValue("rir", w);
    if (!ok) {
        log.error("RIR po kalibracji: " + po + " model " + Rir.model(n));
    }
    return ok;
}

// RIR: pytanie po kazdej serii, dopoki model sie uczy; potem tylko po ostatniej serii cwiczenia
(:test)
function testPytanieRir(log as Test.Logger) as Boolean {
    var n = "_test_pyt_";
    var w = Application.Storage.getValue("rir") as Dictionary or Null;
    if (w != null) {
        w.remove(n);
        Application.Storage.setValue("rir", w);
    }
    var ok = Rir.pytac(n, false) && Rir.pytac(n, true) && !Rir.nauczony(n);
    for (var i = 0; i < 6; i++) {                  // odpowiedzi zgodne z modelem startowym
        var vl = 0.1 + 0.05 * i;
        Rir.zapamietaj(n, vl, Math.round(Rir.A0 + Rir.B0 * vl).toNumber());
    }
    ok = ok && Rir.nauczony(n) && !Rir.pytac(n, false) && Rir.pytac(n, true);
    w = Application.Storage.getValue("rir") as Dictionary;
    w.remove(n);
    Application.Storage.setValue("rir", w);
    if (!ok) {
        log.error("pytanie RIR");
    }
    return ok;
}

// zrob teraz / na koniec / dolaczenie do biezacego / usuniecie z multiserii; multiseria od Trenera; cur sledzi id
(:test)
function testKolejnosc(log as Test.Logger) as Boolean {
    var t = new Trening(Pom.planTestowy());
    t.bezNagrywania = true;
    t.lap(); t.lap();                                   // rozgrzewka zrobiona, przerwa przed A (cur 1)
    var ok = Pom.krok(t, FAZA_PRZERWA, 1, log, "przed A");
    t.zrobTeraz(4);                                     // D przed A+B
    ok = ok && t.cur == 1 && t.cw[1]["n"].equals("D") && t.cw[2]["n"].equals("A");
    t.naKoniec(1);                                      // D z powrotem na koniec, biezace = A
    ok = ok && t.cw[4]["n"].equals("D") && t.cw[t.cur]["n"].equals("A");
    // A+B jest od Trenera: nie da sie do niej dolaczyc, a usunac tylko przed startem
    ok = ok && t.odTrenera(1) && !t.moznaDolaczyc(3) && t.moznaUsunac(2);
    t.lap();                                            // start serii A: grupa ruszyla
    ok = ok && !t.moznaUsunac(1) && !t.moznaUsunac(2);
    t.lap(); t.lap(); t.lap();                          // A1, przejscie, B1 -> przerwa przed A2
    t.usunZGrupy(2);
    ok = ok && t.wGrupie(1) && t.wGrupie(2);            // nadal razem
    if (!ok) {
        log.error("trener: cur " + t.cur + " faza " + t.faza);
    }
    // C jako biezace (wlasne), D dolacza do niego, potem wychodzi
    var t2 = new Trening(Pom.planTestowy());
    t2.bezNagrywania = true;
    t2.cur = 3;
    ok = ok && t2.moznaDolaczyc(4) && !t2.moznaDolaczyc(0) && !t2.moznaDolaczyc(3);
    t2.dolaczDoBiezacego(4);
    ok = ok && t2.wGrupie(3) && t2.cw[4]["g"] == t2.cw[3]["g"] && t2.cw[4]["n"].equals("D") && t2.moznaUsunac(4);
    t2.usunZGrupy(3);                                   // C wychodzi: staje za D
    ok = ok && t2.cw[3]["n"].equals("D") && t2.cw[4]["n"].equals("C") && !t2.wGrupie(3) && t2.cur == 4;
    ok = ok && (t2.cwId(t2.cw[4]["id"] as Number)["n"] as String).equals("C");
    if (!ok) {
        var s = "";
        for (var i = 0; i < t2.cw.size(); i++) {
            s += t2.cw[i]["n"] + "/" + t2.cw[i]["g"] + " ";
        }
        log.error("kolejnosc: " + s + " cur " + t2.cur);
    }
    t.odrzuc();
    t2.odrzuc();
    return ok;
}

// nauka: przeliczenie jednego kanalu tym samym algorytmem; wzorce ruchu z nazwy / kategorii
(:test)
function testNaukaIWzorce(log as Test.Logger) as Boolean {
    var p = [] as Array<Number>;
    for (var i = 0; i < 25 * 20; i++) {
        p.add((300 * Math.sin(2 * Math.PI * i / 50.0) + ((i * 7919) % 41) - 20).toNumber());
    }
    var n = PowtNauka.licz(p, 0.55, 15);
    var ok = n >= 9 && n <= 11;
    if (!ok) {
        log.error("licz " + n);
    }
    var w1 = Cwiczenia.wzorzec({"n" => "Wyciskanie hantli skos"});
    var w2 = Cwiczenia.wzorzec({"n" => "Przysiad ze sztangą"});
    var w3 = Cwiczenia.wzorzec({"n" => "Cokolwiek", "k" => "row/Dumbbell Row"});
    var w4 = Cwiczenia.wzorzec({"n" => "Wyciskanie nad głowę"});
    var w5 = Cwiczenia.wzorzec({"n" => "x", "k" => "calf_raise/Standing Calf Raise"});
    var w6 = Cwiczenia.wzorzec({"n" => "Prostowanie nóg na maszynie"});
    ok = ok && Cwiczenia.glowne(w5).indexOf(Cwiczenia.LYDKI) >= 0 && Cwiczenia.glowne(w6).indexOf(Cwiczenia.CZWOROGLOWE) >= 0;
    ok = ok && Cwiczenia.glowne(w1).indexOf(Cwiczenia.KLATKA) >= 0 && Cwiczenia.glowne(w2).indexOf(Cwiczenia.CZWOROGLOWE) >= 0
        && Cwiczenia.glowne(w3).indexOf(Cwiczenia.PLECY) >= 0 && Cwiczenia.glowne(w4).indexOf(Cwiczenia.BARKI) >= 0;
    if (!ok) {
        log.error("wzorce " + w1 + " " + w2 + " " + w3 + " " + w4);
    }
    return ok;
}

// ustawienia z telefonu maja pierwszenstwo przed Konfig; spacje i "/" na koncu adresu obciete
(:test)
function testUstawienia(log as Test.Logger) as Boolean {
    var stUrl = Application.Properties.getValue("url");
    var stTok = Application.Properties.getValue("token");
    Application.Properties.setValue("url", " https://przyklad.test/ ");
    Application.Properties.setValue("token", "abc");
    var ok = Siec.url().equals("https://przyklad.test") && Siec.token().equals("abc") && Siec.skonfigurowane();
    Application.Properties.setValue("url", "");
    ok = ok && Siec.url().equals(Konfig.URL);
    Application.Properties.setValue("url", stUrl == null ? "" : stUrl as String);
    Application.Properties.setValue("token", stTok == null ? "" : stTok as String);
    ok = ok && Siec.dzienKrotko("2026-12-09").equals("śr 09.12") && Siec.dzienKrotko("2026-12-13").equals("nd 13.12");
    if (!ok) {
        log.error("url '" + Siec.url() + "' dzien " + Siec.dzienKrotko("2026-12-09"));
    }
    return ok;
}

// talerze na strone, rekord (e1RM) wzgledem historii i innych serii, przerwa +30 s
(:test)
function testTalerzeRekordy(log as Test.Logger) as Boolean {
    var t1 = Cwiczenia.naStrone(72.5);
    var ok = t1.size() == 2 && t1[0] == 0 && t1[1] == 6 && Cwiczenia.naStrone(100.0).size() == 2 && Cwiczenia.naStrone(20.0).size() == 0;
    ok = ok && (Trening.e1rm(10, 60.0) - 80.0).abs() < 0.01;
    var st = Application.Storage.getValue("rekordy");
    Application.Storage.setValue("rekordy", {"C" => 60.0});
    var t = new Trening(Pom.planTestowy());
    t.bezNagrywania = true;
    t.cur = 3;                                          // C: 8 x 50 kg -> e1RM 63,3 > 60
    t.lap(); t.lap();
    ok = ok && t.rekordDo > 0 && t.rekordTekst.find("63.3") != null;
    t.poprawSerie(t.log.size() - 1, 5, 50.0);           // poprawka: 5 x 50 = 58,3 < 60 -> bez rekordu
    ok = ok && t.rekordDo == 0;
    t.zapiszRekordy();
    ok = ok && ((Application.Storage.getValue("rekordy") as Dictionary)["C"] as Float) < 60.01;
    // przerwa +30 s
    var p0 = t.przerwaDo;
    t.wydluzPrzerwe(30);
    ok = ok && (t.faza != FAZA_PRZERWA || p0 == 0 || t.przerwaDo == p0 + 30);
    Application.Storage.setValue("rekordy", st);
    if (!ok) {
        log.error("talerze " + t1 + " rekord " + t.rekordTekst + " do " + t.rekordDo);
    }
    t.odrzuc();
    return ok;
}

// edytor: kg zaokraglone do 0,25, czesc po przecinku osobno z przeniesieniem; wyswietlanie 22.25
(:test)
function testEdytorKg(log as Test.Logger) as Boolean {
    var t = new Trening(Pom.planTestowy());
    t.bezNagrywania = true;
    t.cur = 3;
    t.cw[3]["kg"] = 22.3;
    var e = new EdycjaView(t, -1, EdycjaView.POLE_KGU, false);
    var ok = (e.kg() - 22.25).abs() < 0.001;
    e.zmien(1);                                          // 22.5
    e.zmien(1);                                          // 22.75
    e.zmien(1);                                          // 23.0 (przeniesienie)
    ok = ok && (e.kg() - 23.0).abs() < 0.001;
    e.zmien(-1);                                         // 22.75
    e.wybierz(e.pola.indexOf(EdycjaView.POLE_KG));        // jednosci
    e.zmien(-3);                                         // 9 (w kolko, bez przeniesienia) -> 29.75
    ok = ok && (e.kg() - 29.75).abs() < 0.001;
    e.wybierz(e.pola.indexOf(EdycjaView.POLE_KG100));     // setki
    e.zmien(1);                                          // 129.75
    e.wybierz(e.pola.indexOf(EdycjaView.POLE_KG10));      // dziesiatki
    e.zmien(-2);                                         // 109.75
    ok = ok && (e.kg() - 109.75).abs() < 0.001;
    ok = ok && TreningView.kg(22.25).equals("22.25") && TreningView.kg(22.5).equals("22.5") && TreningView.kg(20).equals("20");
    if (!ok) {
        log.error("kg " + e.kg());
    }
    t.odrzuc();
    return ok;
}

// rekordy z Trenera: lepszy wygrywa, moj lepszy zostaje; opis z data
(:test)
function testRekordySync(log as Test.Logger) as Boolean {
    var st = Application.Storage.getValue("rekordy");
    Application.Storage.setValue("rekordy", {"A" => [50.0, 40.0, 8, "01.12.2026"], "B" => 90.0});
    var ile = Rekordy.polacz({"A" => [60.0, 45.0, 10, "10.11.2026", "Siłka Pull"], "B" => [80.0, 60.0, 10, "02.11.2026", "x"],
        "C" => [30.0, 20.0, 15, "05.11.2026", "y"], "D" => "zle"});
    var ok = ile == 2 && (Rekordy.e1rm("A") - 60.0).abs() < 0.01 && (Rekordy.e1rm("B") - 90.0).abs() < 0.01
        && Rekordy.e1rm("C") != null && Rekordy.e1rm("D") == null;
    ok = ok && "45 kg × 10 · 10.11.2026".equals(Rekordy.opis("A")) && Rekordy.opis("B") == null;
    Application.Storage.setValue("rekordy", st);
    if (!ok) {
        log.error("ile " + ile + " A " + Rekordy.opis("A"));
    }
    return ok;
}

// rozgrzewka przed ciezkim bojem ze sztanga (osobny log), progresja po serii z RIR >= 2, ETA, wynik
(:test)
function testRozgrzewkaProgresja(log as Test.Logger) as Boolean {
    var st = Application.Storage.getValue("rozgrzewka");
    Application.Storage.setValue("rozgrzewka", true);
    var t = new Trening({"id" => 9, "t" => "x", "c" => [
        {"n" => "Przysiad ze sztangą", "s" => 2, "r" => 5, "kg" => 60, "p" => 120},
        {"n" => "Uginanie", "s" => 1, "r" => 10, "kg" => 12, "p" => 60}]});
    t.bezNagrywania = true;
    var e0 = t.eta();
    var ok = t.rozgrzewka().size() == 3 && ((t.rozg[0] as Array)[0] as Float) == 25.0 && ((t.rozg[2] as Array)[0] as Float) == 47.5;
    ok = ok && e0[0] > 500 && e0[1] > e0[0];
    for (var i = 0; i < 3; i++) {
        t.lap();                                          // start rozgrzewki
        ok = ok && t.wRozg;
        t.lap();                                          // koniec rozgrzewki -> przerwa
        ok = ok && t.faza == FAZA_PRZERWA && t.cur == 0 && t.przerwaDo == (i < 2 ? 45 : 90);
    }
    ok = ok && t.rozgLog.size() == 3 && t.log.size() == 0 && t.cw[0]["d"] == 0;
    t.lap();                                              // seria robocza
    ok = ok && !t.wRozg && t.faza == FAZA_SERIA;
    t.lap(); t.log[0]["rir"] = 3;
    t.lap(); t.lap(); t.log[1]["rir"] = 2;                // druga seria -> uginanie
    t.lap(); t.lap(); t.log[2]["rir"] = 1;                // uginanie RIR 1 -> bez progresji
    var pp = t.progresja();
    ok = ok && pp.size() == 1 && (pp[0] as Dictionary)["n"].equals("Przysiad ze sztangą")
        && ((pp[0] as Dictionary)["kg"] as Float) == 62.5;
    var w = t.wynik();
    ok = ok && (w["rozg"] as Array).size() == 3 && (w["pp"] as Array).size() == 1;
    ok = ok && (t.tonaz() - (60 * 5 * 2 + 12 * 10)).abs() < 0.1 && t.serieRobocze() == 3;
    if (!ok) {
        log.error("rozg " + t.rozgLog.size() + " log " + t.log.size() + " pp " + pp + " eta " + e0);
    }
    Application.Storage.setValue("rozgrzewka", st == null ? true : st);
    t.odrzuc();
    return ok;
}
