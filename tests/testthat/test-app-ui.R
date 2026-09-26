# The whole page as HTML; renderTags() returns <head> content separately
page_html <- function(masters = fx_masters()) {
  rendered <- htmltools::renderTags(app_ui(NULL, masters))
  paste(rendered$head, rendered$html)
}

# Every value of an id="..." attribute (not data-id, aria-labelledby, etc.)
page_ids <- function(html) {
  ids <- regmatches(html, gregexpr('(?<![-\\w])id="[^"]+"', html, perl = TRUE))[[1]]
  sub('^id="(.*)"$', "\\1", ids)
}

test_that("the page has no duplicate DOM ids", {
  ids <- page_ids(page_html())
  expect_gt(length(ids), 0)
  expect_equal(ids[duplicated(ids)], character(0))
})

test_that("the country selection sits once in the header", {
  html <- page_html()
  expect_equal(sum(page_ids(html) == "iso"), 1)
})

test_that("the methodology bundle is included once", {
  expect_equal(sum(page_ids(page_html()) == "cpf-methodology-context"), 1)
})
