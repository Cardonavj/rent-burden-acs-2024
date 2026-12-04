"""
Phase 3 - Exploratory Data Analysis figures.

All estimates are weighted by the housing unit weight WGTP. Point estimates
here are identical to those the survey design produces; standard errors and
confidence intervals come from the replicate-weight design in R (Phase 4) and
are not shown on these exploratory figures.

Encoding note: housing cost burden is an ORDERED outcome, so it is encoded with
a single-hue sequential ramp (light = less burden, dark = more), not with
categorical hues. Ramp validated for monotone lightness, step separation and
light-end contrast against the chart surface.
"""
import pandas as pd, numpy as np, os
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
from matplotlib.ticker import PercentFormatter

TITLES = False   # False: omit in-chart titles (captions carry them in the document)

BASE = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
OUT  = os.path.join(BASE, "output")
os.makedirs(OUT, exist_ok=True)

# ---- design tokens ---------------------------------------------------
RAMP      = ["#86b6ef", "#2a78d6", "#104281"]   # validated ordinal ramp
SURFACE   = "#fcfcfb"
INK       = "#0b0b0b"
INK_2     = "#52514e"
MUTED     = "#898781"
GRID      = "#e1e0d9"
AXIS      = "#c3c2b7"

plt.rcParams.update({
    "font.family": "sans-serif",
    "font.sans-serif": ["Segoe UI", "DejaVu Sans", "Arial"],
    "figure.facecolor": SURFACE, "axes.facecolor": SURFACE,
    "savefig.facecolor": SURFACE, "savefig.dpi": 200,
    "axes.edgecolor": AXIS, "axes.labelcolor": INK_2,
    "xtick.color": MUTED, "ytick.color": MUTED,
    "text.color": INK, "axes.titlecolor": INK,
    "axes.grid": True, "grid.color": GRID, "grid.linewidth": 0.6,
    "axes.spines.top": False, "axes.spines.right": False,
    "font.size": 9,
})

CATS = ["Not burdened (<30%)", "Burdened (30-49%)", "Severely burdened (>=50%)"]
SHORT = ["<30%", "30-49%", ">=50%"]

df = pd.read_pickle(os.path.join(BASE, "data", "processed", "renters_analysis.pkl"))
an = df[df["BURDEN3"].notna()].copy()
W  = "WGTP"
print(f"analytic n = {len(an):,}   weighted = {an[W].sum():,.0f}")


def wshare(frame, by):
    """Weighted row-percent of burden category within each level of `by`."""
    t = frame.pivot_table(index=by, columns="BURDEN3", values=W,
                          aggfunc="sum", observed=True).fillna(0)
    t = t.reindex(columns=CATS, fill_value=0)
    n = t.sum(axis=1)
    return t.div(n, axis=0), n


def stacked(ax, shares, counts, title, order=None):
    if order is not None:
        shares = shares.reindex(order)
        counts = counts.reindex(order)
    y = np.arange(len(shares))[::-1]
    left = np.zeros(len(shares))
    for i, c in enumerate(CATS):
        v = shares[c].values
        ax.barh(y, v, left=left, height=0.62, color=RAMP[i],
                edgecolor=SURFACE, linewidth=1.6, label=SHORT[i], zorder=3)
        for yi, (l, w) in enumerate(zip(left, v)):
            if w > 0.055:                      # selective direct labels only
                ax.text(l + w / 2, y[yi], f"{w*100:.0f}",
                        ha="center", va="center", fontsize=8,
                        color="white" if i else INK, zorder=4)
        left += v
    ax.set_yticks(y)
    ax.set_yticklabels([f"{ix}" for ix in shares.index], fontsize=8.5, color=INK_2)
    ax.set_xlim(0, 1); ax.xaxis.set_major_formatter(PercentFormatter(1))
    if TITLES: ax.set_title(title, fontsize=10.5, pad=8, loc="left")
    ax.grid(axis="y", visible=False); ax.set_axisbelow(True)
    for yi, nn in zip(y, counts.values):
        ax.text(1.015, yi, f"{nn/1e6:.1f}M", va="center", fontsize=7.5, color=MUTED)


def save(fig, name):
    fig.savefig(os.path.join(OUT, name), bbox_inches="tight")
    plt.close(fig)
    print("  wrote", name)


