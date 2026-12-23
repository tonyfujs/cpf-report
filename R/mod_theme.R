# mod_theme.R — one theme's dashboard, as a Shiny module.
#
# theme_ui() / theme_server() hold everything that belongs to one theme: the
# sidebar, the Sectors, Indicators, Distribution and Distribution 2 sub-tabs, and the data drawer. The app
# creates one instance per theme, so each theme keeps its own sector, sub-tab
# and drawer state.
#
# Every output lives inside the theme's tab. Shiny suspends outputs in hidden
# tabs, so a theme calls /get_data only once its tab is shown. Keep it that
# way: no output outside the tab, and no observer that reads the data.

# One panel per sector: a header with the sector name and a button that opens
# its indicators, above its bar chart. Ids use the sector's position, because
# sector names are free text.
#' @keywords internal
sector_grid_ui <- function(ns, sectors) {
  shiny::div(
    class = "sector-grid",
    lapply(seq_along(sectors), function(i) {
      shiny::div(
        class = "sector-panel",
        shiny::div(
          class = "sector-panel-header",
          shiny::h4(sectors[[i]]),
          shiny::actionButton(
            ns(paste0("open_sector_", i)),
            label = "View indicators →",
            class = "sector-link",
            `aria-label` = paste("View", sectors[[i]], "indicators")
          )
        ),
        shinycssloaders::withSpinner(
          shiny::plotOutput(
            ns(paste0("sector_plot_", i)),
            height = "230px",
            click = ns(paste0("sector_click_", i))
          ),
          type = 8,
          color = cpf_palette$wb_blue_mid
        )
      )
    })
  )
}

# The pieces the legends are made of: a 14px inline SVG, a mean's triangle, a
# mark in its colour, and a row holding a mark and its text.
#' @keywords internal
.legend_shape <- function(...) {
  shiny::tags$svg(
    class = "legend-mark",
    width = 14,
    height = 14,
    viewBox = "0 0 14 14",
    `aria-hidden` = "true",
    ...
  )
}

#' @keywords internal
.legend_triangle <- function(fill) {
  .legend_shape(shiny::tags$polygon(
    points = "7,2 12.5,12 1.5,12",
    fill = fill,
    stroke = cpf_palette$wb_blue_dark,
    `stroke-width` = 1.2
  ))
}

#' @keywords internal
.legend_glyph <- function(text, colour) {
  shiny::span(
    class = "legend-mark",
    style = paste0("color: ", colour, ";"),
    `aria-hidden` = "true",
    text
  )
}

#' @keywords internal
.legend_entry <- function(mark, text) {
  shiny::div(class = "legend-row", mark, shiny::span(text))
}

# The Distribution view's legend, for the sidebar: one row per mark of the
# chart (plot_peer_distribution()), drawn as the chart draws it. A country
# without an income group has no income-group mean to explain.
#' @keywords internal
distribution_legend_ui <- function(country_name, has_income_group = TRUE) {
  means <- .peer_means()
  verdicts <- .peer_verdicts()
  kinds <- names(means$names)
  if (!has_income_group) {
    kinds <- setdiff(kinds, "income_group")
  }

  shiny::div(
    class = "distribution-legend",
    shiny::tags$label(class = "sidebar-label", "Legend"),
    .legend_entry(
      .legend_shape(shiny::tags$polygon(
        points = "7,1 13,7 7,13 1,7",
        fill = cpf_palette$country,
        stroke = cpf_palette$white
      )),
      country_name
    ),
    .legend_entry(
      .legend_shape(shiny::tags$circle(
        cx = 7,
        cy = 7,
        r = 4.5,
        fill = cpf_palette$peer,
        `fill-opacity` = 0.6,
        stroke = adjust_lightness(cpf_palette$peer, -0.2),
        `stroke-width` = 0.8
      )),
      "Peer country"
    ),
    lapply(kinds, function(kind) {
      .legend_entry(.legend_triangle(means$fills[[kind]]), means$names[[kind]])
    }),
    .legend_entry(
      .legend_glyph(verdicts$marks[["better"]], verdicts$colours[["better"]]),
      paste(country_name, "does better than the mean")
    ),
    .legend_entry(
      .legend_glyph(verdicts$marks[["worse"]], verdicts$colours[["worse"]]),
      paste(country_name, "does worse")
    ),
    # The chart's button: a two-headed diagonal arrow in a circle
    .legend_entry(
      .legend_shape(
        shiny::tags$circle(
          cx = 7,
          cy = 7,
          r = 6.5,
          fill = cpf_palette$neutral_light,
          stroke = cpf_palette$neutral_mid
        ),
        shiny::tags$path(
          d = "M4.5 9.5 L9.5 4.5 M6.5 4.5 H9.5 V7.5 M4.5 6.5 V9.5 H7.5",
          fill = "none",
          stroke = cpf_palette$wb_blue_dark
        )
      ),
      "Enlarge a sub-topic or an indicator"
    )
  )
}

