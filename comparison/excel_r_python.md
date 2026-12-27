# Excel, R and Python comparison

**All three versions give the same answer.** Checked December 27, 2026.

## 1. Fixed case, no randomness

NPV in $M.

| Case | Excel | R | Python |
| --- | --- | --- | --- |
| Final model, royalties deducted | 10.27 | 10.27 | 10.27 |
| Final model, royalties not deducted | -19.84 | -19.84 | -19.84 |
| Basic check, royalties deducted | 3.53 | 3.53 | 3.53 |
| Basic check, royalties not deducted | -26.58 | -26.58 | -26.58 |

The basic checks leave out the startup deduction and the land sale. The workbook's Fixed Case sheet labels them "Brief".

## 2. Same random numbers, 1,000 runs

Excel, R and Python have different random number generators, so the same seed gives different draws. `replay_excel_run.R` copies VBA's generator and works out the numbers Excel used. Those numbers then go through the R and Python models.

| | R against Excel | Python against Excel |
| --- | --- | --- |
| Runs compared | 1,000 | 1,000 |
| Runs that match | 1,000 | 1,000 |
| Largest difference ($M) | less than 0.000000000001 | less than 0.000000000001 |

- `excel_run_1000.csv` holds the NPVs that Excel saved.
- `excel_run_1000_draws.csv` holds the numbers that went into each run.
- `compare_python.py` runs the Python check.

## 3. Each version's own random numbers

Default inputs, seed 42. NPV in $M.

**Royalties deducted**

| Result | Excel, 1,000 runs | R, 10,000 runs | Python, 10,000 runs | R, 200,000 runs | Python, 200,000 runs |
| --- | --- | --- | --- | --- | --- |
| Positive | 71.1% | 73.1% | 73.1% | 73.2% | 72.9% |
| Average | 11.35 | 11.47 | 11.63 | 11.67 | 11.59 |
| Median | 9.98 | 10.64 | 11.00 | 10.93 | 10.88 |
| 5th percentile | -18.13 | -16.90 | -16.95 | -16.72 | -16.78 |
| 95th percentile | 45.29 | 42.20 | 42.52 | 42.48 | 42.55 |

**Royalties not deducted**

| Result | R, 200,000 runs | Python, 200,000 runs |
| --- | --- | --- |
| Positive | 19.8% | 19.7% |
| Average | -18.10 | -18.19 |

These differ only because of random variation. With 1,000 runs, the positive share usually lands within about 3 points of the long-run answer.

The full simulation with royalties not deducted hasn't been run in Excel, but the fixed case has.
