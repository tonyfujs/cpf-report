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

test_that("the distribution chart draws every peer once per strip, in the role colours", {
  d <- peer_input()
  p <- plot_peer_distribution(d, "Energy", "Senegal", interactive = FALSE)
  layers <- ggplot2::ggplot_build(p)$data
  is_point <- vapply(layers, function(l) "shape" %in% names(l), logical(1))
  peers <- layers[is_point][[1]]
  selected <- layers[is_point][[2]]
  expect_equal(nrow(peers), sum(!d$dots$is_selected))
  expect_setequal(peers$fill, c(cpf_palette$region, cpf_palette$income_group))
  expect_equal(nrow(selected), sum(d$dots$is_selected))
  expect_equal(unique(selected$fill), cpf_palette$country)
})

test_that("the distribution chart labels the means and the country with their values", {
  d <- peer_input()
  p <- plot_peer_distribution(d, "Energy", "Senegal", interactive = FALSE)
  labels <- unlist(lapply(ggplot2::ggplot_build(p)$data, `[[`, "label"))
  expect_true(all(c("SSF mean 40", "LMC mean 45", "World mean 50") %in% labels))
  expect_true("Senegal 20" %in% labels)
})

test_that("the distribution chart is interactive by default", {
  expect_s3_class(plot_peer_distribution(peer_input(), "Energy", "Senegal"), "girafe")
})

test_that("a country without an income strip still draws", {
  api_data <- fx_get_data("infrastructure")
  api_data$values$group_mean_income_group <- NA_real_
  p <- plot_peer_distribution(peer_input(api_data), "Energy", "Senegal", interactive = FALSE)
  labels <- unlist(lapply(ggplot2::ggplot_build(p)$data, `[[`, "label"))
  expect_false(any(grepl("LMC mean", labels)))
  expect_true("SSF mean 40" %in% labels)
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
