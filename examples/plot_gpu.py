from pathlib import Path
import csv
import matplotlib.pyplot as plt
root = Path(__file__).resolve().parents[1] / 'results'
with (root/'benchmark_gpu.csv').open() as f:
    rows = list(csv.DictReader(f))
x = [int(r['lane_cells']) for r in rows]
for key, label in [('cpu_s','CPU'),('gpu_s','GPU')]:
    plt.plot(x,[float(r[key]) for r in rows],marker='o',label=label)
plt.xscale('log'); plt.yscale('log'); plt.xlabel('Sunu skaits josla'); plt.ylabel('Izpildes laiks, s'); plt.legend(); plt.grid(alpha=.3); plt.tight_layout(); plt.savefig(root/'gpu_time.png',dpi=180); plt.close()
plt.plot(x,[float(r['speedup']) for r in rows],marker='o'); plt.axhline(1,linestyle='--'); plt.xscale('log'); plt.xlabel('Sunu skaits josla'); plt.ylabel('Paātrinājums CPU/GPU'); plt.grid(alpha=.3); plt.tight_layout(); plt.savefig(root/'gpu_speedup.png',dpi=180)
