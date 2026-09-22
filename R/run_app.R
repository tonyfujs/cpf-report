# run_app.R

#' Launch the Planet Diagnostics app
#' @export
run_app <- function() {
  # Contextual help; falls back to the bundled snapshot if the fetch fails.
  load_methodology_context()
  shiny::shinyApp(ui = app_ui, server = app_server)
}
