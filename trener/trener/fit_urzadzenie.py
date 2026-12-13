"""Minimalny czytnik/łatacz plików FIT: odczyt i podmiana urządzenia (producent + model) w file_id i w device_info
urządzenia nagrywającego (device_index 0). Po co: jazda z MyWhoosh wrzucona do Garmina „jako Edge 1050” liczy się do
statusu treningowego i obciążenia (pliki z obcych urządzeń Garmin pomija). Suma CRC liczona od nowa."""
import struct

_CRC = [0x0000, 0xCC01, 0xD801, 0x1400, 0xF001, 0x3C00, 0x2800, 0xE401,
        0xA001, 0x6C00, 0x7800, 0xB401, 0x5000, 0x9C01, 0x8801, 0x4400]


def crc(dane, c=0):
    for b in dane:
        t = _CRC[c & 0xF]
        c = (c >> 4) & 0x0FFF
        c = c ^ t ^ _CRC[b & 0xF]
        t = _CRC[c & 0xF]
        c = (c >> 4) & 0x0FFF
        c = c ^ t ^ _CRC[(b >> 4) & 0xF]
    return c


def _pola(dane):
    """-> lista (global_msg, {nr_pola: (offset, rozmiar, big_endian)}) dla każdej wiadomości z danymi"""
    hs = dane[0]
    if dane[8:12] != b".FIT":
        raise ValueError("to nie jest plik FIT")
    koniec = hs + struct.unpack_from("<I", dane, 4)[0]
    defs, wyn, i = {}, [], hs
    while i < koniec:
        h = dane[i]
        i += 1
        if h & 0x80:                                   # skompresowany znacznik czasu: wiadomość z danymi
            lok = (h >> 5) & 0x3
        elif h & 0x40:                                 # definicja
            lok, dev = h & 0x0F, h & 0x20
            big = dane[i + 1] == 1
            glob = struct.unpack_from(">H" if big else "<H", dane, i + 2)[0]
            n = dane[i + 4]
            pola = [(dane[i + 5 + 3 * k], dane[i + 6 + 3 * k]) for k in range(n)]
            i += 5 + 3 * n
            dev_rozm = 0
            if dev:
                nd = dane[i]
                dev_rozm = sum(dane[i + 2 + 3 * k] for k in range(nd))
                i += 1 + 3 * nd
            defs[lok] = (glob, big, pola, dev_rozm)
            continue
        else:
            lok = h & 0x0F
        glob, big, pola, dev_rozm = defs[lok]
        mapa, o = {}, i
        for nr, rozm in pola:
            mapa[nr] = (o, rozm, big)
            o += rozm
        wyn.append((glob, mapa))
        i = o + dev_rozm
    return wyn


def _czytaj(dane, pole):
    o, rozm, big = pole
    if rozm == 1:
        return dane[o]
    if rozm == 2:
        return struct.unpack_from(">H" if big else "<H", dane, o)[0]
    if rozm == 4:
        return struct.unpack_from(">I" if big else "<I", dane, o)[0]
    return None


def urzadzenie(dane):
    """-> (producent, model) z file_id"""
    for glob, m in _pola(dane):
        if glob == 0:
            return (_czytaj(dane, m[1]) if 1 in m else None, _czytaj(dane, m[2]) if 2 in m else None)
    return (None, None)


def podmien(dane, producent, model):
    """kopia pliku z podmienionym producentem/modelem (file_id + device_info urządzenia 0) i nową sumą CRC"""
    b = bytearray(dane)
    def zapisz(pole, v):
        o, rozm, big = pole
        if rozm == 2:
            struct.pack_into(">H" if big else "<H", b, o, v)
    for glob, m in _pola(dane):
        if glob == 0:                                  # file_id: 1 = manufacturer, 2 = product
            if 1 in m: zapisz(m[1], producent)
            if 2 in m: zapisz(m[2], model)
        elif glob == 23 and 0 in m and _czytaj(dane, m[0]) in (0, None):   # device_info urządzenia nagrywającego
            if 2 in m: zapisz(m[2], producent)
            if 4 in m: zapisz(m[4], model)
    hs = b[0]
    koniec = hs + struct.unpack_from("<I", b, 4)[0]
    if hs == 14:                                       # CRC nagłówka (0 = nie liczony; zostawiamy jak jest)
        pass
    struct.pack_into("<H", b, koniec, crc(b[:koniec]))
    return bytes(b[:koniec + 2])
