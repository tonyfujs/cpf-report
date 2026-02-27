# app_server.R

#' @title App Server
#' @keywords internal
app_server <- function(input, output, session) {
  # --- Load pins once at app start ------------------------------------------
  board <- tryCatch(get_board(), error = function(e) e)
  shiny::validate(shiny::need(
    !inherits(board, "error"),
    paste(
      "Pin board connection failed:",
      if (inherits(board, "error")) conditionMessage(board) else ""
    )
  ))

  planet <- tryCatch(read_planet_pin(board), error = function(e) e)
  countries <- tryCatch(read_countries_pin(board), error = function(e) e)
  shiny::validate(
    shiny::need(
      !inherits(planet, "error"),
      paste("Reading planet pin failed:", conditionMessage(planet))
    ),
    shiny::need(
      !inherits(countries, "error"),
      paste("Reading countries pin failed:", conditionMessage(countries))
    )
  )

  indicator_meta <- tryCatch(get_indicator_meta(planet), error = function(e) e)
  shiny::validate(shiny::need(
    !inherits(indicator_meta, "error"),
    paste("get_indicator_meta() failed:", conditionMessage(indicator_meta))
  ))

  # --- Build ISO choices (only real countries present in planet) ------------
  iso_from_env <- toupper(Sys.getenv("SELECTED_COUNTRY_ISO_CODE"))
  countries_clean <- countries %>%
    dplyr::filter(.data$`region.value` != "Aggregates") %>%
    dplyr::transmute(
      iso3 = toupper(.data$id),
      label = .data$name
    ) %>%
    dplyr::distinct()

  iso_in_planet <- planet %>%
    dplyr::transmute(iso3 = toupper(.data$REF_AREA_ID)) %>%
    dplyr::distinct()

  iso_choices <- countries_clean %>%
    dplyr::semi_join(iso_in_planet, by = "iso3") %>%
    dplyr::arrange(.data$label)

  shiny::updateSelectInput(
    session,
    "iso",
    choices = setNames(iso_choices$iso3, iso_choices$label),
    selected = if (nzchar(iso_from_env) && iso_from_env %in% iso_choices$iso3) {
      iso_from_env
    } else {
      iso_choices$iso3[[1]]
    }
  )

  output$meta_info <- shiny::renderText({
    paste0(
      "Indicators: ",
      dplyr::n_distinct(planet$indicator_code),
      " | Countries in pin: ",
      dplyr::n_distinct(planet$REF_AREA_ID)
    )
  })

  # --- React to ISO selection -----------------------------------------------
  iso_r <- shiny::reactive({
    req(input$iso)
    toupper(input$iso)
  })

  selections_r <- shiny::reactive({
    compute_selected_years(
      planet = planet,
      countries = countries,
      iso = iso_r(),
      coverage_min = 80L,
      fallback_year = 2010L
    )
  })

  comparison_r <- shiny::reactive({
    build_income_comparison(
      planet = planet,
      selections = selections_r(),
      iso = iso_r(),
      indicator_meta = indicator_meta,
      income_codes = c("LMC", "UMC", "HIC", "LIC", "MIC", "LMY")
    )
  })

  circular_tbl_r <- shiny::reactive({
    process_planet_indicators(
      country_code = iso_r(),
      exclude_social = TRUE,
      board = board
    )
  })

  # --- Plots -----------------------------------------------------------------
  output$plot_faceted <- shiny::renderPlot(
    {
      res <- make_faceted_income_country_barchart(
        comparison = comparison_r(),
        indicator_meta = indicator_meta,
        iso = iso_r()
      )
      res$plot
    },
    res = 96
  )

  output$plot_circular <- shiny::renderPlot(
    {
      plot_circular_bar(
        circular_tbl_r(),
        exclude_social = TRUE,
        wrap_width = 20
      )
    },
    res = 96
  )

  output$plot_agri <- shiny::renderPlot(
    {
      df <- circular_tbl_r() %>% dplyr::filter(.data$Group == "Agriculture")
      shiny::validate(shiny::need(
        nrow(df) > 0,
        "No Agriculture indicators available"
      ))
      plot_single_group(df)
    },
    res = 96
  )

  output$plot_clim <- shiny::renderPlot(
    {
      df <- circular_tbl_r() %>% dplyr::filter(.data$Group == "Climate change")
      shiny::validate(shiny::need(
        nrow(df) > 0,
        "No Climate change indicators available"
      ))
      plot_single_group(df)
    },
    res = 96
  )

  output$plot_env <- shiny::renderPlot(
    {
      df <- circular_tbl_r() %>% dplyr::filter(.data$Group == "Environment")
      shiny::validate(shiny::need(
        nrow(df) > 0,
        "No Environment indicators available"
      ))
      plot_single_group(df)
    },
    res = 96
  )

  output$plot_water <- shiny::renderPlot(
    {
      df <- circular_tbl_r() %>% dplyr::filter(.data$Group == "Water")
      shiny::validate(shiny::need(
        nrow(df) > 0,
        "No Water indicators available"
      ))
      plot_single_group(df)
    },
    res = 96
  )
}
