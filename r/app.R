# ============================================================
# app.R: the screen. It collects inputs, calls model.R, shows results.
# To start it from the project folder:  shiny::runApp("r")
# ============================================================

library(shiny)
library(bslib)

source("model.R", local = TRUE)

# On your computer, both apps share one defaults file. The published app can't reach
# that folder, so publish.R puts a copy next to app.R.
shared_defaults <- file.path("..", "shared", "defaults.json")
DEFAULTS <- read_inputs(if (file.exists(shared_defaults)) shared_defaults else "defaults.json")

# Colors: orange for losses, blue for gains. Same meaning in every chart.
GAIN <- "#257de0"
LOSS <- "#f47230"
INK <- "#191919"
INK_SOFT <- "#666666"
GRID <- "#e7e7e7"

DISTRIBUTIONS <- c(
  land = "Three outcomes", royalties = "Beta-PERT", capital = "Normal",
  working_capital = "Uniform", startup = "Normal", sales = "Beta-PERT",
  production = "Triangular", tax = "Two outcomes", interest = "Uniform"
)

FIELD_LABELS <- c(
  low = "Low", mid = "Middle", high = "High", mode = "Mode",
  odds_low = "Odds of low", odds_mid = "Odds of middle", odds_high = "Odds of high",
  average = "Average", stdev = "St. dev.", min = "Min", max = "Max",
  rate_low = "First rate", rate_high = "Second rate"
)

# Rates are stored as decimals (0.35) but shown as percents (35)
is_rate <- function(name, field) name == "interest" || (name == "tax" && grepl("^rate", field))
to_screen <- function(name, field, x) if (is_rate(name, field)) round(100 * x, 8) else x
from_screen <- function(name, field, x) if (is_rate(name, field)) x / 100 else x
box_id <- function(name, field) paste0(name, "__", field)

# ------------------------------------------------------------
# Screen layout
# ------------------------------------------------------------
number_box <- function(name, field) {
  unit <- if (is_rate(name, field) || grepl("^odds", field)) " (%)" else ""
  label <- FIELD_LABELS[[field]]
  if (name == "tax" && field == "odds_low") label <- "Odds of first"
  if (name == "tax" && field == "odds_high") label <- "Odds of second"
  numericInput(box_id(name, field), paste0(label, unit),
               value = to_screen(name, field, DEFAULTS[[name]][[field]]),
               min = 0, step = "any", width = "100%")
}

# One input: its name, its boxes, and a small picture of its distribution
input_block <- function(name, unit) {
  fields <- INPUT_FIELDS[[name]]
  if (name == "land") fields <- c("low", "mid", "high", "odds_low", "odds_mid", "odds_high")
  per_row <- if (length(fields) %% 3 == 0) 3 else 2
  div(class = "input-block",
      div(class = "input-title", strong(INPUT_LABELS[[name]]),
          span(class = "soft", paste0(unit, ", ", DISTRIBUTIONS[[name]]))),
      div(class = paste0("boxes boxes-", per_row), lapply(fields, function(f) number_box(name, f))),
      plotOutput(paste0("shape__", name), height = "64px"))
}

tile <- function(label, id) {
  div(class = "tile", div(class = "soft", label), div(class = "tile-value", textOutput(id, inline = TRUE)))
}

legend_row <- function(loss_text, gain_text) {
  div(class = "legend",
      span(span(class = "key", style = paste0("background:", LOSS)), loss_text),
      span(span(class = "key", style = paste0("background:", GAIN)), gain_text))
}

