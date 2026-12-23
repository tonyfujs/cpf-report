# Stands in for fetch_cpf_api_data(): serves fixtures and records its calls.
# With status = 404 it fails the way httr2 does when a theme has no data.
fake_fetch <- function(drop_sector = NULL, status = 200L) {
  calls <- new.env()
  calls$log <- list()
  fetch <- function(country_code, theme) {
    calls$log <- c(calls$log, list(c(country = country_code, theme = theme)))
    if (status == 404L) {
      stop(errorCondition(
        "HTTP 404 Not Found.",
        class = c("httr2_http_404", "httr2_http", "httr2_error")
      ))
    }
    fx_get_data(theme, drop_sector = drop_sector)
  }
  attr(fetch, "calls") <- calls
  fetch
}

theme_args <- function(theme_id = "infrastructure", fetch_data = fake_fetch()) {
  masters <- fx_masters()
  list(
    theme = masters$themes_master[[theme_id]],
    country_r = shiny::reactive("SEN"),
    countries = masters$countries,
    regions_master = masters$regions_master,
    income_group_codes = masters$income_group_codes,
    fetch_data = fetch_data
  )
}

test_that("sector_grid_ui() gives each sector a panel and a named button", {
  html <- as.character(sector_grid_ui(shiny::NS("infra"), c("Energy", "ICT and digital")))
  expect_match(html, 'id="infra-open_sector_2"', fixed = TRUE)
  expect_match(html, 'id="infra-sector_plot_1"', fixed = TRUE)
  expect_match(html, 'aria-label="View ICT and digital indicators"', fixed = TRUE)
})

test_that("the summary leads the sidebar and the legend follows the grid", {
  html <- as.character(theme_ui("infrastructure", fx_masters()$themes_master$infrastructure))
  summary <- regexpr('id="infrastructure-sector_summary_text"', html, fixed = TRUE)
  main <- regexpr('role="main"', html, fixed = TRUE)
  plots <- gregexpr('id="infrastructure-sector_plot_', html, fixed = TRUE)[[1]]
  legend <- regexpr('id="infrastructure-performance_legend_box"', html, fixed = TRUE)
  expect_gt(summary, 0)
  expect_gt(main, summary)
  expect_gt(legend, max(plots))
})

test_that("a pillar with several topics opens on the Topics view", {
  html <- as.character(theme_ui("infrastructure", fx_masters()$themes_master$infrastructure))
  expect_match(html, 'class="tab-pane active"[^>]*data-value="sectors"')
})

test_that("a pillar with one topic opens on the Indicators view", {
  theme <- fx_masters()$themes_master$infrastructure
  theme$sectors <- theme$sectors[1]
  html <- as.character(theme_ui("infrastructure", theme))
  expect_match(html, 'class="tab-pane active"[^>]*data-value="indicators"')
})

test_that("the UI calls a sector a topic", {
  html <- as.character(theme_ui("infrastructure", fx_masters()$themes_master$infrastructure))
  expect_match(html, '>Topics</a>', fixed = TRUE)
  expect_match(html, '>Topic</label>', fixed = TRUE)
  expect_no_match(html, "Sector")
})

test_that("the Distribution view follows the Indicators view, and Distribution 2 follows it", {
  html <- as.character(theme_ui("infrastructure", fx_masters()$themes_master$infrastructure))
  views <- regmatches(html, gregexpr('<a href="#tab-[^>]*data-value="[a-z0-9]+"', html))[[1]]
  expect_equal(
    sub('.*data-value="([a-z0-9]+)"', "\\1", views),
    c("sectors", "indicators", "distribution", "distribution2")
  )
  expect_match(html, 'id="infrastructure-plot_distribution"', fixed = TRUE)
  expect_match(html, 'data-value="distribution2">Distribution 2</a>', fixed = TRUE)
})

test_that("the topic selector shows on both the Indicators and Distribution views", {
  html <- as.character(theme_ui("infrastructure", fx_masters()$themes_master$infrastructure))
  selector <- regexpr('id="infrastructure-sector"', html, fixed = TRUE)
  conditions <- gregexpr('data-display-if="[^"]*"', html)[[1]]
  # The condition of the panel that holds the selector: the last one before it
  holder <- max(which(conditions < selector))
  expect_equal(
    regmatches(html, gregexpr('data-display-if="[^"]*"', html))[[1]][holder],
    'data-display-if="input.view != &#39;sectors&#39;"'
  )
})

