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

  # --- Fetch API response (both income_group and region benchmarks) -----------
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

  # --- First tab: 2×2 sector grid of comparison bars --------------------------
  output$plot_sector_grid <- shiny::renderPlot({
    api_data_income <- api_data_income_r()
    api_data_region <- api_data_region_r()
    iso3     <- iso_r()

    sectors <- c("Agriculture", "Climate change", "Environment", "Water")

    plots <- lapply(sectors, function(sec) {
      # Combine income groups and region data
      # Income groups: HIC, UMI, LMI, LIC
      bar_input_income <- prep_bar_input_country_vs_groups(
        api_data         = api_data_income,
        sector           = sec,
        country_code     = iso3,
        include_groups   = c("HIC", "UMI", "LMI", "LIC"),
        prefer_sector_means = TRUE
      )
      
      # Region (usually one main region code)
      region_groups <- available_groups_from_api(api_data_region)
      bar_input_region <- if (length(region_groups) > 0) {
        prep_bar_input_country_vs_groups(
          api_data         = api_data_region,
          sector           = sec,
          country_code     = iso3,
          include_groups   = region_groups,
          prefer_sector_means = TRUE
        )
      } else {
        NULL
      }
      
      # Combine: remove country duplicate from one dataset, keep only groups
      bar_data <- bar_input_income %>%
        filter(!is_country) %>%
        bind_rows(
          if (!is.null(bar_input_region)) {
            bar_input_region %>% filter(!is_country)
          } else {
            NULL
          }
        ) %>%
        bind_rows(
          # Add country row back
          tibble::tibble(
            name       = iso3,
            value      = bar_input_income$value[bar_input_income$is_country],
            is_country = TRUE
          )
        )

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

  # --- Second tab: stacked indicators for income group and region -----------
  output$plot_indicators <- shiny::renderPlot({
    iso3       <- iso_r()
    sector     <- input$sector_ind %||% "Environment"

    # Get available groups from both benchmarks
    income_groups <- available_groups_from_api(api_data_income_r())
    region_groups <- available_groups_from_api(api_data_region_r())
    
    # Select default group for each benchmark
    income_group <- if ("HIC" %in% income_groups) "HIC" else income_groups[[1]]
    region_group <- region_groups[[1]]
    
    # Prepare data for both comparisons
    df_ind_income <- prep_indicator_wide_country_vs_group(
      api_data         = api_data_income_r(),
      sector           = sector,
      country_code     = iso3,
      group_code       = income_group,
      rescale_minus1_1 = TRUE
    )
    
    df_ind_region <- prep_indicator_wide_country_vs_group(
      api_data         = api_data_region_r(),
      sector           = sector,
      country_code     = iso3,
      group_code       = region_group,
      rescale_minus1_1 = TRUE
    )
    
    # Create both plots
    plot_income <- plot_indicator_bars_country_vs_single_group(
      data         = df_ind_income,
      subcategory  = sector,
      country_code = iso3,
      group_code   = income_group,
      group_type   = "income",
      bar_width    = 0.70
    )
    
    plot_region <- plot_indicator_bars_country_vs_single_group(
      data         = df_ind_region,
      subcategory  = sector,
      country_code = iso3,
      group_code   = region_group,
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