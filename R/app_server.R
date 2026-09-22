#' @title App Server
#' @keywords internal
app_server <- function(
  input,
  output,
  session,
  regions_master = NULL,
  indicators_master = NULL
) {
  # We rely on excel_plots.R for these plotting functions:
  # - plot_bar_chart_comparison_against_groups()
  # - plot_indicator_bars_country_vs_single_group()
  # - plot_indicator_bars_three_groups()
  #
  # Utils in utils.R provide:
  # - fetch_cpf_api_data()
  # - prep_bar_input_country_vs_groups()
  # - prep_indicator_wide_from_tables()
  # - prep_indicator_wide_merged_three_groups()
  # - available_groups_from_api()

  suppressPackageStartupMessages({
    library(dplyr)
    library(ggplot2)
    library(gridExtra) # for grid.arrange 2×2
  })

  # --- Data360 indicator id lookup (built once) ------------------
  # The indicators master carries `indicator_id`, the Data360 indicator id, which
  # the data drawer uses to link each indicator name to its Data360 page. The API
  # does not project this field yet, so guard on it: when it (or the master) is
  # missing the lookup is NULL and indicator names render as plain text.
  indicator_code_lookup <- if (
    !is.null(indicators_master) &&
      all(c("short_name", "indicator_id") %in% names(indicators_master))
  ) {
    indicators_master |>
      dplyr::transmute(
        indicator_short = as.character(.data$short_name),
        indicator_id = as.character(.data$indicator_id)
      )
  } else {
    NULL
  }

  # --- Load countries data once at app startup (API fetch) -------
  countries_data <- read_countries_api()
  # Sort countries by name for alphabetical dropdown
  countries_sorted <- countries_data[order(countries_data$country_name), ]
  country_choices <- setNames(
    countries_sorted$country_code, # ISO3 codes as values
    countries_sorted$country_name # Country names as labels
  )

  # --- Render country selector UI (dropdown with country names) ---------------
  output$country_selector_ui <- shiny::renderUI({
    shiny::selectInput(
      inputId = "iso",
      label = "Country:",
      choices = country_choices,
      selected = "SEN"
    )
  })

  # --- Reactive ISO3 (from dropdown selection) --------------------------------
  iso_r <- shiny::reactive({
    iso <- input$iso %||% "SEN"
    # Simple validation (dropdown ensures it's a valid ISO3)
    if (!nchar(iso) == 3) {
      return("SEN")
    }
    toupper(iso)
  })

  # --- Data drawer toggle (slide-out panel) -----------------------------------
  drawer_open <- shiny::reactiveVal(FALSE)

  shiny::observeEvent(input$toggle_data_drawer, {
    is_open <- drawer_open()
    if (is_open) {
      # Close the drawer
      shinyjs::removeClass(id = "data_drawer", class = "open")
      drawer_open(FALSE)
    } else {
      # Open the drawer
      shinyjs::addClass(id = "data_drawer", class = "open")
      drawer_open(TRUE)
    }
  })

  shiny::observeEvent(input$close_data_drawer, {
    shinyjs::removeClass(id = "data_drawer", class = "open")
    drawer_open(FALSE)
  })

  # --- Handle sector plot clicks: switch tab and select sector ----------------
  shiny::observeEvent(input$click_agriculture, {
    shiny::updateSelectInput(session, "sector_ind", selected = "Agriculture")
    shinyjs::runjs("$('[data-value=\"tab_indicators\"]').click();")
  })

  shiny::observeEvent(input$click_climate_change, {
    shiny::updateSelectInput(session, "sector_ind", selected = "Climate change")
    shinyjs::runjs("$('[data-value=\"tab_indicators\"]').click();")
  })

  shiny::observeEvent(input$click_environment, {
    shiny::updateSelectInput(session, "sector_ind", selected = "Environment")
    shinyjs::runjs("$('[data-value=\"tab_indicators\"]').click();")
  })

  shiny::observeEvent(input$click_water, {
    shiny::updateSelectInput(session, "sector_ind", selected = "Water")
    shinyjs::runjs("$('[data-value=\"tab_indicators\"]').click();")
  })

  # --- Fetch API response (v2 single call: income group + region combined) -----
  api_data_r <- shiny::reactive({
    fetch_cpf_api_data(
      country_code = iso_r()
      # base_url default used
    )
  })

  # --- Reactive: sector bar data for all four sectors (shared by plot + summary) ---
  sector_bar_data_r <- shiny::reactive({
    api_data <- api_data_r()
    iso3 <- iso_r()

    sectors <- c("Agriculture", "Climate change", "Environment", "Water")

    all_groups_ref <- available_groups_from_api(api_data)
    # Fetch income groups from API and filter out INX (Not classified)
    # Order: HIC, UMC, LMC, LIC
    income_order <- c("HIC", "UMC", "LMC", "LIC")
    income_groups_master <- get_income_groups() %>%
      dplyr::filter(.data$income_group_id != "INX") %>%
      dplyr::pull(.data$income_group_id) %>%
      factor(levels = income_order) %>%
      forcats::fct_drop() %>%
      as.character()
    income_groups <- intersect(income_groups_master, all_groups_ref)
    region_groups <- setdiff(all_groups_ref, income_groups_master)
    include_groups <- c(income_groups, region_groups)

    bar_data_list <- lapply(sectors, function(sec) {
      perf_tier <- .get_sector_performance_tier(api_data, sec)
      prep_bar_input_country_vs_groups(
        api_data = api_data,
        sector = sec,
        country_code = iso3,
        include_groups = include_groups,
        prefer_sector_means = TRUE,
        performance_tier = perf_tier
      )
    })

    list(
      bar_data_list = bar_data_list,
      income_groups = income_groups,
      region_groups = region_groups,
      income_code = get_income_code_from_api(api_data)
    )
  })

  # --- First tab: 2×2 sector grid of comparison bars (income groups only) -----
  output$plot_sector_grid <- shiny::renderPlot(
    {
      iso3 <- iso_r()

      sectors <- c("Agriculture", "Climate change", "Environment", "Water")

      # Use shared reactive for bar data (income code embedded from v2 API)
      bdr <- sector_bar_data_r()
      country_income_code_mapped <- bdr$income_code %||% NA_character_
      bar_data_list <- bdr$bar_data_list

      # Step 2: Compute global max across all four plots (values in [0, 1] scale)
      all_values <- suppressWarnings(
        as.numeric(unlist(lapply(bar_data_list, "[[", "value")))
      )
      all_values <- all_values[is.finite(all_values)]

      if (length(all_values) > 0) {
        global_max <- max(all_values)
        # Pad max by 20% of the max value
        y_max_global <- min(1, global_max * 1.2)
        y_min_global <- 0
      } else {
        y_min_global <- 0
        y_max_global <- 1
      }

      # Step 3: Create all four plots with global max limit (min stays adaptive)
      # Right-side plots (indices 2, 4) hide labels; all plots optimized for compact layout
      bar_slot_pt <- 22  # points allocated per bar row (bar + gap)
      overhead_pt  <- 85  # fixed per-plot overhead: title + x-axis + margins

      # Row heights in pt: pins each grid.arrange row to exactly its content,
      # eliminating excess whitespace between rows.
      row1_pt <- max(nrow(bar_data_list[[1]]), nrow(bar_data_list[[2]])) * bar_slot_pt + overhead_pt
      row2_pt <- max(nrow(bar_data_list[[3]]), nrow(bar_data_list[[4]])) * bar_slot_pt + overhead_pt

      plots <- Map(function(sec, bar_data, idx) {
        # Hide labels on right-side plots (2nd and 4th in grid)
        is_right_side <- idx %in% c(2, 4)
        is_bottom     <- idx %in% c(3, 4)

        plot_bar_chart_comparison_against_groups(
          data = bar_data,
          subcategory = sec,
          country_name = iso3,
          country_income_code = country_income_code_mapped,
          regions_master = regions_master,
          value_accuracy = 1,
          reorder = TRUE,
          y_min = y_min_global,
          y_max = y_max_global,
          show_y_axis = !is_right_side,
          bar_slot_pt = bar_slot_pt,
          plot_margin_top_pt = if (is_bottom) 2 else 6,
          plot_margin_bottom_pt = if (is_bottom) 4 else 0
        )
      }, sectors, bar_data_list, seq_along(sectors))

      # Arrange four plots in 2×2 with enhanced title styling and footnote
      # Get country name from countries data
      country_name <- countries_data$country_name[countries_data$country_code == iso3][1]
      if (is.na(country_name)) {
        country_name <- iso3
      }

      gridExtra::grid.arrange(
        grobs = plots,
        ncol = 2,
        nrow = 2,
        heights = grid::unit(c(row1_pt, row2_pt), "pt"),
        padding = grid::unit(0, "line"),
        top = grid::textGrob(
          paste0(country_name, " vs Income Groups & Region — Sector Averages"),
          gp = grid::gpar(fontsize = 16, fontface = "bold", col = cpf_palette$wb_blue_dark),
          just = "center",
          x = 0.5
        ),
        bottom = grid::grobTree(
          grid::textGrob(
            "* Indicates the country's income group",
            gp = grid::gpar(fontsize = 11, col = cpf_palette$neutral_dark),
            just = "left",
            x = 0.02
          ),
          grid::textGrob(
            "Higher percentile →",
            gp = grid::gpar(fontsize = 11, col = cpf_palette$neutral_dark),
            just = "right",
            x = 0.98
          )
        )
      )
    },
    res = 96
  )

  # --- Sector summary text (outperformance vs income group and region) ---------
  output$sector_summary_text <- shiny::renderUI({
    iso3 <- iso_r()
    bdr <- sector_bar_data_r()
    country_income_code_mapped <- bdr$income_code %||% NA_character_
    sectors <- c("Agriculture", "Climate change", "Environment", "Water")

    country_name <- countries_data$country_name[countries_data$country_code == iso3][1]
    if (is.na(country_name)) country_name <- iso3

    outperformance <- compute_sector_outperformance(
      bar_data_list = bdr$bar_data_list,
      sectors = sectors,
      income_group_code = country_income_code_mapped,
      region_codes = bdr$region_groups
    )

    summary_html <- format_sector_summary_html(country_name, outperformance)

    shiny::div(
      class = "sector-summary-box",
      shiny::tags$h5(
        class = "sector-summary-title",
        ctx_info("sector-average", label = "Performance summary")
      ),
      shiny::HTML(paste0("<p>", summary_html, "</p>"))
    )
  })

  # --- Performance legend box (separate styled box with no title) -----
  output$performance_legend_box <- shiny::renderUI({
    legend_html <- paste0(
      "<ul class='performance-legend-list'>",
      "<li><span class='legend-color' style='background-color: ", cpf_palette$country_beat_none, ";'></span>",
      "Does not outperform income group or region</li>",
      "<li><span class='legend-color' style='background-color: ", cpf_palette$country_beat_one, ";'></span>",
      "Outperforms income group or region</li>",
      "<li><span class='legend-color' style='background-color: ", cpf_palette$country_beat_both, ";'></span>",
      "Outperforms both income group and region</li>",
      "</ul>"
    )
    
    shiny::div(
      class = "performance-legend-box",
      # Titled so the info marker has somewhere to sit: this legend is where
      # "why is the country bar that colour?" actually gets asked.
      shiny::tags$h5(
        class = "sector-summary-title",
        ctx_info("peer-comparison", label = "Country bar colour")
      ),
      shiny::HTML(legend_html)
    )
  })

  # --- Second tab: indicator benchmarks (country vs income group vs region) ----
  # Call unified data prep once, extract for plot and table as needed
  df_ind_unified <- shiny::reactive({
    iso3 <- iso_r()
    sector <- input$sector_ind %||% "Agriculture"
    api_data <- api_data_r()

    # Prepare unified table with both raw and percentile values
    prep_indicator_wide_merged_three_groups(
      api_data = api_data,
      sector = sector,
      country_code = iso3
    ) |>
      # Apply canonical indicator ordering for this sector
      apply_indicator_ordering(sector = sector) |>
      # Apply canonical subcategory ordering for this sector
      apply_subcategory_ordering(sector = sector)
  })

  # Render indicator plot using percentile data extracted from unified table
  output$plot_indicators <- ggiraph::renderGirafe({
    iso3 <- iso_r()
    sector <- input$sector_ind %||% "Agriculture"

    # Extract percentile data for plot
    df_ind_plot <- extract_data_for_plot(df_ind_unified())

    # Get the actual rendered plot width from Shiny's clientData
    plot_width_px <- session$clientData$output_plot_indicators_width %||%
      PLOT_MIN_WIDTH_PX

    # Create interactive girafe plot with hover tooltips
    plot_indicator_bars_three_groups(
      data = df_ind_plot,
      subcategory = sector,
      country_code = iso3,
      bar_width = 0.70,
      plot_width_px = plot_width_px,
      interactive = TRUE
    )
  })

  # Render indicator values table using raw data extracted from unified table
  output$table_indicators <- DT::renderDT(
    {
      # Extract and format raw values for table display
      df_ind_table <- extract_data_for_table(df_ind_unified())

      # Attach the Data360 indicator id so the renderer can link each name
      if (!is.null(indicator_code_lookup)) {
        df_ind_table <- df_ind_table |>
          dplyr::mutate(
            indicator_short = as.character(.data$indicator_short)
          ) |>
          dplyr::left_join(indicator_code_lookup, by = "indicator_short")
      }

      render_indicator_table_three_groups(df_ind_table, plot_width_px = 400)
    },
    options = list(
      searching = TRUE,
      paging = FALSE,
      info = FALSE,
      lengthChange = FALSE
    )
  )
}
