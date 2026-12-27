# Capital Investment Risk Simulator

**How likely is a capital project to make money, and which uncertainty matters most?** This tool answers both questions by simulating a project thousands of times, each with different costs, sales, taxes and interest rates.

With the example inputs, the project makes money in about **73%** of simulations. The average net present value (NPV) is about **$11.6 million**, and royalties affect the result most.

**Try it in your browser, no login needed:**

- **[R version](https://pct1992-capital-risk-simulator.share.connect.posit.cloud)** (Shiny)
- **[Python version](https://pct1992-capital-risk-simulator.streamlit.app/)** (Streamlit). If it's asleep, click the button to wake it.

The same tool runs in Excel VBA, R (Shiny) and Python (Streamlit). All three give the same answer.

![The R app, showing that the project makes money in 73.1% of simulations](r/screenshots/shiny_app.png)

The example inputs are made up. This is a tool, not an analysis of a real investment.

## What it shows

1. The share of simulations that make money
2. The average, median, 5th percentile and 95th percentile NPV
3. A histogram split at break-even
4. A ranking of the inputs that drive the result (R and Python)

You can change every input, switch the tax treatment of royalties, save your inputs, and download every run as a CSV in the R and Python apps.

## How the model works

Each simulation draws one value for each input, then builds a 15-year cash flow:

- **Years 1 and 2:** pay for land, capital, working capital and startup costs.
- **Years 3 to 15:** operate. Sales and production costs run at 50% in year 3, 80% in year 4, and 100% after that.
- **Tax:** applies to profit after costs, royalties and 7-year MACRS depreciation.
- **Year 15:** recover the working capital and sell the land for what it cost.
- **NPV:** discount each year back to year 1 at the drawn interest rate.

| Input | Distribution | Example values |
| --- | --- | --- |
| Land | Three outcomes | $5M (40%), $10M (20%), $20M (40%) |
| Depreciable capital | Normal | average $40M, st. dev. $10M |
| Working capital | Uniform | $14M to $23M |
| Startup costs | Normal | average $15M, st. dev. $3M |
| Sales revenue, per year | Beta-PERT | $40M, $45M, $55M |
| Production costs, per year | Triangular | $6M, $8M, $9M |
| Royalties, per year | Beta-PERT | $5M, $15M, $20M |
| Tax rate | Two outcomes | 35% (50%), 40% (50%) |
| Interest rate | Uniform | 10% to 15% |

The formulas and the reason for each modeling decision are in [docs/model_spec.md](docs/model_spec.md).

## Do the three versions agree?

Yes. This was checked in two ways:

- **One fixed case, no randomness:** all three give an NPV of $10.27 million.
- **The same random numbers:** the numbers Excel drew in a 1,000-run simulation went through the R and Python models. All 1,000 NPVs matched.

With their own random numbers, the results differ slightly, as expected:

| Version | Runs | Makes money | Average NPV |
| --- | --- | --- | --- |
| Excel | 1,000 | 71.1% | $11.35M |
| R | 200,000 | 73.2% | $11.67M |
| Python | 200,000 | 72.9% | $11.59M |

The full comparison is in [comparison/excel_r_python.md](comparison/excel_r_python.md).

## What was wrong in the original

This started as an Excel workbook I built, version 9 (V9). It said the project made money about 71% of the time. A review found errors that happened to offset each other, so the answer looked reasonable for the wrong reasons.

| Problem in V9 | Fix |
| --- | --- |
| The cost of capital was added to profit | Costs are entered as positive numbers and subtracted once |
| One year of sales was compared with the whole project's costs | A full 15-year discounted cash flow |
| Tax was charged on revenue, even in loss years | Tax applies to profit |
| Low and high were swapped in the production cost formula | The correct triangular formula |
| Royalties never went above their most likely value | The full range |
| The first tax rate was always used | Both rates are drawn at their stated odds |
| Results from earlier runs weren't cleared | Each run starts clean |
| Working capital and interest rates were rounded | Any value in the range can be drawn |
| The cash flow sheet added production costs and subtracted working capital twice | Both signs corrected |

Fixing only the cost of capital took the result from about 70% to 0%. The other errors had been hiding how much it mattered.

## Run it yourself

**Excel** for Windows:

1. Download [Monte Carlo Simulation V10.xlsm](excel/Monte%20Carlo%20Simulation%20V10.xlsm).
2. Windows blocks macros in downloaded files. Right-click the file, choose **Properties**, tick **Unblock** and click **OK**.
3. Open it, go to the **Histogram Data** sheet and click **Run Simulation**.

The VBA is also saved as text in `excel/`, so you can read it here without opening the workbook.

**R:** install R, then from this folder:

```r
install.packages(c("shiny", "bslib", "jsonlite"))
shiny::runApp("r")
```

**Python** 3.11 or newer:

```
python -m pip install -r python/requirements.txt
python -m streamlit run python/app.py
```

**Without an app,** using the example inputs or a file you saved from either app:

```
Rscript r/run_simulation.R my_inputs.json results.csv
python python/run_simulation.py my_inputs.json results.csv
```

**Tests:**

```
Rscript -e "testthat::test_file('r/tests/test_model.R')"
python -m pytest python/tests
```

The R tests need the `testthat` package, and the Python tests need `pytest`.

## Limitations

1. The inputs are illustrative, not from a real project.
2. Inputs are treated as unrelated. In reality, sales and production costs tend to move together, which changes the risk.
3. Each value is drawn once and held for the project's life, so year-to-year swings aren't modeled.
4. Royalties are a flat amount per year, even while sales are still building up. Scaling them with sales would raise the share that makes money from about 73% to about 82%.
5. Loss years earn a tax benefit and startup costs are deducted right away. Both assume an established, profitable company.
6. Two choices help the project: deducting startup costs and selling the land. Without them, it makes money about 58% of the time. If royalties can't be deducted, it's about 20%.
7. The result is only as good as the ranges entered.

## What's in this repository

| Folder | Contents |
| --- | --- |
| `docs/` | The model specification: decisions, formulas and expected results |
| `shared/` | The example inputs that both apps start from |
| `excel/` | The corrected workbook, and its VBA as text |
| `r/` | The R model, Shiny app and tests |
| `python/` | The Python model, Streamlit app and tests |
| `comparison/` | The results and scripts that show the versions agree |

## Author and credits

By Peter Thompson ([pct1992-hub](https://github.com/pct1992-hub)).

The project prompt came from a free portfolio-project site, which specified the inputs a user should enter. I designed and wrote the original Excel model, VBA code and form.
