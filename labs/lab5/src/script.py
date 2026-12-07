import os, csv
import matplotlib

matplotlib.use("Agg")
import matplotlib.pyplot as plt

DATA = [(2, 162515, 82.5), (4, 94571, 74.4), (8, 51627, 70.3), (16, 26967, 68.3)]
if os.path.exists("results.csv"):
    DATA = []
    with open("results.csv") as f:
        for row in csv.reader(f):
            if row and row[0] != "V":
                DATA.append((int(row[0]), int(row[1]), float(row[2])))
DATA.sort()
V, I, U = zip(*DATA)

os.makedirs("pic", exist_ok=True)
x = range(len(V))
fig, ax1 = plt.subplots(figsize=(10.5, 5.3))
ax1.plot(x, I, "o-", color="tab:blue", label="Total Vector Instructions")
ax1.set_xticks(list(x))
ax1.set_xticklabels([str(v) for v in V])
ax1.set_xlabel("VECTOR_WIDTH")
ax1.set_ylabel("Total Vector Instructions")
ax1.grid(alpha=0.3)

ax2 = ax1.twinx()
ax2.plot(x, U, "s--", color="tab:red", label="Vector Utilization")
ax2.set_ylabel("Vector Utilization, %")
ax2.set_ylim(60, 90)
for xi, ui in zip(x, U):
    ax2.annotate(
        f"{ui:.1f}%",
        (xi, ui),
        textcoords="offset points",
        xytext=(0, 8),
        color="tab:red",
    )

fig.suptitle("SIMD: инструкции и утилизация vs ширина вектора (N = 10000)")
fig.tight_layout()
fig.savefig("pic/pic.png", dpi=120)
print("saved pic/pic.png")
