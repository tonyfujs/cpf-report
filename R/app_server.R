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

  # --- Fetch API response (income_group benchmark) ----------------------------
  api_data_income_r <- shiny::reactive({
    fetch_cpf_api_data(
      country_code = iso_r(),
      benchmark    = "income_group"
      # base_url default used
    )
  })

  # --- Dynamic UI for group choices in Indicators tab -------------------------
  # Parse the bar_chart columns to discover available "mean_pr_*" groups
  output$group_code_ui <- shiny::renderUI({
    api_data <- api_data_income_r()
    groups <- available_groups_from_api(api_data) # e.g., c("HIC","LMI","UMI","LIC","LCN")
    # Show income groups first, then others
    income_first <- intersect(c("HIC", "UMI", "LMI", "LIC"), groups)
    other_groups <- setdiff(groups, income_first)
    ordered <- c(income_first, other_groups)
    shiny::selectInput(
      inputId = "group_code",
      label   = "Comparison group:",
      choices = ordered,
      selected = if ("HIC" %in% ordered) "HIC" else ordered[[1]]
    )
  })

  # --- First tab: 2×2 sector grid of comparison bars --------------------------
  output$plot_sector_grid <- shiny::renderPlot({
    api_data <- api_data_income_r()
    iso3     <- iso_r()

    sectors <- c("Agriculture", "Climate change", "Environment", "Water")

    plots <- lapply(sectors, function(sec) {
      # This produces a 6-row input: HIC, UMI, LMI, LIC, LCN (if present), and <country>
      bar_input <- prep_bar_input_country_vs_groups(
        api_data         = api_data,
        sector           = sec,
        country_code     = iso3,
        include_groups   = c("HIC", "UMI", "LMI", "LIC", "LCN"),
        prefer_sector_means = TRUE
      )

      plot_bar_chart_comparison_against_groups(
        data         = bar_input,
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
        paste0(iso3, " vs Groups — Sector Means"),
        gp = grid::gpar(fontsize = 16, fontface = "bold")
      )
    )
  }, res = 96)

  # --- Second tab: side-by-side indicators for a chosen sector & group --------
  output$plot_indicators <- shiny::renderPlot({
    api_data   <- api_data_income_r()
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
    group_type <- if (group_code %in% c("HIC","UMI","LMI","LIC")) "income" else "region"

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