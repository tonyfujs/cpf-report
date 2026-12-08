test_that("apply_indicator_ordering() follows the list and puts unlisted indicators last", {
  d <- tibble::tibble(indicator_short = c("b", "z", "a", "c"), value = 1:4)
  out <- apply_indicator_ordering(d, indicator_order = c("c", "a", "b"))
  expect_equal(as.character(out$indicator_short), c("c", "a", "b", "z"))
  expect_equal(levels(out$indicator_short), c("c", "a", "b", "z"))
  expect_equal(out$value, c(4L, 3L, 1L, 2L))
})

test_that("apply_indicator_ordering() keeps the current order when the list is empty", {
  d <- tibble::tibble(indicator_short = c("b", "a"))
  out <- apply_indicator_ordering(d, indicator_order = NULL)
  expect_equal(levels(out$indicator_short), c("b", "a"))
})

test_that("apply_subcategory_ordering() sets factor levels in list order", {
  d <- tibble::tibble(sub_category = c("WASH", "Water resources", "WASH"))
  out <- apply_subcategory_ordering(d, subcategory_order = c("Water resources", "WASH"))
  expect_equal(levels(out$sub_category), c("Water resources", "WASH"))
  expect_equal(as.character(out$sub_category), c("WASH", "Water resources", "WASH"))
})
