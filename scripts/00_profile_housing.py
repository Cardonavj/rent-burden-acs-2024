"""Streaming profile of the 2024 ACS PUMS housing file (renter universe).
Reads only the columns we need, in chunks, to stay inside a small RAM budget.
"""
import pandas as pd, numpy as np, glob, os

RAW = os.path.join(os.path.dirname(__file__), "..", "data", "raw")
COLS = ["SERIALNO","STATE","PUMA","ADJHSG","ADJINC","WGTP","NP","TYPEHUGQ",
        "TEN","GRNTP","GRPIP","HHLDRAGEP","HHT","HINCP"]

tot = gq = 0
ten_counts = {}
grpip_na = grpip_101 = 0
rent_rows = 0
rent_w = 0.0
grpip_vals = []          # reservoir of GRPIP for renters
hincp_zero_neg = 0

for f in sorted(glob.glob(os.path.join(RAW, "psam_hus*.csv"))):
    print(f"reading {os.path.basename(f)} ...", flush=True)
    for ch in pd.read_csv(f, usecols=COLS, dtype=str, chunksize=200_000,
                          na_filter=False, low_memory=False):
        tot += len(ch)
        wgtp = pd.to_numeric(ch["WGTP"], errors="coerce").fillna(0)
        gq += int((wgtp == 0).sum())

        for k, v in ch["TEN"].value_counts().items():
            ten_counts[k] = ten_counts.get(k, 0) + int(v)

        r = ch[ch["TEN"] == "3"]                 # rented for cash rent ONLY
        rent_rows += len(r)
        rw = pd.to_numeric(r["WGTP"], errors="coerce").fillna(0)
        rent_w += float(rw.sum())

        g = r["GRPIP"].str.strip()
        grpip_na += int((g == "").sum())
        gn = pd.to_numeric(g, errors="coerce")
        grpip_101 += int((gn == 101).sum())
        grpip_vals.append(gn.dropna().astype(np.int16).values)

        hi = pd.to_numeric(r["HINCP"].str.strip().replace("", np.nan), errors="coerce")
        hincp_zero_neg += int((hi <= 0).sum())

g = np.concatenate(grpip_vals)

print("\n" + "="*58)
print(f"total housing records      {tot:>12,}")
print(f"  GQ placeholders (WGTP=0) {gq:>12,}")
print("\nTEN distribution (unweighted):")
lbl = {"":"N/A (GQ/vacant)","1":"Owned w/ mortgage","2":"Owned free & clear",
       "3":"Rented","4":"Occupied w/o rent payment"}
for k in sorted(ten_counts, key=lambda x: (x=="", x)):
    print(f"  {k or 'b':<2} {lbl.get(k,'?'):<26} {ten_counts[k]:>12,}")

print(f"\nRENTER UNIVERSE (TEN==3)")
print(f"  unweighted records       {rent_rows:>12,}")
print(f"  weighted households      {rent_w:>12,.0f}")
print(f"  GRPIP blank (N/A)        {grpip_na:>12,}  ({grpip_na/rent_rows*100:.2f}%)")
print(f"  HINCP <= 0               {hincp_zero_neg:>12,}")
print(f"  GRPIP == 101 (topcode)   {grpip_101:>12,}  ({grpip_101/len(g)*100:.2f}% of valid)")
print(f"\nGRPIP (valid, unweighted): n={len(g):,}  min={g.min()}  max={g.max()}")
print(f"  median={np.median(g):.0f}  mean={g.mean():.1f}")
print("\nBurden categories (unweighted, valid GRPIP):")
for name, m in [("<30%  not burdened", g<30), ("30-49% burdened",(g>=30)&(g<50)),
                (">=50% severe", g>=50)]:
    print(f"  {name:<22} {m.sum():>12,}  ({m.mean()*100:5.2f}%)")
print("="*58)
