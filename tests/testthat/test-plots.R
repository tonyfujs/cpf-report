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
  expect_true(all(
    c(
      "Region mean \u00b7 3 countries",
      "Income-group mean \u00b7 3 countries",
      "World mean \u00b7 5 countries",
      "45"
    ) %in% labels
  ))
  # elec_access is 28 for the country. Like 45, it is not an axis tick.
  expect_true(all(c("Senegal", "28") %in% labels))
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

test_that("the key says once what the marks mean", {
  p <- plot_peer_distribution(peer_input(), "Energy", "Senegal", interactive = FALSE)
  key <- ggplot2::get_labs(p)$subtitle
  expect_match(key, "Senegal does better than the mean", fixed = TRUE)
  expect_match(key, "does worse", fixed = TRUE)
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
  expect_true("Region mean \u00b7 3 countries" %in% labels)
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
