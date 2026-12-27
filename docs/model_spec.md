# Model specification

Capital Investment Risk Simulator. Decisions made on December 27, 2026. The Excel, R and Python versions all follow this document.

## Decisions

| # | Question | Decision | Reason |
| --- | --- | --- | --- |
| 1 | Are royalties deducted before tax? | Yes by default, with a switch to turn it off | Royalties are a cost of doing business, so they normally reduce taxable income. The switch shows how much this matters. |
| 2 | What happens in a loss year? | The loss earns a tax benefit in the same year | Assumes the project belongs to a company with other taxable profits. |
| 3 | Are startup costs deductible? | Yes, in year 2, when they are paid | An established company expanding can generally deduct them right away. This is consistent with decision 2. |
| 4 | Is land sold at the end? | Yes, in year 15, at its purchase price | Land isn't depreciated, and it can be sold. Selling at cost means no gain and no tax. |
| 5 | What if a normal draw is negative? | Redraw it | A negative cost makes no sense. Setting it to zero would create an artificial pile-up at zero. |

## Inputs

All costs are entered as positive numbers. The model does the subtracting. Money is in $M.

| Input | Distribution | Defaults |
| --- | --- | --- |
| Land | Discrete, three outcomes | 5 (40%), 10 (20%), 20 (40%) |
| Royalties, per year | Beta-PERT | low 5, mode 15, high 20 |
| Depreciable capital | Normal, redrawn if negative | average 40, st. dev. 10 |
| Working capital | Uniform | min 14, max 23 |
| Startup costs | Normal, redrawn if negative | average 15, st. dev. 3 |
| Sales revenue, per year | Beta-PERT | low 40, mode 45, high 55 |
| Production costs, per year | Triangular | low 6, mode 8, high 9 |
| Tax rate | Discrete, two outcomes | 35% (50%), 40% (50%) |
| Interest rate | Uniform | min 10%, max 15% |

The Excel form takes odds as percents (40) and rates as decimals (0.35). The seed is 42. The number of simulations is 1,000 on the Excel form and 10,000 in R and Python.

**Input checks:** odds add to 100, low <= mode <= high, min <= max, no negative costs or standard deviations, and rates are at least 0 and below 1.

## Distribution formulas

U is a random number between 0 and 1.

- **Uniform:** min + U x (max - min)
- **Normal:** inverse normal at U. Draw again if the result is below 0.
- **Discrete:** the first outcome if U is below its odds, the second if U is below the first two odds added together, otherwise the last.
- **Beta-PERT:** inverse beta at U, scaled from low to high, with
  - a = 1 + 4 x (mode - low) / (high - low)
  - b = 1 + 4 x (high - mode) / (high - low)
- **Triangular:**
  - If U < (mode - low) / (high - low): low + sqrt(U x (high - low) x (mode - low))
  - Otherwise: high - sqrt((1 - U) x (high - low) x (high - mode))

If low equals high, the draw is that value.

## Cash flow

Each simulation draws one value per input and holds it for the project's life.

| Year | Cash flow |
| --- | --- |
| 1 | -(0.5 x capital + land) |
| 2 | -(0.5 x capital + working capital + startup) + tax rate x startup |
| 3 to 15 | taxable profit x (1 - tax rate) + depreciation |
| 15, also | + working capital + land |

- **Taxable profit** = ramp x (sales - production cost) - depreciation - royalties
- **Ramp** = 50% in year 3, 80% in year 4, 100% from year 5
- **Depreciation** = capital x the MACRS 7-year rate: 14.29%, 24.49%, 17.49%, 12.49%, 8.93%, 8.92%, 8.93%, 4.46% in years 3 to 10
- **If the royalty switch is off,** royalties are left out of taxable profit and subtracted after tax instead.
- **NPV** = sum of each year's cash flow / (1 + interest rate)^(year - 1)

## Fixed case

Capital 40, land 10, royalties 15, working capital 18.5, startup 15, sales 45, production cost 8, tax 35%, interest 12%. Every version must match to two decimals.

| Case | Royalties deducted | Startup deducted | Land sold | NPV |
| --- | --- | --- | --- | --- |
| **Final model** | Yes | Yes | Yes | **10.27** |
| Final model, switch off | No | Yes | Yes | -19.84 |
| Basic check | Yes | No | No | 3.53 |
| Basic check | No | No | No | -26.58 |

## Expected simulation results

From a Python rebuild with 200,000 runs and the default inputs. Other versions should agree within random variation.

| Royalties | Average | Median | 5th percentile | 95th percentile | Positive |
| --- | --- | --- | --- | --- | --- |
| Deducted | 11.6 | 10.9 | -16.8 | 42.4 | 73% |
| Not deducted | -18.2 | -19.2 | -51.4 | 18.5 | 20% |

## Limitations

1. The inputs are illustrative, not from a real project.
2. Inputs are treated as unrelated. In reality, sales and production costs tend to move together.
3. Each value is drawn once and held for the project's life, so year-to-year swings aren't modeled.
4. Royalties are a flat amount per year, even in years 3 and 4 when sales run at 50% and 80%. Real royalties often follow sales. Scaling them would raise the positive share from about 73% to about 82%.
5. The tax benefit in loss years and the immediate startup deduction both assume an established, profitable company.
6. Land is sold for exactly what it cost. Leaving out the startup deduction and the land sale would lower the positive share from about 73% to about 58%.
7. The result is only as good as the ranges the user enters.
