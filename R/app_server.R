# app_server.R
library(DT)

#' @title App Server
#' @keywords internal
app_server <- function(input, output, session) {
  # ---- Group colors for bands (same palette you used elsewhere) ---------------
  group_colors <- c(
    "Agriculture" = "#8CD17E",
    "Water" = "#A0CBE8",
    "Environment" = "#F1CE63",
    "Climate change" = "#F4B084"
  )

  # ---- PLACEHOLDER standardization (UI demo only; replace with real pipeline) --
  # We DO NOT have peer distributions here, so we map PercentileRank (0..100)
  # to a pseudo standardized [-1,1] score and a tiny symmetric IQR band around 0.
  # *** TODO: Replace this with your real standardized inputs when available. ***
  .placeholder_std_from_percentile <- function(
    df_group,
    band_halfwidth = 0.12
  ) {
    if (nrow(df_group) == 0) {
      return(tibble::tibble(
        indicator_code = character(),
        indicator_label = character(),
        Group = character(),
        score_std_raw = numeric(),
        band_p25_std_raw = numeric(),
        band_p75_std_raw = numeric()
      ))
    }

    # Deterministic mapping: (p - 50)/50 -> [-1, 1], then shrink a bit for demo
    s <- pmax(pmin((df_group$PercentileRank - 50) / 50, 1), -1) * 0.8

    tibble::tibble(
      indicator_code = paste0("PLH_", seq_len(nrow(df_group))), # placeholder codes
      indicator_label = df_group$Indicator,
      Group = df_group$Group,
      score_std_raw = s, # BEFORE polarity
      band_p25_std_raw = -band_halfwidth, # symmetric placeholder band
      band_p75_std_raw = band_halfwidth
    )
  }

  # ---- PLACEHOLDER (absolute scale with some lower-is-better flags) -----------
  # Map PercentileRank (0..100) -> [0,1] and a narrow symmetric IQR band.
  # Add a crude polarity guess for demo: -1 if label contains emissions/exposure/etc.
  .placeholder_std_absolute <- function(df_group, band_halfwidth = 0.10) {
    if (nrow(df_group) == 0) {
      return(tibble::tibble(
        indicator_code = character(),
        indicator_label = character(),
        Group = character(),
        score_std_raw = numeric(),
        band_p25_std_raw = numeric(),
        band_p75_std_raw = numeric(),
        polarity = numeric()
      ))
    }
    s <- pmax(pmin(df_group$PercentileRank / 100, 1), 0)

    # crude demo polarity inference from label
    lower_is_better <- grepl(
      "(emission|emissions|pollution|hazard|pm2\\.5|exposure|drought|mortality|waste)",
      df_group$Indicator,
      ignore.case = TRUE,
      perl = TRUE
    )
    pol <- ifelse(lower_is_better, -1, +1)

    tibble::tibble(
      indicator_code = paste0("PLH_", seq_len(nrow(df_group))),
      indicator_label = df_group$Indicator,
      Group = df_group$Group,
      score_std_raw = s, # BEFORE polarity
      band_p25_std_raw = pmax(0, s - band_halfwidth), # placeholder band
      band_p75_std_raw = pmin(1, s + band_halfwidth),
      polarity = pol # DEMO polarity
    )
  }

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
      " | Countries in dataset: ",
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
      fallback_year = 2018L
    )
  })

  comparison_r <- shiny::reactive({
    build_income_comparison(
      planet = planet,
      selections = selections_r(),
      iso = iso_r(),
      indicator_meta = indicator_meta,
      income_codes = c("LMC", "UMC", "HIC", "LIC")
    )
  })

  # Extend income comparison with a region aggregate column (placeholder for now)
  comparison_with_region_r <- shiny::reactive({
    cmp <- comparison_r()
    req(cmp, nrow(cmp) > 0)

    # region code for the selected country (e.g., SEN -> "SSA")
    reg_code <- tryCatch(
      get_region_code_for_iso(iso_r(), countries),
      error = function(e) NA_character_
    )

    # TEMP debug: show what we resolved
    if (planet_debug_enabled()) {
      planet_log(
        "region mapping: iso =",
        iso_r(),
        "-> reg_code =",
        ifelse(is.na(reg_code), "NA", reg_code)
      )
    }

    # If no region found, pass-through
    if (is.na(reg_code) || !nzchar(reg_code)) {
      attr(cmp, "region_code") <- NA_character_
      return(cmp)
    }

    # If region column already present (later when you have real aggregates), keep it
    if (!(reg_code %in% names(cmp))) {
      # Placeholder: mean of income aggregates per row (ignore NA)
      income_cols <- c("LMC", "UMC", "HIC", "LIC")

      # Ensure any missing income column exists (as NA) to keep rowMeans stable
      missing_income <- setdiff(income_cols, names(cmp))
      if (length(missing_income) > 0) {
        for (mc in missing_income) {
          cmp[[mc]] <- NA_real_
        }
      }

      # Row-wise mean; convert NaN (all-NA rows) to NA
      cmp[[reg_code]] <- rowMeans(cmp[, income_cols], na.rm = TRUE)
      cmp[[reg_code]][is.nan(cmp[[reg_code]])] <- NA_real_
    }

    attr(cmp, "region_code") <- reg_code
    cmp
  })

  # Optional: simulate Environment aggregates so the facet renders (toggle by env var PLANET_SIM_ENV=1)
  comparison_with_region_sim_r <- shiny::reactive({
    cmp <- comparison_with_region_r()
    sim_on <- identical(Sys.getenv("PLANET_SIM_ENV", "0"), "1")
    if (!sim_on) {
      return(cmp)
    }

    add_env_simulated_aggregates(
      comparison = cmp,
      indicator_meta = indicator_meta,
      iso = iso_r(),
      countries = countries,
      seed_base = 20260304L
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
      # Use the simulated version if PLANET_SIM_ENV=1, else passthrough
      cmp <- comparison_with_region_sim_r()

      res <- make_faceted_income_country_barchart(
        comparison = cmp,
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
        wrap_width = 20,
        legend_position = "bottom",
        legend_compact = TRUE,
      )
    },
    res = 96
  )

  # --- Flower side-by-side using plot_single_group() (PLACEHOLDER) -------------

  # Convert circular_tbl_r() rows to what plot_single_group() requires:
  #   - Indicator (string)
  #   - BenchmarkingScore in [0,1]
  #   - Group (one of the four sub-categories)
  .build_flower_df_placeholder <- function(df_circ_group) {
    if (nrow(df_circ_group) == 0) {
      return(tibble::tibble(
        Indicator = character(),
        BenchmarkingScore = numeric(),
        Group = character()
      ))
    }
    tibble::tibble(
      Indicator = df_circ_group$Indicator,
      BenchmarkingScore = pmax(pmin(df_circ_group$PercentileRank / 100, 1), 0),
      Group = df_circ_group$Group
    )
  }

  # Reactive: the sub-category slice of the circular table
  flower_df_r <- shiny::reactive({
    req(circular_tbl_r(), input$flower_subcat)
    circular_tbl_r() %>%
      dplyr::filter(.data$Group == input$flower_subcat)
  })

  # REGION flower (PLACEHOLDER: currently identical to base; later swap in "relative to Region" scores)
  output$plot_flower_region <- shiny::renderPlot(
    {
      df_sub <- flower_df_r()
      shiny::validate(shiny::need(
        nrow(df_sub) > 0,
        paste("No", input$flower_subcat, "indicators available")
      ))

      # TODO: Replace with real region-benchmarked scores when pipeline is ready
      df_for_plot <- .build_flower_df_placeholder(df_sub)

      plot_single_group(df_for_plot) +
        ggplot2::labs(
          title = paste0(
            iso_r(),
            " vs Region"
          )
        )
    },
    res = 96
  )

  # INCOME-GROUP flower (PLACEHOLDER: currently identical to base; later swap in "relative to Income group" scores)
  output$plot_flower_income <- shiny::renderPlot(
    {
      df_sub <- flower_df_r()
      shiny::validate(shiny::need(
        nrow(df_sub) > 0,
        paste("No", input$flower_subcat, "indicators available")
      ))

      # TODO: Replace with real income-benchmarked scores when pipeline is ready
      df_for_plot <- .build_flower_df_placeholder(df_sub)

      plot_single_group(df_for_plot) +
        ggplot2::labs(
          title = paste0(
            iso_r(),
            " vs Income group"
          )
        )
    },
    res = 96
  )

  # --- Single-plot per sub-category with toggle (Region vs Income group) -----

  .render_ref_plot <- function(df_group, iso3, subcat_label, ref_toggle_value) {
    shiny::validate(shiny::need(
      nrow(df_group) > 0,
      paste("No", subcat_label, "indicators available")
    ))

    # PLACEHOLDER absolute standardized inputs
    df_region_std <- .placeholder_std_absolute(df_group)
    df_income_std <- .placeholder_std_absolute(df_group)

    is_region <- identical(ref_toggle_value, "Region")
    df_std <- if (is_region) df_region_std else df_income_std

    title_txt <- paste0(
      subcat_label,
      " — ",
      iso3,
      " vs ",
      if (is_region) "Region" else "Income group"
    )

    plot_indicator_normalized_iqr(
      data = df_std,
      scale_mode = "signed_absolute",
      marker_type = "tick",
      marker_height = 0.34,
      band_height = 0.24,
      band_alpha = 0.26,
      marker_color = "#2E8B57",
      show_axis_text = FALSE,
      show_axis_title = FALSE,
      label_compact = TRUE,
      title_compact = TRUE,
      margin_compact = TRUE,
      group_colors = group_colors,
      title = title_txt,
      subtitle = "Shaded band shows peer interquartile range (p25–p75)."
    )
  }

  output$plot_agri_ref <- shiny::renderPlot(
    {
      df <- circular_tbl_r() %>% dplyr::filter(.data$Group == "Agriculture")
      .render_ref_plot(df, iso_r(), "Agriculture", input$ref_toggle)
    },
    res = 96
  )

  output$plot_clim_ref <- shiny::renderPlot(
    {
      df <- circular_tbl_r() %>% dplyr::filter(.data$Group == "Climate change")
      .render_ref_plot(df, iso_r(), "Climate change", input$ref_toggle)
    },
    res = 96
  )

  output$plot_env_ref <- shiny::renderPlot(
    {
      df <- circular_tbl_r() %>% dplyr::filter(.data$Group == "Environment")
      .render_ref_plot(df, iso_r(), "Environment", input$ref_toggle)
    },
    res = 96
  )

  output$plot_water_ref <- shiny::renderPlot(
    {
      df <- circular_tbl_r() %>% dplyr::filter(.data$Group == "Water")
      .render_ref_plot(df, iso_r(), "Water", input$ref_toggle)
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
