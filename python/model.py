# ============================================================
# model.py: the calculation. No app or screen code in here.
# Follows docs/model_spec.md, the same as the Excel and R versions.
#
# All costs are entered as POSITIVE numbers, in $M.
# Rates are decimals (0.35 means 35%). Odds are percents (40 means 40%).
# ============================================================

import json
import math

import numpy as np
import pandas as pd

MACRS_7 = [0.1429, 0.2449, 0.1749, 0.1249, 0.0893, 0.0892, 0.0893, 0.0446]

MAX_SIMULATIONS = 200_000

# Which numbers each input needs. Used to check a loaded inputs file.
INPUT_FIELDS = {
    "land": ["low", "mid", "high", "odds_low", "odds_mid", "odds_high"],
    "royalties": ["low", "mode", "high"],
    "capital": ["average", "stdev"],
    "working_capital": ["min", "max"],
    "startup": ["average", "stdev"],
    "sales": ["low", "mode", "high"],
    "production": ["low", "mode", "high"],
    "tax": ["rate_low", "odds_low", "rate_high", "odds_high"],
    "interest": ["min", "max"],
}

INPUT_LABELS = {
    "land": "Land", "royalties": "Royalties", "capital": "Depreciable capital",
    "working_capital": "Working capital", "startup": "Startup costs",
    "sales": "Sales revenue", "production": "Production costs",
    "tax": "Tax rate", "interest": "Interest rate",
}


# ------------------------------------------------------------
# NPV over 15 years. Works on one project or on thousands at once,
# because every input can be a single number or a whole column.
# ------------------------------------------------------------
def project_npv(capital, land, royalties, working_capital, startup,
                sales, production, tax, interest,
                deduct_royalties=True, deduct_startup=True, sell_land=True):
    # Decisions built in (see docs/model_spec.md):
    #  1. Royalties are deducted before tax when deduct_royalties is True.
    #  2. A loss year earns a tax benefit that year (assumes other company profits).
    #  3. Startup costs are deducted in year 2, when they are paid.
    #  4. Land is sold in year 15 at its purchase price, so there is no gain to tax.
    # deduct_startup and sell_land exist so the fixed-case tests can turn them off.

    # Year 1: half the capital, plus land
    npv = -(0.5 * capital + land)

    # Year 2: the other half, plus working capital and startup costs
    cash = -(0.5 * capital + working_capital + startup)
    if deduct_startup:
        cash = cash + startup * tax
    npv = npv + cash / (1 + interest)

    # Years 3 to 15: operating years
    for year in range(3, 16):
        ramp = {3: 0.5, 4: 0.8}.get(year, 1)
        depreciation = capital * MACRS_7[year - 3] if year <= 10 else 0

        taxable = ramp * (sales - production) - depreciation
        if deduct_royalties:
            taxable = taxable - royalties

        # Depreciation lowers tax but is not cash, so add it back
        cash = taxable * (1 - tax) + depreciation
        if not deduct_royalties:
            cash = cash - royalties

        if year == 15:
            cash = cash + working_capital
            if sell_land:
                cash = cash + land
        npv = npv + cash / (1 + interest) ** (year - 1)
    return npv


# ------------------------------------------------------------
# Random draws, one function per distribution
# ------------------------------------------------------------
def draw_discrete(rng, n, values, odds):
    odds = np.array(odds, dtype=float)
    return rng.choice(np.array(values, dtype=float), size=n, p=odds / odds.sum())


def draw_uniform(rng, n, low, high):
    return rng.uniform(low, high, n)


# Normal, redrawn if negative (decision 5)
def draw_normal(rng, n, average, stdev):
    x = rng.normal(average, stdev, n)
    while (negative := x < 0).any():
        x[negative] = rng.normal(average, stdev, negative.sum())
    return x


def draw_pert(rng, n, low, mode, high):
    if high == low:                            # avoids dividing by zero
        return np.full(n, float(low))
    a = 1 + 4 * (mode - low) / (high - low)
    b = 1 + 4 * (high - mode) / (high - low)
    return low + (high - low) * rng.beta(a, b, n)


def draw_triangular(rng, n, low, mode, high):
    if high == low:                            # NumPy refuses a triangle with no width
        return np.full(n, float(low))
    return rng.triangular(low, mode, high, n)


# ------------------------------------------------------------
# Input check. Returns one message per problem, or an empty list if all is well.
# ------------------------------------------------------------
def _is_number(x):
    # Python counts True and False as numbers, so rule them out
    return isinstance(x, (int, float)) and not isinstance(x, bool) and math.isfinite(x)


