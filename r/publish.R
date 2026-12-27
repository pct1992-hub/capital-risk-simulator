# ============================================================
# publish.R: puts the app online with Posit Connect Cloud.
#
# To use it: open this file in RStudio and click Source.
# The first time, a browser window opens so you can create a free account
# or sign in. Run it again after any change to update the same link.
#
# On the free plan the app is PUBLIC: anyone with the link can open it.
# ============================================================

# The published app runs on the same R version as the computer that publishes it.
# Connect Cloud's documentation listed R 4.0.0 to 4.6.0 on December 27, 2026:
# https://docs.posit.co/connect-cloud/user/platform/r.html
# Raise this number when that page lists a newer version.
NEWEST_R <- "4.6.0"

SERVER <- "connect.posit.cloud"
FILES <- c("app.R", "model.R", "defaults.json")

if (getRversion() > NEWEST_R) {
  stop("You're using R ", getRversion(), ", and Connect Cloud lists versions up to ", NEWEST_R, ".\n",
       "In RStudio, go to Tools > Global Options > General, change the R version to ", NEWEST_R, ",\n",
       "restart RStudio, and click Source again.", call. = FALSE)
}

# Find the folder that holds the app, wherever this was started from
this_file <- tryCatch(sys.frame(1)$ofile, error = function(e) NULL)
places <- c(if (!is.null(this_file)) dirname(this_file), ".", "r")
app_dir <- Find(function(p) all(file.exists(file.path(p, c("app.R", "model.R")))), places)
if (is.null(app_dir)) stop("Can't find app.R. Keep publish.R in the same folder as app.R.", call. = FALSE)
app_dir <- normalizePath(app_dir)

# Copy the latest shared defaults next to the app
shared <- file.path(app_dir, "..", "shared", "defaults.json")
if (file.exists(shared)) file.copy(shared, file.path(app_dir, "defaults.json"), overwrite = TRUE)

# Packages: the app needs the first three, and publishing needs rsconnect
needed <- c("shiny", "bslib", "jsonlite", "rsconnect")
missing <- needed[!vapply(needed, requireNamespace, logical(1), quietly = TRUE)]
if (length(missing) > 0) install.packages(missing)
if (packageVersion("rsconnect") < "1.12.0") {
  stop("Run install.packages(\"rsconnect\"), restart R, and click Source again.", call. = FALSE)
}

# Sign in the first time only. You do this part in the browser.
if (nrow(rsconnect::accounts(server = SERVER)) == 0) rsconnect::connectCloudUser()

rsconnect::deployApp(
  appDir = app_dir,
  appFiles = FILES,
  appPrimaryDoc = "app.R",
  appName = "capital-risk-simulator",
  appTitle = "Capital Investment Risk Simulator",
  server = SERVER
)
