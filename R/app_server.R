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

  # The selected country's peer groups, under the country selection. Reads only
  # the startup masters, never a theme's data, so it adds no /get_data call.
  output$country_groups <- shiny::renderText({
    country <- masters$countries[masters$countries$country_code == iso_r(), ]
    paste0(
      country$income_group, " (", country$income_group_code, ") · ",
      country$region, " (", country$region_code, ")"
    )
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