test_that("the main panel fills the row beside the 3-column sidebar", {
  html <- as.character(theme_ui("infrastructure", fx_masters()$themes_master$infrastructure))
  expect_match(html, 'class="col-sm-9 main-panel"', fixed = TRUE)
})

test_that("the legend explains every bar colour", {
  shiny::testServer(theme_server, args = theme_args(), {
    html <- output$performance_legend_box$html
    fills <- c(
      cpf_palette$country_beat_none, cpf_palette$country_beat_one,
      cpf_palette$country_beat_both, cpf_palette$region, cpf_palette$income_group
    )
    for (fill in fills) expect_match(html, fill, fixed = TRUE)
    # Anchored: the info button's label carries methodology prose
    expect_match(html, "Region</li>", fixed = TRUE)
    expect_match(html, "Income groups</li>", fixed = TRUE)
  })
})

test_that("a theme fetches its own data and builds one bar set per sector", {
  fetch <- fake_fetch()
  shiny::testServer(theme_server, args = theme_args(fetch_data = fetch), {
    bars <- sector_bar_data_r()$bar_data
    expect_length(bars, 3)
    expect_true(all(vapply(bars, function(b) "SEN" %in% b$name, logical(1))))
    expect_equal(attr(fetch, "calls")$log, list(c(country = "SEN", theme = "infrastructure")))
  })
})

test_that("each panel reads its own sector's means, whatever the API's row order", {
  # The API sends Energy, ICT and digital, Water; the panels follow the list:
  # Energy, Water, ICT and digital
  fetch <- function(country_code, theme) {
    api_data <- fx_get_data(theme)
    api_data$percentile_rank_sector_mean$country_pr <- c(10, 20, 30)
    api_data
  }
  shiny::testServer(theme_server, args = theme_args(fetch_data = fetch), {
    country_bars <- vapply(
      sector_bar_data_r()$bar_data,
      function(b) b$value[b$is_country],
      numeric(1)
    )
    expect_equal(country_bars, c(0.1, 0.3, 0.2))
  })
})

test_that("every panel shares one x-axis range", {
  shiny::testServer(theme_server, args = theme_args(), {
    # Highest bar is HIC at 0.70; 20% headroom
    expect_equal(x_limits_r(), c(0, 0.84))
  })
})

test_that("the shared range keeps short bars and their value labels in view", {
  # Every bar at 10: 20% headroom alone would end the axis at 0.12, short of
  # the value labels, which sit 0.045 beyond their bars
  fetch <- function(country_code, theme) {
    api_data <- fx_get_data(theme)
    means <- api_data$percentile_rank_sector_mean
    means[grep("^mean_pr_|^country_pr$", names(means))] <- 10
    api_data$percentile_rank_sector_mean <- means
    api_data
  }
  shiny::testServer(theme_server, args = theme_args(fetch_data = fetch), {
    limits <- x_limits_r()
    expect_equal(limits, c(0, 0.3))
    p <- plot_bar_chart_comparison_against_groups(
      sector_bar_data_r()$bar_data[[1]],
      subcategory = "Energy",
      y_min = limits[[1]],
      y_max = limits[[2]]
    )
    expect_false(anyNA(ggplot2::layer_data(p, 2)$x)) # layer 2 is the value labels
  })
})

test_that("indicators follow the theme's list order, not the API's row order", {
  shiny::testServer(theme_server, args = theme_args(), {
    session$setInputs(sector = "Energy")
    d <- df_ind_unified()
    expect_equal(
      as.character(d$indicator_short),
      c("elec_access", "renewable_share", "clean_cooking")
    )
    expect_equal(levels(d$sub_category), c("Access", "Generation"))
  })
})

test_that("a sector without data blanks only its own panel", {
  args <- theme_args(fetch_data = fake_fetch(drop_sector = "Water"))
  shiny::testServer(theme_server, args = args, {
    expect_null(sector_bar_data_r()$bar_data[[2]])
    expect_error(output$sector_plot_2, "No Water data for this country")
    expect_match(output$sector_summary_text$html, "Senegal")
  })
})

test_that("a theme with no data for the country shows the empty state", {
  args <- theme_args(fetch_data = fake_fetch(status = 404L))
  shiny::testServer(theme_server, args = args, {
    expect_match(
      output$status$html,
      "No Infrastructure data is available for Senegal.",
      fixed = TRUE
    )
  })
})

