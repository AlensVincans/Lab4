# Dvīņa grafiki no results/twin/*.csv.
#   python examples/plot_twin.py
import csv
import os
import sys

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt

out = sys.argv[1] if len(sys.argv) > 1 else os.path.join("results", "twin")
THRESHOLD = 30.0
THRESHOLDS = [10.0, 20.0, 30.0, 45.0]


def read(name):
    with open(os.path.join(out, name), newline="") as f:
        return list(csv.DictReader(f))


obs = read("observations.csv")
log = read("twin_log.csv")
met = read("metrics.csv")
met_a = read("metrics_fixed_A.csv")

hours = [float(r["time"]) / 3600 for r in log]          # loga beigas
observed = [float(r["observation"]) for r in log]
simulated = [float(r["simulated"]) for r in log]
residual = [float(r["residual"]) for r in log]
clean = [float(r["clean"]) for r in obs]
anomalous = [r["anomalous"] == "true" for r in obs]
decisions = [r["decision"] for r in log]


def shade(ax):
    # ievietoto anomāliju intervāli
    start = None
    for i, a in enumerate(anomalous + [False]):
        if a and start is None:
            start = i
        if not a and start is not None:
            ax.axvspan(hours[start] - 1 / 6, hours[i - 1], color="tab:red", alpha=0.12, lw=0)
            start = None


# 1. Novērojumi, prognoze un atlikums ar sliekšņiem
fig, (ax1, ax2) = plt.subplots(2, 1, figsize=(10, 7), sharex=True)
shade(ax1)
ax1.plot(hours, clean, color="0.6", lw=1, ls="--", label="tipiskās dienas profils")
ax1.plot(hours, observed, color="tab:blue", lw=1.2, label="detektors (sintētisks)")
ax1.plot(hours, simulated, color="tab:orange", lw=1.2, label="dvīņa modelis")
ax1.set_ylabel("Auto 10 minūtēs, ziemeļu pieeja")
ax1.legend(loc="upper left")
ax1.grid(alpha=0.3)

shade(ax2)
ax2.plot(hours, residual, color="tab:blue", lw=1)
for t in THRESHOLDS:
    style = dict(color="tab:red", lw=1.4) if t == THRESHOLD else dict(color="0.5", lw=0.8, ls=":")
    ax2.axhline(t, **style)
    ax2.axhline(-t, **style)
    ax2.text(24.1, t, f"{t:.0f}", va="center", fontsize=8)
alarms = [i for i, d in enumerate(decisions) if d.startswith("trauksme")]
ax2.scatter([hours[i] for i in alarms], [residual[i] for i in alarms], color="tab:red",
            s=14, zorder=3, label="trauksme (slieksnis 30)")
ax2.set_ylabel("Atlikums (novērots − simulēts)")
ax2.set_xlabel("Diennakts laiks, h (sarkanais fons — ievietotās anomālijas)")
ax2.set_xlim(0, 24.5)
ax2.set_xticks(range(0, 25, 2))
ax2.legend(loc="upper left")
ax2.grid(alpha=0.3)
fig.tight_layout()
fig.savefig(os.path.join(out, "twin_detection.png"), dpi=150)

# 2. Automātiskā režīma izvēle un rinda, salīdzinot ar fiksētu režīmu A
h_m = [float(r["simulated_time"]) / 3600 for r in met]
fig, (ax1, ax2) = plt.subplots(2, 1, figsize=(10, 6), sharex=True)
ax1.step(h_m, [float(r["zalais_zd"]) for r in met], where="post", color="tab:green",
         label="automātiski (B = 40 s, D = 45 s)")
ax1.step(h_m, [float(r["zalais_zd"]) for r in met_a], where="post", color="0.5", ls="--",
         label="fiksēts A (30 s)")
ax1.set_ylabel("Z-D zaļais, s")
ax1.legend(loc="upper left")
ax1.grid(alpha=0.3)
ax2.plot(h_m, [float(r["rinda"]) for r in met], color="tab:green", label="automātiski B/D")
ax2.plot(h_m, [float(r["rinda"]) for r in met_a], color="0.5", ls="--", label="fiksēts A")
ax2.set_ylabel("Rinda loga beigās, auto")
ax2.set_xlabel("Diennakts laiks, h")
ax2.set_xlim(0, 24.5)
ax2.set_xticks(range(0, 25, 2))
ax2.legend(loc="upper left")
ax2.grid(alpha=0.3)
fig.tight_layout()
fig.savefig(os.path.join(out, "twin_decisions.png"), dpi=150)

print("Saglabāts:", os.path.join(out, "twin_detection.png"), "un",
      os.path.join(out, "twin_decisions.png"))
