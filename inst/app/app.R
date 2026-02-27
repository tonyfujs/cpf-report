
# inst/app/app.R  (entrypoint that Connect runs)
library(PlanetDiagnosticsApp)   # your package name
PlanetDiagnosticsApp::run_app()


install.packages("rsconnect")
library(rsconnect)

# For a standard shiny directory (with app.R):
rsconnect::writeManifest(
  appPrimaryDoc = "app.R",     # or "server.R"/"ui.R" pair; see below
  appFiles      = NULL,        # auto-discover; or specify a vector of files/dirs
  appMode       = "shinyapp"   # important: tells Connect it's a Shiny app
)

# For a package-based app with inst/app/app.R as entry:
setwd("inst/app")
rsconnect::writeManifest(
  appPrimaryDoc = "app.R",
  appMode       = "shinyapp"
)