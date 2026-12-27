# ============================================================
# app.py: the screen. It collects inputs, calls model.py, shows results.
# To start it from the project folder:  streamlit run python/app.py
# ============================================================

import math
from pathlib import Path

import altair as alt
import numpy as np
import pandas as pd
import streamlit as st

from model import (INPUT_FIELDS, INPUT_LABELS, MAX_SIMULATIONS, check_inputs, inputs_as_text,
                   parse_inputs, rank_drivers, read_inputs, run_simulation, summarise_npv)

# The R app starts from the same file
DEFAULTS = read_inputs(Path(__file__).resolve().parent.parent / "shared" / "defaults.json")

# Colors: orange for losses, blue for gains. Same meaning in every chart, and in the R app.
GAIN = "#257de0"
LOSS = "#f47230"
GRAY = "#8a8a8a"

DISTRIBUTIONS = {
    "land": "Three outcomes", "royalties": "Beta-PERT", "capital": "Normal",
    "working_capital": "Uniform", "startup": "Normal", "sales": "Beta-PERT",
    "production": "Triangular", "tax": "Two outcomes", "interest": "Uniform",
}

FIELD_LABELS = {
    "low": "Low", "mid": "Mid", "high": "High", "mode": "Mode",
    "odds_low": "Low odds (%)", "odds_mid": "Mid odds (%)", "odds_high": "High odds (%)",
    "average": "Average", "stdev": "St. dev.", "min": "Min", "max": "Max",
}
TAX_LABELS = {"rate_low": "First rate (%)", "odds_low": "Odds of first (%)",
              "rate_high": "Second rate (%)", "odds_high": "Odds of second (%)"}
INTEREST_LABELS = {"min": "Min (%)", "max": "Max (%)"}

GROUPS = {
    "Project costs": {"land": "\\$M", "capital": "\\$M", "working_capital": "\\$M", "startup": "\\$M"},
    "Annual sales and costs": {"sales": "\\$M a year", "production": "\\$M a year",
                               "royalties": "\\$M a year"},
    "Tax and interest": {"tax": "% a year", "interest": "% a year"},
}


# Rates are stored as decimals (0.35) but shown as percents (35)
def is_rate(name, field):
    return name == "interest" or (name == "tax" and field.startswith("rate"))


def field_label(name, field):
    return {"tax": TAX_LABELS, "interest": INTEREST_LABELS}.get(name, FIELD_LABELS)[field]


def money(x):
    x = round(x, 1)
    return f"{'-' if x < 0 else ''}${abs(x):,.1f}M"


# ------------------------------------------------------------
# The boxes on screen
# ------------------------------------------------------------
def fill_boxes(inputs):
    for name, fields in INPUT_FIELDS.items():
        for field in fields:
            x = inputs[name][field]
            st.session_state[f"{name}__{field}"] = float(round(100 * x, 8) if is_rate(name, field) else x)
    st.session_state.deduct_royalties = inputs["deduct_royalties"]
    st.session_state.simulations = int(inputs["simulations"])
    st.session_state.seed = int(inputs["seed"])


def read_boxes():
    inputs = {}
    for name, fields in INPUT_FIELDS.items():
        inputs[name] = {}
        for field in fields:
            x = st.session_state[f"{name}__{field}"]
            inputs[name][field] = x / 100 if x is not None and is_rate(name, field) else x
    for name in ["deduct_royalties", "simulations", "seed"]:
        inputs[name] = st.session_state[name]
    return inputs


def load_file():
    file = st.session_state.loaded_file
    if file is None:
        return
    try:
        fill_boxes(parse_inputs(file.getvalue()))
        st.session_state.load_message = ("success", "Inputs loaded. Click Run simulation to use them.")
    except ValueError as error:
        st.session_state.load_message = ("error", f"Couldn't load that file. {error}")


def run():
    inputs = read_boxes()
    st.session_state.problems = check_inputs(inputs)
    if not st.session_state.problems:
        draws = run_simulation(inputs)
        st.session_state.result = {
            "inputs": inputs, "draws": draws, "summary": summarise_npv(draws["npv"]),
            "bars": count_bars(draws["npv"].to_numpy()), "drivers": rank_drivers(draws),
        }


