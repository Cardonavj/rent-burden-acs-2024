"""
Figure 10 - Model 3 odds ratios with design-based 95% confidence intervals.

Encoding: the outcome's direction is a POLARITY (odds above or below 1), so a
diverging pair is used - blue below 1 (lower odds of burden), red above 1
(higher odds) - with grey for intervals that span 1. Log x-axis, because odds
ratios are multiplicative.

Household income is omitted: at OR 0.065 it would compress every other estimate
against the axis, and per Phase 1 it is not interpreted substantively.
"""
import pandas as pd, numpy as np, os
import matplotlib; matplotlib.use("Agg")
import matplotlib.pyplot as plt

BASE = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
OUT  = os.path.join(BASE, "output")

LOW, HIGH, NS = "#2a78d6", "#e34948", "#898781"
SURFACE, INK, INK2, MUTED, GRID = "#fcfcfb", "#0b0b0b", "#52514e", "#898781", "#e1e0d9"
plt.rcParams.update({
    "font.family": "sans-serif", "font.sans-serif": ["Segoe UI","DejaVu Sans"],
    "figure.facecolor": SURFACE, "axes.facecolor": SURFACE,
    "savefig.facecolor": SURFACE, "savefig.dpi": 200,
    "axes.edgecolor": "#c3c2b7", "xtick.color": MUTED, "ytick.color": MUTED,
    "text.color": INK, "axes.spines.top": False, "axes.spines.right": False,
    "font.size": 9})

df = pd.read_csv(os.path.join(OUT, "model3_odds_ratios.csv"), index_col=0)
df.columns = ["OR", "lo", "hi"]
df = df[~df.index.str.contains(r"\|")]           # drop intercepts
df = df[df.index != "LOG_HINCP"]

LABELS = {
 "EMPLOYNot in labor force":"Not in labor force","EMPLOYUnemployed":"Unemployed",
 "AGE_GRP15-24":"15–24","AGE_GRP35-44":"35–44","AGE_GRP45-54":"45–54",
 "AGE_GRP55-64":"55–64","AGE_GRP65+":"65 and over",
 "HHTYPENonfamily, living alone":"Living alone",
 "HHTYPENonfamily, not alone":"Nonfamily, not alone","HHTYPEOther family":"Other family",
 "HH_SIZE":"Per additional person",
 "EDUCLess than high school":"Less than high school",
 "EDUCSome college / associate":"Some college / associate",
 "EDUCBachelor's degree":"Bachelor's degree",
 "EDUCGraduate / professional":"Graduate / professional",
 "RACE_ETHAIAN, non-Hispanic":"AIAN","RACE_ETHAsian, non-Hispanic":"Asian",
 "RACE_ETHBlack, non-Hispanic":"Black","RACE_ETHHispanic or Latino":"Hispanic or Latino",
 "RACE_ETHNHPI, non-Hispanic":"NHPI","RACE_ETHOther, non-Hispanic":"Other race",
 "RACE_ETHTwo or more races, non-Hispanic":"Two or more races",
 "STRUCTURE2-4 units":"2–4 units","STRUCTURE5-19 units":"5–19 units",
 "STRUCTURE20+ units":"20+ units","STRUCTUREMobile home / other":"Mobile home / other",
 "REGION_NAMEMidwest":"Midwest","REGION_NAMENortheast":"Northeast","REGION_NAMEWest":"West"}

GROUPS = [
 ("Employment (ref: employed)", ["EMPLOYUnemployed","EMPLOYNot in labor force"]),
 ("Age of householder (ref: 25–34)", ["AGE_GRP15-24","AGE_GRP35-44","AGE_GRP45-54",
                                      "AGE_GRP55-64","AGE_GRP65+"]),
 ("Household type (ref: married couple)", ["HHTYPEOther family",
   "HHTYPENonfamily, not alone","HHTYPENonfamily, living alone"]),
 ("Household size", ["HH_SIZE"]),
 ("Education (ref: high school / GED)", ["EDUCGraduate / professional",
   "EDUCBachelor's degree","EDUCSome college / associate","EDUCLess than high school"]),
 ("Race and ethnicity (ref: White, non-Hispanic)", ["RACE_ETHOther, non-Hispanic",
   "RACE_ETHNHPI, non-Hispanic","RACE_ETHHispanic or Latino","RACE_ETHAsian, non-Hispanic",
   "RACE_ETHTwo or more races, non-Hispanic","RACE_ETHBlack, non-Hispanic",
   "RACE_ETHAIAN, non-Hispanic"]),
 ("Units in structure (ref: 1 unit)", ["STRUCTURE20+ units","STRUCTURE5-19 units",
   "STRUCTURE2-4 units","STRUCTUREMobile home / other"]),
 ("Census region (ref: South)", ["REGION_NAMEWest","REGION_NAMENortheast","REGION_NAMEMidwest"]),
]

rows, y, ticks, tlabels, heads = [], 0.0, [], [], []
for title, keys in GROUPS:
    heads.append((y, title)); y -= 0.85
    for k in keys:
        if k not in df.index: continue
        r = df.loc[k]
        rows.append((y, r["OR"], r["lo"], r["hi"]))
        ticks.append(y); tlabels.append(LABELS.get(k, k)); y -= 0.72
    y -= 0.5

fig, ax = plt.subplots(figsize=(7.0, 0.30 * (-y) + 1.1))
ax.axvline(1, color=INK2, lw=1.1, zorder=2)

for yy, orv, lo, hi in rows:
    sig = not (lo < 1 < hi)
    c = NS if not sig else (HIGH if orv > 1 else LOW)
    ax.plot([lo, hi], [yy, yy], color=c, lw=2, solid_capstyle="round", zorder=3)
    ax.plot([orv], [yy], "o", ms=6, color=c, mec=SURFACE, mew=1.2, zorder=4)
    ax.text(hi * 1.06, yy, f"{orv:.2f}", va="center", fontsize=7.5, color=INK2)

for yy, title in heads:
    ax.text(0.30, yy, title, fontsize=8.5, fontweight="bold", va="center", color=INK)

ax.set_yticks(ticks); ax.set_yticklabels(tlabels, fontsize=8, color=INK2)
ax.set_xscale("log")
ax.set_xlim(0.28, 3.1)
ax.set_xticks([0.33, 0.5, 0.75, 1, 1.5, 2, 3])
ax.set_xticklabels(["0.33","0.5","0.75","1","1.5","2","3"])
ax.set_xlabel("Odds ratio (log scale), odds of a higher housing cost burden category")
ax.set_ylim(y + 0.3, 1.0)
ax.grid(axis="x", color=GRID, lw=0.6, zorder=1); ax.set_axisbelow(True)
ax.tick_params(axis="y", length=0)

from matplotlib.lines import Line2D
# legend in FIGURE coordinates so it clears the axis label at any height
fig.legend(handles=[Line2D([],[],color=HIGH,lw=2,marker="o",ms=5,label="Higher odds of burden"),
                    Line2D([],[],color=LOW, lw=2,marker="o",ms=5,label="Lower odds of burden"),
                    Line2D([],[],color=NS,  lw=2,marker="o",ms=5,label="Interval spans 1")],
           loc="lower center", bbox_to_anchor=(0.5, -0.012), ncol=3,
           frameon=False, fontsize=8)
fig.subplots_adjust(bottom=0.055)
fig.savefig(os.path.join(OUT, "fig10_forest_model3.png"), bbox_inches="tight")
print("wrote fig10_forest_model3.png  (", len(rows), "estimates )")
