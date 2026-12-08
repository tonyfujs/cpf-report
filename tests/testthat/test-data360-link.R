test_that("an indicator id cannot break out of its Data360 link", {
  html <- data360_indicator_link("Forest area", 'X" onmouseover="alert(1)')
  expect_match(
    html,
    'href="https://data360.worldbank.org/en/int/indicator/X&quot; onmouseover=&quot;alert(1)"',
    fixed = TRUE
  )
  # A well-formed id is linked as written
  expect_match(
    data360_indicator_link("Forest area", "WB_WDI_AG_LND_FRST_ZS"),
    'href="https://data360.worldbank.org/en/int/indicator/WB_WDI_AG_LND_FRST_ZS"',
    fixed = TRUE
  )
})
