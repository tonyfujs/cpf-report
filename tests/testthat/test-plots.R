bar_input <- tibble::tibble(
  name = c("HIC", "UMC", "LCN", "SEN"),
  value = c(0.62, 0.48, 0.45, 0.57),
  is_country = c(FALSE, FALSE, FALSE, TRUE),
  fill_color = c(NA, NA, NA, cpf_palette$country_beat_one)
)

indicator_input <- tibble::tibble(
  indicator = c("Electricity access", "Renewables"),
  direction = "higher_is_better",
  country = c(0.8, 0.4),
  income_group = c(0.6, 0.5),
  income_group_code = "LMC",
  region = c(0.5, 0.3),
  region_code = "SSF",
  sub_category = c("Access", "Generation")
)

# Every fill a built plot uses, across all of its layers
plot_fills <- function(p) {
  unlist(lapply(ggplot2::ggplot_build(p)$data, `[[`, "fill"))
}

test_that("a sector bar chart keeps its label as the title", {
  p <- plot_bar_chart_comparison_against_groups(bar_input, subcategory = "ICT and digital")
  expect_equal(ggplot2::get_labs(p)$title, "ICT and digital")
})

test_that("a sector bar chart fills income-group bars with the income-group colour", {
  p <- plot_bar_chart_comparison_against_groups(
    bar_input,
    subcategory = "ICT and digital",
    regions_master = tibble::tibble(region_id = "LCN")
  )
  fills <- ggplot2::layer_data(p, 1)$fill # layer 1 is the bars
  expect_equal(sum(fills == cpf_palette$income_group), 2)
  expect_true(cpf_palette$region %in% fills)
  expect_true(cpf_palette$country_beat_one %in% fills)
})

test_that("the indicator chart keeps the sector label and the income-group colour", {
  p <- plot_indicator_bars_three_groups(
    indicator_input,
    subcategory = "ICT and digital",
    country_code = "SEN",
    interactive = FALSE
  )
  expect_match(ggplot2::get_labs(p)$title, "^ICT and digital Indicators")
  expect_true(cpf_palette$income_group %in% plot_fills(p))
})

peer_input <- function(api_data = fx_get_data("infrastructure")) {
  prep_peer_distribution(api_data, "Energy", "SEN", fx_masters()$countries)
}

test_that("the distribution chart has one panel per indicator, in row order", {
  d <- peer_input()
  d$indicators <- d$indicators[c(3, 1, 2), ]
  p <- plot_peer_distribution(d, "Energy", "Senegal", interactive = FALSE)
  built <- ggplot2::ggplot_build(p)
  expect_equal(
    as.character(built$layout$layout$indicator_short),
    as.character(d$indicators$indicator_short)
  )
  expect_match(ggplot2::get_labs(p)$title, "^Energy \u2014 Senegal")
})

# Every value a layer of the built chart gives one aesthetic
peer_plot_aes <- function(api_data = fx_get_data("infrastructure"), aes = "label") {
  p <- plot_peer_distribution(peer_input(api_data), "Energy", "Senegal", interactive = FALSE)
  unlist(lapply(ggplot2::ggplot_build(p)$data, `[[`, aes))
}

test_that("the distribution chart draws every peer once, in grey, and the country in its colour", {
  d <- peer_input()
  p <- plot_peer_distribution(d, "Energy", "Senegal", interactive = FALSE)
  layers <- ggplot2::ggplot_build(p)$data
  points <- dplyr::bind_rows(layers[vapply(layers, function(l) "shape" %in% names(l), logical(1))])
  peers <- points[points$shape == 21, ]
  expect_equal(nrow(peers), sum(!d$dots$is_selected))
  expect_equal(unique(peers$fill), cpf_palette$peer)
  # The country's diamond: once in each strip, once in each table
  country <- points[points$shape == 23, ]
  expect_equal(nrow(country), 2 * nrow(d$indicators))
  expect_equal(unique(country$fill), cpf_palette$country)
})

test_that("the table names each mean with its count and value, and the country with its value", {
  labels <- peer_plot_aes()
  # The count follows the name as "(n=3)", a label of its own: it is set in grey
  expect_true(all(
    c(
      "Region mean",
      "Income-group mean",
      "World mean",
      "(n=3)",
      "(n=5)",
      "45"
    ) %in% labels
  ))
  # The word is not repeated on every row
  expect_false(any(grepl("[0-9] countr", labels)))
  # elec_access is 28 for the country. Like 45, it is not an axis tick.
  expect_true(all(c("Senegal", "28") %in% labels))
})