# ------------------------------------------------------------
# Drawing
# ------------------------------------------------------------

# A small picture of one input's distribution
def shape_chart(name, x):
    scale = 100 if name in ("tax", "interest") else 1
    kind = DISTRIBUTIONS[name]

    if name in ("land", "tax"):
        parts = ["low", "mid", "high"] if name == "land" else ["low", "high"]
        prefix = "" if name == "land" else "rate_"
        data = pd.DataFrame({"x": [scale * x[prefix + p] for p in parts],
                             "height": [x["odds_" + p] for p in parts]})
        data = data.groupby("x", as_index=False).sum()    # outcomes with the same value share a bar
        marks = data["x"].tolist()
    else:
        if kind == "Normal":
            low, high = max(0, x["average"] - 3.5 * x["stdev"]), x["average"] + 3.5 * x["stdev"]
            marks = [low, x["average"], high]
        elif kind == "Uniform":
            low, high = scale * x["min"], scale * x["max"]
            marks = [low, high]
        else:
            low, high = x["low"], x["high"]
            marks = [low, x["mode"], high]
        if high <= low:                                    # no spread: one fixed value
            data = pd.DataFrame({"x": [low], "height": [1.0]})
            marks = [low]
        else:
            at = np.linspace(low, high, 200)
            if kind == "Normal":
                height = np.exp(-0.5 * ((at - x["average"]) / x["stdev"]) ** 2)
            elif kind == "Uniform":
                height = np.ones(200)
            elif kind == "Beta-PERT":
                share = (at - low) / (high - low)
                peak = (x["mode"] - low) / (high - low)
                height = share ** (4 * peak) * (1 - share) ** (4 * (1 - peak))
            else:
                height = np.interp(at, marks, [0, 1, 0]) if low < x["mode"] < high else (
                    (high - at if x["mode"] == low else at - low) / (high - low))
            data = pd.DataFrame({"x": at, "height": height})

    left, right = min(marks), max(marks)
    pad = (right - left) * 0.08 or 1
    axis = alt.Axis(values=sorted(set(marks)), title=None, grid=False, ticks=False, labelFontSize=11,
                    format=".4~r", labelFlush=False, labelOverlap=False)
    base = alt.Chart(data).encode(
        x=alt.X("x:Q", axis=axis, scale=alt.Scale(domain=[left - pad, right + pad], nice=False, zero=False)),
        y=alt.Y("height:Q", axis=None, scale=alt.Scale(domain=[0, data["height"].max() * 1.08 or 1])))
    if len(data) < 200:
        chart = base.mark_bar(size=10, color=GAIN)
    else:
        chart = base.mark_area(color=GAIN, opacity=0.15) + base.mark_line(color=GAIN, strokeWidth=2)
    return chart.properties(height=95).configure_view(strokeWidth=0)


# Counts results into bars of equal width. One bar always starts at exactly 0,
# so no bar mixes losses with gains.
def count_bars(npv):
    spread = npv.max() - npv.min()
    width = 1.0
    if spread >= 1e-6:
        raw = spread / 40
        power = 10 ** math.floor(math.log10(raw))
        width = power * next(size for size, top in [(1, 1.5), (2, 3.5), (5, 7.5), (10, 11)] if raw / power < top)
    slot = np.floor(npv / width).astype(int)
    slots = np.arange(slot.min(), slot.max() + 1)
    bars = pd.DataFrame({"from": slots * width, "to": (slots + 1) * width,
                         "count": np.bincount(slot - slot.min(), minlength=len(slots))})
    bars["Range"] = [f"{money(a)} to {money(b)}" for a, b in zip(bars["from"], bars["to"])]
    bars["Simulations"] = [f"{c:,} ({c / len(npv):.1%})" for c in bars["count"]]
    bars["Result"] = np.where(bars["from"] < 0, "Loses money", "Makes money")
    return bars


