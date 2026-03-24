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

  # --- Load countries data once at app startup (pin read happens once) -------
  countries_data <- read_countries_pin()
  # Sort countries by name for alphabetical dropdown
  countries_sorted <- countries_data[order(countries_data$name), ]
  country_choices <- setNames(
    countries_sorted$id, # ISO3 codes as values
    countries_sorted$name # Country names as labels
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

  # --- Fetch API response (income_group and region benchmarks) ----------------
  api_data_income_r <- shiny::reactive({
    fetch_cpf_api_data(
      country_code = iso3_to_tables_api_code(iso_r()),
      benchmark = "income_group"
      # base_url default used
    )
  })

  api_data_region_r <- shiny::reactive({
    fetch_cpf_api_data(
      country_code = iso3_to_tables_api_code(iso_r()),
      benchmark = "region"
      # base_url default used
    )
  })

  # --- First tab: 2×2 sector grid of comparison bars (income groups only) -----
  output$plot_sector_grid <- shiny::renderPlot(
    {
      api_data <- api_data_income_r()
      iso3 <- iso_r()

      sectors <- c("Agriculture", "Climate change", "Environment", "Water")

      # Step 1: Prepare all bar_data objects to compute global min/max
      all_groups_ref <- available_groups_from_api(api_data)
      income_codes <- c("HIC", "UMI", "LMI", "LIC")
      income_groups <- intersect(income_codes, all_groups_ref)
      region_groups <- setdiff(all_groups_ref, income_codes)
      include_groups <- c(income_groups, region_groups)

      bar_data_list <- lapply(sectors, function(sec) {
        prep_bar_input_country_vs_groups(
          api_data = api_data,
          sector = sec,
          country_code = iso3,
          include_groups = include_groups,
          prefer_sector_means = TRUE
        )
      })

      # Step 2: Compute global min/max across all four plots
      all_values <- unlist(lapply(bar_data_list, function(d) {
        suppressWarnings(as.numeric(d$value))
      }))
      all_values <- all_values[is.finite(all_values)]

      if (length(all_values) > 0) {
        global_min <- min(all_values)
        global_max <- max(all_values)
        data_range <- global_max - global_min
        # Pad by 20% of the range
        pad <- data_range * 0.2
        y_min_global <- global_min - pad
        y_max_global <- global_max + pad
      } else {
        y_min_global <- 0
        y_max_global <- 1
      }

      # Step 3: Create all four plots with universal limits
      plots <- Map(function(sec, bar_data) {
        plot_bar_chart_comparison_against_groups(
          data = bar_data,
          subcategory = sec,
          country_name = iso3,
          regions_master = regions_master,
          value_accuracy = 1,
          reorder = TRUE,
          y_min = y_min_global,
          y_max = y_max_global
        )
      }, sectors, bar_data_list)

      # Arrange four plots in 2×2 with enhanced title styling
      gridExtra::grid.arrange(
        grobs = plots,
        ncol = 2,
        nrow = 2,
        heights = c(1, 1.1),
        top = grid::textGrob(
          paste0(iso3, " vs Income Groups & Region — Sector Averages"),
          gp = grid::gpar(fontsize = 18, fontface = "bold", col = "#002244"),
          just = "center",
          x = 0.5
        )
      )
    },
    res = 96
  )

  # --- Second tab: indicator benchmarks (country vs income group vs region) ----
  # Call unified data prep once, extract for plot and table as needed
  df_ind_unified <- shiny::reactive({
    iso3 <- iso_r()
    sector <- input$sector_ind %||% "Agriculture"
    api_data_income <- api_data_income_r()
    api_data_region <- api_data_region_r()

    # Prepare unified table with both raw and percentile values
    prep_indicator_wide_merged_three_groups(
      api_data_income = api_data_income,
      api_data_region = api_data_region,
      sector = sector,
      country_code = iso3,
      countries_df = countries_data
    ) |>
      # Apply canonical indicator ordering for this sector
      apply_indicator_ordering(sector = sector)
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
