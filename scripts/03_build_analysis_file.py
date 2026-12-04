"""
Phase 2 / step 3 - Merge householder characteristics onto the renter housing
records and derive the analysis variables.

Outcome (BURDEN3): ordered, HUD-convention thresholds
    Not burdened      GRPIP <  30
    Burdened          GRPIP 30-49
    Severely burdened GRPIP >= 50
GRPIP is topcoded at 101 and is N/A when household income is zero or negative;
both conditions are flagged rather than silently dropped.
"""
import pandas as pd, numpy as np, os

BASE = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
OUT  = os.path.join(BASE, "data", "processed")

h  = pd.concat([pd.read_pickle(os.path.join(OUT, f"renters_housing_{p}.pkl"))
                for p in ("a", "b")], ignore_index=True)
hh = pd.concat([pd.read_pickle(os.path.join(OUT, f"householders_{p}.pkl"))
                for p in ("a", "b")], ignore_index=True)
print(f"renter households {len(h):,}   householder records {len(hh):,}")

hh = hh.rename(columns={"SCHL": "HHLDR_SCHL", "ESR": "HHLDR_ESR",
                        "AGEP": "HHLDR_AGEP_P", "SEX": "HHLDR_SEX"})
df = h.merge(hh[["SERIALNO", "HHLDR_SCHL", "HHLDR_ESR", "HHLDR_SEX"]],
             on="SERIALNO", how="left", validate="one_to_one")
print(f"merged {len(df):,}   unmatched {df['HHLDR_SCHL'].isna().sum():,}")

def coded(s):
    return pd.to_numeric(s.astype(str).str.strip().replace("", np.nan), errors="coerce")

# ---- education of householder (SCHL) -------------------------------------
sc = coded(df["HHLDR_SCHL"])
df["EDUC"] = pd.cut(sc, [0, 15, 17, 20, 21, 24],
                    labels=["Less than high school", "High school / GED",
                            "Some college / associate", "Bachelor's degree",
                            "Graduate / professional"], ordered=True)

# ---- employment status of householder (ESR) ------------------------------
es = coded(df["HHLDR_ESR"])
df["EMPLOY"] = np.select(
    [es.isin([1, 2, 4, 5]), es.eq(3), es.eq(6)],
    ["Employed", "Unemployed", "Not in labor force"], default="Unknown")
df["EMPLOY"] = df["EMPLOY"].replace("Unknown", np.nan)

# ---- race / ethnicity of householder --------------------------------------
hisp = df["HHLDRHISP"].astype(str).str.strip()
rac  = coded(df["HHLDRRAC1P"])
df["RACE_ETH"] = np.select(
    [hisp.ne("01") & hisp.ne(""), rac.eq(1), rac.eq(2), rac.eq(6),
     rac.isin([3, 4, 5]), rac.eq(7), rac.eq(9)],
    ["Hispanic or Latino", "White, non-Hispanic", "Black, non-Hispanic",
     "Asian, non-Hispanic", "AIAN, non-Hispanic", "NHPI, non-Hispanic",
     "Two or more races, non-Hispanic"], default="Other, non-Hispanic")

# ---- household type (HHT) --------------------------------------------------
ht = coded(df["HHT"])
df["HHTYPE"] = np.select(
    [ht.eq(1), ht.isin([2, 3]), ht.isin([4, 6]), ht.isin([5, 7])],
    ["Married couple", "Other family", "Nonfamily, living alone",
     "Nonfamily, not alone"], default="Unknown")
df["HHTYPE"] = df["HHTYPE"].replace("Unknown", np.nan)

# ---- age band of householder ----------------------------------------------
df["AGE_BAND"] = pd.cut(df["HHLDRAGEP"], [14, 24, 34, 44, 54, 64, 999],
                        labels=["15-24", "25-34", "35-44", "45-54", "55-64", "65+"],
                        ordered=True)

# ---- structure type (BLD) ---------------------------------------------------
bl = coded(df["BLD"])
df["STRUCTURE"] = np.select(
    [bl.isin([1, 10]), bl.isin([2, 3]), bl.isin([4, 5]),
     bl.isin([6, 7]), bl.isin([8, 9])],
    ["Mobile home / other", "1-unit", "2-4 units",
     "5-19 units", "20+ units"], default="Unknown")
df["STRUCTURE"] = df["STRUCTURE"].replace("Unknown", np.nan)

# ---- census region -----------------------------------------------------------
rg = coded(df["REGION"])
df["REGION_NAME"] = rg.map({1: "Northeast", 2: "Midwest", 3: "South", 4: "West"})

df["HH_SIZE"] = df["NP"].clip(upper=7)
df["LOG_HINCP"] = np.log(df["HINCP_ADJ"].where(df["HINCP_ADJ"] > 0))

df.to_pickle(os.path.join(OUT, "renters_analysis.pkl"))
print(f"\nwrote renters_analysis.pkl  rows={len(df):,} cols={df.shape[1]}")

for v in ["BURDEN3", "EDUC", "EMPLOY", "RACE_ETH", "HHTYPE", "AGE_BAND", "STRUCTURE"]:
    print(f"\n--- {v} ---")
    print(df[v].value_counts(dropna=False).to_string())
