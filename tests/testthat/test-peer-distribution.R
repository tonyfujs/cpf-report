peers_for <- function(api_data = fx_get_data("infrastructure"), sector = "Energy", iso3 = "SEN") {
  prep_peer_distribution(api_data, sector, iso3, fx_masters()$countries)
}

test_that("a response without peer_values gives NULL", {
  expect_null(peers_for(fx_get_data("infrastructure", peers = FALSE)))
})

test_that("only the sector's indicators are kept", {
  d <- peers_for()
  energy <- c("clean_cooking", "elec_access", "renewable_share")
  expect_setequal(d$indicators$indicator_short, energy)
  expect_setequal(d$dots$indicator_short, energy)
  expect_setequal(d$means$indicator_short, energy)
  expect_equal(
    d$indicators$sub_category[d$indicators$indicator_short == "renewable_share"],
    "Generation"
  )
})

test_that("each peer country has one row per indicator, with its membership", {
  dots <- peers_for()$dots
  one <- dots[dots$indicator_short == "elec_access", ]
  expect_equal(
    one$membership[match(c("SEN", "KEN", "MLI", "IND"), one$country_code)],
    c("both", "both", "region", "income_group")
  )
  expect_equal(nrow(one), 4)
  # Mexico is in neither group
  expect_false("MEX" %in% dots$country_code)
})

test_that("the selected country is flagged, once per indicator", {
  dots <- peers_for()$dots
  selected <- dots[dots$is_selected, ]
  expect_equal(unique(selected$country_code), "SEN")
  expect_equal(nrow(selected), 3)
})

test_that("countries are named from the master, or by their code", {
  dots <- peers_for()$dots
  expect_equal(unique(dots$country_name[dots$country_code == "KEN"]), "Kenya")
  expect_equal(unique(dots$country_name[dots$country_code == "MLI"]), "MLI")
})

test_that("the percentile rank is not carried: the view shows values only", {
  expect_false("score" %in% names(peers_for()$dots))
})

test_that("means carry the API's means, not means of the dots, and count their countries", {
  means <- peers_for()$means
  one <- means[means$indicator_short == "elec_access", ]
  kinds <- match(c("region", "income_group", "world"), one$kind)
  expect_equal(one$value[kinds], c(40, 45, 50))
  # Region: SEN, KEN, MLI. Income group: SEN, KEN, IND. World: all five.
  expect_equal(one$n[kinds], c(3, 3, 5))
})

test_that("a country without an income-group mean has no income-group peers", {
  # What the API sends for an unclassified (INX) country
  api_data <- fx_get_data("infrastructure")
  api_data$values$group_mean_income_group <- NA_real_
  api_data$peer_values$income_group_code[api_data$peer_values$country_code == "SEN"] <- "INX"
  d <- peers_for(api_data)
  expect_equal(unique(d$dots$membership), "region")
  expect_false("IND" %in% d$dots$country_code)
  expect_setequal(d$means$kind, c("region", "world"))
})

test_that("a sector the country has no peer values for gives no rows", {
  api_data <- fx_get_data("infrastructure")
  api_data$peer_values <- api_data$peer_values[
    api_data$peer_values$indicator_short == "safe_water",
  ]
  expect_equal(nrow(peers_for(api_data)$indicators), 0)
  expect_equal(nrow(peers_for(api_data, sector = "Water")$indicators), 1)
})
