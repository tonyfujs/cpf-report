test_that("get_themes() returns the theme list", {
  seen <- mock_cpf_api(list(list(theme_id = "planet", theme_name = "Planet", order = 1)))
  themes <- suppressMessages(do.call(get_themes, TEST_API))
  expect_equal(themes$theme_id, "planet")
  expect_equal(seen$urls, "https://cpf.test/themes")
})

test_that("get_themes() returns NULL when the API predates themes", {
  mock_cpf_api(list(detail = "Not Found"), status = 404L)
  expect_null(suppressMessages(do.call(get_themes, TEST_API)))
})

test_that("get_themes() still fails on other HTTP errors", {
  mock_cpf_api(status = 500L)
  expect_error(suppressMessages(do.call(get_themes, TEST_API)), class = "httr2_http_500")
})

test_that("get_indicators_master() sends a theme only when given one", {
  seen <- mock_cpf_api(list(list(short_name = "a", sector = "Energy", sub_category = "Access")))
  suppressMessages({
    do.call(get_indicators_master, TEST_API)
    do.call(get_indicators_master, c(list(theme = "infrastructure"), TEST_API))
  })
  expect_equal(
    seen$urls,
    c("https://cpf.test/indicators", "https://cpf.test/indicators?theme=infrastructure")
  )
})

test_that("fetch_cpf_api_data() asks for the country and the theme", {
  seen <- mock_cpf_api(list(theme = "infrastructure", values = list()))
  api_data <- suppressMessages(
    do.call(fetch_cpf_api_data, c(list("sen", theme = "infrastructure"), TEST_API))
  )
  expect_equal(seen$urls, "https://cpf.test/get_data?country=SEN&theme=infrastructure")
  expect_equal(api_data$theme, "infrastructure")
})

test_that("fetch_cpf_api_data() rejects data for another theme", {
  mock_cpf_api(list(theme = "planet"))
  expect_error(
    suppressMessages(do.call(fetch_cpf_api_data, c(list("SEN", theme = "infrastructure"), TEST_API))),
    "returned theme 'planet'"
  )
})

test_that("every API client retries a timed-out or failed connection", {
  # httr2 answers a mocked request before its retry loop, so a mock cannot fail
  # once and then succeed. Check the policy each client puts on its request.
  reqs <- list()
  httr2::local_mocked_responses(function(req) {
    reqs[[length(reqs) + 1]] <<- req
    httr2::response_json(url = req$url, body = list())
  })
  suppressMessages({
    do.call(read_countries_api, TEST_API)
    do.call(get_regions_master, TEST_API)
    do.call(get_income_groups, TEST_API)
    do.call(get_themes, TEST_API)
  })
  expect_length(reqs, 4)
  for (req in reqs) {
    expect_true(isTRUE(req$policies$retry_on_failure), label = paste("retry on failure for", req$url))
  }
})

test_that("assert_theme_echo() accepts a missing echo only for the fallback theme", {
  expect_no_error(assert_theme_echo(list(values = list()), "planet"))
  expect_error(assert_theme_echo(list(values = list()), "infrastructure"), "did not confirm theme")
  expect_no_error(assert_theme_echo(list(theme = "infrastructure"), "infrastructure"))
})

test_that("CPF_API_URL points the app at another API, e.g. a local one", {
  withr::local_envvar(CPF_API_URL = "http://127.0.0.1:8000")
  expect_equal(suppressMessages(get_cpf_base_url()), "http://127.0.0.1:8000")
  withr::local_envvar(CPF_API_URL = "")
  expect_match(suppressMessages(get_cpf_base_url()), "/cpf-api$")
})

test_that("is_dev_api() is TRUE for the dev endpoint or an overridden API", {
  withr::local_envvar(CPF_USE_DEV_API = NA, CPF_API_URL = NA)
  expect_false(is_dev_api())
  withr::local_envvar(CPF_USE_DEV_API = "Yes")
  expect_true(is_dev_api())
  withr::local_envvar(CPF_USE_DEV_API = "false", CPF_API_URL = "http://127.0.0.1:8000")
  expect_true(is_dev_api())
})