test_that("a sector's button opens that sector in the Indicators view", {
  opened <- new.env()
  testthat::local_mocked_bindings(
    updateSelectInput = function(session, inputId, ..., selected = NULL) {
      opened$sector <- selected
    },
    updateTabsetPanel = function(session, inputId, selected = NULL) {
      opened$view <- selected
    },
    .package = "shiny"
  )
  shiny::testServer(theme_server, args = theme_args(), {
    session$setInputs(open_sector_2 = 1)
    expect_equal(opened$sector, "Water")
    expect_equal(opened$view, "indicators")
  })
})

test_that("peer distributions follow the theme's order and need no second request", {
  fetch <- fake_fetch()
  shiny::testServer(theme_server, args = theme_args(fetch_data = fetch), {
    session$setInputs(sector = "Energy")
    d <- peer_distribution_r()
    # Sub-categories in list order (Access, Generation), then indicators
    expect_equal(
      as.character(d$indicators$indicator_short),
      c("elec_access", "clean_cooking", "renewable_share")
    )
    expect_s3_class(output$plot_distribution, "json")
    expect_length(attr(fetch, "calls")$log, 1)
  })
})

test_that("the Distribution view says so when the API predates peer values", {
  fetch <- function(country_code, theme) fx_get_data(theme, peers = FALSE)
  shiny::testServer(theme_server, args = theme_args(fetch_data = fetch), {
    session$setInputs(sector = "Energy")
    expect_error(output$plot_distribution, "Peer distributions need a newer version of the API.")
    # The other views are unaffected
    expect_equal(nrow(df_ind_unified()), 3)
  })
})

test_that("a topic without peer values blanks only the Distribution view", {
  fetch <- function(country_code, theme) {
    api_data <- fx_get_data(theme)
    api_data$peer_values <- api_data$peer_values[
      api_data$peer_values$indicator_short != "safe_water",
    ]
    api_data
  }
  shiny::testServer(theme_server, args = theme_args(fetch_data = fetch), {
    session$setInputs(sector = "Water")
    expect_error(output$plot_distribution, "No Water data for this country")
    expect_equal(nrow(df_ind_unified()), 1)
  })
})

test_that("the highlight control and the legend sit in the sidebar, under the topic selector", {
  html <- as.character(theme_ui("infrastructure", fx_masters()$themes_master$infrastructure))
  at <- function(x) regexpr(x, html, fixed = TRUE)
  selector <- at('id="infrastructure-sector"')
  control <- at('id="infrastructure-peer_highlight"')
  legend <- at('id="infrastructure-distribution_legend"')
  expect_gt(control, selector)
  expect_gt(legend, control)
  # Everything else in the sidebar comes after them, and the chart after that
  expect_gt(at('id="infrastructure-toggle_data_drawer"'), legend)
  expect_gt(at('role="main"'), at('id="infrastructure-toggle_data_drawer"'))
})

test_that("the highlight control and the legend show on the Distribution view only", {
  html <- as.character(theme_ui("infrastructure", fx_masters()$themes_master$infrastructure))
  control <- regexpr('id="infrastructure-peer_highlight"', html, fixed = TRUE)
  conditions <- gregexpr('data-display-if="[^"]*"', html)[[1]]
  # The condition of the panel that holds the control: the last one before it
  holder <- max(which(conditions < control))
  expect_equal(
    regmatches(html, gregexpr('data-display-if="[^"]*"', html))[[1]][holder],
    'data-display-if="input.view == &#39;distribution&#39;"'
  )
})

test_that("one element holds both the highlight control and the chart it colours", {
  html <- as.character(theme_ui("infrastructure", fx_masters()$themes_master$infrastructure))
  # The highlight rules are scoped to this element (distribution_highlight_css())
  scope <- gregexpr('class="row highlight-scope"', html, fixed = TRUE)[[1]]
  expect_length(scope, 1)
  expect_gt(regexpr('id="infrastructure-peer_highlight"', html, fixed = TRUE), scope)
  expect_gt(regexpr('id="infrastructure-plot_distribution"', html, fixed = TRUE), scope)
})