# A text's width in pixels, in the font the chart is drawn with. Measured large
# and scaled down: at 96 dpi each letter is rounded to a pixel.
peer_text_px <- function(x, size, weight = "normal") {
  systemfonts::string_width(
    x,
    family = ggiraph::validated_fonts()$sans, weight = weight, size = size, res = 96 * 64
  ) / 64
}

# The table's lines in the built chart, one row each: a mean's or the country's
# name and where it starts, then what follows it on the line. The values are the
# only right-aligned texts of these lines.
peer_table_rows <- function(d, plot_width_px = 750, country_name = "Senegal") {
  p <- plot_peer_distribution(
    d, "Energy", country_name,
    plot_width_px = plot_width_px, interactive = FALSE
  )
  layers <- ggplot2::ggplot_build(p)$data
  layers <- layers[vapply(layers, function(l) "label" %in% names(l), logical(1))]
  texts <- dplyr::bind_rows(lapply(layers, function(l) {
    l[intersect(c("PANEL", "x", "y", "label", "hjust"), names(l))]
  }))
  on_line <- function(rows, suffix) {
    stats::setNames(
      rows[c("PANEL", "y", "x", "label")],
      c("PANEL", "y", paste0(c("x", "label"), suffix))
    )
  }
  mean_names <- c("Region mean", "Income-group mean", "World mean")
  texts[texts$label %in% c(mean_names, country_name), c("PANEL", "y", "x", "label")] |>
    dplyr::left_join(
      on_line(texts[startsWith(texts$label, "(n="), ], "_count"),
      by = c("PANEL", "y")
    ) |>
    dplyr::left_join(on_line(texts[texts$hjust %in% 1, ], "_value"), by = c("PANEL", "y"))
}

test_that("each count starts 4px after its own mean's name", {
  rows <- peer_table_rows(peer_input())
  rows <- rows[rows$label != "Senegal", ]
  expect_equal(nrow(rows), 9) # three means for each of three indicators
  expect_equal(rows$x_count - rows$x, peer_text_px(rows$label, 9) + 4)
  # The names differ in width, so the counts do not start in one column
  expect_length(unique(round(rows$x_count)), 3)
})

test_that("an indicator the API gives no mean for still draws, also alone", {
  d <- peer_input()
  first <- as.character(d$indicators$indicator_short[1])
  d$means <- d$means[d$means$indicator_short != first, ]
  p <- plot_peer_distribution(d, "Energy", "Senegal", interactive = FALSE)
  expect_equal(sum(startsWith(unlist(lapply(ggplot2::ggplot_build(p)$data, `[[`, "label")), "(n=")), 6)
  # Shown alone, the chart has no mean at all, so no name to measure
  p <- plot_peer_distribution(
    d, "Energy", "Senegal",
    interactive = FALSE, focus = paste0("indicator:", first)
  )
  labels <- unlist(lapply(ggplot2::ggplot_build(p)$data, `[[`, "label"))
  expect_true("Senegal" %in% labels)
  expect_false(any(startsWith(labels, "(n=")))
})

test_that("a mean covering one country says so in the singular, in its tooltip", {
  d <- peer_input()
  d$means$n[d$means$kind == "region"] <- 1
  p <- plot_peer_distribution(d, "Energy", "Senegal", interactive = FALSE)
  built <- ggplot2::ggplot_build(p)$data
  tooltips <- unlist(lapply(built, `[[`, "tooltip"))
  expect_true(any(endsWith(tooltips, "\u00b7 1 country")))
  expect_false(any(grepl(" 1 countries", tooltips, fixed = TRUE)))
  expect_true("(n=1)" %in% unlist(lapply(built, `[[`, "label")))
})

test_that("the table is 276px wide for ordinary values, and wider for a long one", {
  # The names start 55px into the table, and the panel is the chart less 14px a side
  name_x <- function(d) unique(peer_table_rows(d, 750)$x)
  d <- peer_input()
  expect_equal(name_x(d), 750 - 28 - 276 + 55)
  d$means$value[d$means$kind == "world"] <- 3019010
  expect_lt(name_x(d), 750 - 28 - 276 + 55 - 10)
})