# The Distribution 2 view's legend, one row above its cards: one entry per
# lane, its mark drawn as the chart (plot_peer_lanes()) draws it, named after
# the country's own groups. A country without an income group has no
# income-group lanes to explain.
#' @keywords internal
peer_lanes_legend_ui <- function(
  country_name,
  region_name,
  income_group_name,
  has_income_group = TRUE
) {
  dot <- function(fill) {
    .legend_shape(shiny::tags$circle(
      cx = 7,
      cy = 7,
      r = 4.5,
      fill = fill,
      stroke = adjust_lightness(fill, -0.25),
      `stroke-width` = 0.8
    ))
  }

  means <- .peer_means()
  shiny::div(
    class = "lanes-legend",
    .legend_entry(
      .legend_shape(shiny::tags$polygon(
        points = "7,1 13,7 7,13 1,7",
        fill = cpf_palette$country,
        stroke = cpf_palette$white
      )),
      country_name
    ),
    .legend_entry(dot(cpf_palette$region), paste(region_name, "peers")),
    .legend_entry(.legend_triangle(means$fills[["region"]]), means$names[["region"]]),
    if (has_income_group) {
      shiny::tagList(
        .legend_entry(dot(cpf_palette$income_group), paste(income_group_name, "peers")),
        .legend_entry(
          .legend_triangle(means$fills[["income_group"]]),
          means$names[["income_group"]]
        )
      )
    },
    .legend_entry(.legend_triangle(means$fills[["world"]]), means$names[["world"]])
  )
}

# The marks beside a Distribution 2 card's name: for each mean the API gives,
# whether the country does better or worse than it (.peer_verdict(), as in the
# Distribution view), then that mean's triangle, in the lanes' order. Hovering
# a pair gives both values, and a screen reader gets the group as one sentence.
# NULL when the country has no value or the indicator no mean.
#' @keywords internal
peer_verdict_marks_ui <- function(indicator, means, country_name, has_income_group = TRUE) {
  peer_means <- .peer_means()
  verdicts <- .peer_verdicts()
  kinds <- names(peer_means$names)
  if (!has_income_group) {
    kinds <- setdiff(kinds, "income_group")
  }
  means <- means[match(kinds, as.character(means$kind), nomatch = 0), , drop = FALSE]
  means$verdict <- .peer_verdict(indicator$country_value, means$value, indicator$direction)
  means <- means[!is.na(means$verdict), , drop = FALSE]
  if (!nrow(means)) {
    return(NULL)
  }

  sentences <- paste0(
    verdicts$words[means$verdict],
    " the ",
    tolower(peer_means$names[as.character(means$kind)])
  )
  values <- paste0(
    " (",
    .format_peer_value(indicator$country_value),
    " against ",
    .format_peer_value(means$value),
    ")"
  )
  shiny::span(
    class = "lanes-verdicts",
    role = "img",
    `aria-label` = paste(country_name, paste(sentences, collapse = ", ")),
    lapply(seq_len(nrow(means)), function(i) {
      shiny::span(
        class = "lanes-verdict",
        title = paste0(country_name, " ", sentences[i], values[i]),
        .legend_glyph(
          verdicts$marks[[means$verdict[i]]],
          verdicts$colours[[means$verdict[i]]]
        ),
        .legend_triangle(peer_means$fills[[as.character(means$kind[i])]])
      )
    })
  )
}

# The sidebar's legend for those marks, on the Distribution 2 view: what each
# mark says, and which mean each triangle stands for. A country without an
# income group has no income-group mean to explain.
#' @keywords internal
peer_verdict_legend_ui <- function(country_name, has_income_group = TRUE) {
  means <- .peer_means()
  verdicts <- .peer_verdicts()
  kinds <- names(means$names)
  if (!has_income_group) {
    kinds <- setdiff(kinds, "income_group")
  }

  shiny::div(
    class = "distribution-legend",
    shiny::tags$label(class = "sidebar-label", "Legend"),
    shiny::div(
      class = "help-text",
      "Each mark beside an indicator's name goes with the triangle that follows it."
    ),
    .legend_entry(
      .legend_glyph(verdicts$marks[["better"]], verdicts$colours[["better"]]),
      paste(country_name, "does better than the mean")
    ),
    .legend_entry(
      .legend_glyph(verdicts$marks[["worse"]], verdicts$colours[["worse"]]),
      paste(country_name, "does worse")
    ),
    lapply(kinds, function(kind) {
      .legend_entry(.legend_triangle(means$fills[[kind]]), means$names[[kind]])
    })
  )
}

