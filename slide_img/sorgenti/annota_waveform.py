#!/usr/bin/env python3
"""Sovrappone alla waveform i cerchietti che marcano le transizioni di stato.

Parte da sim_waveform_raw.png, lo screenshot di xsim con le colonne Name e
Value, e produce sim_waveform_annotata.png, dove ogni cambio di stato della
macchina e' cerchiato e numerato, con una legenda che spiega da cosa e'
causato.

Le coordinate dei marcatori sono espresse in nanosecondi di tempo simulato e
convertite in pixel con i due riferimenti T0_PX / T1_PX misurati sulla riga
dei righelli dello screenshot: se ricatturi l'immagine con uno zoom diverso,
basta rimisurare quei due valori.

Uso:  python3 doc/images/annota_waveform.py
"""

import os
from PIL import Image, ImageDraw, ImageFont

SRC = "doc/images/sim_waveform_raw.png"
DST = "doc/images/sim_waveform_annotata.png"

# --- taratura dell'asse dei tempi, misurata sullo screenshot ---------------
# Verificata su due riferimenti indipendenti: il fronte di discesa di rst a
# 70 ns e il passo del clock a 50 MHz (44 px ogni mezzo periodo).
T0_NS, T0_PX = 0.0,   418.7    # istante zero
T1_NS, T1_PX = 500.0, 2612.7   # ultima tacca da 500 ns

# --- riga della traccia tx_fsm, in pixel -----------------------------------
Y_FSM = 499          # centro verticale della riga tx_fsm
R     = 17           # raggio dei cerchietti

AMBRA  = (201, 162, 39)
TESTO  = (29, 29, 31)
GRIGIO = (110, 110, 115)

# --- eventi da marcare: (istante in ns, numero, causa) ---------------------
EVENTI = [
    (130.0, "1", "txf_cnt \u2260 0: c'\u00e8 un campione in coda, la FSM lo preleva"),
    (150.0, "2", "sempre: LSB_REQ dura un ciclo, il tempo di alzare tx_start"),
    (190.0, "3", "tx_busy = 1: la UART ha accettato il byte basso"),
    (270.0, "4", "tx_busy = 0: byte basso trasmesso, si passa all'alto"),
    (330.0, "5", "tx_busy = 1: la UART ha accettato il byte alto"),
    (410.0, "6", "tx_busy = 0: campione completo, ritorno a IDLE"),
]


def ns2px(ns):
    return T0_PX + (ns - T0_NS) * (T1_PX - T0_PX) / (T1_NS - T0_NS)


def font(dim):
    for percorso in ("/System/Library/Fonts/Supplemental/Arial Bold.ttf",
                     "/System/Library/Fonts/Helvetica.ttc"):
        if os.path.exists(percorso):
            try:
                return ImageFont.truetype(percorso, dim)
            except OSError:
                pass
    return ImageFont.load_default()


if not os.path.exists(SRC):
    raise SystemExit(f"manca il file: {SRC}")

base = Image.open(SRC).convert("RGB")
larg, alt = base.size

# Striscia bianca in fondo per la legenda
righe = len(EVENTI)
h_leg = 42 + righe * 34
out = Image.new("RGB", (larg, alt + h_leg), (255, 255, 255))
out.paste(base, (0, 0))
d = ImageDraw.Draw(out)

f_num = font(22)
f_leg = font(23)

for ns, numero, _ in EVENTI:
    x = ns2px(ns)
    d.ellipse([x - R, Y_FSM - R, x + R, Y_FSM + R], outline=AMBRA, width=4)
    # pallino numerato appena sopra la traccia
    cx, cy = x, Y_FSM - R - 20
    d.ellipse([cx - 15, cy - 15, cx + 15, cy + 15], fill=AMBRA)
    bb = d.textbbox((0, 0), numero, font=f_num)
    d.text((cx - (bb[2] - bb[0]) / 2, cy - (bb[3] - bb[1]) / 2 - 2),
           numero, fill=(255, 255, 255), font=f_num)

d.line([(0, alt + 1), (larg, alt + 1)], fill=(210, 210, 214), width=2)
y = alt + 20
for ns, numero, causa in EVENTI:
    d.ellipse([30, y + 2, 56, y + 28], fill=AMBRA)
    bb = d.textbbox((0, 0), numero, font=f_num)
    d.text((43 - (bb[2] - bb[0]) / 2, y + 15 - (bb[3] - bb[1]) / 2 - 2),
           numero, fill=(255, 255, 255), font=f_num)
    d.text((72, y + 3), f"{ns:.0f} ns", fill=GRIGIO, font=f_leg)
    d.text((190, y + 3), causa, fill=TESTO, font=f_leg)
    y += 34

out.save(DST)
print(f"scritto {DST}  {out.size[0]}x{out.size[1]}")