test_that("no count reaches its value, with the largest groups and a value in the millions", {
  d <- peer_input()
  d$means$n <- unname(c(region = 58, income_group = 187, world = 218)[as.character(d$means$kind)])
  d$means$value[d$means$kind == "world"] <- 36405834
  rows <- peer_table_rows(d, 600)
  rows <- rows[rows$label != "Senegal", ]
  expect_true(all(c("(n=58)", "(n=187)", "(n=218)", "36,405,834") %in% unlist(rows)))
  count_end <- rows$x_count + peer_text_px(rows$label_count, 8.5)
  value_start <- rows$x_value - peer_text_px(rows$label_value, 9)
  expect_true(all(value_start - count_end >= 20))
})

test_that("the longest country name stops short of the country's value", {
  # The widest of the API's names once cut to 28 characters
  somalia <- "Somalia, Federal Republic of"
  d <- peer_input()
  d$indicators$country_value <- 36405834
  rows <- peer_table_rows(d, 600, country_name = somalia)
  rows <- rows[rows$label == somalia, ]
  expect_equal(nrow(rows), 3)
  name_end <- rows$x + peer_text_px(rows$label, 9, "bold")
  value_start <- rows$x_value - peer_text_px(rows$label_value, 9, "bold")
  expect_true(all(value_start - name_end >= 10))
})

test_that("the mean markers have a dark outline, and the world mean is dark", {
  p <- plot_peer_distribution(peer_input(), "Energy", "Senegal", interactive = FALSE)
  layers <- ggplot2::ggplot_build(p)$data
  points <- dplyr::bind_rows(layers[vapply(layers, function(l) "shape" %in% names(l), logical(1))])
  means <- points[points$shape == 24, ]
  expect_setequal(
    unique(means$fill),
    c(cpf_palette$region, cpf_palette$income_group, cpf_palette$wb_blue_dark)
  )
  expect_equal(unique(means$colour), cpf_palette$wb_blue_dark)
})

test_that("hovering a mean names it, with its value and its count", {
  tooltips <- peer_plot_aes(aes = "tooltip")
  expect_true(all(
    c(
      "<b>Region mean</b><br>40 \u00b7 3 countries",
      "<b>Income-group mean</b><br>45 \u00b7 3 countries",
      "<b>World mean</b><br>50 \u00b7 5 countries"
    ) %in% tooltips
  ))
})

test_that("hovering a mean marks no country: its marker has a tooltip and no id", {
  g <- plot_peer_distribution(peer_input(), "Energy", "Senegal")
  polygons <- regmatches(g$x$html, gregexpr("<polygon[^>]*>", g$x$html))[[1]]
  means <- polygons[grepl("Region mean", polygons, fixed = TRUE)]
  expect_length(means, 3) # one per indicator
  expect_false(any(grepl("data-id", means, fixed = TRUE)))
})

test_that("each mean row carries only a mark saying whether the country does better", {
  # Higher is better, and the country (20, 28, 36) is below every mean (40, 45, 50)
  labels <- peer_plot_aes()
  expect_equal(sum(labels == "\u2717"), 9)
  expect_false("\u2713" %in% labels)
  expect_false(any(grepl("better than|worse than", labels)))

  lower <- fx_get_data("infrastructure")
  lower$values$direction <- "lower_is_better"
  labels <- peer_plot_aes(lower)
  expect_equal(sum(labels == "\u2713"), 9)
  expect_false("\u2717" %in% labels)

  equal <- fx_get_data("infrastructure")
  equal$values$group_mean_region <- equal$values$country_value
  labels <- peer_plot_aes(equal)
  expect_equal(sum(labels == "="), 3)
  expect_equal(sum(labels == "\u2717"), 6)
})

test_that("the verdict follows the indicator's direction, and is NA without both values", {
  expect_equal(.peer_verdict(30, 20, "higher_is_better"), "better")
  expect_equal(.peer_verdict(10, 20, "higher_is_better"), "worse")
  expect_equal(.peer_verdict(10, 20, "lower_is_better"), "better")
  expect_equal(.peer_verdict(30, 20, "lower_is_better"), "worse")
  expect_equal(.peer_verdict(20, 20, "lower_is_better"), "equal")
  expect_equal(.peer_verdict(NA, 20, "higher_is_better"), NA_character_)
  expect_equal(.peer_verdict(20, NA, "higher_is_better"), NA_character_)
  # One value per mean, as the charts call it
  expect_equal(
    .peer_verdict(c(5, 5, 5), c(4, 5, 6), "higher_is_better"),
    c("better", "equal", "worse")
  )
})

