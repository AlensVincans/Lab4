"""Plot actual benchmark CSVs using Python + matplotlib."""
import csv
from pathlib import Path
import sys
import matplotlib.pyplot as plt
root = Path(sys.argv[1] if len(sys.argv)>1 else 'results')
rows = [r for f in sorted(root.glob('threads_*.csv')) for r in csv.DictReader(f.open())]
if not rows:
    raise SystemExit('Run benchmark_threads.jl first')
for metric, ylabel in [('parallel_s','Izpildes laiks, s'),('speedup','Paātrinājums'),('efficiency','Efektivitāte')]:
    fig, ax = plt.subplots()
    for n,c in sorted({(int(r['scenarios']),int(r['lane_cells'])) for r in rows}):
        data = sorted((int(r['threads']),float(r[metric])) for r in rows if int(r['scenarios'])==n and int(r['lane_cells'])==c)
        ax.plot(*zip(*data), marker='o', label=f'{n} scen., {c} šūnas')
    ax.set(xlabel='CPU pavedienu skaits',ylabel=ylabel)
    ax.grid(alpha=.3); ax.legend(); fig.tight_layout()
    fig.savefig(root/f'{metric}.png',dpi=180); plt.close(fig)
