#' @title App Server
#' @keywords internal
app_server <- function(input, output, session, masters) {
  # --- Reactive ISO3 (from the country dropdown in the header) ---------------
  iso_r <- shiny::reactive({
    iso <- input$iso %||% "SEN"
    # Simple validation (dropdown ensures it's a valid ISO3)
    if (!nchar(iso) == 3) {
      return("SEN")
    }
    toupper(iso)
  })

  # One dashboard per theme. Each fetches its data only once its tab is shown.
  lapply(masters$themes_master, function(theme) {
    theme_server(
      theme$id,
      theme = theme,
      country_r = iso_r,
      countries = masters$countries,
      regions_master = masters$regions_master,
      income_group_codes = masters$income_group_codes
    )
  })
  invisible(NULL)
}
