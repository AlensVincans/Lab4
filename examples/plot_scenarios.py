# Grafiki no results/scenarios_summary.csv.
#   python examples/plot_scenarios.py
import csv
import os
import sys

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt

out = sys.argv[1] if len(sys.argv) > 1 else "results"
with open(os.path.join(out, "scenarios_summary.csv"), newline="") as f:
    rows = list(csv.DictReader(f))

modes = sorted({r["mode"] for r in rows})


def series(mode, key):
    rs = sorted((r for r in rows if r["mode"] == mode), key=lambda r: float(r["demand"]))
    return [float(r["demand"]) for r in rs], [float(r[key]) for r in rs], rs


def label(rs):
    return f"{rs[0]['mode']} ({rs[0]['green_ns']}/{rs[0]['green_ew']} s)"


# 1. Vidējā aizkave pret intensitāti
fig, ax = plt.subplots(figsize=(7, 4.5))
for mode in modes:
    x, y, rs = series(mode, "delay_mean_s")
    _, err, _ = series(mode, "delay_sd_s")
    ax.errorbar(x, y, yerr=err, marker="o", capsize=3, label=label(rs))
ax.set_yscale("log")
ax.set_xlabel("Intensitāte (reizes pret bāzes intensitāti)")
ax.set_ylabel("Vidējā aizkave uz vienu auto, s (log)")
ax.set_xticks(sorted({float(r["demand"]) for r in rows}))
ax.grid(True, which="both", alpha=0.3)
ax.legend(title="Režīms Z-D/A-R zaļais")
fig.tight_layout()
fig.savefig(os.path.join(out, "scenarios_delay.png"), dpi=150)

# 2. Vidējā maksimālā rinda pret intensitāti
fig, ax = plt.subplots(figsize=(7, 4.5))
for mode in modes:
    x, y, rs = series(mode, "peak_queue_mean")
    ax.plot(x, y, marker="o", label=label(rs))
ax.set_xlabel("Intensitāte (reizes pret bāzes intensitāti)")
ax.set_ylabel("Maksimālā rinda vienā pieejā, auto")
ax.set_xticks(sorted({float(r["demand"]) for r in rows}))
ax.grid(True, alpha=0.3)
ax.legend(title="Režīms Z-D/A-R zaļais")
fig.tight_layout()
fig.savefig(os.path.join(out, "scenarios_queue.png"), dpi=150)

print("Saglabāts:", os.path.join(out, "scenarios_delay.png"), "un",
      os.path.join(out, "scenarios_queue.png"))
