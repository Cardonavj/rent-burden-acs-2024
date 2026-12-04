"""
Phase 2 / step 2 - Pull householder (RELSHIPP==20) person records.

Educational attainment (SCHL) and employment status (ESR) are person-level
variables and are NOT carried on the housing record, so the householder's
values must be merged on SERIALNO.
"""
import pandas as pd, numpy as np, os, sys

BASE = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
RAW  = os.path.join(BASE, "data", "raw")
OUT  = os.path.join(BASE, "data", "processed")

part = sys.argv[1]
f    = os.path.join(RAW, f"psam_pus{part}.csv")
WANT = ["SERIALNO", "SPORDER", "RELSHIPP", "SCHL", "ESR", "AGEP", "SEX"]

header = pd.read_csv(f, nrows=0).columns.tolist()
WANT = [c for c in WANT if c in header]

parts, seen = [], 0
print(f"reading {os.path.basename(f)} ...", flush=True)
for ch in pd.read_csv(f, usecols=WANT, dtype=str, chunksize=400_000,
                      na_filter=False, low_memory=False):
    seen += len(ch)
    h = ch[ch["RELSHIPP"] == "20"]
    if len(h):
        parts.append(h)

hh = pd.concat(parts, ignore_index=True)
print(f"scanned {seen:,} person records -> {len(hh):,} householders")

out = os.path.join(OUT, f"householders_{part}.pkl")
hh.to_pickle(out)
print(f"wrote {out}  ({os.path.getsize(out)/1e6:.1f} MB)")
