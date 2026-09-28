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