test_that("each verdict has a mark, a colour from the palette and a wording", {
  verdicts <- .peer_verdicts()
  expect_equal(verdicts$marks, c(better = "\u2713", worse = "\u2717", equal = "="))
  expect_equal(
    verdicts$colours,
    c(
      better = cpf_palette$positive,
      worse = cpf_palette$negative,
      equal = cpf_palette$neutral_dark
    )
  )
  expect_named(verdicts$words, c("better", "worse", "equal"))
})

test_that("the chart carries one key line, under it, and none above", {
  p <- plot_peer_distribution(peer_input(), "Energy", "Senegal", interactive = FALSE)
  # The legend is in the sidebar. This line is for an image of the chart alone.
  expect_null(ggplot2::get_labs(p)$subtitle)
  key <- ggplot2::get_labs(p)$caption
  expect_match(key, "Peer country", fixed = TRUE)
  expect_match(key, "Does better than the mean", fixed = TRUE)
  expect_match(key, "Does worse", fixed = TRUE)
})

# The fixture's Energy sector: two Access indicators, then one Generation
test_that("each sub-topic is named once, in capitals, over the first panel of its group", {
  d <- peer_input()
  # A factor, as the app's ordering makes it
  d$indicators$sub_category <- factor(d$indicators$sub_category, levels = c("Generation", "Access"))
  p <- plot_peer_distribution(d, "Energy", "Senegal", interactive = FALSE)
  layers <- ggplot2::ggplot_build(p)$data
  headings <- layers[vapply(layers, function(l) "ACCESS" %in% l$label, logical(1))][[1]]
  expect_equal(headings$label, c("ACCESS", "GENERATION"))
  expect_equal(as.integer(headings$PANEL), c(1, 3))
  expect_equal(unique(headings$fontface), "bold")
})

test_that("an indicator's header gives its name and year, and leaves the sub-topic to the heading", {
  labels <- peer_plot_aes()
  header <- labels[grepl("Renewables", labels, fixed = TRUE)]
  expect_length(header, 1)
  expect_match(header, "2022", fixed = TRUE)
  expect_no_match(header, "Generation", fixed = TRUE)
})

test_that("an indicator without a sub-topic is headed Other, beside named sub-topics", {
  d <- peer_input()
  d$indicators$sub_category[3] <- NA
  p <- plot_peer_distribution(d, "Energy", "Senegal", interactive = FALSE)
  labels <- unlist(lapply(ggplot2::ggplot_build(p)$data, `[[`, "label"))
  expect_true(all(c("ACCESS", "OTHER") %in% labels))
})

# Each panel's height in pixels, and the top of its y scale
peer_panel_heights <- function(p) {
  list(
    px = as.numeric(p$theme$panel.heights) / 0.75, # a CSS pixel is 0.75pt
    y_max = vapply(
      ggplot2::ggplot_build(p)$layout$panel_params,
      function(panel) panel$y.range[2],
      numeric(1)
    )
  )
}

test_that("a panel that opens a group is 26px taller, and a unit is a pixel in every panel", {
  p <- plot_peer_distribution(peer_input(), "Energy", "Senegal", interactive = FALSE)
  heights <- peer_panel_heights(p)
  expect_equal(heights$px - heights$px[2], c(26, 0, 26))
  # Each y scale ends at its own panel's height: positions stay screen distances
  expect_equal(heights$y_max, heights$px)
})

test_that("the rule that opens a group is dark and thicker; the others stay thin and grey", {
  p <- plot_peer_distribution(peer_input(), "Energy", "Senegal", interactive = FALSE)
  layers <- ggplot2::ggplot_build(p)$data
  is_rule <- vapply(
    layers,
    function(l) "xend" %in% names(l) && all(l$x == 0) && all(l$y == l$yend),
    logical(1)
  )
  expect_equal(sum(is_rule), 1)
  rules <- layers[is_rule][[1]]
  expect_equal(
    rules$colour,
    c(cpf_palette$wb_blue_dark, cpf_palette$neutral_mid, cpf_palette$wb_blue_dark)
  )
  expect_gt(rules$linewidth[1], rules$linewidth[2])
  expect_equal(rules$linewidth[1], rules$linewidth[3])
})

