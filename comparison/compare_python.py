# ============================================================
# Feeds the draws from the saved Excel run into the Python model and
# compares all 1,000 NPVs with the ones Excel saved.
# If the models are the same, every run should match.
#
# replay_excel_run.R works out the draws and saves them in excel_run_1000_draws.csv.
#
# From the project folder:  python comparison/compare_python.py
# ============================================================

import sys
from pathlib import Path

import pandas as pd

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / "python"))
from model import project_npv  # noqa: E402

excel = pd.read_csv(HERE / "excel_run_1000.csv")["npv"]
draws = pd.read_csv(HERE / "excel_run_1000_draws.csv")
npv = project_npv(**draws)

gap = (npv - excel).abs().max()
print(f"Runs compared:              {len(excel):,}")
print(f"Largest difference:         {gap:.1e} ($M)")
print(f"Positive, Excel and Python: {(excel > 0).mean():.1%} and {(npv > 0).mean():.1%}")
print("PASS: Python and Excel agree on every run." if len(npv) == len(excel) and gap < 1e-6
      else "FAIL: at least one run differs.")