#' Theme dashboard UI
#'
#' @param id Module id: the theme id.
#' @param theme One entry of `themes_master` (see [build_themes_master()]).
#' @return A [shiny::tagList()].
#' @keywords internal
theme_ui <- function(id, theme) {
  ns <- shiny::NS(id)

  shiny::tagList(
    shiny::sidebarLayout(
      shiny::sidebarPanel(
        width = 3,
        class = "sidebar",
        # Controls for the Indicators and Distribution views
        shiny::conditionalPanel(
          condition = "input.view != 'sectors'",
          ns = ns,
          shiny::tags$label(class = "sidebar-label", `for` = ns("sector"), "Topic"),
          shiny::selectInput(
            inputId = ns("sector"),
            label = NULL,
            choices = theme$sectors,
            selected = theme$sectors[[1]]
          ),
          shiny::helpText("Choose a topic to view its indicators."),
          # Distribution view: which peers to colour, then the chart's legend.
          # The page's CSS acts on the checked button
          # (distribution_highlight_css()), so the chart is not redrawn.
          shiny::conditionalPanel(
            condition = "input.view == 'distribution'",
            ns = ns,
            shiny::uiOutput(ns("peer_highlight")),
            shiny::uiOutput(ns("distribution_legend"))
          ),
          # Distribution 2 view: what the marks beside each indicator's name say
          shiny::conditionalPanel(
            condition = "input.view == 'distribution2'",
            ns = ns,
            shiny::uiOutput(ns("lanes_verdict_legend"))
          ),
          shiny::actionButton(
            inputId = ns("toggle_data_drawer"),
            label = "View Data",
            class = "btn btn-primary",
            style = "width: 100%;"
          )
        ),
        # Description section for the Sectors view, led by the takeaway.
        # The prose orients the reader to this view; the term list below it
        # carries the methodology, sourced from the published bundle.
        shiny::conditionalPanel(
          condition = "input.view == 'sectors'",
          ns = ns,
          shiny::uiOutput(ns("sector_summary_text")),
          shiny::tags$label(
            class = "sidebar-label",
            "About this view"
          ),
          shiny::div(
            class = "help-text",
            paste0(
              "The bars show scores for each ", theme$name, " topic for the selected country, ",
              "its regional group, and income groups. A higher score indicates better performance ",
              "and shows how the selected country compares with these groups. The scores are ",
              "calculated using a set of indicators for each topic."
            )
          ),
          ctx_term_list(
            keys = c(
              "score",
              "sector-average",
              "income-group-benchmark",
              "region-benchmark",
              "peer-comparison"
            ),
            labels = c(
              "What a score means",
              "How a topic bar is built",
              "The income-group bar",
              "The region bar",
              "Reading against peers"
            )
          ),
          ctx_doc_link()
        ),
        # Description section for the Indicators view
        shiny::conditionalPanel(
          condition = "input.view == 'indicators'",
          ns = ns,
          shiny::hr(),
          shiny::tags$label(
            class = "sidebar-label",
            "About this view"
          ),
          shiny::div(
            class = "help-text",
            "The bars show scores for each indicator for the selected country, its regional group, and income groups. Bar length is the score, so a longer bar is better performance. Indicators where a lower value is better are drawn downwards to set them apart — a long downward bar is still a good result."
          ),
          ctx_term_list(
            keys = c(
              "score",
              "direction",
              "reference-year",
              "coverage-window",
              "data-availability"
            ),
            labels = c(
              "What a score means",
              "Why some bars point down",
              "Which year is compared",
              "Rows marked >2010",
              "Missing indicators"
            )
          ),
          ctx_doc_link()
        ),
        # Description section for the Distribution view
        shiny::conditionalPanel(
          condition = "input.view == 'distribution'",
          ns = ns,
          shiny::hr(),
          shiny::tags$label(
            class = "sidebar-label",
            "About this view"
          ),
          shiny::div(
            class = "help-text",
            "Each strip shows one indicator's actual values, so each indicator has its own scale. The dots are the countries in the selected country's region, in its income group, or in both. The means are simple averages of country values, and the n beside each mean is the number of countries it covers. Hover a dot to name the country and find it under the other indicators, or a triangle to name the mean. The round button at the end of a sub-topic's or an indicator's line shows it alone, with taller strips; \"Show all indicators\" brings the others back."
          ),
          ctx_term_list(
            keys = c(
              "reference-year",
              "coverage-window",
              "data-availability",
              "direction"
            ),
            labels = c(
              "Which year is compared",
              "Indicators marked >2010",
              "Countries without a dot",
              "Which way is better"
            )
          ),
          ctx_doc_link()
        ),
        # Description section for the Distribution 2 view
        shiny::conditionalPanel(
          condition = "input.view == 'distribution2'",
          ns = ns,
          shiny::hr(),
          shiny::tags$label(
            class = "sidebar-label",
            "About this view"
          ),
          shiny::div(
            class = "help-text",
            "Each card shows one indicator's actual values on its own scale. Each lane holds one group: the selected country, the countries of its region and of its income group, and their means. A country in both groups has a dot in both peer lanes. The means are simple averages of country values, the selected country included. The marks beside an indicator's name say whether the selected country does better or worse than each mean, given which way is better. Hover a dot to name the country and find it in the other lane, or a triangle to see how many countries a mean covers."
          ),
          ctx_term_list(
            keys = c(
              "reference-year",
              "coverage-window",
              "data-availability",
              "direction"
            ),
            labels = c(
              "Which year is compared",
              "Indicators marked >2010",
              "Countries without a dot",
              "Which way is better"
            )
          ),
          ctx_doc_link()
        )
      ),
      # 9 columns, filling the row beside the 3-column sidebar (the default is 8)
      shiny::mainPanel(
        width = 9,
        class = "main-panel",
        # Empty state, shown when the theme has no data for the country
        shiny::uiOutput(ns("status")),
        shiny::tabsetPanel(
          id = ns("view"),
          # A pillar with one topic opens on its indicators: one panel would add nothing
          selected = if (length(theme$sectors) == 1) "indicators" else "sectors",
          shiny::tabPanel(
            "Topics",
            value = "sectors",
            shiny::div(
              class = "sectors-view",
              shiny::div(
                class = "sectors-main",
                style = paste0("min-width: ", PLOT_MIN_WIDTH_PX, "px;"),
                shiny::textOutput(ns("grid_title"), container = shiny::h3),
                sector_grid_ui(ns, theme$sectors),
                shiny::div(
                  class = "grid-footnote",
                  shiny::span("* Indicates the country's income group"),
                  shiny::span("Higher percentile →")
                ),
                # The colour key, below the charts so the top stays uncluttered
                shiny::uiOutput(ns("performance_legend_box"))
              )
            )
          ),
          shiny::tabPanel(
            "Indicators",
            value = "indicators",
            shiny::div(
              style = paste0(
                "min-width: ",
                PLOT_MIN_WIDTH_PX,
                "px; overflow-x: auto; overflow-y: clip; margin: 0px -12px; padding: 16px 12px;"
              ),
              shinycssloaders::withSpinner(
                ggiraph::girafeOutput(ns("plot_indicators"), height = "600px"),
                type = 8,
                color = cpf_palette$wb_blue_mid
              )
            )
          ),
          shiny::tabPanel(
            "Distribution",
            value = "distribution",
            shiny::div(
              style = paste0(
                "min-width: ",
                PLOT_MIN_WIDTH_PX,
                "px; overflow-x: auto; margin: 0px -12px; padding: 16px 12px;"
              ),
              # The chart's height follows its number of indicators
              shinycssloaders::withSpinner(
                ggiraph::girafeOutput(ns("plot_distribution"), height = NULL),
                type = 8,
                color = cpf_palette$wb_blue_mid
              )
            )
          ),
          # The same peers as the Distribution view, one card per indicator,
          # with a lane per group; the page scrolls through the cards
          shiny::tabPanel(
            "Distribution 2",
            value = "distribution2",
            shiny::div(
              style = paste0(
                "min-width: ",
                PLOT_MIN_WIDTH_PX,
                "px; overflow-x: auto; margin: 0px -12px; padding: 16px 12px;"
              ),
              shiny::uiOutput(ns("lanes_legend")),
              shinycssloaders::withSpinner(
                shiny::uiOutput(ns("lanes_cards")),
                type = 8,
                color = cpf_palette$wb_blue_mid
              )
            )
          )
        )
      )
    ) |>
      # The scope of the highlight rules (distribution_highlight_css()): the one
      # element that holds both the control, in the sidebar, and the chart
      htmltools::tagAppendAttributes(class = "highlight-scope"),
    # Slide-out drawer for the indicator values. It stays inside the theme's
    # tab, so it is hidden, and its table suspended, while another theme shows.
    shiny::div(
      id = ns("data_drawer"),
      class = "data-drawer",
      shiny::div(
        class = "drawer-header",
        shiny::h4(
          style = "margin: 0;",
          ctx_info("reference-year", label = "Indicator Values")
        ),
        shiny::actionButton(
          inputId = ns("close_data_drawer"),
          label = "×",
          class = "drawer-close-btn"
        )
      ),
      DT::DTOutput(ns("table_indicators"))
    )
  )
}