test_that("a sector with one sub-topic has no heading, and panels of one height", {
  d <- peer_input()
  d$indicators$sub_category <- "Energy"
  p <- plot_peer_distribution(d, "Energy", "Senegal", interactive = FALSE)
  labels <- unlist(lapply(ggplot2::ggplot_build(p)$data, `[[`, "label"))
  expect_false("ENERGY" %in% labels)
  heights <- peer_panel_heights(p)
  expect_length(unique(heights$px), 1)
  expect_equal(heights$y_max, heights$px)
})

test_that("the chart is taller by the room its headings take", {
  # In pixels, at the default width of 750
  chart_height <- function(d) 750 / plot_peer_distribution(d, "Energy", "Senegal")$x$ratio
  d <- peer_input()
  grouped <- chart_height(d)
  d$indicators$sub_category <- "Energy"
  expect_equal(grouped - chart_height(d), 2 * 26)
})

# --- Enlarged views: one sub-topic or one indicator alone ---------------------

# The fixture's Energy sector with a focus, as a static chart
peer_focus_plot <- function(focus, d = peer_input()) {
  plot_peer_distribution(d, "Energy", "Senegal", interactive = FALSE, focus = focus)
}

test_that("a group focus shows that sub-topic alone, enlarged, under its heading", {
  # elec_access is in Access, with clean_cooking
  p <- peer_focus_plot("group:elec_access")
  built <- ggplot2::ggplot_build(p)
  expect_equal(
    as.character(built$layout$layout$indicator_short),
    c("clean_cooking", "elec_access")
  )
  labels <- unlist(lapply(built$data, `[[`, "label"))
  expect_true("ACCESS" %in% labels)
  expect_false("GENERATION" %in% labels)
  # 199px a panel, and 26px more under the heading
  heights <- peer_panel_heights(p)
  expect_equal(heights$px, c(225, 199))
  expect_equal(heights$y_max, heights$px)
})

test_that("an enlarged group draws only its own peers", {
  layers <- ggplot2::ggplot_build(peer_focus_plot("group:elec_access"))$data
  points <- dplyr::bind_rows(layers[vapply(layers, function(l) "shape" %in% names(l), logical(1))])
  # Kenya, Mali and India under each of the two indicators
  expect_equal(sum(points$shape == 21), 6)
})

test_that("an indicator focus shows that indicator alone, under its sub-topic's heading", {
  p <- peer_focus_plot("indicator:renewable_share")
  built <- ggplot2::ggplot_build(p)
  expect_equal(as.character(built$layout$layout$indicator_short), "renewable_share")
  expect_true("GENERATION" %in% unlist(lapply(built$data, `[[`, "label")))
  expect_equal(peer_panel_heights(p)$px, 225)
})

test_that("an enlarged indicator has no heading when the sector has one sub-topic", {
  d <- peer_input()
  d$indicators$sub_category <- "Energy"
  p <- peer_focus_plot("indicator:elec_access", d)
  expect_false("ENERGY" %in% unlist(lapply(ggplot2::ggplot_build(p)$data, `[[`, "label")))
  expect_equal(peer_panel_heights(p)$px, 199)
})

test_that("an enlarged strip is 110px tall, the default one 38px", {
  # The strip is the chart's only rectangle
  strip_height <- function(focus) {
    layers <- ggplot2::ggplot_build(peer_focus_plot(focus))$data
    strip <- layers[vapply(layers, function(l) "ymin" %in% names(l), logical(1))][[1]]
    unique(strip$ymax - strip$ymin)
  }
  expect_equal(strip_height(NULL), 38)
  expect_equal(strip_height("group:elec_access"), 110)
})

test_that("a focus that selects nothing gives the default view", {
  default <- peer_panel_heights(peer_focus_plot(NULL))$px
  expect_length(default, 3)
  not_a_focus <- list(
    "all",
    "group:no_such_indicator",
    "indicator:",
    "elec_access",
    "sub_topic:elec_access",
    "group:no_such_indicator,nor_this_one",
    # An indicator focus names one indicator
    "indicator:clean_cooking,elec_access",
    NA_character_,
    3,
    c("group:elec_access", "indicator:elec_access")
  )
  for (focus in not_a_focus) {
    expect_equal(peer_panel_heights(peer_focus_plot(focus))$px, default)
  }
})

