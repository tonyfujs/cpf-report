#' @title App Server
#' @keywords internal
app_server <- function(input, output, session) {
  # We rely on excel_plots.R for these plotting functions:
  # - plot_bar_chart_comparison_against_groups()
  # - plot_indicator_bars_country_vs_single_group()
  #
  # Utils in utils.R provide:
  # - fetch_cpf_api_data()
  # - prep_bar_input_country_vs_groups()
  # - prep_indicator_wide_country_vs_group()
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

  # --- Second tab: indicator benchmarks from income group and region -----------
  output$plot_indicators <- shiny::renderPlot({
    iso3           <- iso_r()
    sector         <- input$sector_ind %||% "Environment"
    countries_data <- countries_r()

    # Use both API calls for indicator data
    api_data_income <- api_data_income_r()
    api_data_region <- api_data_region_r()

    # Prepare data from tables array
    df_ind_income <- prep_indicator_wide_from_tables(
      api_data         = api_data_income,
      sector           = sector,
      country_code     = iso3,
      group_label      = "income_group",
      countries_df     = countries_data
    )
    
    df_ind_region <- prep_indicator_wide_from_tables(
      api_data         = api_data_region,
      sector           = sector,
      country_code     = iso3,
      group_label      = "region",
      countries_df     = countries_data
    )
    
    cat("\n=== DataFrame (Income Group) ===\n")
    print(df_ind_income)
    
    cat("\n=== DataFrame (Region) ===\n")
    print(df_ind_region)
    
    # Create both plots
    plot_income <- plot_indicator_bars_country_vs_single_group(
      data         = df_ind_income,
      subcategory  = sector,
      country_code = iso3,
      group_code   = "income_group",
      group_type   = "income",
      bar_width    = 0.70
    )
    
    plot_region <- plot_indicator_bars_country_vs_single_group(
      data         = df_ind_region,
      subcategory  = sector,
      country_code = iso3,
      group_code   = "region",
      group_type   = "region",
      bar_width    = 0.70
    )
    
    # Stack plots vertically
    gridExtra::grid.arrange(
      grobs = list(plot_income, plot_region),
      ncol  = 1,
      nrow  = 2
    )
  }, res = 96)
}