test_that("the Distribution sidebar says what the legend does not", {
  html <- as.character(theme_ui("infrastructure", fx_masters()$themes_master$infrastructure))
  expect_match(html, "each indicator has its own scale", fixed = TRUE)
  expect_match(html, "averages of country values", fixed = TRUE)
  # The table writes each count as "(n=46)"
  expect_match(html, "the n beside each mean is the number of countries", fixed = TRUE)
  # The marks are explained by the legend, not by this text
  expect_no_match(html, "triangles under the strip", fixed = TRUE)
  # The first version's two strips and mean lines
  expect_no_match(html, "on one strip", fixed = TRUE)
  expect_no_match(html, "vertical lines", fixed = TRUE)
})

test_that("the legend names the country and every mark of the chart", {
  html <- as.character(distribution_legend_ui("Senegal", has_income_group = TRUE))
  for (entry in c(
    "Senegal",
    "Peer country",
    "Region mean",
    "Income-group mean",
    "World mean",
    "Senegal does better than the mean",
    "Senegal does worse"
  )) {
    expect_match(html, entry, fixed = TRUE)
  }
  # The marks are drawn in the chart's own colours
  expect_match(html, cpf_palette$country, fixed = TRUE)
  expect_match(html, cpf_palette$region, fixed = TRUE)
  expect_match(html, cpf_palette$income_group, fixed = TRUE)
})

test_that("the legend escapes the country's name", {
  html <- as.character(distribution_legend_ui("A <b>& B", has_income_group = TRUE))
  expect_match(html, "A &lt;b&gt;&amp; B", fixed = TRUE)
})

test_that("the legend leaves out the income-group mean when the country has none", {
  html <- as.character(distribution_legend_ui("Senegal", has_income_group = FALSE))
  expect_match(html, "Region mean", fixed = TRUE)
  expect_match(html, "World mean", fixed = TRUE)
  expect_no_match(html, "Income-group mean", fixed = TRUE)
})

# The values of the highlight control's radio buttons, in order
highlight_values <- function(html) {
  inputs <- regmatches(html, gregexpr('<input type="radio"[^>]*>', html))[[1]]
  sub('.*value="([a-z_]+)".*', "\\1", inputs)
}

test_that("the highlight control names the country's region and income group", {
  shiny::testServer(theme_server, args = theme_args(), {
    html <- as.character(output$peer_highlight$html)
    expect_equal(highlight_values(html), c("none", "region", "income_group", "both"))
    expect_match(html, "Sub-Saharan Africa", fixed = TRUE)
    expect_match(html, "Lower middle income", fixed = TRUE)
    expect_match(html, "In both", fixed = TRUE)
    # Nothing is highlighted until the reader asks: every peer is grey
    expect_match(html, 'value="none" checked', fixed = TRUE)
    expect_match(html, paste0("background-color: ", cpf_palette$peer), fixed = TRUE)
    # One choice per line: the sidebar is narrow
    expect_no_match(html, "radio-inline", fixed = TRUE)
  })
})

test_that("a country without an income-group classification is offered only its region", {
  args <- theme_args()
  args$countries$income_group_code[args$countries$country_code == "SEN"] <- "INX"
  shiny::testServer(theme_server, args = args, {
    html <- as.character(output$peer_highlight$html)
    expect_equal(highlight_values(html), c("none", "region"))
    expect_no_match(as.character(output$distribution_legend$html), "Income-group mean", fixed = TRUE)
  })
})

test_that("the sidebar legend names the selected country", {
  shiny::testServer(theme_server, args = theme_args(), {
    html <- as.character(output$distribution_legend$html)
    expect_match(html, "Senegal does better than the mean", fixed = TRUE)
    expect_match(html, "Income-group mean", fixed = TRUE)
  })
})

# --- Enlarged views of the Distribution chart ---------------------------------

test_that("the legend explains the button that shows a subset alone", {
  html <- as.character(distribution_legend_ui("Senegal", has_income_group = TRUE))
  expect_match(html, "Enlarge a sub-topic or an indicator", fixed = TRUE)
})

test_that("the Distribution sidebar says how to enlarge a subset and come back", {
  html <- as.character(theme_ui("infrastructure", fx_masters()$themes_master$infrastructure))
  expect_match(html, "round button", fixed = TRUE)
  expect_match(html, "Show all indicators", fixed = TRUE)
})

# Whether the Distribution chart has the button of one indicator, or the way back
chart_has <- function(chart, value) {
  grepl(paste0("data-focus='", value, "'"), chart, fixed = TRUE)
}

