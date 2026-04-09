# run_app.R

#' Launch the Planet Diagnostics app
#' @export
run_app <- function() {
  shiny::shinyApp(ui = app_ui, server = app_server)
}
