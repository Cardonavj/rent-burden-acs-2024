"""
Figure 5.9 (revised) - map of severe cost burden by state.

Replaces the bar chart at the second reader's suggestion.

A grid ("tile") map rather than a geographic choropleth. Two reasons, one
practical and one editorial. Practical: the usmap route pulls in sf ->
classInt -> e1071 -> proxy, and this machine's application-control policy
blocks proxy.dll, so no sf-based map can be drawn here. Editorial: on a true
choropleth the states with the highest burden are mostly small - Rhode Island,
New Jersey, Delaware, DC, Massachusetts - and are nearly invisible, while
Montana and Wyoming dominate the field at the low end. Equal-area tiles give
every jurisdiction the same visual weight, which is the right weighting when
the quantity shown is a rate rather than a count.

Fill is the same single-hue sequential ramp as the other figures: severity is
an ordered magnitude, so one hue light to dark.

Input:  output/dash_state.csv  (from 20_dashboard_data.R)
Output: output/fig09_severe_by_state_map.png
"""
import csv, os
import matplotlib; matplotlib.use("Agg")
import matplotlib.pyplot as plt
from matplotlib.colors import LinearSegmentedColormap, Normalize
from matplotlib.cm import ScalarMappable

BASE = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
OUT  = os.path.join(BASE, "output")

SURFACE, INK, INK2, MUTED = "#fcfcfb", "#0b0b0b", "#52514e", "#898781"
RAMP = ["#eaf2fd", "#b1c4de", "#7b98c0", "#476da0", "#104281"]
plt.rcParams.update({
    "font.family": "sans-serif", "font.sans-serif": ["Segoe UI", "DejaVu Sans"],
    "figure.facecolor": SURFACE, "axes.facecolor": SURFACE,
    "savefig.facecolor": SURFACE, "savefig.dpi": 200, "font.size": 9})

FIPS = {"01":"AL","02":"AK","04":"AZ","05":"AR","06":"CA","08":"CO","09":"CT",
        "10":"DE","11":"DC","12":"FL","13":"GA","15":"HI","16":"ID","17":"IL",
        "18":"IN","19":"IA","20":"KS","21":"KY","22":"LA","23":"ME","24":"MD",
        "25":"MA","26":"MI","27":"MN","28":"MS","29":"MO","30":"MT","31":"NE",
        "32":"NV","33":"NH","34":"NJ","35":"NM","36":"NY","37":"NC","38":"ND",
        "39":"OH","40":"OK","41":"OR","42":"PA","44":"RI","45":"SC","46":"SD",
        "47":"TN","48":"TX","49":"UT","50":"VT","51":"VA","53":"WA","54":"WV",
        "55":"WI","56":"WY"}

GRID = {
 "ME":(0,10),
 "VT":(1,9), "NH":(1,10),
 "WA":(2,0),"ID":(2,1),"MT":(2,2),"ND":(2,3),"MN":(2,4),"WI":(2,5),"MI":(2,6),
 "NY":(2,8),"MA":(2,9),"RI":(2,10),
 "OR":(3,0),"NV":(3,1),"WY":(3,2),"SD":(3,3),"IA":(3,4),"IL":(3,5),"IN":(3,6),
 "OH":(3,7),"PA":(3,8),"NJ":(3,9),"CT":(3,10),
 "CA":(4,0),"UT":(4,1),"CO":(4,2),"NE":(4,3),"MO":(4,4),"KY":(4,5),"WV":(4,6),
 "VA":(4,7),"MD":(4,8),"DE":(4,9),
 "AZ":(5,1),"NM":(5,2),"KS":(5,3),"AR":(5,4),"TN":(5,5),"NC":(5,6),"SC":(5,7),
 "DC":(5,8),
 "OK":(6,3),"LA":(6,4),"MS":(6,5),"AL":(6,6),"GA":(6,7),
 "TX":(7,3),"FL":(7,8),
 "AK":(8,0),"HI":(8,1),
}

rows = list(csv.DictReader(open(os.path.join(OUT, "dash_state.csv"))))
vals = {}
for r in rows:
    code = FIPS.get(str(r["state"]).zfill(2))
    if code:
        vals[code] = 100 * float(r["sev_share"])

missing = sorted(set(GRID) - set(vals))
if missing:
    raise SystemExit("no estimate for: " + ", ".join(missing))
print(f"states mapped: {len(vals)}")

lo, hi = min(vals.values()), max(vals.values())
lo_s = min(vals, key=vals.get); hi_s = max(vals, key=vals.get)
print(f"range: {lo:.1f}% ({lo_s}) to {hi:.1f}% ({hi_s})")

cmap = LinearSegmentedColormap.from_list("burden", RAMP)
norm = Normalize(vmin=lo, vmax=hi)

# The tile grid is 11 x 9, so the figure is sized to that aspect; a shorter
# figure constrains the grid by height and shrinks the tiles instead.
fig, ax = plt.subplots(figsize=(7.6, 5.9))
CELL, GAP = 1.0, 0.09
for code, (r, c) in GRID.items():
    v = vals[code]
    x, y = c * (CELL + GAP), -r * (CELL + GAP)
    fc = cmap(norm(v))
    ax.add_patch(plt.Rectangle((x, y), CELL, CELL, facecolor=fc,
                               edgecolor=SURFACE, linewidth=1.1))
    ink = "#ffffff" if norm(v) > 0.60 else INK
    ax.text(x + CELL/2, y + CELL*0.60, code, ha="center", va="center",
            fontsize=8.2, fontweight="bold", color=ink)
    ax.text(x + CELL/2, y + CELL*0.28, f"{v:.0f}", ha="center", va="center",
            fontsize=7.4, color=ink, alpha=0.9)

ax.set_xlim(-0.25, 11 * (CELL + GAP))
ax.set_ylim(-9 * (CELL + GAP), CELL + 0.25)
ax.set_aspect("equal"); ax.axis("off")

sm = ScalarMappable(norm=norm, cmap=cmap); sm.set_array([])
cb = fig.colorbar(sm, ax=ax, fraction=0.030, pad=0.02, aspect=18)
cb.set_label("Share paying 50% or more of income in rent",
             fontsize=8.5, color=INK2)
cb.ax.tick_params(labelsize=8, colors=MUTED, length=0)
cb.outline.set_visible(False)
cb.set_ticks([lo, (lo+hi)/2, hi])
cb.ax.set_yticklabels([f"{lo:.0f}%", f"{(lo+hi)/2:.0f}%", f"{hi:.0f}%"])

fig.text(0.5, 0.055,
         "Tiles are positioned approximately, not to scale; each carries equal "
         "area so that small states remain legible.",
         ha="center", fontsize=7.6, color=MUTED)

out = os.path.join(OUT, "fig09_severe_by_state_map.png")
fig.savefig(out, bbox_inches="tight")
print("wrote", out)