test_that("a group focus holds when the country lacks some of the sub-topic's indicators", {
  # What the Access heading's button asks for, for a country that has both
  focus <- "group:clean_cooking,elec_access"
  without <- function(id) lapply(peer_input(), function(d) d[d$indicator_short != id, ])

  # No clean_cooking, the first of the two: Access is still shown alone
  p <- peer_focus_plot(focus, without("clean_cooking"))
  built <- ggplot2::ggplot_build(p)
  expect_equal(as.character(built$layout$layout$indicator_short), "elec_access")
  expect_true("ACCESS" %in% unlist(lapply(built$data, `[[`, "label")))
  expect_equal(peer_panel_heights(p)$px, 225)

  # The country may also have one the button did not list
  p <- peer_focus_plot("group:elec_access", peer_input())
  expect_equal(
    as.character(ggplot2::ggplot_build(p)$layout$layout$indicator_short),
    c("clean_cooking", "elec_access")
  )

  # Neither of them: every indicator
  d <- without("clean_cooking") |> lapply(function(d) d[d$indicator_short != "elec_access", ])
  expect_equal(
    peer_panel_heights(peer_focus_plot(focus, d))$px,
    peer_panel_heights(peer_focus_plot(NULL, d))$px
  )
})

test_that("an enlarged chart is as tall as its panels", {
  # In pixels, at the default width of 750
  chart_height <- function(focus) {
    750 / plot_peer_distribution(peer_input(), "Energy", "Senegal", focus = focus)$x$ratio
  }
  # 57 above the first panel, 10 between panels, 33 under the last
  expect_equal(chart_height("group:elec_access"), 57 + 225 + 10 + 199 + 33)
  expect_equal(chart_height("indicator:renewable_share"), 57 + 225 + 33)
})

# The round buttons of the interactive chart: each one's data-focus value
peer_buttons <- function(focus = NULL, d = peer_input()) {
  html <- plot_peer_distribution(d, "Energy", "Senegal", focus = focus)$x$html
  circles <- regmatches(html, gregexpr("<circle[^>]*data-focus[^>]*>", html))[[1]]
  list(
    html = html,
    circles = circles,
    values = sub(".*data-focus=['\"]([^'\"]*)['\"].*", "\\1", circles)
  )
}

test_that("every heading and every indicator has a button that shows it alone", {
  b <- peer_buttons()
  # A sub-topic is named by its indicators, all of them: a country may lack
  # the first. Ids need no escaping.
  expect_setequal(
    b$values,
    c(
      "group:clean_cooking,elec_access",
      "group:renewable_share",
      "indicator:clean_cooking",
      "indicator:elec_access",
      "indicator:renewable_share"
    )
  )
  expect_length(b$values, 5)
  # A tooltip says what it shows. No id: hovering a button fades no dot.
  expect_match(b$html, "title='Enlarge Access'", fixed = TRUE)
  expect_match(b$html, "title='Enlarge Renewables'", fixed = TRUE)
  expect_false(any(grepl("data-id", b$circles, fixed = TRUE)))
  # Nothing to come back from
  expect_no_match(b$html, "Show all indicators", fixed = TRUE)
})

test_that("an enlarged sub-topic offers the way back, and each of its indicators alone", {
  b <- peer_buttons("group:elec_access")
  expect_setequal(b$values, c("all", "indicator:clean_cooking", "indicator:elec_access"))
  expect_length(b$values, 3)
  # The way back is also written out, and the words are clickable too
  expect_match(b$html, "Show all indicators", fixed = TRUE)
  texts <- regmatches(b$html, gregexpr("<text[^>]*data-focus[^>]*>", b$html))[[1]]
  expect_length(texts, 1)
  expect_match(texts, "data-focus='all'", fixed = TRUE)
  expect_match(b$html, "title='Show all Energy indicators'", fixed = TRUE)
})

test_that("an indicator shown alone offers only the way back", {
  expect_equal(peer_buttons("indicator:elec_access")$values, "all")
  # Generation holds one indicator: showing that one alone would change nothing
  expect_equal(peer_buttons("group:renewable_share")$values, "all")
})

