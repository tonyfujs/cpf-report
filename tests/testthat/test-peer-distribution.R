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
  expect_setequal(d$lines$indicator_short, energy)
  expect_equal(
    d$indicators$sub_category[d$indicators$indicator_short == "renewable_share"],
    "Generation"
  )
})

test_that("each strip holds the selected country's own group", {
  dots <- peers_for()$dots
  one <- dots[dots$indicator_short == "elec_access", ]
  expect_setequal(one$country_code[one$strip == "region"], c("SEN", "KEN", "MLI"))
  expect_setequal(one$country_code[one$strip == "income_group"], c("SEN", "KEN", "IND"))
  # Mexico is in neither group
  expect_false("MEX" %in% dots$country_code)
})

test_that("the selected country is flagged, once per strip", {
  dots <- peers_for()$dots
  selected <- dots[dots$is_selected, ]
  expect_equal(unique(selected$country_code), "SEN")
  expect_equal(nrow(selected), 3 * 2) # three indicators, two strips
})

test_that("countries and groups are named from the master, or by their code", {
  dots <- peers_for()$dots
  expect_equal(unique(dots$country_name[dots$country_code == "KEN"]), "Kenya")
  expect_equal(unique(dots$country_name[dots$country_code == "MLI"]), "MLI")
  expect_equal(unique(dots$group_name[dots$strip == "region"]), "Sub-Saharan Africa")
  expect_equal(unique(dots$group_code[dots$strip == "income_group"]), "LMC")
})

test_that("scores are the percentile ranks on a 0-100 scale", {
  dots <- peers_for()$dots
  expect_equal(unique(dots$score[dots$country_code == "KEN"]), 40)
})

test_that("lines carry the API's means, not means of the dots", {
  lines <- peers_for()$lines
  one <- lines[lines$indicator_short == "elec_access", ]
  expect_equal(
    one$value[match(c("region", "income_group", "world"), one$kind)],
    c(40, 45, 50)
  )
  expect_equal(
    one$group_code[match(c("region", "income_group", "world"), one$kind)],
    c("SSF", "LMC", "World")
  )
})

test_that("a country without an income-group mean has no income strip", {
  # What the API sends for an unclassified (INX) country
  api_data <- fx_get_data("infrastructure")
  api_data$values$group_mean_income_group <- NA_real_
  api_data$peer_values$income_group_code[api_data$peer_values$country_code == "SEN"] <- "INX"
  d <- peers_for(api_data)
  expect_equal(unique(d$dots$strip), "region")
  expect_setequal(d$lines$kind, c("region", "world"))
})

test_that("a sector the country has no peer values for gives no rows", {
  api_data <- fx_get_data("infrastructure")
  api_data$peer_values <- api_data$peer_values[
    api_data$peer_values$indicator_short == "safe_water",
  ]
  expect_equal(nrow(peers_for(api_data)$indicators), 0)
  expect_equal(nrow(peers_for(api_data, sector = "Water")$indicators), 1)
})