# ---- Figure 1: overall distribution ---------------------------------
tot = an.groupby("BURDEN3", observed=True)[W].sum().reindex(CATS)
sh  = tot / tot.sum()
fig, ax = plt.subplots(figsize=(7.2, 1.55))
left = 0
for i, c in enumerate(CATS):
    ax.barh([0], [sh[c]], left=[left], height=0.5, color=RAMP[i],
            edgecolor=SURFACE, linewidth=2, zorder=3)
    ax.text(left + sh[c] / 2, 0, f"{sh[c]*100:.1f}%",
            ha="center", va="center", color="white" if i else INK,
            fontsize=11, zorder=4)
    ax.text(left + sh[c] / 2, -0.42, f"{SHORT[i]}\n{tot[c]/1e6:.1f}M households",
            ha="center", va="top", fontsize=8, color=INK_2)
    left += sh[c]
ax.set_xlim(0, 1); ax.set_ylim(-0.95, 0.42)
ax.axis("off")
if TITLES: ax.set_title("Housing cost burden among U.S. renter households, 2024",
                        fontsize=11.5, loc="left", pad=10)
save(fig, "fig01_burden_distribution.png")

# ---- Figure 2: GRPIP distribution and the topcode --------------------
fig, ax = plt.subplots(figsize=(7.2, 3.4))
g = an["GRPIP"].values; w = an[W].values
ax.hist(g[g < 101], bins=np.arange(0, 101, 2), weights=w[g < 101] / 1e6,
        color=RAMP[1], edgecolor=SURFACE, linewidth=0.5, zorder=3)
top = w[g == 101].sum() / 1e6
ax.bar([101], [top], width=2, color=RAMP[2], edgecolor=SURFACE,
       linewidth=0.5, zorder=3)
ymax = ax.get_ylim()[1]
for x, lab in [(30, "30% threshold"), (50, "50% threshold")]:
    ax.axvline(x, color=MUTED, lw=0.9, ls=(0, (4, 3)), zorder=2)
    ax.text(x + 1.2, ymax * 0.63, lab, fontsize=7.5, color=MUTED,
            va="center", rotation=90)
ax.annotate(f"topcode: {top:.1f}M households (10.0% of\nrenters) recorded as '101% or more'",
            xy=(100, top), xytext=(92, ymax * 0.90),
            fontsize=8, color=INK_2, ha="right", va="top",
            arrowprops=dict(arrowstyle="-", color=MUTED, lw=0.9,
                            shrinkA=2, shrinkB=2))
ax.set_xlabel("Gross rent as a percentage of household income (GRPIP)")
ax.set_ylabel("Households (millions)")
if TITLES: ax.set_title("Distribution of gross rent as a share of income, with the topcode at 101",
                        fontsize=10.5, loc="left", pad=8)
ax.grid(axis="x", visible=False); ax.set_axisbelow(True)
save(fig, "fig02_grpip_distribution.png")

# ---- Figures 3-7: burden by predictor --------------------------------
an["INC_Q"] = pd.cut(an["HINCP_ADJ"],
                     bins=[-np.inf, 20000, 40000, 60000, 100000, np.inf],
                     labels=["< $20k", "$20-40k", "$40-60k", "$60-100k", "$100k +"])

panels = [
    ("INC_Q",     "Household income (2024 dollars)",        "fig03_burden_by_income.png",   None),
    ("AGE_BAND",  "Age of householder",                     "fig04_burden_by_age.png",      None),
    ("RACE_ETH",  "Race and ethnicity of householder",      "fig05_burden_by_race.png",     None),
    ("HHTYPE",    "Household type",                         "fig06_burden_by_hhtype.png",   None),
    ("EDUC",      "Educational attainment of householder",  "fig07_burden_by_educ.png",     None),
    ("STRUCTURE", "Units in structure",                     "fig08_burden_by_structure.png",None),
]
for col, title, fname, order in panels:
    sub = an[an[col].notna()]
    shares, counts = wshare(sub, col)
    if col == "RACE_ETH":                      # drop tiny groups from the figure
        keep = counts[counts > 4e5].index
        shares, counts = shares.loc[keep], counts.loc[keep]
        shares = shares.loc[counts.sort_values(ascending=False).index]
        counts = counts.loc[shares.index]
    h = 1.15 + 0.42 * len(shares)
    fig, ax = plt.subplots(figsize=(7.2, h))
    stacked(ax, shares, counts, f"Housing cost burden by {title.lower()}")
    ax.legend(loc="upper center", bbox_to_anchor=(0.5, -0.16), ncol=3,
              frameon=False, fontsize=8, handlelength=1.1, handleheight=1.1)
    save(fig, fname)