test_that("a button can be reached with the keyboard, and says what it does", {
  b <- peer_buttons()
  # The circle is the button: one stop per button, not one per line of its icon
  expect_true(all(grepl("tabindex='0'", b$circles, fixed = TRUE)))
  expect_true(all(grepl("role='button'", b$circles, fixed = TRUE)))
  expect_length(gregexpr("tabindex=", b$html, fixed = TRUE)[[1]], length(b$circles))
  expect_match(b$html, "aria-label='Enlarge Access'", fixed = TRUE)
  expect_match(b$html, "aria-label='Enlarge Electricity access'", fixed = TRUE)

  back <- peer_buttons("group:elec_access")
  expect_true(all(grepl("tabindex='0'", back$circles, fixed = TRUE)))
  expect_length(gregexpr("tabindex=", back$html, fixed = TRUE)[[1]], 3)
  expect_match(back$html, "aria-label='Show all Energy indicators'", fixed = TRUE)
})

test_that("a button's name is escaped once, its tooltip as before", {
  d <- peer_input()
  d$indicators$sub_category[d$indicators$sub_category == "Access"] <- "Access & use"
  b <- peer_buttons(d = d)
  expect_match(b$html, "aria-label='Enlarge Access &amp; use'", fixed = TRUE)
})

test_that("the way back is the first button of an enlarged view, as it is the first on the page", {
  expect_equal(
    peer_buttons("group:elec_access")$values,
    c("all", "indicator:clean_cooking", "indicator:elec_access")
  )
})

test_that("a sector with one sub-topic has a button on each indicator only", {
  d <- peer_input()
  d$indicators$sub_category <- "Energy"
  expect_setequal(
    peer_buttons(d = d)$values,
    paste0("indicator:", d$indicators$indicator_short)
  )
})

test_that("the static chart has no buttons", {
  for (focus in list(NULL, "group:elec_access")) {
    p <- peer_focus_plot(focus)
    is_button <- vapply(p$layers, function(l) "data-focus" %in% names(l$mapping), logical(1))
    expect_false(any(is_button))
    labels <- unlist(lapply(ggplot2::ggplot_build(p)$data, `[[`, "label"))
    expect_false("Show all indicators" %in% labels)
  }
})

# How wide each header line is drawn, in pixels. Its parts differ in size and
# weight: the name, the year (and the dash), then the full name.
peer_header_px <- function(d, plot_width_px, focus = NULL) {
  p <- plot_peer_distribution(
    d, "Energy", "Senegal",
    plot_width_px = plot_width_px, interactive = FALSE, focus = focus
  )
  labels <- unlist(lapply(ggplot2::ggplot_build(p)$data, `[[`, "label"))
  headers <- labels[startsWith(labels, "**")]
  after_name <- sub("^\\*\\*.*\\*\\*<span[^>]*>", "", headers)
  full <- ifelse(
    grepl("font-size", after_name, fixed = TRUE),
    sub("^.*<span[^>]*>(.*)</span></span>$", "\\1", after_name),
    ""
  )
  list(
    full = full,
    px = peer_text_px(sub("^\\*\\*(.*)\\*\\*<span.*$", "\\1", headers), 10.5, "bold") +
      peer_text_px(sub("<.*$", "", after_name), 10.5) +
      peer_text_px(full, 8.5)
  )
}

test_that("a long header stops short of the button that ends its line", {
  d <- peer_input()
  d$indicators$indicator_full <- paste(
    d$indicators$indicator_label,
    strrep("as a share of the population that has it ", 4)
  )
  headers <- peer_header_px(d, 600)
  expect_length(headers$px, 3)
  expect_true(all(endsWith(headers$full, "\u2026")))
  # The panel is the chart less 14px on each side; the button and its gap take
  # 24px. The line is used: no more than a character or two of it is left.
  expect_true(all(headers$px <= 600 - 28 - 24))
  expect_true(all(headers$px > 600 - 28 - 24 - 12))
})

test_that("a header that fits is whole", {
  d <- peer_input()
  d$indicators$indicator_full <- paste(d$indicators$indicator_label, "as a share of the population")
  headers <- peer_header_px(d, 1400)
  expect_equal(headers$full, d$indicators$indicator_full)
})

test_that("a header leaves the full name out when hardly any of it would fit", {
  d <- peer_input()
  d$indicators$indicator_label <- strrep("A long name ", 6)
  d$indicators$indicator_full <- paste(d$indicators$indicator_label, "as a share of the population")
  expect_equal(peer_header_px(d, 600)$full, rep("", 3))
})

