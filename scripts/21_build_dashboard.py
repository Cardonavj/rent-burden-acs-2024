"""
Phase 7 - build the public dashboard.

Reads the design-based estimates written by scripts/20_dashboard_data.R and
emits a single self-contained HTML file. No external resources: the page
renders from a local file, from GitHub Pages, or from a USB stick in ten
years' time, which is the durability the write-up commits to.

Every figure carries a 95% margin of error computed from the 80 replicate
weights, and the universe definition and topcode caveat sit on the face of
the page rather than in documentation.

Usage:  python3 scripts/21_build_dashboard.py [outfile]
"""
import csv, json, os, sys

BASE = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
OUT  = os.path.join(BASE, "output")
DEST = sys.argv[1] if len(sys.argv) > 1 else os.path.join(BASE, "repo", "docs", "index.html")

RAMP = ["#86b6ef", "#2a78d6", "#104281"]          # ordered severity, light -> dark
MAP5 = ["#eaf2fd", "#b1c4de", "#7b98c0", "#476da0", "#104281"]
CATS = ["Not burdened", "Cost burdened", "Severely burdened"]
Z95  = 1.96

FIPS = {"01":"AL","02":"AK","04":"AZ","05":"AR","06":"CA","08":"CO","09":"CT",
        "10":"DE","11":"DC","12":"FL","13":"GA","15":"HI","16":"ID","17":"IL",
        "18":"IN","19":"IA","20":"KS","21":"KY","22":"LA","23":"ME","24":"MD",
        "25":"MA","26":"MI","27":"MN","28":"MS","29":"MO","30":"MT","31":"NE",
        "32":"NV","33":"NH","34":"NJ","35":"NM","36":"NY","37":"NC","38":"ND",
        "39":"OH","40":"OK","41":"OR","42":"PA","44":"RI","45":"SC","46":"SD",
        "47":"TN","48":"TX","49":"UT","50":"VT","51":"VA","53":"WA","54":"WV",
        "55":"WI","56":"WY","72":"PR"}

# statebins-style tile grid: (row, col) per postal code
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
 "AK":(8,0),"HI":(8,1),"PR":(8,9),
}

VAR_ORDER = ["INC_Q","AGE_BAND","EDUC","RACE_ETH","HHTYPE","EMPLOY","STRUCTURE","REGION_NAME"]

# R orders factor levels with the modelling reference first, then
# alphabetically, which puts "20+ units" before "5-19 units" and scatters the
# education ladder. Display order is a reading decision, not a modelling one.
LEVEL_ORDER = {
 "EDUC": ["Less than high school", "High school / GED", "Some college / associate",
          "Bachelor's degree", "Graduate / professional"],
 "STRUCTURE": ["1-unit", "2-4 units", "5-19 units", "20+ units", "Mobile home / other"],
 "REGION_NAME": ["Northeast", "Midwest", "South", "West"],
 "EMPLOY": ["Employed", "Unemployed", "Not in labor force"],
}

def ordered(key, rows):
    """Apply a display order; anything unlisted keeps its position at the end."""
    want = LEVEL_ORDER.get(key)
    if not want:
        return rows
    pos = {lv: i for i, lv in enumerate(want)}
    missing = [r["level"] for r in rows if r["level"] not in pos]
    if missing:
        print(f"  note: {key} has unlisted level(s) {missing}; left at the end")
    return sorted(rows, key=lambda r: pos.get(r["level"], len(pos)))

def read(name):
    p = os.path.join(OUT, name)
    if not os.path.exists(p):
        sys.exit(f"missing {p}\n  run scripts/20_dashboard_data.R first")
    with open(p, newline="", encoding="utf-8") as f:
        return list(csv.DictReader(f))

def num(x):
    try: return float(x)
    except (TypeError, ValueError): return None

# ---- assemble --------------------------------------------------------
head = read("dash_headline.csv")
headline = [{"cat": CATS[i],
             "share": num(r["share"]), "moe": (num(r["share_se"]) or 0) * Z95,
             "hh": num(r["households"])} for i, r in enumerate(head)]
base = sum(h["hh"] for h in headline)