test_that("a click on a chart button shows that subset alone, and the way back restores the rest", {
  shiny::testServer(theme_server, args = theme_args(), {
    session$setInputs(sector = "Energy")
    expect_true(chart_has(output$plot_distribution, "indicator:renewable_share"))
    expect_false(chart_has(output$plot_distribution, "all"))

    # What the page's script sends for the button on the Access heading: its
    # indicators, in the theme's order
    expect_true(chart_has(output$plot_distribution, "group:elec_access,clean_cooking"))
    session$setInputs(focus = "group:elec_access,clean_cooking")
    expect_true(chart_has(output$plot_distribution, "indicator:elec_access"))
    expect_false(chart_has(output$plot_distribution, "indicator:renewable_share"))
    expect_true(chart_has(output$plot_distribution, "all"))

    session$setInputs(focus = "all")
    expect_true(chart_has(output$plot_distribution, "indicator:renewable_share"))
    expect_false(chart_has(output$plot_distribution, "all"))
  })
})

test_that("a new topic shows every indicator, also on coming back to the first topic", {
  shiny::testServer(theme_server, args = theme_args(), {
    session$setInputs(sector = "Energy")
    session$setInputs(focus = "indicator:elec_access")
    expect_true(chart_has(output$plot_distribution, "all"))
    session$setInputs(sector = "ICT and digital")
    expect_false(chart_has(output$plot_distribution, "all"))
    session$setInputs(sector = "Energy")
    expect_false(chart_has(output$plot_distribution, "all"))
    expect_true(chart_has(output$plot_distribution, "indicator:elec_access"))
  })
})

test_that("a new country keeps the enlarged subset", {
  args <- theme_args()
  country <- shiny::reactiveVal("SEN")
  args$country_r <- country
  shiny::testServer(theme_server, args = args, {
    session$setInputs(sector = "Energy")
    session$setInputs(focus = "group:clean_cooking")
    country("KEN")
    session$flushReact()
    expect_true(chart_has(output$plot_distribution, "all"))
    expect_false(chart_has(output$plot_distribution, "indicator:renewable_share"))
  })
})

test_that("a new country keeps the enlarged sub-topic when it lacks some of its indicators", {
  # Kenya has no value for elec_access, the first indicator of Access
  fetch <- function(country_code, theme) {
    api_data <- fx_get_data(theme)
    if (country_code == "KEN") {
      for (table in c("values", "percentile_rank", "peer_values")) {
        api_data[[table]] <- api_data[[table]][api_data[[table]]$indicator_short != "elec_access", ]
      }
    }
    api_data
  }
  args <- theme_args(fetch_data = fetch)
  country <- shiny::reactiveVal("SEN")
  args$country_r <- country
  shiny::testServer(theme_server, args = args, {
    session$setInputs(sector = "Energy")
    session$setInputs(focus = "group:elec_access,clean_cooking")
    expect_true(chart_has(output$plot_distribution, "indicator:elec_access"))
    country("KEN")
    session$flushReact()
    # Access alone, with the one indicator Kenya has: only the way back
    expect_true(chart_has(output$plot_distribution, "all"))
    chart <- as.character(output$plot_distribution)
    expect_no_match(chart, "data-focus='indicator:", fixed = TRUE)
    expect_no_match(chart, "data-focus='group:", fixed = TRUE)
  })
})

test_that("enlarging a subset fetches nothing", {
  fetch <- fake_fetch()
  shiny::testServer(theme_server, args = theme_args(fetch_data = fetch), {
    session$setInputs(sector = "Energy")
    invisible(output$plot_distribution)
    before <- length(attr(fetch, "calls")$log)
    session$setInputs(focus = "group:clean_cooking")
    invisible(output$plot_distribution)
    expect_equal(length(attr(fetch, "calls")$log), before)
  })
})

# --- Distribution 2: one card per indicator ------------------------------------

test_that("Distribution 2 holds its legend row above its cards", {
  html <- as.character(theme_ui("infrastructure", fx_masters()$themes_master$infrastructure))
  legend <- regexpr('id="infrastructure-lanes_legend"', html, fixed = TRUE)
  cards <- regexpr('id="infrastructure-lanes_cards"', html, fixed = TRUE)
  expect_gt(legend, regexpr('data-value="distribution2"', html, fixed = TRUE))
  expect_gt(cards, legend)
})