test_that("the first header of an enlarged view without headings leaves room for the way back", {
  d <- peer_input()
  d$indicators$sub_category <- "Energy"
  d$indicators$indicator_full <- paste(
    d$indicators$indicator_label,
    strrep("as a share of the population that has it ", 4)
  )
  headers <- peer_header_px(d, 600, focus = "indicator:elec_access")
  expect_true(endsWith(headers$full, "\u2026"))
  expect_lte(headers$px, 600 - 28 - 150)
})

test_that("the direction cue sits at the end where better is", {
  api_data <- fx_get_data("infrastructure")
  api_data$values$direction[api_data$values$indicator_short == "elec_access"] <- "lower_is_better"
  p <- plot_peer_distribution(peer_input(api_data), "Energy", "Senegal", interactive = FALSE)
  layers <- ggplot2::ggplot_build(p)$data
  cues <- dplyr::bind_rows(layers[vapply(
    layers,
    function(l) any(grepl("IS BETTER", l$label)),
    logical(1)
  )])
  lower <- cues[grepl("LOWER", cues$label), ]
  higher <- cues[grepl("HIGHER", cues$label), ]
  expect_equal(nrow(lower), 1)
  expect_equal(nrow(higher), 2)
  expect_true(all(lower$x < higher$x))
  expect_equal(unique(cues$fontface), "bold")
})

test_that("the direction cue's arrow is drawn, and points where better is", {
  api_data <- fx_get_data("infrastructure")
  api_data$values$direction[api_data$values$indicator_short == "elec_access"] <- "lower_is_better"
  d <- peer_input(api_data)
  p <- plot_peer_distribution(d, "Energy", "Senegal", interactive = FALSE)
  # As a glyph in the label the arrow renders small and low
  labels <- unlist(lapply(ggplot2::ggplot_build(p)$data, `[[`, "label"))
  expect_false(any(grepl("[\u2190\u2192]", labels)))
  is_arrow <- vapply(p$layers, function(l) !is.null(l$geom_params$arrow), logical(1))
  expect_equal(sum(is_arrow), 1)
  arrows <- ggplot2::layer_data(p, which(is_arrow))
  lower <- as.integer(arrows$PANEL) == match("elec_access", d$indicators$indicator_short)
  expect_true(all(arrows$xend[lower] < arrows$x[lower]))
  expect_true(all(arrows$xend[!lower] > arrows$x[!lower]))
})

test_that("a dot's tooltip gives the country, its value and the year, and no score", {
  tooltips <- peer_plot_aes(aes = "tooltip")
  expect_true("<b>Kenya</b><br>35 \u00b7 2022" %in% tooltips)
  expect_false(any(grepl("Score", tooltips)))
})

test_that("the distribution chart is interactive by default, and its dots carry their membership", {
  g <- plot_peer_distribution(peer_input(), "Energy", "Senegal")
  expect_s3_class(g, "girafe")
  circles <- regmatches(g$x$html, gregexpr("<circle[^>]*>", g$x$html))[[1]]
  membership <- sub(".*data-membership=['\"]([^'\"]*)['\"].*", "\\1", circles)
  # Per indicator: Kenya in both, Mali in the region, India in the income group
  expect_equal(
    as.vector(table(membership)[c("region income_group both", "region", "income_group")]),
    c(3, 3, 3)
  )
})

test_that("a country without an income-group mean still draws", {
  api_data <- fx_get_data("infrastructure")
  api_data$values$group_mean_income_group <- NA_real_
  labels <- peer_plot_aes(api_data)
  expect_false(any(grepl("Income-group mean", labels)))
  expect_true("Region mean" %in% labels)
})

test_that("peer values drop trailing zeros and decimals from 1,000 up", {
  expect_equal(.format_peer_value(c(20, 17.5, 30.256, 1480.4)), c("20", "17.5", "30.26", "1,480"))
})

test_that("dots that would overlap are spread; the fixed one stays on the line", {
  offsets <- .swarm_offsets(c(10, 10, 10, 50), r = 4, max_offset = 12, fixed = c(FALSE, TRUE, FALSE, FALSE))
  expect_equal(offsets[2], 0)
  expect_equal(offsets[4], 0) # nothing near it
  expect_equal(sort(offsets[c(1, 3)]), c(-8, 8))
})

test_that("a dot that fits nowhere stays on the centre line", {
  offsets <- .swarm_offsets(rep(10, 5), r = 4, max_offset = 8)
  expect_equal(sort(offsets), c(-8, 0, 0, 0, 8))
})
