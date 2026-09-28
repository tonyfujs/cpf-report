
# ---- Minimal Shiny entrypoint (no package install needed) ----

# Source app components directly
source(file.path("R", "constants.R"),           chdir = TRUE)
source(file.path("R", "viz_design.R"),          chdir = TRUE)
source(file.path("R", "utils.R"),               chdir = TRUE)
source(file.path("R", "themes_master.R"),       chdir = TRUE)
source(file.path("R", "methodology_assets.R"),  chdir = TRUE)
source(file.path("R", "methodology.R"),         chdir = TRUE)
source(file.path("R", "excel_plots.R"),         chdir = TRUE)
source(file.path("R", "mod_theme.R"),           chdir = TRUE)
source(file.path("R", "app_ui.R"),              chdir = TRUE)
source(file.path("R", "app_server.R"),          chdir = TRUE)

# ---- Fetch reference data once at startup -----------------------------------
# Countries, regions, income groups and the theme registry, shared by every
# session.
masters <- load_app_masters()

# Contextual help, published by the cpf-methodology repository. Falls back to
# the snapshot in inst/ if the fetch fails, so a methodology outage degrades the
# help rather than blocking startup.
load_methodology_context()

# ---- Launch -----------------------------------------------------------------
shiny::shinyApp(
  ui     = function(request) app_ui(request, masters = masters),
  server = function(input, output, session) {
    app_server(input, output, session, masters = masters)
  }
)
