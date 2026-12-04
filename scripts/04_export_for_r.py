"""Phase 2 / step 4 - Export the analysis file as gzipped CSV for R."""
import pandas as pd, numpy as np, os
BASE = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
OUT  = os.path.join(BASE, "data", "processed")

df = pd.read_pickle(os.path.join(OUT, "renters_analysis.pkl"))

KEEP = (["SERIALNO","STATE","PUMA","REGION","REGION_NAME","DIVISION",
         "WGTP"] + [f"WGTP{i}" for i in range(1,81)] +
        ["GRPIP","BURDEN3","BURDEN_ANY","BURDEN_SEVERE",
         "GRPIP_TOPCODED","GRPIP_NA","ZERO_NEG_INC",
         "HINCP","HINCP_ADJ","LOG_HINCP","GRNTP","GRNTP_ADJ",
         "HHLDRAGEP","AGE_BAND","HHTYPE","HHT","RACE_ETH","EDUC","EMPLOY",
         "HHLDR_SEX","NP","HH_SIZE","BDSP","RMSP","BLD","STRUCTURE",
         "YRBLT","WIF","TEN"])
KEEP = [c for c in KEEP if c in df.columns]
out  = df[KEEP].copy()

tmp   = os.path.join(OUT, "renters_analysis.csv.gz.tmp")
final = os.path.join(OUT, "renters_analysis.csv.gz")
out.to_csv(tmp, index=False, compression="gzip")
os.replace(tmp, final)
print(f"wrote {final}  ({os.path.getsize(final)/1e6:.1f} MB)  rows={len(out):,} cols={out.shape[1]}")
print("\ncolumns:"); print(", ".join(out.columns))
