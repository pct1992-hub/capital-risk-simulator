# ============================================================
# Tests for model.py. From the project folder, run:
#   python -m pytest python/tests
# ============================================================

import copy
import math
import sys
from pathlib import Path

import numpy as np
import pytest

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent))
from model import *  # noqa: E402,F403

DEFAULTS = read_inputs(HERE.parent.parent / "shared" / "defaults.json")
N = 200_000
FIXED = dict(capital=40, land=10, royalties=15, working_capital=18.5, startup=15,
             sales=45, production=8, tax=0.35, interest=0.12)


def changed(**changes):
    """The default inputs with some numbers changed."""
    out = copy.deepcopy(DEFAULTS)
    for name, value in changes.items():
        if isinstance(value, dict):
            out[name].update(value)
        else:
            out[name] = value
    return out


# --- Fixed case: must match Excel and R to two decimals ---------------------
@pytest.mark.parametrize("switches, answer", [
    ({}, 10.27),
    ({"deduct_royalties": False}, -19.84),
    ({"deduct_startup": False, "sell_land": False}, 3.53),
    ({"deduct_royalties": False, "deduct_startup": False, "sell_land": False}, -26.58),
])
def test_fixed_cases_match_excel(switches, answer):
    assert round(project_npv(**FIXED, **switches), 2) == answer


def test_a_column_of_projects_matches_one_at_a_time():
    both = project_npv(**FIXED | {"capital": np.array([40, 50]), "tax": np.array([0.35, 0.40])})
    assert both[0] == pytest.approx(project_npv(**FIXED))
    assert both[1] == pytest.approx(project_npv(**FIXED | {"capital": 50, "tax": 0.40}))


@pytest.mark.parametrize("name", ["capital", "land", "royalties", "working_capital",
                                  "startup", "sales", "production"])
def test_each_input_moves_npv_the_sensible_way(name):
    change = project_npv(**FIXED | {name: FIXED[name] + 1}) - project_npv(**FIXED)
    assert change > 0 if name == "sales" else change < 0


def test_depreciation_adds_to_100_percent():
    assert sum(MACRS_7) == pytest.approx(1)


# --- Each input alone: stays in its limits, average where it should be ------
def near(x, target):
    return abs(x.mean() - target) < 5 * x.std() / math.sqrt(len(x))


def test_discrete_draws():
    x = draw_discrete(np.random.default_rng(1), N, [5, 10, 20], [40, 20, 40])
    assert set(x) == {5, 10, 20}
    assert abs((x == 5).mean() - 0.4) < 0.01
    assert abs((x == 10).mean() - 0.2) < 0.01


@pytest.mark.parametrize("low, mode, high", [(5, 15, 20), (40, 45, 55)])
def test_pert_draws(low, mode, high):
    x = draw_pert(np.random.default_rng(1), N, low, mode, high)
    assert x.min() >= low and x.max() <= high
    assert near(x, (low + 4 * mode + high) / 6)


def test_triangular_draws():
    x = draw_triangular(np.random.default_rng(1), N, 6, 8, 9)
    assert x.min() >= 6 and x.max() <= 9
    assert near(x, 23 / 3)
    assert abs(x.std() - math.sqrt((36 + 64 + 81 - 48 - 54 - 72) / 18)) < 0.01


def test_uniform_draws():
    x = draw_uniform(np.random.default_rng(1), N, 14, 23)
    assert x.min() >= 14 and x.max() <= 23
    assert near(x, 18.5)


def test_normal_draws():
    x = draw_normal(np.random.default_rng(1), N, 15, 3)
    assert near(x, 15)
    assert abs(x.std() - 3) < 0.05


def test_royalties_can_pass_the_mode():
    """V9 never allowed this."""
    assert (draw_pert(np.random.default_rng(1), N, 5, 15, 20) > 15).mean() > 0.3