#' Theme dashboard server
#'
#' @param id Module id: the theme id.
#' @param theme One entry of `themes_master` (see [build_themes_master()]).
#' @param country_r Reactive returning the selected ISO3 code.
#' @param countries Countries master (`country_code`, `country_name`).
#' @param regions_master Regions master (`region_id`), used to colour region bars.
#' @param income_group_codes Income-group codes to show, in bar order.
#' @param fetch_data Function `(country_code, theme)` returning the `/get_data`
#'   response. Tests replace it.
#' @keywords internal
theme_server <- function(
  id,
  theme,
  country_r,
  countries,
  regions_master,
  income_group_codes,
  fetch_data = fetch_cpf_api_data
) {
  shiny::moduleServer(id, function(input, output, session) {
    country_name_r <- shiny::reactive({
      iso3 <- country_r()
      name <- countries$country_name[countries$country_code == iso3][1]
      if (is.na(name)) iso3 else name
    })

    # --- Data -----------------------------------------------------------------
    # NULL when the API has no data for this theme and country (HTTP 404).
    api_data_r <- shiny::reactive({
      tryCatch(
        fetch_data(country_r(), theme = theme$id),
        # A 422 (unknown theme: the API restarted with another theme list) is
        # deliberately not caught, so it shows as an error until the app restarts.
        httr2_http_404 = function(e) NULL
      )
    })

    # Stops the calling output quietly when there is no data; output$status
    # explains why.
    theme_data_r <- shiny::reactive({
      api_data <- api_data_r()
      shiny::validate(shiny::need(!is.null(api_data), message = FALSE))
      api_data
    })

    output$status <- shiny::renderUI({
      if (!is.null(api_data_r())) {
        return(NULL)
      }
      shiny::div(
        class = "empty-state",
        paste0("No ", theme$name, " data is available for ", country_name_r(), ".")
      )
    })

    # --- Sectors view ---------------------------------------------------------
    # One bar set per sector, in list order. NULL for a sector the API left
    # out because the country has no data in it.
    sector_bar_data_r <- shiny::reactive({
      api_data <- theme_data_r()
      iso3 <- country_r()

      all_groups <- available_groups_from_api(api_data)
      income_groups <- intersect(income_group_codes, all_groups)
      region_groups <- setdiff(all_groups, income_group_codes)

      sector_means <- tibble::as_tibble(
        api_data$percentile_rank_sector_mean %||% tibble::tibble()
      )
      sectors_present <- .norm_sector(sector_means$sector %||% character())

      bar_data <- lapply(theme$sectors, function(sec) {
        if (!.norm_sector(sec) %in% sectors_present) {
          return(NULL)
        }
        prep_bar_input_country_vs_groups(
          api_data = api_data,
          sector = sec,
          country_code = iso3,
          include_groups = c(income_groups, region_groups),
          prefer_sector_means = TRUE,
          performance_tier = .get_sector_performance_tier(api_data, sec)
        )
      })

      list(
        bar_data = bar_data,
        region_groups = region_groups,
        income_code = get_income_code_from_api(api_data)
      )
    })

    # Shared by every panel, so bars compare across sectors: 20% headroom above
    # the highest value, capped at 1. Never below 0.3: the scale drops what
    # falls outside it, and a value label sits 0.045 beyond its bar.
    x_limits_r <- shiny::reactive({
      values <- suppressWarnings(
        as.numeric(unlist(lapply(sector_bar_data_r()$bar_data, `[[`, "value")))
      )
      values <- values[is.finite(values)]
      c(0, if (length(values)) min(1, max(0.3, max(values) * 1.2)) else 1)
    })

    output$grid_title <- shiny::renderText({
      paste0(country_name_r(), " vs Income Groups & Region — Topic Averages")
    })

    lapply(seq_along(theme$sectors), function(i) {
      sector <- theme$sectors[[i]]

      output[[paste0("sector_plot_", i)]] <- shiny::renderPlot(
        {
          bdr <- sector_bar_data_r()
          bar_data <- bdr$bar_data[[i]]
          shiny::validate(
            shiny::need(!is.null(bar_data), paste("No", sector, "data for this country."))
          )
          limits <- x_limits_r()
          plot_bar_chart_comparison_against_groups(
            data = bar_data,
            subcategory = sector,
            country_name = country_r(),
            country_income_code = bdr$income_code %||% NA_character_,
            regions_master = regions_master,
            value_accuracy = 1,
            reorder = TRUE,
            y_min = limits[[1]],
            y_max = limits[[2]]
          ) +
            # The panel header already names the sector
            ggplot2::labs(title = NULL)
        },
        res = 96
      )

      open_sector <- function() {
        shiny::updateSelectInput(session, "sector", selected = sector)
        shiny::updateTabsetPanel(session, "view", selected = "indicators")
      }
      shiny::observeEvent(input[[paste0("open_sector_", i)]], open_sector())
      shiny::observeEvent(input[[paste0("sector_click_", i)]], open_sector())
    })

    output$sector_summary_text <- shiny::renderUI({
      bdr <- sector_bar_data_r()
      has_data <- !vapply(bdr$bar_data, is.null, logical(1))

      outperformance <- compute_sector_outperformance(
        bar_data_list = bdr$bar_data[has_data],
        sectors = theme$sectors[has_data],
        income_group_code = bdr$income_code %||% NA_character_,
        region_codes = bdr$region_groups
      )

      shiny::div(
        class = "sector-summary-box",
        shiny::tags$h5(
          class = "sector-summary-title",
          ctx_info("sector-average", label = "Performance summary")
        ),
        shiny::HTML(paste0(
          "<p>", format_sector_summary_html(country_name_r(), outperformance), "</p>"
        ))
      )
    })

    output$performance_legend_box <- shiny::renderUI({
      legend_html <- paste0(
        "<ul class='performance-legend-list'>",
        "<li><span class='legend-color' style='background-color: ", cpf_palette$country_beat_none, ";'></span>",
        "Country: does not outperform income group or region</li>",
        "<li><span class='legend-color' style='background-color: ", cpf_palette$country_beat_one, ";'></span>",
        "Country: outperforms income group or region</li>",
        "<li><span class='legend-color' style='background-color: ", cpf_palette$country_beat_both, ";'></span>",
        "Country: outperforms both income group and region</li>",
        "<li><span class='legend-color' style='background-color: ", cpf_palette$region, ";'></span>",
        "Region</li>",
        "<li><span class='legend-color' style='background-color: ", cpf_palette$income_group, ";'></span>",
        "Income groups</li>",
        "</ul>"
      )

      shiny::div(
        class = "performance-legend-box",
        # Titled so the info marker has somewhere to sit: this legend is where
        # "why is the country bar that colour?" actually gets asked.
        shiny::tags$h5(
          class = "sector-summary-title",
          ctx_info("peer-comparison", label = "Bar colours")
        ),
        shiny::HTML(legend_html)
      )
    })

    # --- Indicators view and data drawer ---------------------------------------
    selected_sector_r <- shiny::reactive({
      input$sector %||% theme$sectors[[1]]
    })

    # One table for the chart and the drawer: raw values and percentile ranks,
    # in the theme's list order.
    df_ind_unified <- shiny::reactive({
      sector <- selected_sector_r()
      d <- prep_indicator_wide_merged_three_groups(
        api_data = theme_data_r(),
        sector = sector,
        country_code = country_r()
      )
      shiny::validate(shiny::need(nrow(d) > 0, paste("No", sector, "data for this country.")))
      d |>
        apply_indicator_ordering(indicator_order = theme$indicators[[sector]]) |>
        apply_subcategory_ordering(subcategory_order = theme$sub_categories[[sector]])
    })

    output$plot_indicators <- ggiraph::renderGirafe({
      # clientData is not namespaced: the key carries the output's full id
      width_key <- paste0("output_", session$ns("plot_indicators"), "_width")
      plot_indicator_bars_three_groups(
        data = extract_data_for_plot(df_ind_unified()),
        subcategory = selected_sector_r(),
        country_code = country_r(),
        bar_width = 0.70,
        plot_width_px = session$clientData[[width_key]] %||% PLOT_MIN_WIDTH_PX,
        interactive = TRUE
      )
    })

    # --- Distribution view ------------------------------------------------------
    # Every peer country's value for the selected sector, in the theme's list
    # order. Reads the same response as the other views: no extra request.
    peer_distribution_r <- shiny::reactive({
      sector <- selected_sector_r()
      d <- prep_peer_distribution(
        api_data = theme_data_r(),
        sector = sector,
        country_code = country_r(),
        countries = countries
      )
      shiny::validate(
        shiny::need(!is.null(d), "Peer distributions need a newer version of the API.")
      )
      shiny::validate(
        shiny::need(nrow(d$indicators) > 0, paste("No", sector, "data for this country."))
      )
      d$indicators <- d$indicators |>
        apply_indicator_ordering(indicator_order = theme$indicators[[sector]]) |>
        apply_subcategory_ordering(subcategory_order = theme$sub_categories[[sector]]) |>
        dplyr::arrange(.data$sub_category, .data$indicator_short)
      d
    })

    # The "Highlight peers" buttons, named after the country's own groups. They
    # depend on the country alone: a new topic keeps the choice, a new country
    # renders them again, which returns them to None.
    output$peer_highlight <- shiny::renderUI({
      country <- countries[match(country_r(), countries$country_code), , drop = FALSE]
      swatch <- function(colour) {
        shiny::span(class = "peer-swatch", style = paste0("background-color: ", colour, ";"))
      }
      choices <- list(
        # The grey every peer has until a group is picked
        none = shiny::tagList(swatch(cpf_palette$peer), "None"),
        region = shiny::tagList(swatch(cpf_palette$region), country$region),
        income_group = shiny::tagList(swatch(cpf_palette$income_group), country$income_group),
        both = shiny::tagList(swatch(cpf_palette$peer_both), "In both")
      )
      # An unclassified country has no income-group peers
      if (!country$income_group_code %in% income_group_codes) {
        choices <- choices[c("none", "region")]
      }
      shiny::radioButtons(
        session$ns("highlight"),
        label = "Highlight peers",
        choiceNames = unname(choices),
        choiceValues = names(choices),
        selected = "none"
      )
    })

    # The chart's legend, under the buttons. It too depends on the country alone.
    output$distribution_legend <- shiny::renderUI({
      country <- countries[match(country_r(), countries$country_code), , drop = FALSE]
      distribution_legend_ui(
        country_name_r(),
        has_income_group = country$income_group_code %in% income_group_codes
      )
    })

    # What the chart shows: every indicator of the topic (NULL), or the sub-topic
    # or indicator whose button was clicked in the chart: the page's script
    # (distribution_focus_js()) puts that button's value in input$focus. A new
    # topic shows all of its indicators; a new country keeps the choice. These
    # observers read inputs only: one that read the theme's data would fetch it
    # at page load.
    focus_r <- shiny::reactiveVal(NULL)
    shiny::observeEvent(input$focus, focus_r(input$focus))
    shiny::observeEvent(input$sector, focus_r(NULL))

    output$plot_distribution <- ggiraph::renderGirafe({
      # The width is read once per draw, not depended on. This output has no fixed
      # height, so its spinner swaps it for a placeholder while it redraws; that
      # moves a scrollbar and changes the width, and depending on the width would
      # redraw forever. rescale = TRUE fits the chart to any later width.
      width_key <- paste0("output_", session$ns("plot_distribution"), "_width")
      plot_peer_distribution(
        data = peer_distribution_r(),
        subcategory = selected_sector_r(),
        country_name = country_name_r(),
        plot_width_px = shiny::isolate(session$clientData[[width_key]]) %||% PLOT_MIN_WIDTH_PX,
        interactive = TRUE,
        focus = focus_r()
      )
    })

    # --- Distribution 2 view ------------------------------------------------------
    # The same peers as the Distribution view (peer_distribution_r()), one card
    # per indicator. A country without an income group has no income-group
    # lanes; the card's output and its chart both take their height from
    # .peer_lanes(), so the two agree.
    has_income_group_r <- shiny::reactive({
      code <- countries$income_group_code[match(country_r(), countries$country_code)]
      isTRUE(code %in% income_group_codes)
    })

    # The legend row above the cards. It depends on the country alone.
    output$lanes_legend <- shiny::renderUI({
      country <- countries[match(country_r(), countries$country_code), , drop = FALSE]
      peer_lanes_legend_ui(
        country_name_r(),
        region_name = country$region,
        income_group_name = country$income_group,
        has_income_group = has_income_group_r()
      )
    })

    # The sidebar's legend for the marks beside each card's name. Like the row
    # above the cards, it depends on the country alone.
    output$lanes_verdict_legend <- shiny::renderUI({
      peer_verdict_legend_ui(country_name_r(), has_income_group = has_income_group_r())
    })

    # One card per indicator of the topic, in the theme's order: its header,
    # then its chart, the output lanes_plot_<k> for the k-th indicator. The
    # header gives the name and the year, then a mark per mean (better or
    # worse), then the long name. A sub-topic is named above the first card of
    # its group, when the topic has more than one, as in the Distribution view.
    output$lanes_cards <- shiny::renderUI({
      means <- peer_distribution_r()$means
      indicators <- peer_distribution_r()$indicators
      sub_topics <- dplyr::coalesce(as.character(indicators$sub_category), "Other")
      starts_group <- dplyr::n_distinct(sub_topics) > 1 &
        sub_topics != dplyr::lag(sub_topics, default = "")
      chart_height <- paste0(.peer_lanes(has_income_group_r())$chart_px, "px")
      shiny::tagList(lapply(seq_len(nrow(indicators)), function(k) {
        ind <- indicators[k, ]
        year <- as.character(ind$country_best_year)
        if (identical(year, ">2010")) {
          year <- ">2010 average"
        }
        shiny::tagList(
          if (starts_group[k]) shiny::h4(class = "lanes-subtopic", sub_topics[k]),
          shiny::div(
            class = "lanes-card",
            shiny::div(
              class = "lanes-card-header",
              shiny::span(class = "lanes-card-title", ind$indicator_label),
              shiny::span(class = "lanes-card-detail", paste0(" \u00b7 ", year)),
              peer_verdict_marks_ui(
                ind,
                means[as.character(means$indicator_short) == as.character(ind$indicator_short), ],
                country_name_r(),
                has_income_group = has_income_group_r()
              ),
              if (!identical(ind$indicator_full, ind$indicator_label)) {
                shiny::span(class = "lanes-card-detail lanes-card-full", ind$indicator_full)
              }
            ),
            shinycssloaders::withSpinner(
              ggiraph::girafeOutput(session$ns(paste0("lanes_plot_", k)), height = chart_height),
              type = 8,
              color = cpf_palette$wb_blue_mid
            )
          )
        )
      }))
    })

    # The cards' charts: one output per position, registered once for as many
    # indicators as the theme has. Slot k draws the k-th indicator of the topic
    # shown; one past the last stays silent. An output the page does not hold
    # never runs, so only the cards shown are drawn.
    lapply(seq_along(unlist(theme$indicators)), function(k) {
      id <- paste0("lanes_plot_", k)
      output[[id]] <- ggiraph::renderGirafe({
        d <- peer_distribution_r()
        shiny::req(k <= nrow(d$indicators))
        ind <- as.character(d$indicators$indicator_short[k])
        one <- lapply(d, function(t) t[as.character(t$indicator_short) == ind, , drop = FALSE])
        # The chart's height is fixed, so it may follow its width
        width_key <- paste0("output_", session$ns(id), "_width")
        plot_peer_lanes(
          data = one,
          country_name = country_name_r(),
          plot_width_px = session$clientData[[width_key]] %||% PLOT_MIN_WIDTH_PX,
          has_income_group = has_income_group_r(),
          interactive = TRUE
        )
      })
    })

    output$table_indicators <- DT::renderDT(
      {
        df_ind_table <- extract_data_for_table(df_ind_unified())

        # Attach the Data360 indicator id so the renderer can link each name
        if (!is.null(theme$indicator_ids)) {
          df_ind_table <- df_ind_table |>
            dplyr::mutate(indicator_short = as.character(.data$indicator_short)) |>
            dplyr::left_join(theme$indicator_ids, by = "indicator_short")
        }

        render_indicator_table_three_groups(df_ind_table, plot_width_px = 400)
      }
    )

    drawer_open <- shiny::reactiveVal(FALSE)

    shiny::observeEvent(input$toggle_data_drawer, {
      # shinyjs namespaces the id itself inside a module
      if (drawer_open()) {
        shinyjs::removeClass(id = "data_drawer", class = "open")
      } else {
        shinyjs::addClass(id = "data_drawer", class = "open")
      }
      drawer_open(!drawer_open())
    })

    shiny::observeEvent(input$close_data_drawer, {
      shinyjs::removeClass(id = "data_drawer", class = "open")
      drawer_open(FALSE)
    })
  })
}
