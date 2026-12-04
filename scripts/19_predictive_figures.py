"""
Figures 11 and 12 - the predictive comparison.

Fig 11: grouped bars, the three models plus baseline, with and without income,
on accuracy and the two kappa schemes. Encoding is a MAGNITUDE comparison
across a small number of named models, so bars from a common zero baseline.
A single categorical hue per metric; the with/without-income contrast carries
the panel split rather than a second hue, because that is the larger effect.

Fig 12: the three confusion matrices for the models with income, as a
sequential heatmap. Rows are observed, columns predicted, cells are weighted
shares of all test households, so each matrix sums to 1.
"""
import pandas as pd, numpy as np, os
import matplotlib; matplotlib.use("Agg")
import matplotlib.pyplot as plt

BASE = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
OUT  = os.path.join(BASE, "output")

SURFACE, INK, INK2, MUTED, GRID = "#fcfcfb", "#0b0b0b", "#52514e", "#898781", "#e1e0d9"
ACC, KL, KQ, BASE_C = "#2a78d6", "#4e9f6d", "#c2843a", "#b8b6ac"
plt.rcParams.update({
    "font.family": "sans-serif", "font.sans-serif": ["Segoe UI","DejaVu Sans"],
    "figure.facecolor": SURFACE, "axes.facecolor": SURFACE,
    "savefig.facecolor": SURFACE, "savefig.dpi": 200,
    "axes.edgecolor": "#c3c2b7", "xtick.color": MUTED, "ytick.color": MUTED,
    "text.color": INK, "axes.spines.top": False, "axes.spines.right": False,
    "font.size": 9})

# ---------------------------------------------------------------- figure 11
m = pd.read_csv(os.path.join(OUT, "final_predictive_metrics.csv"))
kc = [c for c in m.columns if "key" in c.lower()][0]
m = m.set_index(kc)

def col(*cands):
    for c in cands:
        for actual in m.columns:
            if actual.lower().replace("_","") == c:
                return actual
    raise KeyError(cands)

C_ACC = col("accuracy")
C_KL  = col("kappalinear","kappalin","linearkappa")
C_KQ  = col("kappaquadratic","kappaquad","quadratickappa")

PANELS = [("With household income",   ["pom_income","tree_income","nnet_income"]),
          ("Without household income",["pom_no_income","tree_no_income","nnet_no_income"])]
NAMES  = {"pom_income":"POM","tree_income":"Ordinal\ntree","nnet_income":"Ordinal\nnetwork",
          "pom_no_income":"POM","tree_no_income":"Ordinal\ntree","nnet_no_income":"Ordinal\nnetwork"}

fig, axes = plt.subplots(1, 2, figsize=(8.6, 3.5), sharey=True)
w = 0.26
for ax, (title, keys) in zip(axes, PANELS):
    x = np.arange(len(keys))
    for off, (c, lab, cl) in zip((-w, 0, w),
            [(C_ACC,"Accuracy",ACC), (C_KL,"Linear kappa",KL), (C_KQ,"Quadratic kappa",KQ)]):
        v = [m.loc[k, c] for k in keys]
        ax.bar(x+off, v, w, color=cl, label=lab, zorder=3)
        for xi, vi in zip(x+off, v):
            ax.text(xi, vi+0.012, f"{vi:.3f}", ha="center", fontsize=6.6, color=INK2, zorder=4)
    ax.axhline(m.loc["baseline", C_ACC], color=MUTED, lw=1.1, ls=(0,(4,3)), zorder=2)
    ax.set_xticks(x); ax.set_xticklabels([NAMES[k] for k in keys], fontsize=8.5, color=INK)
    ax.set_title(title, fontsize=9.5, fontweight="bold", color=INK, pad=8)
    ax.grid(axis="y", color=GRID, lw=0.6, zorder=1); ax.set_axisbelow(True)
    ax.set_ylim(0, 0.84)
axes[0].set_ylabel("Weighted score on held-out test set", fontsize=8.5, color=INK2)
axes[0].text(-0.46, m.loc["baseline", C_ACC]-0.052,
             "dashed line: baseline accuracy 0.480",
             fontsize=7.2, color=MUTED, ha="left")
h, l = axes[0].get_legend_handles_labels()
fig.legend(h, l, loc="lower center", ncol=3, frameon=False, fontsize=8.5,
           bbox_to_anchor=(0.5, -0.06))
fig.tight_layout()
fig.savefig(os.path.join(OUT, "fig11_predictive_comparison.png"), bbox_inches="tight")
plt.close(fig)

# ---------------------------------------------------------------- figure 12
cm = pd.read_csv(os.path.join(OUT, "final_confusion_matrices.csv"))
LV = ["Not burdened (<30%)", "Burdened (30-49%)", "Severely burdened (>=50%)"]
SHORT = ["Not\nburdened", "Cost\nburdened", "Severely\nburdened"]
TRIO = [("pom_income","Proportional odds"), ("tree_income","Ordinal tree"),
        ("nnet_income","Ordinal network")]

fig, axes = plt.subplots(1, 3, figsize=(9.4, 3.5))
for ax, (key, title) in zip(axes, TRIO):
    sub = cm[cm["key"] == key]
    M = np.zeros((3,3))
    for _, r in sub.iterrows():
        M[LV.index(r["observed"]), LV.index(r["predicted"])] = r["share"]
    ax.imshow(M, cmap="Blues", vmin=0, vmax=0.40)
    for i in range(3):
        for j in range(3):
            ax.text(j, i, f"{M[i,j]*100:.1f}", ha="center", va="center",
                    fontsize=8.5, fontweight="bold" if i == j else "normal",
                    color="#ffffff" if M[i,j] > 0.22 else INK)
    ax.set_xticks(range(3)); ax.set_yticks(range(3))
    ax.set_xticklabels(SHORT, fontsize=7.2, color=INK2)
    ax.set_yticklabels(SHORT, fontsize=7.2, color=INK2)
    ax.set_title(title + f"\naccuracy {np.trace(M)*100:.1f}%", fontsize=9, fontweight="bold",
                 color=INK, pad=7)
    ax.set_xlabel("Predicted", fontsize=8, color=MUTED)
    for s in ax.spines.values(): s.set_visible(False)
    ax.tick_params(length=0)
axes[0].set_ylabel("Observed", fontsize=8, color=MUTED)
fig.text(0.5, -0.05, "Cells are weighted percentages of all test households; each matrix sums to 100.",
         ha="center", fontsize=7.6, color=MUTED)
fig.tight_layout()
fig.savefig(os.path.join(OUT, "fig12_confusion_matrices.png"), bbox_inches="tight")
plt.close(fig)
print("wrote fig11_predictive_comparison.png and fig12_confusion_matrices.png")