def test_negative_normal_draws_are_redrawn_not_set_to_zero():
    x = draw_normal(np.random.default_rng(1), N, 5, 10)
    assert x.min() >= 0
    assert (x == 0).mean() < 0.001
    # Known average of a normal distribution cut off at zero
    density = math.exp(-0.125) / math.sqrt(2 * math.pi)
    share_above = 0.5 * (1 + math.erf(0.5 / math.sqrt(2)))
    assert abs(x.mean() - (5 + 10 * density / share_above)) < 0.1


def test_inputs_with_no_spread_give_a_constant():
    rng = np.random.default_rng(1)
    for x in [draw_pert(rng, 3, 7, 7, 7), draw_triangular(rng, 3, 7, 7, 7),
              draw_normal(rng, 3, 7, 0), draw_uniform(rng, 3, 7, 7)]:
        assert list(x) == [7, 7, 7]


# --- Full simulation --------------------------------------------------------
def test_simulation_lands_near_the_specification():
    s = summarise_npv(run_simulation(changed(simulations=N))["npv"])
    assert abs(s["share_positive"] - 0.731) < 0.006
    assert abs(s["average"] - 11.59) < 0.25
    assert abs(s["median"] - 10.91) < 0.3
    assert abs(s["p5"] - -16.79) < 0.4
    assert abs(s["p95"] - 42.43) < 0.5

    s = summarise_npv(run_simulation(changed(simulations=N, deduct_royalties=False))["npv"])
    assert abs(s["share_positive"] - 0.197) < 0.006
    assert abs(s["average"] - -18.19) < 0.3


def test_same_seed_repeats_and_a_new_seed_does_not():
    first = run_simulation(DEFAULTS)
    assert first.equals(run_simulation(DEFAULTS))
    assert not first.equals(run_simulation(changed(seed=7)))
    assert len(run_simulation(changed(seed=-5))) == DEFAULTS["simulations"]   # R allows these too


def test_edge_cases_run():
    one = run_simulation(changed(simulations=1))
    assert len(one) == 1
    assert (rank_drivers(one)["effect"] == 0).all()
    flat = rank_drivers(run_simulation(changed(sales={"low": 45, "mode": 45, "high": 45})))
    assert flat.set_index("input")["effect"]["Sales revenue"] == 0


def test_drivers_are_sorted_with_the_right_sign():
    d = rank_drivers(run_simulation(DEFAULTS))
    assert len(d) == 9
    assert d["effect"].abs().is_monotonic_decreasing
    for row in d.itertuples():
        assert row.effect > 0 if row.input == "Sales revenue" else row.effect < 0


# --- Input checks -----------------------------------------------------------
def test_defaults_pass():
    assert check_inputs(DEFAULTS) == []


@pytest.mark.parametrize("change, message", [
    ({"land": {"odds_low": 50}}, "Land odds must add to 100"),
    ({"sales": {"low": 60}}, "Sales revenue: low, mode and high"),
    ({"interest": {"min": 0.2}}, "min is above max"),
    ({"capital": {"stdev": -1}}, "standard deviation"),
    ({"tax": {"rate_low": 35}}, "Tax rates"),
    ({"capital": {"average": None}}, "average needs a number"),
    ({"capital": {"average": math.nan}}, "average needs a number"),
    ({"capital": {"average": True}}, "average needs a number"),
    ({"simulations": 1.5}, "whole number"),
    ({"seed": 2.5}, "Seed must be"),
    ({"royalties": "x"}, "Royalties is missing"),
])
def test_bad_inputs_get_a_clear_message(change, message):
    assert message in " ".join(check_inputs(changed(**change)))


def test_bad_inputs_stop_the_simulation():
    with pytest.raises(ValueError, match="Number of simulations"):
        run_simulation(changed(simulations=0))


def test_inputs_survive_being_saved_and_loaded():
    saved = changed(deduct_royalties=False)
    assert parse_inputs(inputs_as_text(saved)) == saved


@pytest.mark.parametrize("text, message", [("not json", "JSON"), ("[1, 2]", "inputs file"),
                                           ("{}", "Land is missing"), (b"\xff\xfe\x00", "JSON")])
def test_bad_files_get_a_clear_message(text, message):
    with pytest.raises(ValueError, match=message):
        parse_inputs(text)
