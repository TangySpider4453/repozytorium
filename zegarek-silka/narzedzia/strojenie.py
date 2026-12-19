"""Strojenie licznika powtórzeń na nagranych seriach (tryb „Debug raw data” w apce).

1. Na siłowni: w apce przytrzymaj UP → „Debug raw data: On”. Każda seria idzie do Trenera
   (~/trener/dane/zegarek_surowe/<u>-<nr>.json, z poprawioną liczbą powtórzeń „r”).
2. Pobierz na komputer:  scp -r pi:trener/dane/zegarek_surowe .   (albo przez Sambę)
3. python strojenie.py zegarek_surowe            -> wynik obecnych ustawień, seria po serii
   python strojenie.py zegarek_surowe --szukaj   -> przeszukanie parametrów, najlepsze na górze
4. Najlepsze parametry wpisz w source/Powtorzenia.mc (alfaG, okno, k, minProg, minOdstep).

Algorytm = kopia LicznikPowtorzen/Detektor z Powtorzenia.mc (zmieniaj w obu miejscach).
"""
import itertools
import json
import math
import sys
from pathlib import Path

DOMYSLNE = {"alfaG": 0.04, "okno": 4, "k": 0.55, "minProg": 35.0, "minOdstep": 15}


class Detektor:
    def __init__(self):
        self.liczba, self.czasy, self.amplitudy, self.szarpania = 0, [], [], []
        self.pol, self.stan, self.ostatnie, self.granica = 0, 0, -1000, -1
        self.min = self.max = self.suma_j = self.poprz = 0.0
        self.probek = 0

    def probka(self, v, i, prog, min_odstep):
        if self.probek > 0:
            self.suma_j += abs(v - self.poprz)
        self.poprz = v
        self.probek += 1
        self.min, self.max = min(self.min, v), max(self.max, v)
        nowy = 1 if v > prog else (-1 if v < -prog else 0)
        if nowy == 0 or nowy == self.stan or i - self.ostatnie < min_odstep // 2:
            return
        if self.stan != 0:
            self.pol += 1
            self.liczba = (self.pol + 1) // 2
            if self.pol % 2 == 0:
                if self.granica >= 0:
                    self.czasy.append(i - self.granica)
                    self.amplitudy.append(self.max - self.min)
                    self.szarpania.append(self.suma_j / self.probek if self.probek else 0.0)
                self.granica = i
                self.min = self.max = v
                self.suma_j, self.probek = 0.0, 0
        else:
            self.pol, self.liczba = 1, 1
        self.stan, self.ostatnie = nowy, i


def licz(ax, ay, az, alfaG, okno, k, minProg, minOdstep):
    """-> (liczba powtórzeń, oś dominująca, detektor)"""
    g, buf, suma_b = [0.0] * 3, [[0.0] * okno for _ in range(3)], [0.0] * 3
    s1, s2, det = [0.0] * 3, [0.0] * 3, [Detektor() for _ in range(3)]
    n = 0
    for i in range(min(len(ax), len(ay), len(az))):
        for o, a in enumerate((ax[i], ay[i], az[i])):
            a = float(a)
            if n == 0:
                g[o] = a
            g[o] += alfaG * (a - g[o])
            poz, dyn = n % okno, a - g[o]
            suma_b[o] += dyn - buf[o][poz]
            buf[o][poz] = dyn
            v = suma_b[o] / min(n + 1, okno)
            s1[o] += v
            s2[o] += v * v
            m = s1[o] / (n + 1)
            war = s2[o] / (n + 1) - m * m
            prog = max(minProg, k * math.sqrt(war) if war > 0 else 0.0)
            det[o].probka(v, n, prog, minOdstep)
        n += 1
    war = [(s2[o] / n - (s1[o] / n) ** 2) if n else 0 for o in range(3)]
    dom = max(range(3), key=lambda o: war[o])
    return det[dom].liczba, dom, det[dom]


def serie(katalog):
    for p in sorted(Path(katalog).glob("*.json")):
        d = json.loads(p.read_text(encoding="utf-8"))
        if d.get("r") is not None and d.get("ay"):
            yield p.name, d


def ocena(dane, par):
    bledy = [licz(d["ax"], d["ay"], d["az"], **par)[0] - d["r"] for _, d in dane]
    return sum(abs(b) for b in bledy), sum(1 for b in bledy if b == 0), bledy


def main():
    if len(sys.argv) < 2:
        print(__doc__)
        return
    dane = list(serie(sys.argv[1]))
    if not dane:
        print("brak serii z poprawioną liczbą powtórzeń (pole r)")
        return
    if "--szukaj" in sys.argv:
        siatka = {"alfaG": [0.02, 0.04, 0.08], "okno": [2, 4, 6], "k": [0.35, 0.45, 0.55, 0.7, 0.9],
                  "minProg": [20.0, 35.0, 60.0], "minOdstep": [10, 15, 20, 30]}
        wyniki = []
        for wart in itertools.product(*siatka.values()):
            par = dict(zip(siatka, wart))
            suma, trafione, _ = ocena(dane, par)
            wyniki.append((suma, -trafione, par))
        wyniki.sort(key=lambda w: (w[0], w[1]))
        print(f"{len(dane)} serii; najlepsze (suma |błędów|, trafione dokładnie):")
        for suma, tr, par in wyniki[:10]:
            print(f"  {suma:4d}  {-tr:3d}/{len(dane)}  {par}")
        return
    suma, trafione, bledy = ocena(dane, DOMYSLNE)
    for (nazwa, d), b in zip(dane, bledy):
        print(f"{nazwa:28s} {d.get('n', '')[:30]:30s} prawda {d['r']:3d}  licznik {d['r'] + b:3d}  ({b:+d})")
    print(f"suma |błędów| {suma}, dokładnie {trafione}/{len(dane)}  (ustawienia {DOMYSLNE})")


if __name__ == "__main__":
    main()
