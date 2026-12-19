"""Trening rowerowy z planu → plik .zwo (Zwift; MyWhoosh też go importuje). Moc jako ułamek FTP."""
from xml.sax.saxutils import escape, quoteattr

STREFA = [.5, .65, .82, .97, 1.12, 1.3, 1.6]          # środek stref mocy 1–7 (ułamek FTP)
DOMYSLNIE = {"rozgrzewka": (.45, .65), "praca": (.72, .72), "odpoczynek": (.5, .5), "schlodzenie": (.6, .45)}


def _moc(k, ftp):
    """(od, do) jako ułamek FTP dla kroku"""
    cel = k.get("cel") or "brak"
    if cel == "moc" and k.get("od") and k.get("do") and ftp:
        return k["od"] / ftp, k["do"] / ftp
    if cel in ("strefa_mocy", "strefa_tetna") and k.get("strefa"):
        z = STREFA[min(7, max(1, int(k["strefa"]))) - 1]
        return z, z
    return DOMYSLNIE.get(k.get("rodzaj"), (.6, .6))


def _sek(k):
    if k.get("czas_min"):
        return int(round(float(k["czas_min"]) * 60))
    return int(round(float(k.get("dystans_km") or 1) * 2.2 * 60))   # jak budowa.czas_min: ~27 km/h


def _napis(k):
    o = (k.get("opis") or "").strip()
    return f'<textevent timeoffset="5" message={quoteattr(o[:120])}/>' if o else ""


def _krok(k, ftp):
    od, do = _moc(k, ftp)
    s, r = _sek(k), k.get("rodzaj")
    if r == "rozgrzewka":
        return f'<Warmup Duration="{s}" PowerLow="{min(od, do):.2f}" PowerHigh="{max(od, do):.2f}">{_napis(k)}</Warmup>'
    if r == "schlodzenie":                            # Zwift: PowerLow = moc na starcie, PowerHigh = na końcu
        return f'<Cooldown Duration="{s}" PowerLow="{max(od, do):.2f}" PowerHigh="{min(od, do):.2f}">{_napis(k)}</Cooldown>'
    return f'<SteadyState Duration="{s}" Power="{(od + do) / 2:.2f}">{_napis(k)}</SteadyState>'


def buduj(t, ftp):
    """t: wiersz planu (kroki jako lista) → tekst pliku .zwo"""
    kroki = []
    for k in t.get("kroki") or []:
        if k.get("rodzaj") == "powtorz":
            wew, razy = k.get("kroki") or [], int(k.get("razy") or 1)
            if len(wew) == 2:                             # klasyczne interwały: praca / odpoczynek
                (a, b), (c, d) = _moc(wew[0], ftp), _moc(wew[1], ftp)
                kroki.append(f'<IntervalsT Repeat="{razy}" OnDuration="{_sek(wew[0])}" OffDuration="{_sek(wew[1])}" '
                             f'OnPower="{(a + b) / 2:.2f}" OffPower="{(c + d) / 2:.2f}">{_napis(wew[0])}</IntervalsT>')
            else:
                kroki += [_krok(x, ftp) for _ in range(razy) for x in wew]
        else:
            kroki.append(_krok(k, ftp))
    return (f'<workout_file>\n  <author>Trener</author>\n  <name>{escape(t.get("tytul") or "Trening")}</name>\n'
            f'  <description>{escape((t.get("opis") or "")[:600])}</description>\n  <sportType>bike</sportType>\n  <tags/>\n'
            f'  <workout>\n    ' + "\n    ".join(kroki) + "\n  </workout>\n</workout_file>\n")