styles <- "
  body { background: #f9f9f9; color: #191919; }
  .soft { color: #666666; font-size: 0.85rem; }
  .run-bar { position: sticky; top: 0; z-index: 5; background: #ffffff; padding: 0.5rem 0 0.75rem; }
  .group-title { font-size: 1.05rem; font-weight: 600; margin: 0.25rem 0 0.5rem; }
  .input-block { border-top: 1px solid #e7e7e7; padding: 0.6rem 0 0.25rem; }
  .input-title { display: flex; justify-content: space-between; align-items: baseline; gap: 0.5rem; }
  .boxes { display: grid; gap: 0 0.5rem; margin-top: 0.25rem; }
  .boxes-3 { grid-template-columns: repeat(3, minmax(0, 1fr)); }
  .boxes-2 { grid-template-columns: repeat(2, minmax(0, 1fr)); }
  .boxes .form-group { margin-bottom: 0.4rem; }
  .boxes label { font-size: 0.78rem; color: #666666; margin-bottom: 0.1rem; }
  .headline { font-size: 1.6rem; font-weight: 600; line-height: 1.25; margin: 0; }
  .tiles { display: grid; grid-template-columns: repeat(auto-fit, minmax(130px, 1fr)); gap: 0.75rem; }
  .tile { background: #ffffff; border: 1px solid #e7e7e7; border-radius: 8px; padding: 0.6rem 0.9rem; }
  .tile-value { font-size: 1.4rem; font-weight: 600; }
  .notice { background: #fff4e5; border: 1px solid #f2c078; border-radius: 8px; padding: 0.5rem 0.9rem; }
  .problems { background: #fdecec; border: 1px solid #dc3c3d; border-radius: 8px; padding: 0.6rem 0.9rem; }
  .problems ul { margin: 0.25rem 0 0; padding-left: 1.2rem; }
  .legend { display: flex; flex-wrap: wrap; gap: 0 1.25rem; color: #666666; font-size: 0.9rem; }
  .key { display: inline-block; width: 12px; height: 12px; border-radius: 2px; margin-right: 0.4rem; }
  .run-bar .form-group { margin: 0.6rem 0 0; }
  .problems, .notice { margin-bottom: 1rem; }
  .tiles { margin: 0.75rem 0 0.6rem; }
  .bslib-page-main .card, .main .card { margin-bottom: 1rem; }
  .bslib-page-main > p.soft, .main > p.soft { margin-bottom: 1rem; }
  .btn-row { display: flex; flex-wrap: wrap; gap: 0.5rem; }
"

ui <- page_sidebar(
  title = "Capital Investment Risk Simulator",
  window_title = "Capital Investment Risk Simulator",
  fillable = FALSE,
  theme = bs_theme(version = 5, primary = "#1c63b7",
                   base_font = "system-ui, -apple-system, 'Segoe UI', sans-serif"),
  tags$head(tags$style(HTML(styles))),

  sidebar = sidebar(
    width = 420, bg = "#ffffff",
    div(class = "run-bar",
        actionButton("run", "Run simulation", class = "btn-primary w-100"),
        checkboxInput("deduct_royalties", "Deduct royalties before tax",
                      value = DEFAULTS$deduct_royalties, width = "100%")),

    div(h2(class = "group-title", "Project costs"),
        input_block("land", "$M"),
        input_block("capital", "$M"),
        input_block("working_capital", "$M"),
        input_block("startup", "$M")),
    div(h2(class = "group-title", "Annual sales and costs"),
        input_block("sales", "$M a year"),
        input_block("production", "$M a year"),
        input_block("royalties", "$M a year")),
    div(h2(class = "group-title", "Tax and interest"),
        input_block("tax", "% a year"),
        input_block("interest", "% a year")),
    div(h2(class = "group-title", "Settings"),
        div(class = "boxes boxes-2",
            numericInput("simulations", "Simulations", DEFAULTS$simulations,
                         min = 1, max = MAX_SIMULATIONS, step = 1, width = "100%"),
            numericInput("seed", "Seed", DEFAULTS$seed, step = 1, width = "100%")),
        p(class = "soft", "The same seed and inputs always give the same results."),
        fileInput("load", "Load saved inputs", accept = ".json", width = "100%"),
        div(class = "btn-row",
            downloadButton("save", "Save inputs", class = "btn-outline-primary btn-sm"),
            actionButton("reset", "Reset to defaults", class = "btn-outline-secondary btn-sm")))
  ),

  uiOutput("problems"),
  uiOutput("stale"),
  p(class = "headline", textOutput("headline", inline = TRUE)),
  p(class = "soft", textOutput("subhead", inline = TRUE)),
  div(class = "tiles",
      tile("Average NPV", "average"), tile("Median NPV", "median"),
      tile("5th percentile", "p5"), tile("95th percentile", "p95")),
  p(class = "soft", "NPV (net present value) is what the project is worth in today's money, after all costs. ",
    "One run in 20 falls below the 5th percentile, and one in 20 falls above the 95th."),

  card(card_header("How the results spread out"),
       legend_row("Loses money", "Makes money"),
       plotOutput("histogram", height = "340px",
                  hover = hoverOpts("hist_hover", delay = 60, delayType = "throttle")),
       p(class = "soft", textOutput("hist_text", inline = TRUE))),
  card(card_header("What drives the result"),
       legend_row("Higher input lowers NPV", "Higher input raises NPV"),
       plotOutput("drivers", height = "320px"),
       p(class = "soft", "Each bar shows how closely an input moves with NPV, from 0 (no link) to 1 or -1 ",
         "(they always move together). Bars to the right raise NPV and bars to the left lower it. ",
         "The ranking depends on the ranges entered: an input with a wide range matters more.")),
  div(class = "mb-3", downloadButton("csv", "Download every run (CSV)", class = "btn-outline-primary btn-sm")),

  card(card_header("Assumptions"),
       tags$ul(
         tags$li("The project spends money in years 1 and 2 and operates in years 3 to 15. ",
                 "Sales run at 50% in year 3 and 80% in year 4."),
         tags$li("Capital is depreciated over 7 years (MACRS)."),
         tags$li("A loss in any year earns a tax benefit that year. This assumes the company has other profits."),
         tags$li("Startup costs are deducted in year 2, when they are paid."),
         tags$li("Working capital comes back in year 15, and land is sold then at its purchase price."),
         tags$li("Draws that would make capital or startup costs negative are redrawn."))),
  card(card_header("Limitations"),
       tags$ul(
         tags$li("The default inputs are illustrative. They don't come from a real project."),
         tags$li("Inputs are treated as unrelated. In reality, sales and production costs tend to move together."),
         tags$li("Each value is drawn once and held for the project's life, so year-to-year swings aren't modeled."),
         tags$li("Royalties are a flat amount each year, even while sales are still building up."),
         tags$li("The result is only as good as the ranges entered.")))
)

# ------------------------------------------------------------
# Drawing
# ------------------------------------------------------------

# A small picture of one input's distribution. Draws nothing if it can't.
draw_shape <- function(name, x) {
  par(mar = c(1.6, 0.3, 0.2, 0.3), mgp = c(0, 0.25, 0), family = "sans")
  scale <- if (name %in% c("tax", "interest")) 100 else 1
  axis_line <- function(at) {
    axis(1, at = unique(at), labels = format(unique(at), trim = TRUE, drop0trailing = TRUE, digits = 4),
         tick = FALSE, cex.axis = 0.8, col.axis = INK_SOFT)
    abline(h = 0, col = "#c2c2c2")
  }

  if (name %in% c("land", "tax")) {
    values <- if (name == "land") c(x$low, x$mid, x$high) else 100 * c(x$rate_low, x$rate_high)
    odds <- if (name == "land") c(x$odds_low, x$odds_mid, x$odds_high) else c(x$odds_low, x$odds_high)
    totals <- tapply(odds, values, sum)            # outcomes with the same value share a bar
    values <- as.numeric(names(totals))
    pad <- if (length(values) > 1) diff(range(values)) * 0.12 else 1
    plot(values, totals, type = "n", axes = FALSE, xlab = "", ylab = "",
         xlim = range(values) + c(-pad, pad), ylim = c(0, max(totals, 1) * 1.05), yaxs = "i")
    segments(values, 0, values, totals, col = GAIN, lwd = 10, lend = "butt")
    return(axis_line(values))
  }

  if (name %in% c("capital", "startup")) {
    lo <- max(0, x$average - 3.5 * x$stdev); hi <- x$average + 3.5 * x$stdev
    marks <- c(lo, x$average, hi)
  } else if (name %in% c("working_capital", "interest")) {
    lo <- scale * x$min; hi <- scale * x$max; marks <- c(lo, hi)
  } else {
    lo <- x$low; hi <- x$high; marks <- c(lo, x$mode, hi)
  }

  if (hi <= lo) {                                   # no spread: one fixed value
    plot(lo, 1, type = "n", axes = FALSE, xlab = "", ylab = "", xlim = lo + c(-1, 1), ylim = c(0, 1.05), yaxs = "i")
    segments(lo, 0, lo, 1, col = GAIN, lwd = 3, lend = "butt")
    return(axis_line(lo))
  }

  at <- seq(lo, hi, length.out = 200)
  height <- switch(DISTRIBUTIONS[[name]],
    "Normal" = dnorm(at, x$average, x$stdev),
    "Uniform" = rep(1, 200),
    "Beta-PERT" = dbeta((at - lo) / (hi - lo), 1 + 4 * (x$mode - lo) / (hi - lo), 1 + 4 * (hi - x$mode) / (hi - lo)),
    "Triangular" = ifelse(at < x$mode, (at - lo) / max(x$mode - lo, 1e-12), (hi - at) / max(hi - x$mode, 1e-12)))
  plot(at, height, type = "n", axes = FALSE, xlab = "", ylab = "", ylim = c(0, max(height) * 1.08), yaxs = "i")
  polygon(c(lo, at, hi), c(0, height, 0), col = adjustcolor(GAIN, 0.12), border = NA)
  lines(at, height, col = GAIN, lwd = 2)
  axis_line(round(marks, 2))
}

# Counts results into bars of equal width. One bar always starts at exactly 0,
# so no bar mixes losses with gains.
count_bars <- function(npv) {
  spread <- diff(range(npv))
  width <- if (spread < 1e-6) 1 else {
    raw <- spread / 40
    power <- 10^floor(log10(raw))
    power * c(1, 2, 5, 10)[findInterval(raw / power, c(1, 1.5, 3.5, 7.5))]
  }
  index <- floor(npv / width)
  slots <- min(index):max(index)
  data.frame(from = slots * width, to = (slots + 1) * width,
             count = tabulate(index - min(index) + 1, length(slots)))
}

draw_histogram <- function(bars) {
  par(mar = c(3.4, 4.2, 1.6, 0.5), mgp = c(2.2, 0.5, 0), las = 1, family = "sans",
      col.lab = INK_SOFT, col.axis = INK_SOFT)
  top <- max(bars$count)
  left <- min(bars$from, 0); right <- max(bars$to, 0)
  plot(NA, xlim = c(left, right), ylim = c(0, top * 1.05), axes = FALSE, yaxs = "i",
       xlab = "NPV ($M)", ylab = "Simulations")
  ticks <- pretty(c(0, top), 5)
  ticks <- ticks[ticks == round(ticks)]
  abline(h = ticks, col = GRID)
  gap <- (right - left) * 0.0012
  rect(bars$from + gap, 0, bars$to - gap, bars$count,
       col = ifelse(bars$from < 0, LOSS, GAIN), border = NA)
  abline(v = 0, col = INK_SOFT, lty = 2, lwd = 1.5)
  mtext("Break-even (0)", side = 3, at = 0, line = 0.2, cex = 0.85, col = INK_SOFT)
  axis(1, col = NA, col.ticks = "#c2c2c2")
  axis(2, at = ticks, labels = format(ticks, big.mark = ",", trim = TRUE, scientific = FALSE), tick = FALSE)
}

draw_drivers <- function(d) {
  d <- d[rev(seq_len(nrow(d))), ]
  par(mar = c(0.4, 9.5, 0.4, 0.5), mgp = c(2, 0.4, 0), las = 1, family = "sans", col.axis = INK_SOFT)
  # Leave half an inch on each side for the numbers, even on a narrow phone screen
  half_width <- par("pin")[1] / 2
  limit <- max(abs(d$effect), 0.1) * half_width / max(half_width - 0.5, 0.2)
  y <- seq_len(nrow(d))
  plot(NA, xlim = c(-limit, limit), ylim = c(0.5, nrow(d) + 0.5), axes = FALSE, xlab = "", ylab = "")
  rect(pmin(0, d$effect), y - 0.3, pmax(0, d$effect), y + 0.3,
       col = ifelse(d$effect < 0, LOSS, GAIN), border = NA)
  abline(v = 0, col = "#c2c2c2")
  axis(2, at = y, labels = d$input, tick = FALSE, col.axis = INK)
  text(d$effect, y, sprintf("%.2f", d$effect), pos = ifelse(d$effect < 0, 2, 4), col = INK, cex = 0.95)
}

money <- function(x) sprintf("%s$%sM", ifelse(round(x, 1) < 0, "-", ""),
                             formatC(abs(round(x, 1)), format = "f", digits = 1, big.mark = ","))
whole <- function(x) format(x, big.mark = ",", scientific = FALSE, trim = TRUE)

# ------------------------------------------------------------
# What happens when someone uses the app
# ------------------------------------------------------------
server <- function(input, output, session) {

  # The inputs as they are on screen right now
  current <- reactive({
    boxes <- lapply(names(INPUT_FIELDS), function(name) {
      fields <- INPUT_FIELDS[[name]]
      setNames(lapply(fields, function(f) from_screen(name, f, input[[box_id(name, f)]])), fields)
    })
    c(setNames(boxes, names(INPUT_FIELDS)),
      list(deduct_royalties = isTRUE(input$deduct_royalties),
           simulations = input$simulations, seed = input$seed))
  })

  # Runs once when the app opens, then only when Run is clicked
  result <- reactiveVal(NULL)
  problems <- reactiveVal(character(0))
  observeEvent(input$run, {
    inputs <- current()
    found <- check_inputs(inputs)
    problems(found)
    if (length(found) == 0) {
      draws <- run_simulation(inputs)
      result(list(inputs = inputs, draws = draws, summary = summarise_npv(draws$npv),
                  bars = count_bars(draws$npv), drivers = rank_drivers(draws)))
    }
  }, ignoreNULL = FALSE)

  output$problems <- renderUI({
    req(length(problems()) > 0)
    div(class = "problems", role = "alert", strong("Please fix these inputs, then run again:"),
        tags$ul(lapply(problems(), tags$li)))
  })

  output$stale <- renderUI({
    req(result(), length(problems()) == 0, !isTRUE(all.equal(current(), result()$inputs)))
    div(class = "notice", "You've changed the inputs. Click Run simulation to update these results.")
  })

  output$headline <- renderText({
    sprintf("This project makes money in %.1f%% of simulations.", 100 * req(result())$summary$share_positive)
  })
  output$subhead <- renderText({
    r <- req(result())
    sprintf("%s simulations. Royalties are taken out %s tax.", whole(r$summary$simulations),
            if (r$inputs$deduct_royalties) "before" else "after")
  })
  for (stat in c("average", "median", "p5", "p95")) local({
    s <- stat
    output[[s]] <- renderText(money(req(result())$summary[[s]]))
  })

  output$histogram <- renderPlot(draw_histogram(req(result())$bars), res = 96, alt = reactive({
    s <- req(result())$summary
    sprintf("Histogram of simulated NPV. %.1f%% of results are above zero. The median is %s.",
            100 * s$share_positive, money(s$median))
  }))
  output$hist_text <- renderText({
    r <- req(result())
    x <- input$hist_hover$x
    bar <- if (is.null(x)) r$bars[0, ] else r$bars[r$bars$from <= x & x < r$bars$to, ]
    if (nrow(bar) == 0) return("Point at a bar to see its numbers.")
    sprintf("%s to %s: %s simulations (%.1f%%)", money(bar$from), money(bar$to),
            whole(bar$count), 100 * bar$count / r$summary$simulations)
  })
  output$drivers <- renderPlot(draw_drivers(req(result())$drivers), res = 96, alt = reactive({
    d <- req(result())$drivers
    paste0("Inputs ranked by how closely they move with NPV: ",
           paste(sprintf("%s %.2f", d$input, d$effect), collapse = ", "), ".")
  }))

  for (name in names(INPUT_FIELDS)) local({
    n <- name
    output[[paste0("shape__", n)]] <- renderPlot({
      # Redraw as this input changes. Leave a gap while its numbers don't make sense.
      x <- current()[[n]]
      trial <- DEFAULTS
      trial[[n]] <- x
      req(length(check_inputs(trial)) == 0)
      draw_shape(n, x)
    }, res = 96, alt = paste("Shape of the", tolower(INPUT_LABELS[[n]]), "distribution"))
  })

  # Put a set of inputs into the boxes
  fill_boxes <- function(inputs) {
    for (name in names(INPUT_FIELDS)) for (f in INPUT_FIELDS[[name]]) {
      updateNumericInput(session, box_id(name, f), value = to_screen(name, f, inputs[[name]][[f]]))
    }
    updateCheckboxInput(session, "deduct_royalties", value = inputs$deduct_royalties)
    updateNumericInput(session, "simulations", value = inputs$simulations)
    updateNumericInput(session, "seed", value = inputs$seed)
  }
  observeEvent(input$reset, fill_boxes(DEFAULTS))
  observeEvent(input$load, {
    loaded <- tryCatch(read_inputs(input$load$datapath), error = function(e) e)
    if (inherits(loaded, "error")) {
      showNotification(paste("Couldn't load that file.", conditionMessage(loaded)), type = "error", duration = 10)
    } else {
      fill_boxes(loaded)
      showNotification("Inputs loaded. Click Run simulation to use them.", type = "message")
    }
  })

  output$save <- downloadHandler("simulator_inputs.json", function(file) {
    write_inputs(current(), file)
  })
  output$csv <- downloadHandler("simulation_results.csv", function(file) {
    write.csv(req(result())$draws, file, row.names = FALSE)
  })
}

shinyApp(ui, server)
