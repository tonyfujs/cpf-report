test_that("the performance summary escapes the names it is given", {
  html <- format_sector_summary_html(
    "<i>Senegal</i>",
    list(
      income_code = "LMC",
      region_code = "SSF",
      income_outperform = c("Energy", "Water & sanitation"),
      region_outperform = character(0)
    )
  )
  expect_match(html, "<strong>&lt;i&gt;Senegal&lt;/i&gt;</strong>", fixed = TRUE)
  expect_match(html, "in the Energy and Water &amp; sanitation sectors.", fixed = TRUE)
})
