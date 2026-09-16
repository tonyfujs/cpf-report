
# ---- Minimal Shiny entrypoint (no package install needed) ----

# Source app components directly
source(file.path("R", "constants.R"),   chdir = TRUE)
source(file.path("R", "viz_design.R"),  chdir = TRUE)
source(file.path("R", "utils.R"),       chdir = TRUE)
source(file.path("R", "excel_plots.R"), chdir = TRUE)
source(file.path("R", "app_ui.R"),      chdir = TRUE)
source(file.path("R", "app_server.R"),  chdir = TRUE)

# ---- Fetch master reference data once at startup ----------------------------
regions_master    <- get_regions_master()
indicators_master <- get_indicators_master()

# ---- Launch -----------------------------------------------------------------
shiny::shinyApp(
  ui     = app_ui,
  server = function(input, output, session) {
    app_server(input, output, session,
               regions_master    = regions_master,
               indicators_master = indicators_master)
  }
)