test_that("the Distribution 2 sidebar says what the lanes are", {
  html <- as.character(theme_ui("infrastructure", fx_masters()$themes_master$infrastructure))
  expect_match(html, 'data-display-if="input.view == &#39;distribution2&#39;"', fixed = TRUE)
  expect_match(html, "has a dot in both peer lanes", fixed = TRUE)
  expect_match(html, "the selected country included", fixed = TRUE)
})

# The headings and card titles of the Distribution 2 view, in page order
lanes_outline <- function(html) {
  html <- as.character(html)
  hits <- regmatches(
    html,
    gregexpr('<h4 class="lanes-subtopic">[^<]*</h4>|<span class="lanes-card-title">[^<]*</span>', html)
  )[[1]]
  sub("<[^>]*>([^<]*)<.*", "\\1", hits)
}

test_that("Distribution 2 draws one card per indicator, in the theme's order, under its sub-topics", {
  shiny::testServer(theme_server, args = theme_args(), {
    session$setInputs(sector = "Energy")
    html <- output$lanes_cards$html
    expect_equal(
      lanes_outline(html),
      c("Access", "Electricity access", "Clean cooking", "Generation", "Renewables")
    )
    # One chart per card, keyed by its position, each as tall as its lanes
    for (k in 1:3) {
      expect_match(as.character(html), paste0('id="', session$ns(paste0("lanes_plot_", k)), '"'), fixed = TRUE)
    }
    expect_no_match(as.character(html), "lanes_plot_4", fixed = TRUE)
    expect_match(as.character(html), "height:318px", fixed = TRUE)
    # The header gives the year and the full name
    expect_match(as.character(html), "\u00b7 2022", fixed = TRUE)
    expect_match(as.character(html), "Access to electricity", fixed = TRUE)
  })
})

test_that("a topic with one sub-topic has no headings", {
  shiny::testServer(theme_server, args = theme_args(), {
    session$setInputs(sector = "ICT and digital")
    expect_equal(lanes_outline(output$lanes_cards$html), c("Internet users", "Mobile broadband"))
  })
})

test_that("each card's chart draws its own indicator, and a slot past the last stays silent", {
  shiny::testServer(theme_server, args = theme_args(), {
    session$setInputs(sector = "Energy")
    # Senegal's own values: 28 for electricity access, 20 for clean cooking
    expect_match(as.character(output$lanes_plot_1), "28 \u00b7 2022", fixed = TRUE)
    expect_match(as.character(output$lanes_plot_2), "20 \u00b7 2022", fixed = TRUE)
    expect_error(output$lanes_plot_4, class = "shiny.silent.error")
  })
})

test_that("Distribution 2 says so when the API predates peer values", {
  fetch <- function(country_code, theme) fx_get_data(theme, peers = FALSE)
  shiny::testServer(theme_server, args = theme_args(fetch_data = fetch), {
    session$setInputs(sector = "Energy")
    expect_error(output$lanes_cards, "Peer distributions need a newer version of the API.")
  })
})

test_that("both distribution views read the theme's one request", {
  fetch <- fake_fetch()
  shiny::testServer(theme_server, args = theme_args(fetch_data = fetch), {
    session$setInputs(sector = "Energy")
    invisible(output$plot_distribution)
    invisible(output$lanes_cards)
    invisible(output$lanes_plot_1)
    session$setInputs(sector = "Water")
    invisible(output$lanes_cards)
    invisible(output$lanes_plot_1)
    expect_length(attr(fetch, "calls")$log, 1)
  })
})

test_that("the lanes legend names the country and its groups", {
  shiny::testServer(theme_server, args = theme_args(), {
    html <- as.character(output$lanes_legend$html)
    for (entry in c(
      "Senegal", "Sub-Saharan Africa peers", "Region mean",
      "Lower middle income peers", "Income-group mean", "World mean"
    )) {
      expect_match(html, entry, fixed = TRUE)
    }
    # Each mark in the chart's own colour
    for (fill in c(cpf_palette$country, cpf_palette$region, cpf_palette$income_group)) {
      expect_match(html, fill, fixed = TRUE)
    }
  })
})

test_that("the lanes legend escapes the names it is given", {
  html <- as.character(peer_lanes_legend_ui("A <b>& B", "R & S", "I & J", has_income_group = TRUE))
  expect_match(html, "A &lt;b&gt;&amp; B", fixed = TRUE)
  expect_match(html, "R &amp; S peers", fixed = TRUE)
})

