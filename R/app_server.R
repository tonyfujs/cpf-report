#' @title App Server
#' @keywords internal
app_server <- function(input, output, session) {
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
    library(gridExtra)  # for grid.arrange 2×2
  })

  # --- Reactive ISO3 (uppercased, 3 letters) ----------------------------------
  iso_r <- shiny::reactive({
    iso <- toupper(trimws(input$iso %||% "USA"))
    # Minimal guard: keep only A-Z
    iso <- gsub("[^A-Z]", "", iso)
    if (nchar(iso) != 3) {
      return("USA")
    }
    iso
  })

  # --- Fetch API response (income_group and region benchmarks) ----------------
  api_data_income_r <- shiny::reactive({
    fetch_cpf_api_data(
      country_code = iso_r(),
      benchmark    = "income_group"
      # base_url default used
    )
  })

  api_data_region_r <- shiny::reactive({
    fetch_cpf_api_data(
      country_code = iso_r(),
      benchmark    = "region"
      # base_url default used
    )
  })

  # --- Load country metadata from pin (income level, region, etc.) -----------
  countries_r <- shiny::reactive({
    read_countries_pin()
  })

  # --- First tab: 2×2 sector grid of comparison bars (income groups only) -----
  output$plot_sector_grid <- shiny::renderPlot({
    api_data <- api_data_income_r()
    iso3     <- iso_r()

    sectors <- c("Agriculture", "Climate change", "Environment", "Water")

    plots <- lapply(sectors, function(sec) {
      # Dynamically determine which groups to include: income codes + region
      all_groups <- available_groups_from_api(api_data)
      income_codes <- c("HIC", "UMI", "LMI", "LIC")
      income_groups <- intersect(income_codes, all_groups)
      region_groups <- setdiff(all_groups, income_codes)
      include_groups <- c(income_groups, region_groups)
      
      # Get income groups and region from income_group API call
      bar_data <- prep_bar_input_country_vs_groups(
        api_data         = api_data,
        sector           = sec,
        country_code     = iso3,
        include_groups   = include_groups,
        prefer_sector_means = TRUE
      )
      
      cat("\n=== Bar Data for", sec, "===\n")
      print(bar_data)

      plot_bar_chart_comparison_against_groups(
        data         = bar_data,
        subcategory  = sec,
        country_name = iso3,
        # You can tweak widths/labels if needed:
        value_accuracy = 0.01,
        reorder = TRUE
      )
    })

    # Arrange four plots in 2×2
    gridExtra::grid.arrange(
      grobs = plots,
      ncol  = 2,
      nrow  = 2,
      top   = grid::textGrob(
        paste0(iso3, " vs Income Groups & Region — Sector Means"),
        gp = grid::gpar(fontsize = 16, fontface = "bold")
      )
    )
  }, res = 96)

  # --- Second tab: indicator benchmarks (country vs income group vs region) ----
  output$plot_indicators <- shiny::renderPlot({
    iso3           <- iso_r()
    sector         <- input$sector_ind %||% "Environment"
    countries_data <- countries_r()

    # Use both API calls for indicator data
    api_data_income <- api_data_income_r()
    api_data_region <- api_data_region_r()

    # Prepare merged data with three comparisons: country, income_group, region
    df_ind_merged <- prep_indicator_wide_merged_three_groups(
      api_data_income  = api_data_income,
      api_data_region  = api_data_region,
      sector           = sector,
      country_code     = iso3,
      countries_df     = countries_data
    )
    
    cat("\n=== Merged DataFrame (Country vs Income Group vs Region) ===\n")
    print(df_ind_merged)
    
    # Create single plot with three bars per indicator
    plot_indicator_bars_three_groups(
      data         = df_ind_merged,
      subcategory  = sector,
      country_code = iso3,
      bar_width    = 0.70
    )
  }, res = 96)
}