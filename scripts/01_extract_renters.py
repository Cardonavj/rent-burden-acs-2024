"""
Phase 2 / step 1 - Extract the renter universe from the 2024 ACS PUMS housing file.

Universe: TYPEHUGQ==1 (housing unit), WGTP>0 (drop GQ placeholders), TEN==3
(rented for cash rent). TEN==4 "occupied without payment of rent" is EXCLUDED
because GRPIP is N/A for those units by definition (2024 PUMS Data Dictionary).
"""
import pandas as pd, numpy as np, glob, os, sys

BASE = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
RAW  = os.path.join(BASE, "data", "raw")
OUT  = os.path.join(BASE, "data", "processed")
os.makedirs(OUT, exist_ok=True)

ID    = ["SERIALNO", "STATE", "PUMA", "DIVISION", "REGION"]
ADJ   = ["ADJINC", "ADJHSG"]
DESIGN= ["WGTP"] + [f"WGTP{i}" for i in range(1, 81)]
HOUSE = ["TYPEHUGQ", "TEN", "GRNTP", "GRPIP", "BDSP", "BLD", "RMSP", "YRBLT", "ACR"]
HHOLD = ["NP", "HHT", "HHT2", "HHLDRAGEP", "HHLDRRAC1P", "HHLDRHISP",
         "HINCP", "WIF", "WKEXREL", "HUPAC", "FS"]
WANT  = ID + ADJ + DESIGN + HOUSE + HHOLD

part  = sys.argv[1]                      # "a" or "b"
files = [os.path.join(RAW, f"psam_hus{part}.csv")]
header = pd.read_csv(files[0], nrows=0).columns.tolist()
missing = [c for c in WANT if c not in header]
if missing:
    print(f"WARNING: not in file, dropping -> {missing}", file=sys.stderr)
WANT = [c for c in WANT if c in header]

parts, seen = [], 0
for f in files:
    print(f"reading {os.path.basename(f)} ...", flush=True)
    for ch in pd.read_csv(f, usecols=WANT, dtype=str, chunksize=150_000,
                          na_filter=False, low_memory=False):
        seen += len(ch)
        w = pd.to_numeric(ch["WGTP"], errors="coerce").fillna(0)
        keep = (ch["TYPEHUGQ"] == "1") & (w > 0) & (ch["TEN"] == "3")
        if keep.any():
            parts.append(ch[keep])

df = pd.concat(parts, ignore_index=True)
print(f"\nscanned {seen:,} housing records -> {len(df):,} renter households")

# numeric conversions
for c in DESIGN + ["GRNTP", "GRPIP", "HINCP", "HHLDRAGEP", "NP", "BDSP", "RMSP"]:
    if c in df.columns:
        df[c] = pd.to_numeric(df[c].str.strip().replace("", np.nan), errors="coerce")

# inflation adjustment (6 implied decimals per the data dictionary)
df["ADJINC_F"] = pd.to_numeric(df["ADJINC"], errors="coerce") / 1e6
df["ADJHSG_F"] = pd.to_numeric(df["ADJHSG"], errors="coerce") / 1e6
df["HINCP_ADJ"] = df["HINCP"] * df["ADJINC_F"]
df["GRNTP_ADJ"] = df["GRNTP"] * df["ADJHSG_F"]

# flags carrying the measurement limits of GRPIP
df["GRPIP_TOPCODED"] = (df["GRPIP"] == 101).astype("Int8")
df["GRPIP_NA"]       = df["GRPIP"].isna().astype("Int8")
df["ZERO_NEG_INC"]   = (df["HINCP"] <= 0).astype("Int8")

# ordered outcome: HUD-convention thresholds
df["BURDEN3"] = pd.cut(df["GRPIP"], bins=[-0.1, 29.9, 49.9, 999],
                       labels=["Not burdened (<30%)",
                               "Burdened (30-49%)",
                               "Severely burdened (>=50%)"], ordered=True)
df["BURDEN_ANY"]    = (df["GRPIP"] >= 30).astype("Int8")
df["BURDEN_SEVERE"] = (df["GRPIP"] >= 50).astype("Int8")

out = os.path.join(OUT, f"renters_housing_{part}.pkl")
df.to_pickle(out)
print(f"wrote {out}  ({os.path.getsize(out)/1e6:.1f} MB)")
print("\nBURDEN3 (unweighted):")
print(df["BURDEN3"].value_counts(dropna=False).to_string())
print(f"\nweighted renter households: {df['WGTP'].sum():,.0f}")
