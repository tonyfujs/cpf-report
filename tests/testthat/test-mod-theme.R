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

test_that("the Distribution view follows the Indicators view", {
  html <- as.character(theme_ui("infrastructure", fx_masters()$themes_master$infrastructure))
  views <- regmatches(html, gregexpr('<a href="#tab-[^>]*data-value="[a-z]+"', html))[[1]]
  expect_equal(sub('.*data-value="([a-z]+)"', "\\1", views), c("sectors", "indicators", "distribution"))
  expect_match(html, 'id="infrastructure-plot_distribution"', fixed = TRUE)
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

test_that("the Distribution view has a highlight control above its chart", {
  html <- as.character(theme_ui("infrastructure", fx_masters()$themes_master$infrastructure))
  view <- regexpr('class="distribution-view"', html, fixed = TRUE)
  control <- regexpr('id="infrastructure-peer_highlight"', html, fixed = TRUE)
  chart <- regexpr('id="infrastructure-plot_distribution"', html, fixed = TRUE)
  expect_gt(view, 0)
  expect_gt(control, view)
  expect_gt(chart, control)
})

test_that("the Distribution sidebar describes one strip, its means and the highlight", {
  html <- as.character(theme_ui("infrastructure", fx_masters()$themes_master$infrastructure))
  expect_match(html, "in its income group, or in both", fixed = TRUE)
  expect_match(html, "Highlight peers", fixed = TRUE)
  # The first version's two strips and mean lines
  expect_no_match(html, "on one strip", fixed = TRUE)
  expect_no_match(html, "vertical lines", fixed = TRUE)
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
    # Nothing is highlighted until the reader asks
    expect_match(html, 'value="none" checked', fixed = TRUE)
  })
})

test_that("a country without an income-group classification is offered only its region", {
  args <- theme_args()
  args$countries$income_group_code[args$countries$country_code == "SEN"] <- "INX"
  shiny::testServer(theme_server, args = args, {
    html <- as.character(output$peer_highlight$html)
    expect_equal(highlight_values(html), c("none", "region"))
  })
})
