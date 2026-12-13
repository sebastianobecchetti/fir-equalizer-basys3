#!/usr/bin/env python3
"""Spezza lo screenshot della waveform in due meta' impilate.

Lo screenshot di xsim e' largo e basso (circa 3,5:1): inserito a tutta larghezza
pagina diventa alto pochi centimetri e le tredici tracce non si leggono. Qui la
finestra temporale viene tagliata a meta' e le due meta' impilate una sopra
l'altra, ripetendo in entrambe la colonna dei nomi. Il risultato e' quasi
quadrato e raddoppia la scala orizzontale.

Uso:  python3 doc/images/split_waveform.py sorgente.png
      (senza argomenti riusa doc/images/sim_waveform_raw.png)
"""

import sys
import os
from PIL import Image

SRC_DEFAULT = "doc/images/sim_waveform_raw.png"
DST         = "doc/images/sim_waveform.png"

# Colonna in cui inizia il pannello nero delle forme d'onda, misurata sullo
# screenshot: a sinistra ci sono le colonne Name e Value, che vanno ripetute.
X_PANEL = 443

GAP        = 18            # spazio fra le due meta'
BG         = (255, 255, 255)
SEP        = (210, 210, 214)

src = sys.argv[1] if len(sys.argv) > 1 else SRC_DEFAULT
if not os.path.exists(src):
    sys.exit(f"sorgente non trovata: {src}")

im = Image.open(src).convert("RGB")
w, h = im.size

etichette = im.crop((0, 0, X_PANEL, h))       # colonne Name + Value
panel_w   = w - X_PANEL
meta      = panel_w // 2

sinistra = im.crop((X_PANEL,        0, X_PANEL + meta, h))
destra   = im.crop((X_PANEL + meta, 0, w,              h))

out_w = X_PANEL + meta
out_h = h * 2 + GAP
out = Image.new("RGB", (out_w, out_h), BG)

out.paste(etichette, (0, 0))
out.paste(sinistra,  (X_PANEL, 0))
out.paste(etichette, (0, h + GAP))
out.paste(destra,    (X_PANEL, h + GAP))

# Filetto di separazione fra le due meta'
for y in range(h + GAP // 2 - 1, h + GAP // 2 + 1):
    for x in range(out_w):
        out.putpixel((x, y), SEP)

out.save(DST)
print(f"scritto {DST}  {out.size[0]}x{out.size[1]}")