# ---- Figure 9: severe burden by state --------------------------------
FIPS = {"01":"AL","02":"AK","04":"AZ","05":"AR","06":"CA","08":"CO","09":"CT",
        "10":"DE","11":"DC","12":"FL","13":"GA","15":"HI","16":"ID","17":"IL",
        "18":"IN","19":"IA","20":"KS","21":"KY","22":"LA","23":"ME","24":"MD",
        "25":"MA","26":"MI","27":"MN","28":"MS","29":"MO","30":"MT","31":"NE",
        "32":"NV","33":"NH","34":"NJ","35":"NM","36":"NY","37":"NC","38":"ND",
        "39":"OH","40":"OK","41":"OR","42":"PA","44":"RI","45":"SC","46":"SD",
        "47":"TN","48":"TX","49":"UT","50":"VT","51":"VA","53":"WA","54":"WV",
        "55":"WI","56":"WY","72":"PR"}
st = an.groupby("STATE", observed=True).apply(
    lambda d: pd.Series({"severe": (d[W] * (d["BURDEN_SEVERE"] == 1)).sum() / d[W].sum(),
                         "n": d[W].sum()}), include_groups=False)
st = st[st["n"] > 1e5].sort_values("severe")
fig, ax = plt.subplots(figsize=(7.2, 8.6))
y = np.arange(len(st))
ax.barh(y, st["severe"].values, height=0.66, color=RAMP[1],
        edgecolor=SURFACE, linewidth=0.8, zorder=3)
nat = (an[W] * (an["BURDEN_SEVERE"] == 1)).sum() / an[W].sum()
ax.axvline(nat, color=INK_2, lw=1.1, ls=(0, (4, 3)), zorder=4)
ax.text(nat, len(st) + 0.4, f" national {nat*100:.1f}%", fontsize=8, color=INK_2)
import matplotlib.patheffects as pe
for yi, v in zip(y, st["severe"].values):          # value at the end of each bar
    ax.text(v + 0.0035, yi, f"{v*100:.1f}", va="center", ha="left",
            fontsize=6.6, color=INK_2, zorder=6,
            path_effects=[pe.withStroke(linewidth=2.2, foreground=SURFACE)])
ax.set_xlim(0, st["severe"].max() * 1.10)          # room for the labels
ax.set_yticks(y)
ax.set_yticklabels([FIPS.get(str(i).zfill(2), str(i)) for i in st.index], fontsize=7.5)
ax.xaxis.set_major_formatter(PercentFormatter(1))
ax.set_xlabel("Share of renter households paying 50% or more of income in rent")
if TITLES: ax.set_title("Severe housing cost burden by state, 2024", fontsize=10.5, loc="left", pad=8)
ax.grid(axis="y", visible=False); ax.set_axisbelow(True)
ax.set_ylim(-0.8, len(st) - 0.2)
save(fig, "fig09_severe_by_state.png")

# ---- text tables ------------------------------------------------------
lines = ["WEIGHTED DESCRIPTIVE STATISTICS - 2024 ACS PUMS renter households",
         f"analytic n = {len(an):,} unweighted, {an[W].sum():,.0f} weighted", ""]
for col, title, _, _ in panels:
    sub = an[an[col].notna()]
    shares, counts = wshare(sub, col)
    lines.append(f"--- {title} ---")
    lines.append(f"{'level':<34}{'households':>13}{'<30%':>9}{'30-49%':>9}{'>=50%':>9}")
    for ix in shares.index:
        lines.append(f"{str(ix):<34}{counts[ix]:>13,.0f}"
                     + "".join(f"{shares.loc[ix, c]*100:>9.1f}" for c in CATS))
    lines.append("")
open(os.path.join(OUT, "eda_tables.txt"), "w").write("\n".join(lines))
print("  wrote eda_tables.txt")