def color_by(field, loss_text, gain_text):
    return alt.Color(f"{field}:N", title=None, sort=[loss_text, gain_text],
                     scale=alt.Scale(domain=[loss_text, gain_text], range=[LOSS, GAIN]),
                     legend=alt.Legend(orient="top", labelLimit=300, symbolType="square"))


def histogram(bars):
    left, right = min(bars["from"].min(), 0), max(bars["to"].max(), 0)
    chart = alt.Chart(bars).mark_bar(binSpacing=1).encode(
        x=alt.X("from:Q", bin="binned", title="NPV ($M)",
                scale=alt.Scale(domain=[left, right], nice=False), axis=alt.Axis(grid=False, tickCount=8)),
        x2="to:Q",
        y=alt.Y("count:Q", title="Simulations", axis=alt.Axis(tickMinStep=1, tickCount=5, format=",d")),
        color=color_by("Result", "Loses money", "Makes money"),
        tooltip=["Range", "Simulations"])
    zero = alt.Chart(pd.DataFrame({"x": [0]}))
    line = zero.mark_rule(color=GRAY, strokeDash=[5, 4], strokeWidth=1.5).encode(x="x:Q")
    label = zero.mark_text(text="Break-even (0)", color=GRAY, y=-10, fontSize=12).encode(x="x:Q")
    return (chart + line + label).properties(height=340)


def driver_chart(drivers):
    d = drivers.assign(Effect=np.where(drivers["effect"] < 0, "Higher input lowers NPV", "Higher input raises NPV"),
                       Correlation=drivers["effect"].map("{:.2f}".format))
    limit = max(d["effect"].abs().max(), 0.1) * 1.25
    base = alt.Chart(d).encode(
        x=alt.X("effect:Q", axis=None, scale=alt.Scale(domain=[-limit, limit])),
        y=alt.Y("input:N", sort=list(d["input"]), title=None,
                axis=alt.Axis(ticks=False, domain=False, labelLimit=200, labelFontSize=13)),
        tooltip=[alt.Tooltip("input:N", title="Input"), "Correlation"])
    bars = base.mark_bar(size=20).encode(
        color=color_by("Effect", "Higher input lowers NPV", "Higher input raises NPV"))
    text = dict(fontSize=13, color=GRAY)
    left = base.transform_filter("datum.effect < 0").mark_text(align="right", dx=-5, **text)
    right = base.transform_filter("datum.effect >= 0").mark_text(align="left", dx=5, **text)
    return (bars + left.encode(text="Correlation") + right.encode(text="Correlation")).properties(height=330)


# ------------------------------------------------------------
# The page. Streamlit runs everything below again after each click or change.
# ------------------------------------------------------------
st.set_page_config(page_title="Capital Investment Risk Simulator", layout="wide",
                   initial_sidebar_state=420)

# On the first visit, fill the boxes and run once with the defaults
if "result" not in st.session_state:
    fill_boxes(DEFAULTS)
    run()

with st.sidebar:
    st.button("Run simulation", type="primary", width="stretch", on_click=run)
    st.checkbox("Deduct royalties before tax", key="deduct_royalties")

    for group, blocks in GROUPS.items():
        st.subheader(group)
        for name, unit in blocks.items():
            with st.container(border=True):
                st.markdown(f"**{INPUT_LABELS[name]}** :gray[:small[{unit}, {DISTRIBUTIONS[name]}]]")
                fields = INPUT_FIELDS[name]
                per_row = 3 if len(fields) % 3 == 0 else 2
                for start in range(0, len(fields), per_row):
                    row = fields[start:start + per_row]
                    for column, field in zip(st.columns(per_row, gap="small"), row):
                        # value=None lets a box be empty, so a cleared box gets a message, not a 0
                        column.number_input(field_label(name, field), value=None, step=1.0,
                                            format="%g", key=f"{name}__{field}")
                # Leave the picture out while this input's numbers don't make sense
                now = read_boxes()[name]
                if not check_inputs(DEFAULTS | {name: now}):
                    st.altair_chart(shape_chart(name, now), width="stretch", key=f"shape__{name}",
                                    alt=f"Shape of the {INPUT_LABELS[name].lower()} distribution")

    st.subheader("Settings")
    left, right = st.columns(2)
    left.number_input("Simulations", value=None, step=1000, key="simulations",
                      help=f"A whole number from 1 to {MAX_SIMULATIONS:,}")
    right.number_input("Seed", value=None, step=1, key="seed", help="The same seed and inputs always give the same results.")
    st.file_uploader("Load saved inputs", type="json", key="loaded_file", on_change=load_file)
    if "load_message" in st.session_state:
        kind, text = st.session_state.pop("load_message")
        getattr(st, kind)(text)
    left, right = st.columns(2)
    left.download_button("Save inputs", inputs_as_text(read_boxes()), "simulator_inputs.json",
                         "application/json", on_click="ignore", width="stretch")
    right.button("Reset", on_click=fill_boxes, args=[DEFAULTS], width="stretch", help="Go back to the defaults")