def check_inputs(inputs):
    if not isinstance(inputs, dict):
        return ["This isn't an inputs file for this tool."]

    # First: is every number there?
    missing = []
    for name, fields in INPUT_FIELDS.items():
        if not isinstance(inputs.get(name), dict):
            missing.append(f"{INPUT_LABELS[name]} is missing.")
            continue
        for field in fields:
            if not _is_number(inputs[name].get(field)):
                missing.append(f"{INPUT_LABELS[name]}: {field.replace('_', ' ')} needs a number.")
    if not _is_number(inputs.get("simulations")):
        missing.append("Number of simulations needs a number.")
    if not _is_number(inputs.get("seed")):
        missing.append("Seed needs a number.")
    if not isinstance(inputs.get("deduct_royalties"), bool):
        missing.append("Deduct royalties must be true or false.")
    if missing:
        return missing

    # Then: do the numbers make sense?
    problems = []

    def add(bad, message):
        if bad:
            problems.append(message)

    land = inputs["land"]
    odds = [land["odds_low"], land["odds_mid"], land["odds_high"]]
    add(min(land["low"], land["mid"], land["high"]) < 0, "Land costs can't be negative.")
    add(min(odds) < 0, "Land odds can't be negative.")
    add(abs(sum(odds) - 100) > 0.001, "Land odds must add to 100.")

    for name in ["royalties", "sales", "production"]:
        x = inputs[name]
        add(x["low"] < 0, f"{INPUT_LABELS[name]} can't be negative.")
        add(not x["low"] <= x["mode"] <= x["high"],
            f"{INPUT_LABELS[name]}: low, mode and high must be in order.")
    for name in ["capital", "startup"]:
        x = inputs[name]
        add(x["average"] < 0, f"{INPUT_LABELS[name]}: the average can't be negative.")
        add(x["stdev"] < 0, f"{INPUT_LABELS[name]}: the standard deviation can't be negative.")

    wc = inputs["working_capital"]
    add(wc["min"] < 0, "Working capital can't be negative.")
    add(wc["min"] > wc["max"], "Working capital: min is above max.")

    tax = inputs["tax"]
    add(min(tax["odds_low"], tax["odds_high"]) < 0, "Tax odds can't be negative.")
    add(abs(tax["odds_low"] + tax["odds_high"] - 100) > 0.001, "Tax odds must add to 100.")
    add(not (0 <= tax["rate_low"] < 1 and 0 <= tax["rate_high"] < 1),
        "Tax rates must be from 0% to less than 100%.")

    interest = inputs["interest"]
    add(not (0 <= interest["min"] < 1 and 0 <= interest["max"] < 1),
        "Interest rates must be from 0% to less than 100%.")
    add(interest["min"] > interest["max"], "Interest rate: min is above max.")

    n, seed = inputs["simulations"], inputs["seed"]
    add(not 1 <= n <= MAX_SIMULATIONS or n != round(n),
        f"Number of simulations must be a whole number from 1 to {MAX_SIMULATIONS:,}.")
    add(abs(seed) > 1e9 or seed != round(seed),
        "Seed must be a whole number up to 1,000,000,000.")
    return problems


# ------------------------------------------------------------
# The simulation: one row per run, with every draw and its NPV
# ------------------------------------------------------------
def run_simulation(inputs):
    problems = check_inputs(inputs)
    if problems:
        raise ValueError("\n".join(problems))

    # Same seed + same inputs = same results every time.
    # NumPy refuses negative seeds and R doesn't, so wrap them to keep files usable in both.
    rng = np.random.default_rng(int(inputs["seed"]) % 2**32)
    n = int(inputs["simulations"])
    i = inputs
    land, tax = i["land"], i["tax"]

    draws = pd.DataFrame({
        "land": draw_discrete(rng, n, [land["low"], land["mid"], land["high"]],
                              [land["odds_low"], land["odds_mid"], land["odds_high"]]),
        "royalties": draw_pert(rng, n, **i["royalties"]),
        "capital": draw_normal(rng, n, **i["capital"]),
        "working_capital": draw_uniform(rng, n, i["working_capital"]["min"], i["working_capital"]["max"]),
        "startup": draw_normal(rng, n, **i["startup"]),
        "sales": draw_pert(rng, n, **i["sales"]),
        "production": draw_triangular(rng, n, **i["production"]),
        "tax": draw_discrete(rng, n, [tax["rate_low"], tax["rate_high"]],
                             [tax["odds_low"], tax["odds_high"]]),
        "interest": draw_uniform(rng, n, i["interest"]["min"], i["interest"]["max"]),
    })
    draws["npv"] = project_npv(**draws, deduct_royalties=i["deduct_royalties"])
    return draws


# ------------------------------------------------------------
# Results
# ------------------------------------------------------------
def summarise_npv(npv):
    return {
        "simulations": len(npv),
        "share_positive": float(np.mean(npv > 0)),
        "average": float(np.mean(npv)),
        "median": float(np.median(npv)),
        "p5": float(np.quantile(npv, 0.05)),
        "p95": float(np.quantile(npv, 0.95)),
    }


# Which inputs drive the result most.
# Rank correlation with NPV: 0 means no link. Near 1 or -1 means a strong link.
# Positive: a higher input goes with a higher NPV. Negative: with a lower NPV.
def rank_drivers(draws):
    npv_rank = draws["npv"].rank()
    effects = []
    for name in INPUT_FIELDS:
        # An input that never changes, or a single run, can't be ranked
        if draws[name].nunique() < 2 or draws["npv"].nunique() < 2:
            effects.append(0.0)
        else:
            effects.append(float(np.corrcoef(draws[name].rank(), npv_rank)[0, 1]))
    out = pd.DataFrame({"input": [INPUT_LABELS[n] for n in INPUT_FIELDS], "effect": effects})
    return out.sort_values("effect", key=abs, ascending=False, kind="stable", ignore_index=True)


# ------------------------------------------------------------
# Reading and writing inputs files (JSON). The R app uses the same format.
# ------------------------------------------------------------
def parse_inputs(text):
    try:
        inputs = json.loads(text)
    except ValueError:
        raise ValueError("This isn't a readable JSON inputs file.") from None
    problems = check_inputs(inputs)
    if problems:
        raise ValueError("\n".join(problems))
    # Keep only what the tool uses, in case the file has extra entries
    clean = {name: {f: inputs[name][f] for f in fields} for name, fields in INPUT_FIELDS.items()}
    return clean | {k: inputs[k] for k in ["deduct_royalties", "simulations", "seed"]}


def read_inputs(path):
    with open(path, "rb") as file:
        return parse_inputs(file.read())


def inputs_as_text(inputs):
    return json.dumps(inputs, indent=2)