test_that("a country without an income group gets four lanes and no income-group legend", {
  args <- theme_args()
  args$countries$income_group_code[args$countries$country_code == "SEN"] <- "INX"
  shiny::testServer(theme_server, args = args, {
    session$setInputs(sector = "Energy")
    expect_match(as.character(output$lanes_cards$html), "height:220px", fixed = TRUE)
    legend <- as.character(output$lanes_legend$html)
    expect_no_match(legend, "Income-group mean", fixed = TRUE)
    expect_no_match(legend, "Lower middle income", fixed = TRUE)
    # The chart leaves out the two lanes as well
    expect_no_match(as.character(output$lanes_plot_1), "Income-group peers", fixed = TRUE)
    # And each card's marks leave out the income-group mean
    cards <- as.character(output$lanes_cards$html)
    expect_length(gregexpr('class="lanes-verdict"', cards, fixed = TRUE)[[1]], 6)
    expect_no_match(cards, "income-group mean", fixed = TRUE)
  })
})

# --- Distribution 2: better or worse than each mean, beside the card's name ---

# One indicator and its three means: the country's 45.5 lies between them
verdict_input <- function(
  direction = "lower_is_better",
  country_value = 45.5,
  means = c(region = 65.11, income_group = 45.12, world = 32.93)
) {
  list(
    indicator = tibble::tibble(
      indicator_short = "diet",
      direction = direction,
      country_value = country_value
    ),
    means = tibble::tibble(
      indicator_short = "diet",
      kind = names(means),
      value = unname(means),
      n = 40L
    )
  )
}

verdict_html <- function(input = verdict_input(), country_name = "Senegal", ...) {
  as.character(peer_verdict_marks_ui(input$indicator, input$means, country_name, ...))
}

# What a card's marks hold, in page order: the marks, the triangles' fills
# and the pairs' tooltips
verdict_parts <- function(html) {
  capture <- function(pattern) {
    sub(pattern, "\\1", regmatches(html, gregexpr(pattern, html))[[1]])
  }
  list(
    marks = capture('aria-hidden="true">([^<]+)</span>'),
    fills = capture('<polygon[^>]* fill="([^"]+)"'),
    titles = capture('<span class="lanes-verdict" title="([^"]+)"')
  )
}

test_that("a card's marks compare the country with each mean, in the lanes' order", {
  lower <- verdict_parts(verdict_html())
  expect_equal(lower$marks, c("\u2713", "\u2717", "\u2717"))
  expect_equal(lower$fills, unname(.peer_means()$fills))

  higher <- verdict_parts(verdict_html(verdict_input(direction = "higher_is_better")))
  expect_equal(higher$marks, c("\u2717", "\u2713", "\u2713"))
})

test_that("the marks are the Distribution view's, in its colours", {
  html <- verdict_html()
  expect_match(html, paste0("color: ", cpf_palette$positive, ";"), fixed = TRUE)
  expect_match(html, paste0("color: ", cpf_palette$negative, ";"), fixed = TRUE)
})

test_that("each mark says in words what it compares, with both values", {
  html <- verdict_html()
  expect_equal(
    verdict_parts(html)$titles,
    c(
      "Senegal does better than the region mean (45.5 against 65.11)",
      "Senegal does worse than the income-group mean (45.5 against 45.12)",
      "Senegal does worse than the world mean (45.5 against 32.93)"
    )
  )
  # Read aloud as one sentence: the marks themselves are hidden from a screen reader
  expect_match(html, 'role="img"', fixed = TRUE)
  expect_match(
    html,
    paste0(
      'aria-label="Senegal does better than the region mean, does worse than the ',
      'income-group mean, does worse than the world mean"'
    ),
    fixed = TRUE
  )
})

test_that("a mean the API does not give has no mark", {
  input <- verdict_input(means = c(region = 65.11, world = 32.93))
  parts <- verdict_parts(verdict_html(input))
  expect_equal(parts$marks, c("\u2713", "\u2717"))
  expect_equal(parts$fills, unname(.peer_means()$fills[c("region", "world")]))
})

test_that("a country without an income group has no income-group mark", {
  parts <- verdict_parts(verdict_html(has_income_group = FALSE))
  expect_equal(parts$marks, c("\u2713", "\u2717"))
  expect_equal(parts$fills, unname(.peer_means()$fills[c("region", "world")]))
})