panels = []
for v in VAR_ORDER:
    rows = read(f"dash_{v.lower()}.csv")
    if not rows: continue
    levels = [{
        "level": r["level"],
        "hh": num(r["households"]),
        "shares": [num(r["not_share"]), num(r["mod_share"]), num(r["sev_share"])],
        "moes":  [(num(r["not_se"]) or 0)*Z95, (num(r["mod_se"]) or 0)*Z95,
                  (num(r["sev_se"]) or 0)*Z95],
    } for r in rows]
    panels.append({"key": v, "label": rows[0]["label"],
                   "levels": ordered(v, levels)})

states = []
for r in read("dash_state.csv"):
    code = FIPS.get(str(r["state"]).zfill(2))
    if not code or code not in GRID: continue
    states.append({"code": code, "row": GRID[code][0], "col": GRID[code][1],
                   "sev": num(r["sev_share"]),
                   "moe": (num(r["sev_se"]) or 0)*Z95,
                   "hh": num(r["households"])})
states.sort(key=lambda s: -s["sev"])

DATA = {"headline": headline, "base": base, "panels": panels,
        "states": states, "ramp": RAMP, "map5": MAP5, "cats": CATS}

TEMPLATE = r"""<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Housing Cost Burden Among U.S. Renter Households, 2024</title>
<style>
  :root{
    --surface:#fcfcfb; --panel:#ffffff; --ink:#0b0b0b; --ink2:#52514e;
    --muted:#898781; --grid:#e1e0d9; --axis:#c3c2b7; --accent:#104281;
  }
  *{box-sizing:border-box}
  body{margin:0;background:var(--surface);color:var(--ink);
       font:15px/1.55 "Segoe UI",system-ui,-apple-system,"Helvetica Neue",Arial,sans-serif;}
  .wrap{max-width:1040px;margin:0 auto;padding:32px 22px 64px}
  h1{font-size:25px;line-height:1.25;margin:0 0 6px;letter-spacing:-.01em}
  .sub{color:var(--ink2);font-size:14.5px;margin:0 0 20px}
  .caveat{border:1px solid var(--grid);border-left:3px solid var(--accent);
          background:var(--panel);border-radius:6px;padding:13px 16px;margin:0 0 26px;
          font-size:13px;color:var(--ink2)}
  .caveat b{color:var(--ink)}
  .caveat p{margin:0 0 7px} .caveat p:last-child{margin:0}
  h2{font-size:16px;margin:34px 0 4px;letter-spacing:-.005em}
  .note{color:var(--muted);font-size:12.5px;margin:0 0 14px}
  .tiles{display:grid;grid-template-columns:repeat(3,1fr);gap:12px;margin:0 0 8px}
  .tile{background:var(--panel);border:1px solid var(--grid);border-radius:8px;padding:15px 16px}
  .tile .k{font-size:12.5px;color:var(--ink2);display:flex;align-items:center;gap:7px}
  .tile .sw{width:11px;height:11px;border-radius:2px;flex:none}
  .tile .v{font-size:29px;font-weight:600;letter-spacing:-.02em;margin:7px 0 1px}
  .tile .m{font-size:12px;color:var(--muted)}
  .controls{display:flex;flex-wrap:wrap;gap:7px;margin:0 0 16px}
  button{font:inherit;font-size:13px;padding:6px 13px;border-radius:999px;cursor:pointer;
         border:1px solid var(--axis);background:var(--panel);color:var(--ink2);transition:.12s}
  button:hover{border-color:var(--accent);color:var(--ink)}
  button[aria-pressed="true"]{background:var(--accent);border-color:var(--accent);color:#fff}
  .card{background:var(--panel);border:1px solid var(--grid);border-radius:8px;padding:18px}
  .legend{display:flex;flex-wrap:wrap;gap:16px;margin:0 0 14px;font-size:12.5px;color:var(--ink2)}
  .legend span{display:flex;align-items:center;gap:7px}
  .legend i{width:12px;height:12px;border-radius:2px;display:block}
  svg{display:block;width:100%;height:auto;overflow:visible}
  svg text{pointer-events:none}
  .vlabel{font-size:11.5px;fill:var(--ink2)}
  .vval{font-size:11px;fill:#fff;font-weight:600}
  .vval.dark{fill:var(--ink2);font-weight:500}
  .tick{font-size:10.5px;fill:var(--muted)}
  table{border-collapse:collapse;width:100%;font-size:13px;margin-top:4px}
  th,td{text-align:right;padding:7px 9px;border-bottom:1px solid var(--grid)}
  th:first-child,td:first-child{text-align:left}
  th{color:var(--ink2);font-weight:600;font-size:12px}
  .tog{margin:12px 0 0}
  .hide{display:none}
  #tip{position:fixed;pointer-events:none;opacity:0;transition:opacity .1s;
       background:#0b0b0b;color:#fff;font-size:12px;line-height:1.45;padding:8px 10px;
       border-radius:6px;max-width:260px;z-index:9}
  #tip b{display:block;margin-bottom:3px}
  .mapgrid{font-size:10px}
  .mapcode{font-size:9.5px;font-weight:600}
  footer{margin-top:44px;padding-top:18px;border-top:1px solid var(--grid);
         font-size:12.5px;color:var(--muted)}
  footer a{color:var(--ink2)}
  @media (max-width:680px){.tiles{grid-template-columns:1fr}}
</style>
</head>
<body>
<div class="wrap">

<h1>Housing cost burden among U.S. renter households</h1>
<p class="sub">2024 American Community Survey, 1-year Public Use Microdata Sample.
Jorge Cardona · DATA 599 capstone · Central Connecticut State University</p>

<div class="caveat">
  <p><b>What these numbers cover.</b> Renter households paying cash rent, with a
  computable ratio of gross rent to household income. 329,492 sampled households
  representing <span id="baseN"></span> nationally.</p>
  <p><b>What they leave out.</b> Households renting without payment of rent, and
  958,242 households whose income is zero or negative, for whom the ratio is
  undefined. Including the latter as severely burdened raises the severe share by
  1.61 percentage points.</p>
  <p><b>The measurement limit.</b> The source variable is topcoded at 101 percent,
  affecting 10.0 percent of households by weight. Those households are all
  severely burdened, but the data cannot say how far above 50 percent they fall.</p>
  <p><b>Margins of error</b> are 95 percent, computed from the 80 replicate weights
  using the Successive Difference Replication method. Estimates for small groups
  carry wide margins; the figure is shown with every estimate rather than hidden.</p>
</div>

<h2>Nationally</h2>
<p class="note">Share of renter households in each burden category.</p>
<div class="tiles" id="tiles"></div>

<h2>By household characteristic</h2>
<p class="note">Each bar totals 100 percent. Hover any segment for its margin of error.</p>
<div class="controls" id="picker"></div>
<div class="card">
  <div class="legend" id="legend"></div>
  <div id="chart"></div>
  <div id="chartTable" class="hide"></div>
  <div class="tog"><button id="togBtn" aria-pressed="false">Show as table</button></div>
</div>

<h2>By state</h2>
<p class="note">Share of renter households paying at least half of income in rent.
Tiles are positioned approximately, not to scale.</p>
<div class="card">
  <div class="legend" id="mapLegend"></div>
  <div id="map"></div>
  <div id="mapTable" class="hide"></div>
  <div class="tog"><button id="mapBtn" aria-pressed="false">Show as table</button></div>
</div>

<footer>
  <p>Source: U.S. Census Bureau, 2024 American Community Survey 1-year PUMS.
  Estimates are weighted by the housing unit weight WGTP. Analysis code and the
  full write-up are in the project repository.</p>
  <p>Built as a single self-contained file: it loads nothing from the network.</p>
</footer>
</div>

<div id="tip" role="tooltip"></div>

<script>
const D = /*__DATA__*/;
const RAMP = D.ramp, CATS = D.cats, MAP5 = D.map5;
const pct = v => (v*100).toFixed(1) + "%";
const hh  = v => v >= 1e6 ? (v/1e6).toFixed(2)+" M" : Math.round(v).toLocaleString();
const esc = s => String(s).replace(/[&<>"]/g, c => ({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;"}[c]));

document.getElementById("baseN").textContent = D.base.toLocaleString(undefined,{maximumFractionDigits:0});

/* ---- tooltip ---- */
const tip = document.getElementById("tip");
function showTip(e, html){
  tip.innerHTML = html; tip.style.opacity = 1;
  const r = tip.getBoundingClientRect();
  let x = e.clientX + 14, y = e.clientY + 14;
  if (x + r.width  > innerWidth  - 8) x = e.clientX - r.width  - 14;
  if (y + r.height > innerHeight - 8) y = e.clientY - r.height - 14;
  tip.style.left = x + "px"; tip.style.top = y + "px";
}
const hideTip = () => tip.style.opacity = 0;

/* ---- headline tiles ---- */
document.getElementById("tiles").innerHTML = D.headline.map((h,i)=>`
  <div class="tile">
    <div class="k"><span class="sw" style="background:${RAMP[i]}"></span>${esc(h.cat)}</div>
    <div class="v">${pct(h.share)}</div>
    <div class="m">± ${(h.moe*100).toFixed(2)} pp · ${hh(h.hh)} households</div>
  </div>`).join("");

/* ---- legend ---- */
document.getElementById("legend").innerHTML = CATS.map((c,i)=>
  `<span><i style="background:${RAMP[i]}"></i>${esc(c)}</span>`).join("");

/* ---- stacked bars ---- */
let cur = 0;
const picker = document.getElementById("picker");
picker.innerHTML = D.panels.map((p,i)=>
  `<button data-i="${i}" aria-pressed="${i===0}">${esc(p.label)}</button>`).join("");
picker.addEventListener("click", e => {
  const b = e.target.closest("button"); if(!b) return;
  cur = +b.dataset.i;
  [...picker.children].forEach((c,i)=>c.setAttribute("aria-pressed", i===cur));
  drawBars(); drawBarTable();
});

const ROW = 34, GAP = 9, PAD_L = 184, PAD_R = 54, W = 940;

function drawBars(){
  const p = D.panels[cur], n = p.levels.length;
  const H = n*(ROW+GAP) + 26;
  const plotW = W - PAD_L - PAD_R;
  let s = `<svg viewBox="0 0 ${W} ${H}" role="img" aria-label="${esc(p.label)}">`;
  // x gridlines at 25/50/75/100
  [0,.25,.5,.75,1].forEach(t=>{
    const x = PAD_L + t*plotW;
    s += `<line x1="${x}" y1="14" x2="${x}" y2="${n*(ROW+GAP)}" stroke="var(--grid)" stroke-width="1"/>`;
    s += `<text class="tick" x="${x}" y="${n*(ROW+GAP)+16}" text-anchor="middle">${t*100}%</text>`;
  });
  p.levels.forEach((lv,r)=>{
    const y = 14 + r*(ROW+GAP);
    s += `<text class="vlabel" x="${PAD_L-12}" y="${y+ROW/2+4}" text-anchor="end">${esc(lv.level)}</text>`;
    let x = PAD_L;
    lv.shares.forEach((sh,i)=>{
      const w = sh*plotW;
      if (w <= 0) return;
      // 2px surface gap between segments
      const wd = Math.max(0, w - 2);
      const t = `<b>${esc(lv.level)}</b>${esc(CATS[i])}<br>${pct(sh)} ± ${(lv.moes[i]*100).toFixed(2)} pp<br>${hh(lv.hh*sh)} households`;
      s += `<rect x="${x}" y="${y}" width="${wd}" height="${ROW}" rx="3" fill="${RAMP[i]}"
             data-t="${esc(t).replace(/"/g,'&quot;')}"/>`;
      if (w > 46)
        s += `<text class="vval${i===0?" dark":""}" x="${x+wd/2}" y="${y+ROW/2+4}" text-anchor="middle">${(sh*100).toFixed(0)}</text>`;
      x += w;
    });
    s += `<text class="tick" x="${W-PAD_R+10}" y="${y+ROW/2+4}">${hh(lv.hh)}</text>`;
  });
  s += `<text class="tick" x="${W-PAD_R+10}" y="6">households</text>`;
  s += `</svg>`;
  const c = document.getElementById("chart");
  c.innerHTML = s;
  c.querySelectorAll("rect[data-t]").forEach(el=>{
    el.addEventListener("mousemove", e=>showTip(e, el.dataset.t));
    el.addEventListener("mouseleave", hideTip);
  });
}

function drawBarTable(){
  const p = D.panels[cur];
  let h = `<table><thead><tr><th>${esc(p.label)}</th>`
        + CATS.map(c=>`<th>${esc(c)}</th>`).join("")
        + `<th>Households</th></tr></thead><tbody>`;
  p.levels.forEach(lv=>{
    h += `<tr><td>${esc(lv.level)}</td>`
       + lv.shares.map((s,i)=>`<td>${pct(s)} <span style="color:var(--muted)">± ${(lv.moes[i]*100).toFixed(2)}</span></td>`).join("")
       + `<td>${hh(lv.hh)}</td></tr>`;
  });
  document.getElementById("chartTable").innerHTML = h + `</tbody></table>`;
}

document.getElementById("togBtn").addEventListener("click", e=>{
  const on = e.target.getAttribute("aria-pressed") === "true";
  e.target.setAttribute("aria-pressed", !on);
  e.target.textContent = on ? "Show as table" : "Show as chart";
  document.getElementById("chart").classList.toggle("hide", !on);
  document.getElementById("chartTable").classList.toggle("hide", on);
});

/* ---- state tile map ---- */
const sev = D.states.map(s=>s.sev);
const lo = Math.min(...sev), hi = Math.max(...sev);
const brk = [0,1,2,3,4].map(i => lo + (hi-lo)*i/5);
const binOf = v => { let b=0; for(let i=1;i<5;i++) if(v>=brk[i]) b=i; return b; };

document.getElementById("mapLegend").innerHTML =
  MAP5.map((c,i)=>{
    const a = brk[i], b = i<4 ? brk[i+1] : hi;
    const txt = i===0 ? `under ${(b*100).toFixed(0)}%`
              : i===4 ? `${(a*100).toFixed(0)}% and over`
              : `${(a*100).toFixed(0)}–${(b*100).toFixed(0)}%`;
    return `<span><i style="background:${c};border:1px solid var(--grid)"></i>${txt}</span>`;
  }).join("");

function drawMap(){
  const CELL=52, G=5, rows=9, cols=11;
  const w = cols*(CELL+G), h = rows*(CELL+G);
  let s = `<svg viewBox="0 0 ${w} ${h}" role="img" aria-label="Severe burden by state">`;
  D.states.forEach(st=>{
    const x = st.col*(CELL+G), y = st.row*(CELL+G), b = binOf(st.sev);
    const fill = MAP5[b], ink = b>=3 ? "#fff" : "#0b0b0b";
    const t = `<b>${esc(st.code)}</b>${pct(st.sev)} severely burdened<br>± ${(st.moe*100).toFixed(2)} pp<br>${hh(st.hh)} renter households`;
    s += `<g data-t="${esc(t).replace(/"/g,'&quot;')}">
      <rect x="${x}" y="${y}" width="${CELL}" height="${CELL}" rx="4" fill="${fill}" stroke="var(--grid)"/>
      <text class="mapcode" x="${x+CELL/2}" y="${y+CELL/2-2}" text-anchor="middle" fill="${ink}">${st.code}</text>
      <text class="mapgrid" x="${x+CELL/2}" y="${y+CELL/2+12}" text-anchor="middle" fill="${ink}" opacity=".85">${(st.sev*100).toFixed(0)}</text>
    </g>`;
  });
  s += `</svg>`;
  const m = document.getElementById("map");
  m.innerHTML = s;
  m.querySelectorAll("g[data-t]").forEach(el=>{
    el.addEventListener("mousemove", e=>showTip(e, el.dataset.t));
    el.addEventListener("mouseleave", hideTip);
  });
}

document.getElementById("mapTable").innerHTML =
  `<table><thead><tr><th>State</th><th>Severely burdened</th><th>Renter households</th></tr></thead><tbody>`
  + D.states.map(s=>`<tr><td>${esc(s.code)}</td><td>${pct(s.sev)} <span style="color:var(--muted)">± ${(s.moe*100).toFixed(2)}</span></td><td>${hh(s.hh)}</td></tr>`).join("")
  + `</tbody></table>`;

document.getElementById("mapBtn").addEventListener("click", e=>{
  const on = e.target.getAttribute("aria-pressed") === "true";
  e.target.setAttribute("aria-pressed", !on);
  e.target.textContent = on ? "Show as table" : "Show as map";
  document.getElementById("map").classList.toggle("hide", !on);
  document.getElementById("mapTable").classList.toggle("hide", on);
});

drawBars(); drawBarTable(); drawMap();
</script>
</body>
</html>
"""

html = TEMPLATE.replace("/*__DATA__*/", json.dumps(DATA))
os.makedirs(os.path.dirname(DEST), exist_ok=True)
with open(DEST, "w", encoding="utf-8") as f:
    f.write(html)
print(f"wrote {DEST}  {os.path.getsize(DEST):,} bytes")
print(f"  {len(panels)} characteristics, {len(states)} states, base {base:,.0f}")
