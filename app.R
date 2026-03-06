
# ---- Minimal Shiny entrypoint (no package install needed) ----

# Source app components directly
source(file.path("R", "app_ui.R"),    chdir = TRUE)
source(file.path("R", "app_server.R"), chdir = TRUE)
source(file.path("R", "utils.R"),      chdir = TRUE)
source(file.path("R", "excel_plots.R"),      chdir = TRUE)

# Launch
shiny::shinyApp(ui = app_ui, server = app_server)
