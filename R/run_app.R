# run_app.R

#' Launch the Planet Diagnostics app
#' @export
run_app <- function() {
  # Contextual help; falls back to the bundled snapshot if the fetch fails.
  load_methodology_context()
  masters <- load_app_masters()
  shiny::shinyApp(
    ui = app_ui,
    server = function(input, output, session) {
      app_server(input, output, session, masters = masters)
    }
  )
}
