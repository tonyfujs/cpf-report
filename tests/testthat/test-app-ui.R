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

test_that("the country's peer groups sit in the header, above the theme tabs", {
  html <- page_html()
  expect_equal(sum(page_ids(html) == "country_groups"), 1)
  header <- regexpr('class="page-header"', html, fixed = TRUE)
  groups <- regexpr('id="country_groups"', html, fixed = TRUE)
  expect_gt(groups, header)
  expect_gt(regexpr('class="theme-tabs"', html, fixed = TRUE), groups)
  # Screen readers announce the new groups when the country changes
  expect_match(html, '<div class="country-groups" aria-live="polite">', fixed = TRUE)
})

test_that("the country selection leads the header, before the title", {
  html <- page_html()
  header <- regexpr('class="page-header"', html, fixed = TRUE)
  selection <- regexpr('id="iso"', html, fixed = TRUE)
  title <- regexpr("<h1", html, fixed = TRUE)
  expect_gt(selection, header)
  expect_gt(title, selection)
})

test_that("each theme gets a tab, in the registry's order", {
  html <- page_html()
  planet <- regexpr('data-value="planet"', html, fixed = TRUE)
  infrastructure <- regexpr('data-value="infrastructure"', html, fixed = TRUE)
  expect_gt(planet, 0)
  expect_gt(infrastructure, planet)
})

test_that("the page title names no theme", {
  html <- page_html()
  expect_match(html, ">Systematic Country Diagnostic<", fixed = TRUE)
  expect_match(html, "<title>Systematic Country Diagnostic</title>", fixed = TRUE)
})

test_that("the methodology bundle is included once", {
  expect_equal(sum(page_ids(page_html()) == "cpf-methodology-context"), 1)
})

test_that("the DEV badge is absent against the production API", {
  withr::local_envvar(CPF_USE_DEV_API = NA, CPF_API_URL = NA)
  expect_no_match(page_html(), 'class="env-badge"', fixed = TRUE)
})

test_that("the DEV badge shows against the dev API", {
  withr::local_envvar(CPF_USE_DEV_API = "true", CPF_API_URL = NA)
  html <- page_html()
  expect_match(html, 'class="env-badge"', fixed = TRUE)
  expect_match(html, "DEV — test data", fixed = TRUE)
})

test_that("the highlight rules colour each peer group from the palette", {
  css <- distribution_highlight_css()
  for (group in c("region", "income_group", "both")) {
    # Scoped to the element that holds both the control and the chart
    expect_match(
      css,
      paste0(".highlight-scope:has(input[value='", group, "']:checked)"),
      fixed = TRUE
    )
    expect_match(css, paste0("circle[data-membership~='", group, "']"), fixed = TRUE)
  }
  expect_match(css, paste0("fill: ", cpf_palette$region), fixed = TRUE)
  expect_match(css, paste0("fill: ", cpf_palette$income_group), fixed = TRUE)
  expect_match(css, paste0("fill: ", cpf_palette$peer_both), fixed = TRUE)
  # The hover outline is a stroke: the rules must leave it alone
  expect_no_match(css, "stroke:", fixed = TRUE)
  expect_match(page_html(), css, fixed = TRUE)
})

test_that("the page acts on a click on one of the Distribution chart's buttons", {
  js <- distribution_focus_js()
  html <- page_html()
  expect_match(html, js, fixed = TRUE)
  # Any element of a chart that carries data-focus is a button
  expect_match(js, "closest('[data-focus]')", fixed = TRUE)
  # The value goes to the theme's own input: its id follows from the chart's id
  expect_match(js, "replace(/plot_distribution$/, 'focus')", fixed = TRUE)
  expect_match(js, "Shiny.setInputValue", fixed = TRUE)
  # A second click on the same button must count: the value alone would not change
  expect_match(js, "priority: 'event'", fixed = TRUE)
  # The chart is brought back into the window when its top is above it
  expect_match(js, "scrollIntoView", fixed = TRUE)
  # And the buttons look clickable
  expect_match(html, ".girafe [data-focus]", fixed = TRUE)
  expect_match(html, "cursor: pointer", fixed = TRUE)
})

test_that("the page acts on Enter or Space on one of the Distribution chart's buttons", {
  js <- distribution_focus_js()
  expect_match(js, "addEventListener('keydown'", fixed = TRUE)
  expect_match(js, "event.key !== 'Enter'", fixed = TRUE)
  expect_match(js, "event.key !== ' '", fixed = TRUE)
  # Space would scroll the page
  expect_match(js, "preventDefault", fixed = TRUE)
  # The focused button goes with the old chart: the new one's first button takes over
  expect_match(js, "MutationObserver", fixed = TRUE)
  expect_match(js, ".focus()", fixed = TRUE)
})

test_that("the chart's buttons are hidden in ggiraph's full-screen view, where they cannot work", {
  expect_match(
    page_html(),
    "\\.ggiraph-fullscreen-modal \\[data-focus\\] \\{\\s*display: none;"
  )
})