test_that("a value equal to a mean is marked as equal, not as better or worse", {
  input <- verdict_input(means = c(region = 45.5, income_group = 45.12, world = 32.93))
  html <- verdict_html(input)
  expect_equal(verdict_parts(html)$marks, c("=", "\u2717", "\u2717"))
  expect_match(html, "Senegal equals the region mean (45.5 against 45.5)", fixed = TRUE)
})

test_that("there are no marks without a country value, or without any mean", {
  expect_null(peer_verdict_marks_ui(
    verdict_input(country_value = NA_real_)$indicator,
    verdict_input()$means,
    "Senegal"
  ))
  expect_null(peer_verdict_marks_ui(
    verdict_input()$indicator,
    verdict_input()$means[0, ],
    "Senegal"
  ))
})

test_that("the marks escape the country's name", {
  html <- verdict_html(country_name = "A <b>& B")
  expect_match(html, "A &lt;b&gt;&amp; B does better than", fixed = TRUE)
  expect_no_match(html, "<b>", fixed = TRUE)
})

test_that("each card shows its marks after the name and year, before the long name", {
  shiny::testServer(theme_server, args = theme_args(), {
    session$setInputs(sector = "Energy")
    html <- as.character(output$lanes_cards$html)
    # One group of marks per card; Senegal is below every mean of the fixture
    expect_length(gregexpr('class="lanes-verdicts"', html, fixed = TRUE)[[1]], 3)
    expect_equal(verdict_parts(html)$marks, rep("\u2717", 9))
    expect_match(html, "Senegal does worse than the region mean (28 against 40)", fixed = TRUE)
    at <- function(x) regexpr(x, html, fixed = TRUE)
    expect_gt(at('class="lanes-verdicts"'), at("\u00b7 2022"))
    expect_gt(at("Access to electricity"), at('class="lanes-verdicts"'))
    # The marks now stand between the year and the long name
    expect_no_match(html, "\u2014", fixed = TRUE)
  })
})

test_that("the sidebar explains the marks, on the Distribution 2 view only", {
  html <- as.character(theme_ui("infrastructure", fx_masters()$themes_master$infrastructure))
  at <- function(x) regexpr(x, html, fixed = TRUE)
  legend <- at('id="infrastructure-lanes_verdict_legend"')
  expect_gt(legend, at('id="infrastructure-sector"'))
  expect_gt(at('id="infrastructure-toggle_data_drawer"'), legend)
  # The condition of the panel that holds it: the last one before it
  conditions <- gregexpr('data-display-if="[^"]*"', html)[[1]]
  expect_equal(
    regmatches(html, gregexpr('data-display-if="[^"]*"', html))[[1]][max(which(conditions < legend))],
    'data-display-if="input.view == &#39;distribution2&#39;"'
  )
  expect_match(html, "does better or worse than each mean", fixed = TRUE)
})

test_that("the marks' legend names the country, both marks and each mean's triangle", {
  html <- as.character(peer_verdict_legend_ui("Senegal", has_income_group = TRUE))
  for (entry in c(
    "Senegal does better than the mean", "Senegal does worse",
    "Region mean", "Income-group mean", "World mean"
  )) {
    expect_match(html, entry, fixed = TRUE)
  }
  parts <- verdict_parts(html)
  expect_equal(parts$marks, c("\u2713", "\u2717"))
  expect_equal(parts$fills, unname(.peer_means()$fills))
  # Which triangle a mark goes with
  expect_match(html, "goes with the triangle that follows it", fixed = TRUE)
})

test_that("the marks' legend leaves out the income-group mean when the country has none", {
  html <- as.character(peer_verdict_legend_ui("Senegal", has_income_group = FALSE))
  expect_no_match(html, "Income-group mean", fixed = TRUE)
  expect_equal(verdict_parts(html)$fills, unname(.peer_means()$fills[c("region", "world")]))
})

test_that("the marks' legend escapes the country's name", {
  html <- as.character(peer_verdict_legend_ui("A <b>& B", has_income_group = TRUE))
  expect_match(html, "A &lt;b&gt;&amp; B does better than the mean", fixed = TRUE)
})

test_that("the marks' legend follows the country, in the server", {
  shiny::testServer(theme_server, args = theme_args(), {
    expect_match(
      as.character(output$lanes_verdict_legend$html),
      "Senegal does better than the mean",
      fixed = TRUE
    )
  })
})
