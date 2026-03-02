# app_server.R
library(DT)

#' @title App Server
#' @keywords internal
app_server <- function(input, output, session) {
  # --- Load pins once at app start ------------------------------------------
  board <- tryCatch(get_board(), error = function(e) e)
  shiny::validate(shiny::need(
    !inherits(board, "error"),
    paste(
      "Pin board connection failed:",
      if (inherits(board, "error")) "uh oh" else ""
    )
  ))

  planet <- tryCatch(read_planet_pin(board), error = function(e) e)
  countries <- tryCatch(read_countries_pin(board), error = function(e) e)
  shiny::validate(
    shiny::need(
      !inherits(planet, "error"),
      paste("Reading planet pin failed:")
    ),
    shiny::need(
      !inherits(countries, "error"),
      paste("Reading countries pin failed:")
    )
  )

  indicator_meta <- tryCatch(get_indicator_meta(planet), error = function(e) e)
  shiny::validate(shiny::need(
    !inherits(indicator_meta, "error"),
    paste("get_indicator_meta() failed:")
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

  # ---- Debug (Environment Aggregates) Tab -------------------------------------
  # We keep it self-contained and robust to missing DT package.

  diag_res <- shiny::reactiveVal(NULL)

  # Run diagnostics on click
  shiny::observeEvent(input$diag_run, {
    withCallingHandlers(
      {
        # Respect selected income aggregates (default LMC/UMC/HIC/LIC)
        aggs <- input$diag_aggregates
        if (length(aggs) == 0) {
          shiny::showNotification(
            "Select at least one income aggregate.",
            type = "warning"
          )
          return(NULL)
        }
        # Use existing board/planet/meta already loaded in server startup
        res <- diagnose_environment_aggregates(
          board = board,
          planet = planet,
          indicator_meta = indicator_meta,
          aggregates = aggs
        )
        diag_res(res)
      },
      error = function(e) {
        shiny::showNotification(
          paste("Diagnostics failed:", e$message),
          type = "error",
          duration = 8
        )
      }
    )
  })

  # Helper: DT if available, else plain table
  .render_table_or_dt <- function(
    df,
    rownames = FALSE,
    options = list(pageLength = 10)
  ) {
    if (is.null(df) || nrow(df) == 0) {
      return(shiny::tagList(tags$em("No data to display")))
    }
    if (requireNamespace("DT", quietly = TRUE)) {
      DT::datatable(df, rownames = rownames, options = options, filter = "top")
    } else {
      shiny::tableOutput(NULL) # placeholder (we'll render below if no DT)
    }
  }

  # Apply indicator regex + year range filter to a table that has TIME_PERIOD
  .filter_by_inputs <- function(df, regex, yr_range) {
    if (is.null(df) || nrow(df) == 0) {
      return(df)
    }
    out <- df
    # Filter by indicator regex if INDICATOR_NAME present
    if (!is.null(regex) && nzchar(regex) && "INDICATOR_NAME" %in% names(out)) {
      out <- dplyr::filter(
        out,
        grepl(regex, .data$INDICATOR_NAME, ignore.case = TRUE, perl = TRUE)
      )
    }
    # Filter by year range if TIME_PERIOD present
    if ("TIME_PERIOD" %in% names(out)) {
      out <- dplyr::filter(
        out,
        .data$TIME_PERIOD >= yr_range[1],
        .data$TIME_PERIOD <= yr_range[2]
      )
    }
    out
  }

  # Update year slider to actual min/max after we have rows
  shiny::observeEvent(diag_res(), {
    res <- diag_res()
    if (is.null(res) || nrow(res$rows) == 0) {
      return()
    }
    yr_min <- suppressWarnings(min(res$rows$TIME_PERIOD, na.rm = TRUE))
    yr_max <- suppressWarnings(max(res$rows$TIME_PERIOD, na.rm = TRUE))
    if (is.finite(yr_min) && is.finite(yr_max) && yr_min < yr_max) {
      shiny::updateSliderInput(
        session,
        "diag_year_range",
        min = yr_min,
        max = yr_max,
        value = c(yr_min, yr_max)
      )
    }
  })

  # Summary text
  output$diag_summary <- shiny::renderText({
    res <- diag_res()
    if (is.null(res)) {
      return("Click 'Run diagnostics' to fetch data.")
    }
    n_rows <- nrow(res$rows)
    n_inds <- dplyr::n_distinct(res$rows$indicator_code)
    aggs <- paste(input$diag_aggregates, collapse = ", ")
    top_miss <- if (
      !is.null(res$aggregate_missing_rate) &&
        nrow(res$aggregate_missing_rate) > 0
    ) {
      paste(
        res$aggregate_missing_rate$REF_AREA_ID,
        paste0(res$aggregate_missing_rate$pct_missing, "%"),
        collapse = "  |  "
      )
    } else {
      "n/a"
    }
    paste0(
      "Environment aggregate rows: ",
      n_rows,
      "\n",
      "Distinct Environment indicators: ",
      n_inds,
      "\n",
      "Aggregates inspected: {",
      aggs,
      "}\n",
      "Missingness by aggregate (descending): ",
      top_miss
    )
  })

  # Tables (use uiOutput so we can insert DT widgets if available)
  output$diag_aggmiss_table <- shiny::renderUI({
    res <- diag_res()
    if (is.null(res)) {
      return(tags$em("No results yet"))
    }
    df <- res$aggregate_missing_rate
    if (requireNamespace("DT", quietly = TRUE)) {
      DT::renderDataTable(DT::datatable(df, options = list(pageLength = 10)))
    } else {
      shiny::tableOutput("diag_aggmiss_plain")
    }
  })
  if (!requireNamespace("DT", quietly = TRUE)) {
    output$diag_aggmiss_plain <- shiny::renderTable({
      res <- diag_res()
      if (is.null(res)) {
        return(NULL)
      }
      res$aggregate_missing_rate
    })
  }

  output$diag_cov_table <- shiny::renderUI({
    res <- diag_res()
    if (is.null(res)) {
      return(tags$em("No results yet"))
    }
    df <- .filter_by_inputs(
      res$coverage_by_year,
      input$diag_indicator_search,
      input$diag_year_range
    )
    if (requireNamespace("DT", quietly = TRUE)) {
      DT::renderDataTable(DT::datatable(df, options = list(pageLength = 10)))
    } else {
      shiny::tableOutput("diag_cov_plain")
    }
  })
  if (!requireNamespace("DT", quietly = TRUE)) {
    output$diag_cov_plain <- shiny::renderTable({
      res <- diag_res()
      if (is.null(res)) {
        return(NULL)
      }
      .filter_by_inputs(
        res$coverage_by_year,
        input$diag_indicator_search,
        input$diag_year_range
      )
    })
  }

  output$diag_indmiss_table <- shiny::renderUI({
    res <- diag_res()
    if (is.null(res)) {
      return(tags$em("No results yet"))
    }
    df <- res$indicator_missing_rate
    if (requireNamespace("DT", quietly = TRUE)) {
      DT::renderDataTable(DT::datatable(df, options = list(pageLength = 10)))
    } else {
      shiny::tableOutput("diag_indmiss_plain")
    }
  })
  if (!requireNamespace("DT", quietly = TRUE)) {
    output$diag_indmiss_plain <- shiny::renderTable({
      res <- diag_res()
      if (is.null(res)) {
        return(NULL)
      }
      res$indicator_missing_rate
    })
  }

  output$diag_presence_table <- shiny::renderUI({
    res <- diag_res()
    if (is.null(res)) {
      return(tags$em("No results yet"))
    }
    df <- res$presence_matrix
    if (requireNamespace("DT", quietly = TRUE)) {
      DT::renderDataTable(DT::datatable(
        df,
        options = list(scrollX = TRUE, pageLength = 10)
      ))
    } else {
      shiny::tableOutput("diag_presence_plain")
    }
  })
  if (!requireNamespace("DT", quietly = TRUE)) {
    output$diag_presence_plain <- shiny::renderTable({
      res <- diag_res()
      if (is.null(res)) {
        return(NULL)
      }
      res$presence_matrix
    })
  }

  output$diag_rows_table <- shiny::renderUI({
    res <- diag_res()
    if (is.null(res)) {
      return(tags$em("No results yet"))
    }
    df <- .filter_by_inputs(
      res$rows,
      input$diag_indicator_search,
      input$diag_year_range
    )
    if (requireNamespace("DT", quietly = TRUE)) {
      DT::renderDataTable(DT::datatable(df, options = list(pageLength = 10)))
    } else {
      shiny::tableOutput("diag_rows_plain")
    }
  })
  if (!requireNamespace("DT", quietly = TRUE)) {
    output$diag_rows_plain <- shiny::renderTable({
      res <- diag_res()
      if (is.null(res)) {
        return(NULL)
      }
      .filter_by_inputs(
        res$rows,
        input$diag_indicator_search,
        input$diag_year_range
      )
    })
  }

  # Downloads
  output$diag_download_rows <- shiny::downloadHandler(
    filename = function() paste0("env_rows_", Sys.Date(), ".csv"),
    content = function(file) {
      res <- diag_res()
      req(res)
      utils::write.csv(res$rows, file, row.names = FALSE, na = "")
    }
  )
  output$diag_download_cov <- shiny::downloadHandler(
    filename = function() paste0("env_coverage_by_year_", Sys.Date(), ".csv"),
    content = function(file) {
      res <- diag_res()
      req(res)
      utils::write.csv(res$coverage_by_year, file, row.names = FALSE, na = "")
    }
  )
  output$diag_download_aggmiss <- shiny::downloadHandler(
    filename = function() {
      paste0("env_aggregate_missing_rate_", Sys.Date(), ".csv")
    },
    content = function(file) {
      res <- diag_res()
      req(res)
      utils::write.csv(
        res$aggregate_missing_rate,
        file,
        row.names = FALSE,
        na = ""
      )
    }
  )
  output$diag_download_indmiss <- shiny::downloadHandler(
    filename = function() {
      paste0("env_indicator_missing_rate_", Sys.Date(), ".csv")
    },
    content = function(file) {
      res <- diag_res()
      req(res)
      utils::write.csv(
        res$indicator_missing_rate,
        file,
        row.names = FALSE,
        na = ""
      )
    }
  )
}
