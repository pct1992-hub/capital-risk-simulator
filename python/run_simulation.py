# ============================================================
# Runs the simulation from the command line, with no app.
#
#   python python/run_simulation.py                       uses shared/defaults.json
#   python python/run_simulation.py my_inputs.json        uses your inputs file
#   python python/run_simulation.py my_inputs.json out.csv    also saves every run
# ============================================================

import sys
from pathlib import Path

from model import rank_drivers, read_inputs, run_simulation, summarise_npv

args = sys.argv[1:]
shared_defaults = Path(__file__).resolve().parent.parent / "shared" / "defaults.json"
try:
    inputs = read_inputs(args[0] if args else shared_defaults)
except (OSError, ValueError) as error:
    sys.exit(f"Couldn't use that inputs file.\n{error}")

draws = run_simulation(inputs)
s = summarise_npv(draws["npv"])

print(f"This project makes money in {s['share_positive']:.1%} of {s['simulations']:,} simulations.\n")
print("NPV in $M")
print(f"  Average          {s['average']:8.2f}")
print(f"  Median           {s['median']:8.2f}")
print(f"  5th percentile   {s['p5']:8.2f}")
print(f"  95th percentile  {s['p95']:8.2f}")
print(f"  Royalties deducted before tax: {'yes' if inputs['deduct_royalties'] else 'no'}\n")

print("What drives the result (rank correlation with NPV)")
for driver in rank_drivers(draws).itertuples():
    print(f"  {driver.input:<20} {driver.effect:6.2f}")

if len(args) >= 2:
    draws.to_csv(args[1], index=False)
    print(f"\nSaved every run to {args[1]}")
