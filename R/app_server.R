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

  # --- Dynamic UI for group choices in Indicators tab -------------------------
  # Parse the bar_chart columns to discover available "mean_pr_*" groups
  # based on the selected benchmark type
  output$group_code_ui <- shiny::renderUI({
    benchmark <- input$benchmark_type %||% "income_group"
    
    api_data <- if (benchmark == "region") {
      api_data_region_r()
    } else {
      api_data_income_r()
    }
    
    groups <- available_groups_from_api(api_data)
    
    # For income_group benchmark, show standard income groups first
    if (benchmark == "income_group") {
      income_first <- intersect(c("HIC", "UMI", "LMI", "LIC"), groups)
      other_groups <- setdiff(groups, income_first)
      ordered <- c(income_first, other_groups)
      selected_default <- if ("HIC" %in% ordered) "HIC" else ordered[[1]]
    } else {
      # For region benchmark, just show all available region codes
      ordered <- sort(groups)
      selected_default <- ordered[[1]]
    }
    
    shiny::selectInput(
      inputId = "group_code",
      label   = "Comparison group:",
      choices = ordered,
      selected = selected_default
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

  # --- Second tab: side-by-side indicators for a chosen sector & group --------
  output$plot_indicators <- shiny::renderPlot({
    benchmark <- input$benchmark_type %||% "income_group"
    
    api_data <- if (benchmark == "region") {
      api_data_region_r()
    } else {
      api_data_income_r()
    }
    
    iso3       <- iso_r()
    sector     <- input$sector_ind %||% "Environment"
    group_code <- input$group_code %||% "HIC"

    # Build wide indicator table (indicator, <country>, <group>) from bar_chart
    df_ind <- prep_indicator_wide_country_vs_group(
      api_data         = api_data,
      sector           = sector,
      country_code     = iso3,
      group_code       = group_code,
      rescale_minus1_1 = TRUE   # use full [-1, 1] range in your plotting fn
    )

    # Subtitle label ("region" vs "income") for your plotting function
    group_type <- if (benchmark == "region") "region" else "income"

    # Your excel_plots.R function
    plot_indicator_bars_country_vs_single_group(
      data         = df_ind,
      subcategory  = sector,
      country_code = iso3,
      group_code   = group_code,
      group_type   = group_type,
      bar_width    = 0.70
    )
  }, res = 96)
}