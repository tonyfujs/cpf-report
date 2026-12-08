test_that("themes come back in tab order, keyed by id", {
  tm <- build_themes_master(fx_themes, fx_indicators)
  expect_equal(names(tm), c("planet", "infrastructure"))
  expect_equal(tm$infrastructure$id, "infrastructure")
  expect_equal(tm$infrastructure$name, "Infrastructure")
})

test_that("sectors, sub-categories and indicators keep list order", {
  infra <- build_themes_master(fx_themes, fx_indicators)$infrastructure
  expect_equal(infra$sectors, c("Energy", "Water", "ICT and digital"))
  expect_equal(infra$sub_categories$Energy, c("Access", "Generation"))
  expect_equal(infra$indicators$Energy, c("elec_access", "renewable_share", "clean_cooking"))
})

test_that("a sector name and a short_name shared by two themes stay separate", {
  tm <- build_themes_master(fx_themes, fx_indicators)
  expect_equal(tm$planet$indicators$Water, c("water_stress", "safe_water"))
  expect_equal(tm$infrastructure$indicators$Water, "safe_water")
  expect_equal(tm$planet$sub_categories$Water, c("Water resources", "WASH"))
})

test_that("indicator_ids carries Data360 ids when the API sends them", {
  tm <- build_themes_master(fx_themes, fx_indicators)
  expect_equal(tm$planet$indicator_ids$indicator_id[1], "WB_WDI_AG_LND_FRST_ZS")

  no_ids <- lapply(fx_indicators, function(d) d[setdiff(names(d), "indicator_id")])
  expect_null(build_themes_master(fx_themes, no_ids)$planet$indicator_ids)
})

test_that("an invalid theme id is refused", {
  bad <- fx_themes
  bad$theme_id[1] <- "Infra-structure"
  expect_error(build_themes_master(bad, fx_indicators), "Invalid theme id")
})

test_that("a theme without indicators is dropped with a warning", {
  sparse <- fx_indicators
  sparse$infrastructure <- sparse$infrastructure[0, ]
  expect_warning(tm <- build_themes_master(fx_themes, sparse), "has no indicators")
  expect_equal(names(tm), "planet")
})

test_that("load_themes_master() falls back to one Planet theme on an old API", {
  asked <- new.env()
  asked$themes <- list()
  local_app_bindings(
    get_themes = function(...) NULL,
    get_indicators_master = function(theme = NULL, ...) {
      asked$themes <- c(asked$themes, list(theme))
      fx_indicators$planet
    }
  )
  tm <- suppressMessages(load_themes_master())
  expect_equal(names(tm), "planet")
  expect_equal(asked$themes, list(NULL))
})

test_that("load_themes_master() asks for each theme's indicators on a new API", {
  local_app_bindings(
    get_themes = function(...) fx_themes,
    get_indicators_master = function(theme = NULL, ...) fx_indicators[[theme]]
  )
  expect_equal(names(load_themes_master()), c("planet", "infrastructure"))
})
