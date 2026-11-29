#!/usr/bin/env python3
"""YAEC - rigenera la tabella TGAL144 di YAEC.cs (temperatura galattica del cielo a 144 MHz lungo l'eclittica).

Fonte: mappa a 408 MHz di Haslam et al., A&AS 47, 1 (1982), gia' nella cartella dati/cielo
(haslam1982_gal408.bin.gz: HEALPix nside 128, RING, equatoriali J2000, senza la parte extragalattica).
Metodo: fascio gaussiano di 15 gradi (Yagi EME tipica a 144 MHz), poi scala 408 -> 144 MHz con indice 2,6.
La tabella ha 180 valori, longitudine eclittica 2, 4, ... 360 gradi.

Uso: pip install healpy numpy ; python tools/tsky_eclittica.py
"""
import gzip
import os

import healpy as hp
import numpy as np

QUI = os.path.dirname(os.path.abspath(__file__))
MAPPA = os.path.join(QUI, "..", "dati", "cielo", "haslam1982_gal408.bin.gz")

FWHM_GRADI = 15.0
INDICE = 2.6
OBLIQUITA = 23.4393  # J2000

m = np.frombuffer(gzip.open(MAPPA).read(), dtype="<f4").astype(float)
m = hp.smoothing(m, fwhm=np.radians(FWHM_GRADI))
lam = np.radians(np.arange(1, 181) * 2.0)
eps = np.radians(OBLIQUITA)
ra = np.degrees(np.arctan2(np.sin(lam) * np.cos(eps), np.cos(lam))) % 360.0
dec = np.degrees(np.arcsin(np.sin(lam) * np.sin(eps)))
t = hp.get_interp_val(m, np.radians(90.0 - dec), np.radians(ra)) * (408.0 / 144.0) ** INDICE
t = np.rint(t).astype(int)
for i in range(0, 180, 10):
    print("             " + ", ".join("%4d" % v for v in t[i:i + 10]) + ("," if i < 170 else ""))
