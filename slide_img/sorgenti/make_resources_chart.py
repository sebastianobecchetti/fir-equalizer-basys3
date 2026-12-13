#!/usr/bin/env python3
"""Rigenera images/resources.png dai dati del report di utilizzo post place & route.

Fonte dei numeri:
  progetto_vivado/fir_bank_ip/fir_bank_ip.runs/impl_1/
      subbank_filter_top_utilization_placed.rpt

Uso:  python3 doc/images/make_resources_chart.py
"""

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt

DEVICE = "Artix-7 xc7a35ti-CPG236-1L"

# (etichetta, usati, disponibili)  -- ordine dal basso verso l'alto nel grafico
RISORSE = [
    ("IOB",        22,    106),
    ("Slice LUT",  755,   20800),
    ("Slice Reg",  4919,  41600),
    ("BRAM 18K",   78,    100),
    ("DSP48E1",    84,    90),
]

NAVY   = "#15344a"
TEAL   = "#22708f"
ORANGE = "#e8a055"
TRACK  = "#e8eef1"

fig, ax = plt.subplots(figsize=(11.5, 5.0), dpi=160)

etichette = [r[0] for r in RISORSE]
y = range(len(RISORSE))

for i, (nome, usati, tot) in enumerate(RISORSE):
    perc = 100.0 * usati / tot
    # La risorsa piu' sollecitata viene evidenziata in arancione.
    colore = ORANGE if perc >= 90 else TEAL
    ax.barh(i, 100, color=TRACK, height=0.52, zorder=1)
    ax.barh(i, perc, color=colore, height=0.52, zorder=2)
    # Il testo va dentro la barra se c'e' spazio, altrimenti subito dopo.
    dentro = perc > 55
    ax.text(perc - 1.5 if dentro else perc + 1.5, i,
            f"{usati} / {tot}  ({perc:.1f} %)",
            va="center", ha="right" if dentro else "left",
            color="white" if dentro else NAVY,
            fontsize=13, fontweight="bold", zorder=3)

ax.set_yticks(list(y))
ax.set_yticklabels(etichette, fontsize=14, color=NAVY)
ax.set_xlim(0, 100)
ax.set_xticks([0, 20, 40, 60, 80, 100])
ax.tick_params(axis="x", labelsize=12, colors=NAVY)
ax.set_xlabel(f"Utilizzo [%] — {DEVICE}", fontsize=13, color=NAVY, labelpad=10)
ax.set_title("Occupazione risorse dopo place & route",
             fontsize=17, fontweight="bold", color=NAVY, pad=16)

ax.xaxis.grid(True, color="white", linewidth=1.2, zorder=0)
ax.set_axisbelow(False)
for lato in ("top", "right", "left"):
    ax.spines[lato].set_visible(False)
ax.spines["bottom"].set_color(NAVY)

fig.tight_layout()
fig.savefig("doc/images/resources.png", facecolor="white")
print("scritto doc/images/resources.png")