st.markdown("#### Capital Investment Risk Simulator")
result, problems = st.session_state.result, st.session_state.problems
summary = result["summary"]

if problems:
    st.error("**Please fix these inputs, then run again:**\n\n" + "\n".join(f"- {p}" for p in problems))
elif read_boxes() != result["inputs"]:
    st.warning("You've changed the inputs. Click Run simulation to update these results.")

st.title(f"This project makes money in {summary['share_positive']:.1%} of simulations.")
st.caption(f"{summary['simulations']:,} simulations. Royalties are taken out "
           f"{'before' if result['inputs']['deduct_royalties'] else 'after'} tax.")

# The four boxes share one row, and wrap onto a second when the window is too narrow for them
with st.container(horizontal=True):
    for label, stat in [("Average NPV", "average"), ("Median NPV", "median"),
                        ("5th percentile", "p5"), ("95th percentile", "p95")]:
        st.metric(label, money(summary[stat]).replace("$", "\\$"), border=True, width="stretch")
st.caption("NPV (net present value) is what the project is worth in today's money, after all costs. "
           "One run in 20 falls below the 5th percentile, and one in 20 falls above the 95th.")

with st.container(border=True):
    st.subheader("How the results spread out")
    st.altair_chart(histogram(result["bars"]), width="stretch",
                    alt=f"Histogram of simulated NPV. {summary['share_positive']:.1%} of results are above zero.")
    st.caption("Point at a bar to see its numbers.")

with st.container(border=True):
    st.subheader("What drives the result")
    st.altair_chart(driver_chart(result["drivers"]), width="stretch",
                    alt="Inputs ranked by how closely they move with NPV: " + ", ".join(
                        f"{d.input} {d.effect:.2f}" for d in result["drivers"].itertuples()))
    st.caption("Each bar shows how closely an input moves with NPV, from 0 (no link) to 1 or -1 (they always "
               "move together). Bars to the right raise NPV and bars to the left lower it. The ranking depends "
               "on the ranges entered: an input with a wide range matters more.")

st.download_button("Download every run (CSV)", lambda: result["draws"].to_csv(index=False),
                   "simulation_results.csv", "text/csv", on_click="ignore")

with st.container(border=True):
    st.subheader("Assumptions")
    st.markdown("""
- The project spends money in years 1 and 2 and operates in years 3 to 15. Sales run at 50% in year 3 and 80% in year 4.
- Capital is depreciated over 7 years (MACRS).
- A loss in any year earns a tax benefit that year. This assumes the company has other profits.
- Startup costs are deducted in year 2, when they are paid.
- Working capital comes back in year 15, and land is sold then at its purchase price.
- Draws that would make capital or startup costs negative are redrawn.
""")

with st.container(border=True):
    st.subheader("Limitations")
    st.markdown("""
- The default inputs are illustrative. They don't come from a real project.
- Inputs are treated as unrelated. In reality, sales and production costs tend to move together.
- Each value is drawn once and held for the project's life, so year-to-year swings aren't modeled.
- Royalties are a flat amount each year, even while sales are still building up.
- The result is only as good as the ranges entered.
""")
