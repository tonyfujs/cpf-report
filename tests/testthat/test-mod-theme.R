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
