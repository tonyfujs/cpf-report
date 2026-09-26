# Multi-theme cpf-report Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Turn the single-theme Planet dashboard into one where every theme returned by the CPF API gets its own tab in the page header, each a self-contained dashboard (sector panels, indicator chart, data drawer) driven by that theme's own indicator list.

**Architecture:** A theme registry (`themes_master`) is built once at startup from `GET /themes` and `GET /indicators?theme=<id>`, falling back to a single Planet theme when the API predates themes. The page shell holds the title, a global country select and a `tabsetPanel` with one tab per theme; each tab is one instance of a Shiny module (`theme_ui()` / `theme_server()`) that fetches `/get_data?country=&theme=` only once its tab is shown. The fixed 2×2 image with hand-positioned invisible buttons becomes a CSS grid of one `plotOutput` per sector.

**Tech Stack:** R 4.5, shiny 1.14 (modules, `testServer`), shinyjs, httr2 1.3, ggplot2 4.0, ggiraph, DT, testthat 3 (new), withr.

**Spec:** [`specs/2026-09-25-multi-theme-design.md`](2026-09-25-multi-theme-design.md), section 4 ("App — `cpf-report`") and "Environments". Read it before starting; this plan argues from it.

## Global Constraints

- **Vocabulary:** the domain concept is **theme** everywhere in new code. The registry is `themes_master`. Do not rename or touch the ggplot helper `cpf_theme()`.
- **Theme ids** match `^[a-z][a-z0-9_]*$` (they become Shiny module namespaces and DOM ids).
- **Fallback theme:** `FALLBACK_THEME <- list(theme_id = "planet", theme_name = "Planet")`. A `/get_data` response without a `theme` echo is accepted only for `planet`.
- **Display order** of sectors, sub-categories and indicators comes **only** from `/indicators` (via `themes_master`), never from `/get_data` row order — the API sorts those rows alphabetically.
- **Page title:** `"Country Diagnostics - World Bank"` exactly. Do not put "CPF" in the title (commit `0a6655f` removed it on purpose).
- **Empty-state copy:** `"No {theme name} data is available for {country name}."`; per-panel gap copy: `"No {sector} data for this country."`
- **Colours:** income-group bars use the new `cpf_palette$income_group` (`"#5DA5DA"`) in every theme and sector. No new colours. Sector labels render exactly as written — never through `stringr::str_to_title()`.
- **Lazy fetching:** every per-theme output (the data drawer included) stays inside its theme's tab, and no `observe()` / `observeEvent()` reads the data reactive. Shiny then fetches a theme's data only once its tab is shown.
- **Loading model:** every new file under `R/` needs a `source()` line in `app.R` (see CLAUDE.md → Loading model). Namespace every call (`shiny::`, `dplyr::`, …); add no `library()` calls.
- **Running R:** `Rscript` is not on `PATH` on this machine. Use PowerShell with the full path, from the repository root:
  - tests: `& "C:\Program Files\R\R-4.5.2\bin\Rscript.exe" --vanilla -e "testthat::test_dir('tests/testthat')"` — `--vanilla` skips `.Rprofile` (which activates an empty renv library) and `.Renviron` (tests need no API key);
  - the app: `& "C:\Program Files\R\R-4.5.2\bin\Rscript.exe" --no-init-file -e "shiny::runApp('app.R', launch.browser = TRUE)"` — keeps `.Renviron` for `CONNECT_API_KEY`; needs VPN access to `datanalytics-int.worldbank.org`.
  - Never run tests with `devtools::test()` or `load_all()`: they source the gitignored `R/TMP.R`.
- **Test noise:** a WARN reading `package '…' was built under R version 4.5.3` comes from this machine's R install, not the code. Any other WARN is a real problem.
- **Commits:** conventional prefixes as in the history (`feat:`, `fix:`, `test:`, `refactor:`, `docs:`, `chore:`). Work on the feature branch `feat/multi-theme`, based on `DEV` (Task 1, Step 1). Do not push or deploy while executing the tasks.
- **Branches and environments** (spec → Environments): feature branches come from `DEV`, and their PRs go into `DEV`, which the DEV Connect content tracks. Promotion to PROD is a PR `DEV` → `main`. Do not deploy PROD before the DEV app has been checked on the DEV chain. The one-time setup (the `DEV` branch, branch protection, the DEV Connect content) is the spec's checklist, not a task here.
- **Scope:** this repository only. The sibling repositories get their own plans, written against the spec's "Seams and owners" table.
- **Upstream contract assumed** (spec §3 and "Seams and owners"): `GET /themes` returns `[{theme_id, theme_name, order, generated_at}]`, or 404 on an API that predates themes; `/get_data` and `/indicators` take `?theme=` (default `planet`); `/get_data` echoes a top-level `theme`; `/indicators` comes in list order; 404 means the country has no data in the theme, 422 means an unknown theme. The app catches only the 404s. If cpf-api's plan changes any of this, this plan changes with it.
- **Which API build prod runs:** the manual checks "against today's production API" assume the pins-based cpf-api. The last recorded deployment (April 2026) is the Excel build, whose `/indicators` comes in catalogue order without `indicator_id`. Confirm the build before each such check; on the Excel build, indicator order follows the catalogue and drawer names are plain text.

## File map

| File | Status | Responsibility |
|---|---|---|
| `tests/testthat/helper-load.R` | new | Sources `R/` in `app.R`'s order; `local_app_bindings()` stand-ins |
| `tests/testthat/helper-api.R` | new | `mock_cpf_api()`: canned HTTP responses, no network |
| `tests/testthat/helper-fixtures.R` | new | Theme, indicator and `/get_data` fixtures |
| `tests/testthat/test-*.R` | new | One file per unit (loading, api-client, themes-master, ordering, plots, mod-theme, app-ui, app-server) |
| `R/constants.R` | modify | Add `FALLBACK_THEME`; delete `INDICATOR_ORDER` / `SUB_CATEGORY_ORDER` |
| `R/utils.R` | modify | `cpf_api_get()`, `assert_theme_echo()`, `get_themes()`; `theme` on two clients; ordering functions take vectors; `is_dev_api()` |
| `R/themes_master.R` | new | `build_themes_master()`, `load_themes_master()`, `load_app_masters()` |
| `R/viz_design.R` | modify | `cpf_palette$income_group` |
| `R/excel_plots.R` | modify | Role colour, labels as written; drop `subcategory_colors` and `bar_slot_pt` |
| `R/mod_theme.R` | new | `sector_grid_ui()`, `theme_ui()`, `theme_server()` |
| `R/app_ui.R` | modify | Header with country select and DEV badge, theme tabs, new CSS |
| `R/app_server.R` | rewrite | Country reactive + one `theme_server()` per theme |
| `app.R`, `R/run_app.R` | modify | `load_app_masters()`; pass `masters` to UI and server |
| `DESCRIPTION`, `.rscignore`, `CLAUDE.md`, `.github/copilot-instructions.md`, `README.md`, `NAMESPACE`, `man/` | modify | Test deps, version, docs |

---

### Task 1: Test harness

**Files:**
- Create: `tests/testthat/test-loading.R`
- Create: `tests/testthat/helper-load.R`
- Modify: `DESCRIPTION` (`Suggests`, `Config/testthat/edition`)
- Modify: `.rscignore`

**Interfaces:**
- Produces: `cpf_root` (repository root path) and `cpf_sourced_files()` (the `R/` files `app.R` sources, in order). Every later test relies on `helper-load.R` having sourced the app code into the test environment.

- [ ] **Step 1: Work on the feature branch**

The spec was committed on `feat/multi-theme`, which predates the `DEV` branch. Once `DEV` exists (spec → Environments → One-time setup, item 1), base the branch on it and check you are on it:

```bash
git fetch origin
git checkout feat/multi-theme
git rebase origin/DEV
git branch --show-current
```

Expected: `feat/multi-theme`, with `origin/DEV` as an ancestor (`git merge-base --is-ancestor origin/DEV HEAD` exits 0). `DEV` was created from `main`, so the rebase replays only the spec commits. Its PR later goes into `DEV`, not `main`.

- [ ] **Step 2: Write the failing test**

Create `tests/testthat/test-loading.R`:

```r
test_that("app.R sources every file in R/ except the deliberate exclusions", {
  on_disk <- list.files(file.path(cpf_root, "R"), pattern = "\\.R$")
  excluded <- c("_disable_autoload.R", "run_app.R", "TMP.R")
  expect_setequal(cpf_sourced_files(), setdiff(on_disk, excluded))
})
```

- [ ] **Step 3: Run it to verify it fails**

Run: `& "C:\Program Files\R\R-4.5.2\bin\Rscript.exe" --vanilla -e "testthat::test_dir('tests/testthat')"`
Expected: FAIL — `object 'cpf_root' not found`.

- [ ] **Step 4: Add the loader helper**

Create `tests/testthat/helper-load.R`:

```r
# Loads the app the way app.R does, so the tests exercise the code Posit
# Connect runs. app.R's source() list is the single source of truth, so it is
# parsed here rather than copied.

cpf_root <- normalizePath(testthat::test_path("..", ".."), winslash = "/")

cpf_sourced_files <- function(root = cpf_root) {
  lines <- readLines(file.path(root, "app.R"), warn = FALSE)
  hits <- regmatches(lines, regexec('source\\(file\\.path\\("R", "([^"]+)"\\)', lines))
  vapply(Filter(length, hits), `[[`, character(1), 2)
}

for (cpf_file in cpf_sourced_files()) {
  source(file.path(cpf_root, "R", cpf_file), local = TRUE, chdir = TRUE)
}
rm(cpf_file)
```

- [ ] **Step 5: Declare the test dependencies**

In `DESCRIPTION`, replace

```
Suggests:
    roxygen2,
    devtools
```

with

```
Suggests:
    roxygen2,
    devtools,
    testthat (>= 3.0.0),
    withr
```

and add this line directly after `Config/roxygen2/version: 8.1.0`:

```
Config/testthat/edition: 3
```

In `.rscignore`, after the `.venv` line in the "Local working directories" block, add:

```
tests
```

(Tests and their dependencies must stay out of the Connect bundle.)

- [ ] **Step 6: Run the tests to verify they pass**

Run: `& "C:\Program Files\R\R-4.5.2\bin\Rscript.exe" --vanilla -e "testthat::test_dir('tests/testthat')"`
Expected: `[ FAIL 0 | WARN 0 | SKIP 0 | PASS 1 ]`

- [ ] **Step 7: Commit**

```bash
git add tests/testthat/helper-load.R tests/testthat/test-loading.R DESCRIPTION .rscignore
git commit -m "test: add a testthat harness that loads R/ the way app.R does"
```

---

### Task 2: Theme-aware API client

**Files:**
- Modify: `R/constants.R` (after `DATA360_INDICATOR_URL_BASE`)
- Modify: `R/utils.R` — replace `fetch_cpf_api_data()` (currently lines 69-120) and `get_indicators_master()` (currently lines 294-349)
- Create: `tests/testthat/helper-api.R`
- Test: `tests/testthat/test-api-client.R`

**Interfaces:**
- Consumes and extends: `get_cpf_base_url()` — `CPF_API_URL`, when set, overrides the prod/dev choice.
- Produces:
  - `FALLBACK_THEME` — `list(theme_id = "planet", theme_name = "Planet")`
  - `cpf_api_get(path, query = list(), base_url, api_key, auth_scheme, timeout_sec)` — internal; parsed JSON; raises httr2's classed conditions (`httr2_http_404`, …)
  - `assert_theme_echo(api_data, theme_id)` — internal; errors unless the echo matches (missing echo allowed only for `"planet"`); returns `api_data` invisibly
  - `fetch_cpf_api_data(country_code, theme = FALLBACK_THEME$theme_id, base_url, api_key, auth_scheme, timeout_sec)` — list with `$values`, `$percentile_rank`, `$percentile_rank_sector_mean`, `$distance`, `$theme`
  - `get_themes(base_url, api_key, auth_scheme, timeout_sec)` — tibble `theme_id`, `theme_name`, `order`, … or `NULL` on HTTP 404
  - `get_indicators_master(theme = NULL, base_url, api_key, auth_scheme, timeout_sec)` — tibble in list order; sends `?theme=` only when `theme` is non-NULL
  - test helpers `mock_cpf_api(body, status)` and `TEST_API`

- [ ] **Step 1: Add the canned-response helper**

Create `tests/testthat/helper-api.R`:

```r
# Serves every CPF API request in the calling test with one canned JSON
# response, and records the URLs requested. No network is involved.
mock_cpf_api <- function(body = list(), status = 200L, env = parent.frame()) {
  seen <- new.env()
  seen$urls <- character()
  httr2::local_mocked_responses(
    function(req) {
      seen$urls <- c(seen$urls, req$url)
      httr2::response_json(status_code = status, url = req$url, body = body)
    },
    env = env
  )
  seen
}

# Arguments that keep the API clients off the real endpoint and credentials.
TEST_API <- list(base_url = "https://cpf.test", api_key = "test-key")
```

- [ ] **Step 2: Write the failing tests**

Create `tests/testthat/test-api-client.R`:

```r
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
```

- [ ] **Step 3: Run them to verify they fail**

Run: `& "C:\Program Files\R\R-4.5.2\bin\Rscript.exe" --vanilla -e "testthat::test_file('tests/testthat/test-api-client.R')"`
Expected: FAIL — `could not find function "get_themes"`, `could not find function "assert_theme_echo"`, `unused argument (theme = "infrastructure")`, and the `CPF_API_URL` test (the prod URL comes back).

- [ ] **Step 4: Add the fallback theme constant**

In `R/constants.R`, directly after the line `DATA360_INDICATOR_URL_BASE <- "https://data360.worldbank.org/en/int/indicator/"`, add:

```r

# The theme an API that predates themes serves, and the one a request without a
# `theme` parameter gets. Also the app's only theme when GET /themes is missing.
FALLBACK_THEME <- list(theme_id = "planet", theme_name = "Planet")
```

- [ ] **Step 5: Replace `fetch_cpf_api_data()` with the shared helper and the theme-aware clients**

In `R/utils.R`, replace the whole block from the roxygen line `#' Fetch CPF API v2 data with httr2 and an Authorization header` down to and including the closing `}` of `fetch_cpf_api_data()` (the line after `httr2::resp_body_json(resp, simplifyVector = TRUE)`) with:

```r
# One GET against the CPF API, parsed from JSON. httr2 signals any HTTP error
# status as a classed condition (e.g. `httr2_http_404`), so a caller that
# expects a particular status catches it by class.
#' @keywords internal
cpf_api_get <- function(
  path,
  query = list(),
  base_url = get_cpf_base_url(),
  api_key = Sys.getenv("CONNECT_API_KEY"),
  auth_scheme = c("Key", "Bearer"),
  timeout_sec = 20
) {
  auth_scheme <- match.arg(auth_scheme)

  if (!nzchar(api_key)) {
    stop("No API key found. Set CONNECT_API_KEY or pass api_key explicitly.")
  }

  req <- httr2::request(sub("/+$", "", base_url)) |>
    httr2::req_url_path_append(path) |>
    httr2::req_url_query(!!!query) |>
    httr2::req_headers(Authorization = paste(auth_scheme, api_key)) |>
    httr2::req_user_agent("PlanetDiagnostics/1.0 (+R httr2)") |>
    httr2::req_timeout(timeout_sec) |>
    httr2::req_retry(max_tries = 2)

  message("[CPF API] GET ", req$url)
  httr2::resp_body_json(httr2::req_perform(req), simplifyVector = TRUE)
}

# Check that /get_data served the theme that was asked for. An API that
# predates themes ignores the `theme` parameter and returns Planet with no
# echo, so a missing echo is only acceptable for the fallback theme.
#' @keywords internal
assert_theme_echo <- function(api_data, theme_id) {
  echo <- api_data$theme
  if (is.null(echo)) {
    if (!identical(theme_id, FALLBACK_THEME$theme_id)) {
      stop(
        "The CPF API did not confirm theme '", theme_id, "': it predates themes and only serves '",
        FALLBACK_THEME$theme_id, "'.",
        call. = FALSE
      )
    }
  } else if (!identical(as.character(echo), theme_id)) {
    stop(
      "The CPF API returned theme '", echo, "' for a request for '", theme_id, "'.",
      call. = FALSE
    )
  }
  invisible(api_data)
}

#' Fetch CPF API data for one country and one theme
#'
#' @param country_code ISO3, e.g. "USA"
#' @param theme Theme id, e.g. `"planet"`. Defaults to the theme an API that
#'   predates themes serves.
#' @param base_url API root URL (no endpoint path). Defaults to URL determined by CPF_USE_DEV_API env var.
#' @param api_key API key (defaults to CONNECT_API_KEY env var)
#' @param auth_scheme "Key" (default) or "Bearer"
#' @param timeout_sec request timeout in seconds
#' @return parsed JSON list with elements: $values, $percentile_rank,
#'   $percentile_rank_sector_mean, $distance, and $theme when the API echoes it.
#'   Errors when the API serves a different theme than the one requested.
#' @export
fetch_cpf_api_data <- function(
  country_code,
  theme = FALLBACK_THEME$theme_id,
  base_url = get_cpf_base_url(),
  api_key = Sys.getenv("CONNECT_API_KEY"),
  auth_scheme = c("Key", "Bearer"),
  timeout_sec = 20
) {
  auth_scheme <- match.arg(auth_scheme)
  api_data <- cpf_api_get(
    "get_data",
    query = list(country = toupper(country_code), theme = theme),
    base_url = base_url,
    api_key = api_key,
    auth_scheme = auth_scheme,
    timeout_sec = timeout_sec
  )
  assert_theme_echo(api_data, theme)
  api_data
}

#' Fetch the list of themes from the CPF API
#'
#' @inheritParams fetch_cpf_api_data
#'
#' @return tibble with one row per theme (columns: `theme_id`, `theme_name`,
#'   `order`, `generated_at`), or `NULL` when the API predates themes and has no
#'   `/themes` endpoint.
#'
#' @examples
#' \dontrun{
#' themes <- get_themes()
#' }
#'
#' @export
get_themes <- function(
  base_url = get_cpf_base_url(),
  api_key = Sys.getenv("CONNECT_API_KEY"),
  auth_scheme = c("Key", "Bearer"),
  timeout_sec = 20
) {
  auth_scheme <- match.arg(auth_scheme)
  tryCatch(
    tibble::as_tibble(cpf_api_get(
      "themes",
      base_url = base_url,
      api_key = api_key,
      auth_scheme = auth_scheme,
      timeout_sec = timeout_sec
    )),
    httr2_http_404 = function(e) {
      message("[CPF API] /themes not found: this API predates themes")
      NULL
    }
  )
}
```

- [ ] **Step 6: Replace `get_indicators_master()`**

In `R/utils.R`, replace the whole block from `#' Fetch the master list of indicators from the CPF API` down to and including the closing `}` of `get_indicators_master()` with:

```r
#' Fetch the master list of indicators from the CPF API
#'
#' @param theme Theme id, e.g. `"planet"`. `NULL` (the default) sends no
#'   `theme` parameter, which an API that predates themes requires.
#' @param base_url API root URL (no endpoint path). Defaults to URL determined by
#'   `CPF_USE_DEV_API` env var.
#' @param api_key API key (defaults to `CONNECT_API_KEY` env var).
#' @param auth_scheme `"Key"` (default) or `"Bearer"`.
#' @param timeout_sec request timeout in seconds.
#'
#' @return tibble with one row per indicator, in the theme's list order
#'   (columns depend on API response, typically including `short_name`,
#'   `full_name`, `sector`, `sub_category`, `direction` and `label`, plus
#'   `indicator_id` (the Data360 indicator id used to build indicator page
#'   links) where the API provides it).
#'
#' @examples
#' \dontrun{
#' indicators <- get_indicators_master(theme = "planet")
#' }
#'
#' @export
get_indicators_master <- function(
  theme = NULL,
  base_url = get_cpf_base_url(),
  api_key = Sys.getenv("CONNECT_API_KEY"),
  auth_scheme = c("Key", "Bearer"),
  timeout_sec = 20
) {
  auth_scheme <- match.arg(auth_scheme)
  tibble::as_tibble(cpf_api_get(
    "indicators",
    query = if (is.null(theme)) list() else list(theme = theme),
    base_url = base_url,
    api_key = api_key,
    auth_scheme = auth_scheme,
    timeout_sec = timeout_sec
  ))
}
```

In `get_cpf_base_url()`, add a paragraph to the roxygen `@description`:

```r
#' `CPF_API_URL`, when set, overrides both endpoints — e.g. a local cpf-api for
#' the end-to-end check in the spec's Verification section.
```

and make these the first lines of its body:

```r
  api_url <- Sys.getenv("CPF_API_URL")
  if (nzchar(api_url)) {
    message("[CPF API] Using CPF_API_URL: ", api_url)
    return(api_url)
  }
```

Leave `get_income_groups()`, `get_regions_master()` and `read_countries_api()` untouched. (Their `if (httr2::resp_status(resp) >= 400)` branches never run, because httr2 throws first. The spec notes this; do not change it here.)

`R/app_server.R` needs no change: its `fetch_cpf_api_data(country_code = iso_r())` now sends `theme=planet`, which today's API ignores.

- [ ] **Step 7: Run the tests to verify they pass**

Run: `& "C:\Program Files\R\R-4.5.2\bin\Rscript.exe" --vanilla -e "testthat::test_dir('tests/testthat')"`
Expected: `[ FAIL 0 | WARN 0 | SKIP 0 | PASS 14 ]`

- [ ] **Step 8: Commit**

```bash
git add R/constants.R R/utils.R tests/testthat/helper-api.R tests/testthat/test-api-client.R
git commit -m "feat: theme-aware API client with a /themes fallback and a theme echo check"
```

---

### Task 3: Theme registry and startup data

**Files:**
- Create: `R/themes_master.R`
- Modify: `app.R` (add a `source()` line)
- Modify: `tests/testthat/helper-load.R` (add `cpf_env` and `local_app_bindings()`)
- Create: `tests/testthat/helper-fixtures.R`
- Test: `tests/testthat/test-themes-master.R`

**Interfaces:**
- Consumes: `get_themes()`, `get_indicators_master(theme)`, `FALLBACK_THEME` (Task 2); `read_countries_api()`, `get_regions_master()`, `get_income_groups()` (unchanged).
- Produces:
  - `build_themes_master(themes, indicators_by_theme)` — named list keyed by theme id, in tab order. Each element: `list(id, name, sectors, sub_categories, indicators, indicator_ids)` where `sectors` is a character vector (first-appearance order), `sub_categories` and `indicators` are lists keyed by sector name (list order), `indicator_ids` is a tibble `indicator_short`, `indicator_id` or `NULL`.
  - `load_themes_master()` — same shape, from the API.
  - `load_app_masters()` — `list(countries, regions_master, income_group_codes, themes_master)`; `countries` sorted by `country_name`; `income_group_codes` = those of `c("HIC", "UMC", "LMC", "LIC")` the API knows, in that order.
  - test helpers `fx_themes`, `fx_indicators`, `local_app_bindings(...)`.

- [ ] **Step 1: Add the fixtures**

Create `tests/testthat/helper-fixtures.R`:

```r
# Fixture data shaped like the CPF API's responses. Deliberately awkward:
# themes arrive out of tab order, both themes have a "Water" sector and a
# `safe_water` indicator, sub-categories interleave, and list order is not
# alphabetical.

fx_themes <- tibble::tibble(
  theme_id = c("infrastructure", "planet"),
  theme_name = c("Infrastructure", "Planet"),
  order = c(2L, 1L)
)

fx_indicators <- list(
  planet = tibble::tibble(
    short_name = c("forest_area", "water_stress", "safe_water"),
    full_name = c("Forest area", "Level of water stress", "Safely managed drinking water"),
    sector = c("Environment", "Water", "Water"),
    sub_category = c("Green", "Water resources", "WASH"),
    direction = c("higher_is_better", "lower_is_better", "higher_is_better"),
    label = c("Forest area", "Water stress", "Safe water"),
    indicator_id = c("WB_WDI_AG_LND_FRST_ZS", "WB_WDI_ER_H2O_FWST_ZS", "WB_WDI_SH_H2O_SMDW_ZS")
  ),
  infrastructure = tibble::tibble(
    short_name = c(
      "elec_access", "renewable_share", "clean_cooking",
      "safe_water", "internet_users", "mobile_broadband"
    ),
    full_name = c(
      "Access to electricity", "Renewable electricity share", "Access to clean cooking",
      "Safely managed drinking water", "Individuals using the Internet", "Mobile broadband subscriptions"
    ),
    sector = c("Energy", "Energy", "Energy", "Water", "ICT and digital", "ICT and digital"),
    sub_category = c("Access", "Generation", "Access", "WASH", "Access", "Access"),
    direction = "higher_is_better",
    label = c(
      "Electricity access", "Renewables", "Clean cooking",
      "Safe water", "Internet users", "Mobile broadband"
    ),
    indicator_id = c(
      "WB_WDI_EG_ELC_ACCS_ZS", "WB_WDI_EG_ELC_RNEW_ZS", "WB_WDI_EG_CFT_ACCS_ZS",
      "WB_WDI_SH_H2O_SMDW_ZS", "WB_WDI_IT_NET_USER_ZS", "ITU_MOBILE_BB"
    )
  )
)
```

- [ ] **Step 2: Let tests stand in for app functions**

withr 3.0.3 has no `local_bindings()`, and `testthat::local_mocked_bindings()` only targets packages, so add a small helper. Replace the whole of `tests/testthat/helper-load.R` with:

```r
# Loads the app the way app.R does, so the tests exercise the code Posit
# Connect runs. app.R's source() list is the single source of truth, so it is
# parsed here rather than copied.

cpf_root <- normalizePath(testthat::test_path("..", ".."), winslash = "/")
cpf_env <- environment()

cpf_sourced_files <- function(root = cpf_root) {
  lines <- readLines(file.path(root, "app.R"), warn = FALSE)
  hits <- regmatches(lines, regexec('source\\(file\\.path\\("R", "([^"]+)"\\)', lines))
  vapply(Filter(length, hits), `[[`, character(1), 2)
}

for (cpf_file in cpf_sourced_files()) {
  source(file.path(cpf_root, "R", cpf_file), local = TRUE, chdir = TRUE)
}
rm(cpf_file)

# Replaces app functions for the rest of the calling test (e.g. an API client
# with a stand-in) and puts the originals back when the test ends.
local_app_bindings <- function(..., .frame = parent.frame()) {
  replacements <- list(...)
  originals <- mget(names(replacements), envir = cpf_env)
  list2env(replacements, envir = cpf_env)
  withr::defer(list2env(originals, envir = cpf_env), envir = .frame)
}
```

- [ ] **Step 3: Write the failing tests**

Create `tests/testthat/test-themes-master.R`:

```r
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
```

- [ ] **Step 4: Run them to verify they fail**

Run: `& "C:\Program Files\R\R-4.5.2\bin\Rscript.exe" --vanilla -e "testthat::test_file('tests/testthat/test-themes-master.R')"`
Expected: FAIL — `could not find function "build_themes_master"` (and `object 'load_themes_master' not found` from `local_app_bindings()`).

- [ ] **Step 5: Write the registry**

Create `R/themes_master.R`:

```r
# themes_master.R — the theme registry and the app's startup reference data.
#
# A theme is one indicator list, owned by one team. The registry records, per
# theme, its sectors, sub-categories and indicators in the list's own order,
# which is display order everywhere in the app. It is built once at startup
# from GET /themes and GET /indicators?theme=<id>, and never from /get_data,
# whose rows the API sorts alphabetically.

#' Build the theme registry
#'
#' Pure function: it makes no API calls.
#'
#' @param themes Data frame with `theme_id`, `theme_name` and `order`, as
#'   returned by [get_themes()].
#' @param indicators_by_theme Named list with one data frame per theme id, as
#'   returned by [get_indicators_master()]: one row per indicator in the theme's
#'   list order, with at least `short_name`, `sector` and `sub_category`.
#'
#' @return Named list keyed by theme id, in tab order. Each element is a list
#'   with `id`, `name`, `sectors` (in order of first appearance),
#'   `sub_categories` and `indicators` (lists keyed by sector, in list order),
#'   and `indicator_ids` (a tibble of `indicator_short` and `indicator_id`, or
#'   `NULL` when the API sends no Data360 ids). A theme with no indicators is
#'   dropped with a warning.
#' @keywords internal
build_themes_master <- function(themes, indicators_by_theme) {
  themes <- tibble::as_tibble(themes)
  themes <- themes[order(themes$order), , drop = FALSE]

  # Theme ids become Shiny module namespaces and DOM ids.
  bad_id <- !grepl("^[a-z][a-z0-9_]*$", themes$theme_id)
  if (any(bad_id)) {
    stop(
      "Invalid theme id(s): ", paste(themes$theme_id[bad_id], collapse = ", "),
      ". Use lower-case letters, digits and underscores, starting with a letter.",
      call. = FALSE
    )
  }
  if (anyDuplicated(themes$theme_id)) {
    stop("Duplicate theme ids in the theme list.", call. = FALSE)
  }

  registry <- Map(
    .build_theme,
    themes$theme_id,
    themes$theme_name,
    indicators_by_theme[themes$theme_id]
  )
  registry <- Filter(Negate(is.null), registry)
  if (!length(registry)) {
    stop("No theme has any indicators.", call. = FALSE)
  }
  registry
}

# One registry entry. Returns NULL for a theme without indicators.
.build_theme <- function(theme_id, theme_name, indicators) {
  ind <- tibble::as_tibble(indicators %||% tibble::tibble())
  if (!nrow(ind)) {
    warning("Theme '", theme_id, "' has no indicators and is not shown.", call. = FALSE)
    return(NULL)
  }
  missing_cols <- setdiff(c("short_name", "sector", "sub_category"), names(ind))
  if (length(missing_cols)) {
    stop(
      "Indicators for theme '", theme_id, "' lack column(s): ",
      paste(missing_cols, collapse = ", "),
      call. = FALSE
    )
  }

  sectors <- unique(as.character(ind$sector))
  by_sector <- function(col) {
    stats::setNames(
      lapply(sectors, function(s) unique(as.character(ind[[col]][ind$sector == s]))),
      sectors
    )
  }

  list(
    id = theme_id,
    name = theme_name,
    sectors = sectors,
    sub_categories = by_sector("sub_category"),
    indicators = by_sector("short_name"),
    indicator_ids = if ("indicator_id" %in% names(ind)) {
      tibble::tibble(
        indicator_short = as.character(ind$short_name),
        indicator_id = as.character(ind$indicator_id)
      )
    } else {
      NULL
    }
  )
}

#' Load the theme registry from the CPF API
#'
#' Against an API that predates themes (no `/themes` endpoint), falls back to a
#' single Planet theme built from `/indicators` without a theme parameter.
#'
#' @return See [build_themes_master()].
#' @keywords internal
load_themes_master <- function() {
  themes <- get_themes()
  if (is.null(themes)) {
    message("[CPF] Falling back to a single '", FALLBACK_THEME$theme_name, "' theme")
    themes <- tibble::tibble(
      theme_id = FALLBACK_THEME$theme_id,
      theme_name = FALLBACK_THEME$theme_name,
      order = 1L
    )
    indicators_by_theme <- stats::setNames(
      list(get_indicators_master()),
      FALLBACK_THEME$theme_id
    )
  } else {
    indicators_by_theme <- stats::setNames(
      lapply(themes$theme_id, function(id) get_indicators_master(theme = id)),
      themes$theme_id
    )
  }
  build_themes_master(themes, indicators_by_theme)
}

#' Load the reference data the app needs, once per process
#'
#' Called by `app.R` and [run_app()] before the app starts, so no session
#' repeats these requests.
#'
#' @return List with `countries` (sorted by name), `regions_master`,
#'   `income_group_codes` (those of HIC, UMC, LMC and LIC the API knows, in that
#'   order) and `themes_master` (see [build_themes_master()]).
#' @keywords internal
load_app_masters <- function() {
  countries <- read_countries_api()
  list(
    countries = countries[order(countries$country_name), , drop = FALSE],
    regions_master = get_regions_master(),
    income_group_codes = intersect(
      c("HIC", "UMC", "LMC", "LIC"),
      get_income_groups()$income_group_id
    ),
    themes_master = load_themes_master()
  )
}
```

- [ ] **Step 6: Source the new file**

In `app.R`, directly after the line `source(file.path("R", "utils.R"),               chdir = TRUE)`, add:

```r
source(file.path("R", "themes_master.R"),       chdir = TRUE)
```

- [ ] **Step 7: Run the tests to verify they pass**

Run: `& "C:\Program Files\R\R-4.5.2\bin\Rscript.exe" --vanilla -e "testthat::test_dir('tests/testthat')"`
Expected: `[ FAIL 0 | WARN 0 | SKIP 0 | PASS 31 ]`

- [ ] **Step 8: Commit**

```bash
git add R/themes_master.R app.R tests/testthat/helper-load.R tests/testthat/helper-fixtures.R tests/testthat/test-themes-master.R
git commit -m "feat: build the theme registry from /themes and /indicators at startup"
```

---

### Task 4: Load startup data once and order by the theme's list

Still a single theme on screen: the app now runs on `themes_master[[1]]`. **Visible change:** Planet's indicators and sub-category facets follow the Planet list's order instead of the out-of-date constants (Environment's order, and Water's facets become "Water resources", then "WASH"). The Planet team must confirm the order of its list before this ships (spec → Rollout, step 3).

**Files:**
- Modify: `R/utils.R` — `apply_indicator_ordering()` and `apply_subcategory_ordering()`
- Modify: `R/constants.R` — delete `INDICATOR_ORDER` and `SUB_CATEGORY_ORDER`
- Modify: `R/app_server.R`, `app.R`, `R/run_app.R`
- Test: `tests/testthat/test-ordering.R`

**Interfaces:**
- Consumes: `load_app_masters()`, `themes_master` shape (Task 3).
- Produces:
  - `apply_indicator_ordering(data, indicator_order)` — `indicator_short` becomes a factor in list order; unlisted indicators last, in their current order; rows arranged by it.
  - `apply_subcategory_ordering(data, subcategory_order)` — `sub_category` becomes a factor in list order; unlisted last.
  - `app_server(input, output, session, masters)` — `masters` as returned by `load_app_masters()`.

- [ ] **Step 1: Write the failing tests**

Create `tests/testthat/test-ordering.R`:

```r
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
```

- [ ] **Step 2: Run them to verify they fail**

Run: `& "C:\Program Files\R\R-4.5.2\bin\Rscript.exe" --vanilla -e "testthat::test_file('tests/testthat/test-ordering.R')"`
Expected: FAIL — `unused argument (indicator_order = …)` / `unused argument (subcategory_order = …)`.

- [ ] **Step 3: Take the order as an argument**

In `R/utils.R`, replace both functions — from the comment `# Apply canonical indicator ordering per sector` down to the closing `}` of `apply_subcategory_ordering()` — with:

```r
# Order one sector's rows by the theme's list order.
# `indicator_order` is the sector's indicator_short codes from themes_master.
# Indicators the list does not name go last, in their current order.
#' @keywords internal
apply_indicator_ordering <- function(data, indicator_order) {
  if (!"indicator_short" %in% names(data)) {
    return(data)
  }

  available <- unique(data$indicator_short)
  final_order <- c(
    intersect(indicator_order, available),
    setdiff(available, indicator_order)
  )

  data |>
    dplyr::mutate(
      indicator_short = factor(.data$indicator_short, levels = final_order)
    ) |>
    dplyr::arrange(.data$indicator_short)
}

# Set sub-category factor levels to the theme's list order.
# `subcategory_order` is the sector's sub-categories from themes_master.
# Sub-categories the list does not name go last, in their current order.
#' @keywords internal
apply_subcategory_ordering <- function(data, subcategory_order) {
  if (!"sub_category" %in% names(data)) {
    return(data)
  }

  available <- unique(data$sub_category)
  final_order <- c(
    intersect(subcategory_order, available),
    setdiff(available, subcategory_order)
  )

  data |>
    dplyr::mutate(
      sub_category = factor(.data$sub_category, levels = final_order)
    )
}
```

In `R/constants.R`, delete everything from the comment `# Indicator ordering per sector` to the end of the file (the `INDICATOR_ORDER` and `SUB_CATEGORY_ORDER` definitions). The file then ends with the closing `)` of `COUNTRY_CODE_TO_TABLES_API`.

- [ ] **Step 4: Run the ordering tests to verify they pass**

Run: `& "C:\Program Files\R\R-4.5.2\bin\Rscript.exe" --vanilla -e "testthat::test_file('tests/testthat/test-ordering.R')"`
Expected: PASS (6 expectations).

- [ ] **Step 5: Point the server at the registry**

Make these five edits in `R/app_server.R`.

(a) Replace the signature

```r
app_server <- function(
  input,
  output,
  session,
  regions_master = NULL,
  indicators_master = NULL
) {
```

with

```r
app_server <- function(input, output, session, masters) {
  # The first theme only, until the theme tabs are added.
  theme <- masters$themes_master[[1]]
  regions_master <- masters$regions_master
```

(b) Replace the block from `  # --- Data360 indicator id lookup (built once) ------------------` down to and including the `country_choices <- setNames(…)` statement with:

```r
  # --- Data360 indicator id lookup ------------------------------------------
  # The data drawer links each indicator name to its Data360 page. NULL when
  # the API sends no Data360 ids; names then render as plain text.
  indicator_code_lookup <- theme$indicator_ids

  # --- Countries, loaded once per process by load_app_masters() --------------
  countries_data <- masters$countries
  country_choices <- setNames(
    countries_data$country_code, # ISO3 codes as values
    countries_data$country_name # Country names as labels
  )
```

(c) Replace

```r
    fetch_cpf_api_data(
      country_code = iso_r()
      # base_url default used
    )
```

with

```r
    fetch_cpf_api_data(country_code = iso_r(), theme = theme$id)
```

(d) In `sector_bar_data_r`, replace

```r
    sectors <- c("Agriculture", "Climate change", "Environment", "Water")

    all_groups_ref <- available_groups_from_api(api_data)
    # Fetch income groups from API and filter out INX (Not classified)
    # Order: HIC, UMC, LMC, LIC
    income_order <- c("HIC", "UMC", "LMC", "LIC")
    income_groups_master <- get_income_groups() %>%
      dplyr::filter(.data$income_group_id != "INX") %>%
      dplyr::pull(.data$income_group_id) %>%
      factor(levels = income_order) %>%
      forcats::fct_drop() %>%
      as.character()
    income_groups <- intersect(income_groups_master, all_groups_ref)
    region_groups <- setdiff(all_groups_ref, income_groups_master)
```

with

```r
    sectors <- theme$sectors

    all_groups_ref <- available_groups_from_api(api_data)
    # Income groups HIC, UMC, LMC, LIC (INX excluded), loaded once at startup
    income_groups <- intersect(masters$income_group_codes, all_groups_ref)
    region_groups <- setdiff(all_groups_ref, masters$income_group_codes)
```

Then replace the two remaining occurrences of `sectors <- c("Agriculture", "Climate change", "Environment", "Water")` (in `output$plot_sector_grid` and `output$sector_summary_text`) with `sectors <- theme$sectors`.

(e) In `df_ind_unified`, replace

```r
      # Apply canonical indicator ordering for this sector
      apply_indicator_ordering(sector = sector) |>
      # Apply canonical subcategory ordering for this sector
      apply_subcategory_ordering(sector = sector)
```

with

```r
      # Display order is the theme's list order, from themes_master
      apply_indicator_ordering(indicator_order = theme$indicators[[sector]]) |>
      apply_subcategory_ordering(subcategory_order = theme$sub_categories[[sector]])
```

- [ ] **Step 6: Load the masters once and pass them to the server**

In `app.R`, replace the block from `# ---- Fetch master reference data once at startup ----------------------------` to the end of the file with:

```r
# ---- Fetch reference data once at startup -----------------------------------
# Countries, regions, income groups and the theme registry, shared by every
# session.
masters <- load_app_masters()

# Contextual help, published by the cpf-methodology repository. Falls back to
# the snapshot in inst/ if the fetch fails, so a methodology outage degrades the
# help rather than blocking startup.
load_methodology_context()

# ---- Launch -----------------------------------------------------------------
shiny::shinyApp(
  ui     = app_ui,
  server = function(input, output, session) {
    app_server(input, output, session, masters = masters)
  }
)
```

Replace the whole of `R/run_app.R` with:

```r
# run_app.R

#' Launch the Planet Diagnostics app
#' @export
run_app <- function() {
  # Contextual help; falls back to the bundled snapshot if the fetch fails.
  load_methodology_context()
  masters <- load_app_masters()
  shiny::shinyApp(
    ui = app_ui,
    server = function(input, output, session) {
      app_server(input, output, session, masters = masters)
    }
  )
}
```

- [ ] **Step 7: Run the whole suite**

Run: `& "C:\Program Files\R\R-4.5.2\bin\Rscript.exe" --vanilla -e "testthat::test_dir('tests/testthat')"`
Expected: `[ FAIL 0 | WARN 0 | SKIP 0 | PASS 37 ]`

- [ ] **Step 8: Check the app by hand against today's production API**

Run: `& "C:\Program Files\R\R-4.5.2\bin\Rscript.exe" --no-init-file -e "shiny::runApp('app.R', launch.browser = TRUE)"`
First confirm which cpf-api build prod runs (see Global Constraints); the order and link checks below hold only on the pins-based build.
Expected in the console: `GET …/themes`, then `[CPF API] /themes not found: this API predates themes` and `[CPF] Falling back to a single 'Planet' theme`; then `GET …/get_data?country=SEN&theme=planet`. In the browser the Sectors grid and the Indicators tab render as before, except that indicator order follows the Planet list, and the data drawer's links still open Data360. Stop the app with Ctrl+C.

- [ ] **Step 9: Commit**

```bash
git add R/utils.R R/constants.R R/app_server.R app.R R/run_app.R tests/testthat/test-ordering.R
git commit -m "refactor: load reference data once and order indicators by the theme's list"
```

---

### Task 5: Income-group colour and sector labels as written

Today any sector name outside Planet's four crashes both plot functions: `cpf_subcategory_colors` is an atomic vector, so `[["Ict And Digital"]]` throws `subscript out of bounds` before the `is.null()` fallback runs.

**Files:**
- Modify: `R/viz_design.R` — `cpf_palette`, `cpf_subcategory_colors` roxygen
- Modify: `R/excel_plots.R` — both plot functions
- Test: `tests/testthat/test-plots.R`

**Interfaces:**
- Produces: `cpf_palette$income_group` (`"#5DA5DA"`). `plot_bar_chart_comparison_against_groups()` and `plot_indicator_bars_three_groups()` lose the `subcategory_colors` argument; their `subcategory` argument is the sector label, printed exactly as given.

- [ ] **Step 1: Write the failing tests**

Create `tests/testthat/test-plots.R`:

```r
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
```

- [ ] **Step 2: Run them to verify they fail**

Run: `& "C:\Program Files\R\R-4.5.2\bin\Rscript.exe" --vanilla -e "testthat::test_file('tests/testthat/test-plots.R')"`
Expected: FAIL — `subscript out of bounds` in all three tests.

- [ ] **Step 3: Add the role colour**

In `R/viz_design.R`, inside `cpf_palette`, directly after the line `  region = "#BFBD3Bff", # region benchmark (yellow)`, add:

```r
  income_group = "#5DA5DA", # income-group benchmark, in every theme and sector (blue)
```

In the `cpf_subcategory_colors` roxygen, replace

```r
#' Ready-to-pass named vector for `subcategory_colors` arguments in the
#' `plot_bar_chart_*` and `plot_indicator_bars_*` families.
```

with

```r
#' Named vector used by [cpf_scale_fill_sectors()] and
#' [cpf_scale_color_sectors()]. Covers the four Planet sectors only; the app's
#' plots colour income-group bars with `cpf_palette$income_group` instead.
```

- [ ] **Step 4: Use it in the bar chart, and keep the label as written**

In `R/excel_plots.R`, in the roxygen of `plot_bar_chart_comparison_against_groups()`:
- replace the three `@param subcategory` lines (`#' @param subcategory Character: sub-category to color non-country bars, e.g.,` … `#'   Variants like "climate_change" are accepted.`) with

```r
#' @param subcategory Character: the sector's display label, used as the plot
#'   title exactly as written, e.g. "Climate change" or "ICT and digital".
```

- replace

```r
#'   `cpf_palette$region` instead of the subcategory colour.
#' @param subcategory_colors Named character vector mapping subcategory -> hex color.
```

with

```r
#'   `cpf_palette$region` instead of the income-group colour
#'   (`cpf_palette$income_group`).
```

In the signature, delete the line `  subcategory_colors = cpf_subcategory_colors,`.

In the body, replace

```r
  # --- Resolve subcategory label & color --------------------------------------
  subcat_clean <- subcategory %>%
    stringr::str_replace_all("_", " ") %>%
    stringr::str_to_title()

  fill_default <- subcategory_colors[[subcat_clean]]
  if (is.null(fill_default)) {
    fill_default <- cpf_palette$fallback
  }
```

with

```r
  # Income-group bars share one colour in every theme and sector
  fill_default <- cpf_palette$income_group
```

and in its `ggplot2::labs(...)` call replace `title = subcat_clean,` with `title = subcategory,`.

- [ ] **Step 5: Same in the indicator chart**

In `R/excel_plots.R`, in the roxygen of `plot_indicator_bars_three_groups()`:
- replace `#' @param subcategory Character, e.g. "Environment", "Water"` with

```r
#' @param subcategory Character: the sector's display label, used in the title
#'   exactly as written, e.g. "Environment" or "ICT and digital"
```

- delete the line `#' @param subcategory_colors Named vector assigning hex colors`
- in `@examples`, replace `#'   subcategory = "environment",` with `#'   subcategory = "Environment",`

In the signature, delete the line `  subcategory_colors = cpf_subcategory_colors,`.

In the body, replace

```r
  # ...existing code...
  subcat_clean <- subcategory %>%
    stringr::str_replace_all("_", " ") %>%
    stringr::str_to_title()

  group_fill <- subcategory_colors[[subcat_clean]]
  if (is.null(group_fill)) {
    group_fill <- cpf_palette$fallback
  }
```

with

```r
  # Income-group bars share one colour in every theme and sector
  group_fill <- cpf_palette$income_group
```

replace `paste0(subcat_clean, " Indicators vs. Peer Countries by Percentile"),` with `paste0(subcategory, " Indicators vs. Peer Countries by Percentile"),`

and replace `sub_category = forcats::fct_explicit_na(sub_category, na_level = "Other")` with

```r
      sub_category = forcats::fct_na_value_to_level(sub_category, level = "Other")
```

(`fct_explicit_na()` is deprecated; the new test would otherwise report a deprecation warning. Same behaviour: missing sub-categories become "Other".)

- [ ] **Step 6: Run the whole suite**

Run: `& "C:\Program Files\R\R-4.5.2\bin\Rscript.exe" --vanilla -e "testthat::test_dir('tests/testthat')"`
Expected: `[ FAIL 0 | WARN 0 | SKIP 0 | PASS 43 ]`. A search of `R/excel_plots.R` for `subcat_clean` or `subcategory_colors` finds nothing.

- [ ] **Step 7: Commit**

```bash
git add R/viz_design.R R/excel_plots.R tests/testthat/test-plots.R
git commit -m "fix: colour income-group bars by role and keep sector labels as written"
```

---

### Task 6: Theme module, sector panels and the header country select

Still one theme on screen — the first in `themes_master`. The page gains a country select in the header, the 2×2 image becomes one panel per sector, and a theme with no data for the country shows an empty state.

**Files:**
- Create: `R/mod_theme.R`
- Rewrite: `R/app_server.R`
- Modify: `R/app_ui.R`, `app.R`, `R/run_app.R`
- Modify: `R/excel_plots.R` — remove `bar_slot_pt`
- Modify: `tests/testthat/helper-fixtures.R` — add `fx_get_data()`, `fx_masters()`
- Test: `tests/testthat/test-mod-theme.R`, `tests/testthat/test-app-ui.R`

**Interfaces:**
- Consumes: `themes_master` entries (Task 3); `fetch_cpf_api_data(country_code, theme)` (Task 2); `apply_*_ordering()` (Task 4); plot functions (Task 5); existing `available_groups_from_api()`, `.norm_sector()`, `.get_sector_performance_tier()`, `prep_bar_input_country_vs_groups()`, `get_income_code_from_api()`, `prep_indicator_wide_merged_three_groups()`, `extract_data_for_plot()`, `extract_data_for_table()`, `render_indicator_table_three_groups()`, `compute_sector_outperformance()`, `format_sector_summary_html()`, `ctx_info()`, `ctx_term_list()`, `ctx_doc_link()`.
- Produces:
  - `sector_grid_ui(ns, sectors)` — ids `open_sector_<i>`, `sector_plot_<i>`, `sector_click_<i>` (by position); button `aria-label` `"View {sector} indicators"`.
  - `theme_ui(id, theme)`; `theme_server(id, theme, country_r, countries, regions_master, income_group_codes, fetch_data = fetch_cpf_api_data)`. Sub-tabset id `view` with values `"sectors"` / `"indicators"`; sector select id `sector`; outputs `status`, `grid_title`, `sector_plot_<i>`, `sector_summary_text`, `performance_legend_box`, `plot_indicators`, `table_indicators`; reactives `sector_bar_data_r()` (`list(bar_data, region_groups, income_code)`, `bar_data[[i]]` `NULL` for a sector the API left out), `x_limits_r()`, `df_ind_unified()`.
  - `app_ui(request, masters)`: header `selectInput("iso")`.
  - test helpers `fx_get_data(theme_id, drop_sector = NULL)`, `fx_masters()`.

- [ ] **Step 1: Add the `/get_data` and masters fixtures**

Append to `tests/testthat/helper-fixtures.R`:

```r

# A /get_data response for one theme and one Senegal-like country (LMC, SSF).
# Rows are sorted by sector then indicator, as the API sorts them. A sector in
# `drop_sector` is left out entirely, as the API does when the country has no
# data in it.
fx_get_data <- function(theme_id, drop_sector = NULL) {
  ind <- fx_indicators[[theme_id]]
  ind <- ind[!ind$sector %in% drop_sector, , drop = FALSE]
  ind <- ind[order(ind$sector, ind$short_name), , drop = FALSE]
  country_pr <- seq(0.2, 0.6, length.out = nrow(ind))
  sectors <- unique(ind$sector)

  list(
    theme = theme_id,
    values = tibble::tibble(
      sector = ind$sector,
      indicator_short = ind$short_name,
      indicator_full = ind$full_name,
      label = ind$label,
      direction = ind$direction,
      country_best_year = "2022",
      country_value = country_pr * 100,
      group_mean_income_group = 45,
      group_mean_region = 40
    ),
    percentile_rank = tibble::tibble(
      sector = ind$sector,
      indicator_short = ind$short_name,
      indicator_full = ind$full_name,
      label = ind$label,
      direction = ind$direction,
      sub_category = ind$sub_category,
      country_best_year = "2022",
      country_pr = country_pr,
      mean_pr_HIC = 0.7,
      mean_pr_LIC = 0.3,
      mean_pr_LMC = 0.45,
      mean_pr_UMC = 0.55,
      mean_pr_SSF = 0.4
    ),
    percentile_rank_sector_mean = tibble::tibble(
      sector = sectors,
      income_group = "LMC",
      country_relative_performance = "beat_income_group",
      mean_pr_HIC = 70,
      mean_pr_LMC = 45,
      mean_pr_UMC = 55,
      mean_pr_LIC = 30,
      mean_pr_SSF = 40,
      country_pr = 50
    ),
    distance = tibble::tibble()
  )
}

# What load_app_masters() returns, built from the fixtures. A function because
# build_themes_master() is sourced after this helper runs.
fx_masters <- function() {
  list(
    countries = tibble::tibble(
      country_code = c("KEN", "SEN"),
      country_name = c("Kenya", "Senegal")
    ),
    regions_master = tibble::tibble(
      region_id = c("LCN", "SSF"),
      region_name = c("Latin America & Caribbean", "Sub-Saharan Africa")
    ),
    income_group_codes = c("HIC", "UMC", "LMC", "LIC"),
    themes_master = build_themes_master(fx_themes, fx_indicators)
  )
}
```

- [ ] **Step 2: Write the failing module tests**

Create `tests/testthat/test-mod-theme.R`:

```r
# Stands in for fetch_cpf_api_data(): serves fixtures and records its calls.
# With status = 404 it fails the way httr2 does when a theme has no data.
fake_fetch <- function(drop_sector = NULL, status = 200L) {
  calls <- new.env()
  calls$log <- list()
  fetch <- function(country_code, theme) {
    calls$log <- c(calls$log, list(c(country = country_code, theme = theme)))
    if (status == 404L) {
      stop(errorCondition(
        "HTTP 404 Not Found.",
        class = c("httr2_http_404", "httr2_http", "httr2_error")
      ))
    }
    fx_get_data(theme, drop_sector = drop_sector)
  }
  attr(fetch, "calls") <- calls
  fetch
}

theme_args <- function(theme_id = "infrastructure", fetch_data = fake_fetch()) {
  masters <- fx_masters()
  list(
    theme = masters$themes_master[[theme_id]],
    country_r = shiny::reactive("SEN"),
    countries = masters$countries,
    regions_master = masters$regions_master,
    income_group_codes = masters$income_group_codes,
    fetch_data = fetch_data
  )
}

test_that("sector_grid_ui() gives each sector a panel and a named button", {
  html <- as.character(sector_grid_ui(shiny::NS("infra"), c("Energy", "ICT and digital")))
  expect_match(html, 'id="infra-open_sector_2"', fixed = TRUE)
  expect_match(html, 'id="infra-sector_plot_1"', fixed = TRUE)
  expect_match(html, 'aria-label="View ICT and digital indicators"', fixed = TRUE)
})

test_that("a theme fetches its own data and builds one bar set per sector", {
  fetch <- fake_fetch()
  shiny::testServer(theme_server, args = theme_args(fetch_data = fetch), {
    bars <- sector_bar_data_r()$bar_data
    expect_length(bars, 3)
    expect_true(all(vapply(bars, function(b) "SEN" %in% b$name, logical(1))))
    expect_equal(attr(fetch, "calls")$log, list(c(country = "SEN", theme = "infrastructure")))
  })
})

test_that("every panel shares one x-axis range", {
  shiny::testServer(theme_server, args = theme_args(), {
    # Highest bar is HIC at 0.70; 20% headroom
    expect_equal(x_limits_r(), c(0, 0.84))
  })
})

test_that("indicators follow the theme's list order, not the API's row order", {
  shiny::testServer(theme_server, args = theme_args(), {
    session$setInputs(sector = "Energy")
    d <- df_ind_unified()
    expect_equal(
      as.character(d$indicator_short),
      c("elec_access", "renewable_share", "clean_cooking")
    )
    expect_equal(levels(d$sub_category), c("Access", "Generation"))
  })
})

test_that("a sector without data blanks only its own panel", {
  args <- theme_args(fetch_data = fake_fetch(drop_sector = "Water"))
  shiny::testServer(theme_server, args = args, {
    expect_null(sector_bar_data_r()$bar_data[[2]])
    expect_error(output$sector_plot_2, "No Water data for this country")
    expect_match(output$sector_summary_text$html, "Senegal")
  })
})

test_that("a theme with no data for the country shows the empty state", {
  args <- theme_args(fetch_data = fake_fetch(status = 404L))
  shiny::testServer(theme_server, args = args, {
    expect_match(
      output$status$html,
      "No Infrastructure data is available for Senegal.",
      fixed = TRUE
    )
  })
})

test_that("a sector's button opens that sector in the Indicators view", {
  opened <- new.env()
  testthat::local_mocked_bindings(
    updateSelectInput = function(session, inputId, ..., selected = NULL) {
      opened$sector <- selected
    },
    updateTabsetPanel = function(session, inputId, selected = NULL) {
      opened$view <- selected
    },
    .package = "shiny"
  )
  shiny::testServer(theme_server, args = theme_args(), {
    session$setInputs(open_sector_2 = 1)
    expect_equal(opened$sector, "Water")
    expect_equal(opened$view, "indicators")
  })
})
```

(`update*()` functions are no-ops inside `testServer()`, so the last test replaces them to see what the observer asked for.)

- [ ] **Step 3: Write the failing page tests**

Create `tests/testthat/test-app-ui.R`:

```r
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
```

- [ ] **Step 4: Run them to verify they fail**

Run: `& "C:\Program Files\R\R-4.5.2\bin\Rscript.exe" --vanilla -e "testthat::test_dir('tests/testthat')"`
Expected: FAIL — `could not find function "sector_grid_ui"` / `"theme_server"` in `test-mod-theme.R`, and `unused argument (masters)` in `test-app-ui.R`.

- [ ] **Step 5: Write the module**

Create `R/mod_theme.R`:

```r
# mod_theme.R — one theme's dashboard, as a Shiny module.
#
# theme_ui() / theme_server() hold everything that belongs to one theme: the
# sidebar, the Sectors and Indicators sub-tabs, and the data drawer. The app
# creates one instance per theme, so each theme keeps its own sector, sub-tab
# and drawer state.
#
# Every output lives inside the theme's tab. Shiny suspends outputs in hidden
# tabs, so a theme calls /get_data only once its tab is shown. Keep it that
# way: no output outside the tab, and no observer that reads the data.

# One panel per sector: a header with the sector name and a button that opens
# its indicators, above its bar chart. Ids use the sector's position, because
# sector names are free text.
#' @keywords internal
sector_grid_ui <- function(ns, sectors) {
  shiny::div(
    class = "sector-grid",
    lapply(seq_along(sectors), function(i) {
      shiny::div(
        class = "sector-panel",
        shiny::div(
          class = "sector-panel-header",
          shiny::h4(sectors[[i]]),
          shiny::actionButton(
            ns(paste0("open_sector_", i)),
            label = "View indicators →",
            class = "sector-link",
            `aria-label` = paste("View", sectors[[i]], "indicators")
          )
        ),
        shinycssloaders::withSpinner(
          shiny::plotOutput(
            ns(paste0("sector_plot_", i)),
            height = "230px",
            click = ns(paste0("sector_click_", i))
          ),
          type = 8,
          color = "#1E4D8C"
        )
      )
    })
  )
}

#' Theme dashboard UI
#'
#' @param id Module id: the theme id.
#' @param theme One entry of `themes_master` (see [build_themes_master()]).
#' @return A [shiny::tagList()].
#' @keywords internal
theme_ui <- function(id, theme) {
  ns <- shiny::NS(id)

  shiny::tagList(
    shiny::sidebarLayout(
      shiny::sidebarPanel(
        width = 3,
        class = "sidebar",
        # Controls for the Indicators view
        shiny::conditionalPanel(
          condition = "input.view == 'indicators'",
          ns = ns,
          shiny::tags$label(class = "sidebar-label", `for` = ns("sector"), "Sector"),
          shiny::selectInput(
            inputId = ns("sector"),
            label = NULL,
            choices = theme$sectors,
            selected = theme$sectors[[1]]
          ),
          shiny::helpText("Choose a sector to view its indicators."),
          shiny::actionButton(
            inputId = ns("toggle_data_drawer"),
            label = "View Data",
            class = "btn btn-primary",
            style = "width: 100%;"
          )
        ),
        # Description section for the Sectors view.
        # The prose orients the reader to this view; the term list below it
        # carries the methodology, sourced from the published bundle.
        shiny::conditionalPanel(
          condition = "input.view == 'sectors'",
          ns = ns,
          shiny::tags$label(
            class = "sidebar-label",
            "About this view"
          ),
          shiny::div(
            class = "help-text",
            paste0(
              "The bars show scores for each ", theme$name, " sector for the selected country, ",
              "its regional group, and income groups. A higher score indicates better performance ",
              "and shows how the selected country compares with these groups. The scores are ",
              "calculated using a set of indicators for each sector."
            )
          ),
          ctx_term_list(
            keys = c(
              "score",
              "sector-average",
              "income-group-benchmark",
              "region-benchmark",
              "peer-comparison"
            ),
            labels = c(
              "What a score means",
              "How a sector bar is built",
              "The income-group bar",
              "The region bar",
              "Reading against peers"
            )
          ),
          ctx_doc_link()
        ),
        # Description section for the Indicators view
        shiny::conditionalPanel(
          condition = "input.view == 'indicators'",
          ns = ns,
          shiny::hr(),
          shiny::tags$label(
            class = "sidebar-label",
            "About this view"
          ),
          shiny::div(
            class = "help-text",
            "The bars show scores for each indicator for the selected country, its regional group, and income groups. Bar length is the score, so a longer bar is better performance. Indicators where a lower value is better are drawn downwards to set them apart — a long downward bar is still a good result."
          ),
          ctx_term_list(
            keys = c(
              "score",
              "direction",
              "reference-year",
              "coverage-window",
              "data-availability"
            ),
            labels = c(
              "What a score means",
              "Why some bars point down",
              "Which year is compared",
              "Rows marked >2010",
              "Missing indicators"
            )
          ),
          ctx_doc_link()
        )
      ),
      shiny::mainPanel(
        class = "main-panel",
        # Empty state, shown when the theme has no data for the country
        shiny::uiOutput(ns("status")),
        shiny::tabsetPanel(
          id = ns("view"),
          shiny::tabPanel(
            "Sectors",
            value = "sectors",
            shiny::div(
              class = "sectors-view",
              shiny::div(
                class = "sectors-main",
                style = paste0("min-width: ", PLOT_MIN_WIDTH_PX, "px;"),
                shiny::textOutput(ns("grid_title"), container = shiny::h3),
                sector_grid_ui(ns, theme$sectors),
                shiny::div(
                  class = "grid-footnote",
                  shiny::span("* Indicates the country's income group"),
                  shiny::span("Higher percentile →")
                )
              ),
              shiny::div(
                class = "sectors-side",
                shiny::uiOutput(ns("sector_summary_text")),
                shiny::uiOutput(ns("performance_legend_box"))
              )
            )
          ),
          shiny::tabPanel(
            "Indicators",
            value = "indicators",
            shiny::div(
              style = paste0(
                "min-width: ",
                PLOT_MIN_WIDTH_PX,
                "px; overflow-x: auto; overflow-y: clip; margin: 0px -12px; padding: 16px 12px;"
              ),
              shinycssloaders::withSpinner(
                ggiraph::girafeOutput(ns("plot_indicators"), height = "600px"),
                type = 8,
                color = "#1E4D8C"
              )
            )
          )
        )
      )
    ),
    # Slide-out drawer for the indicator values. It stays inside the theme's
    # tab, so it is hidden, and its table suspended, while another theme shows.
    shiny::div(
      id = ns("data_drawer"),
      class = "data-drawer",
      shiny::div(
        class = "drawer-header",
        shiny::h4(
          style = "margin: 0;",
          ctx_info("reference-year", label = "Indicator Values")
        ),
        shiny::actionButton(
          inputId = ns("close_data_drawer"),
          label = "×",
          class = "drawer-close-btn"
        )
      ),
      DT::DTOutput(ns("table_indicators"))
    )
  )
}

#' Theme dashboard server
#'
#' @param id Module id: the theme id.
#' @param theme One entry of `themes_master` (see [build_themes_master()]).
#' @param country_r Reactive returning the selected ISO3 code.
#' @param countries Countries master (`country_code`, `country_name`).
#' @param regions_master Regions master (`region_id`), used to colour region bars.
#' @param income_group_codes Income-group codes to show, in bar order.
#' @param fetch_data Function `(country_code, theme)` returning the `/get_data`
#'   response. Tests replace it.
#' @keywords internal
theme_server <- function(
  id,
  theme,
  country_r,
  countries,
  regions_master,
  income_group_codes,
  fetch_data = fetch_cpf_api_data
) {
  shiny::moduleServer(id, function(input, output, session) {
    country_name_r <- shiny::reactive({
      iso3 <- country_r()
      name <- countries$country_name[countries$country_code == iso3][1]
      if (is.na(name)) iso3 else name
    })

    # --- Data -----------------------------------------------------------------
    # NULL when the API has no data for this theme and country (HTTP 404).
    api_data_r <- shiny::reactive({
      tryCatch(
        fetch_data(country_r(), theme = theme$id),
        # A 422 (unknown theme: the API restarted with another theme list) is
        # deliberately not caught, so it shows as an error until the app restarts.
        httr2_http_404 = function(e) NULL
      )
    })

    # Stops the calling output quietly when there is no data; output$status
    # explains why.
    theme_data_r <- shiny::reactive({
      api_data <- api_data_r()
      shiny::validate(shiny::need(!is.null(api_data), message = FALSE))
      api_data
    })

    output$status <- shiny::renderUI({
      if (!is.null(api_data_r())) {
        return(NULL)
      }
      shiny::div(
        class = "empty-state",
        paste0("No ", theme$name, " data is available for ", country_name_r(), ".")
      )
    })

    # --- Sectors view ---------------------------------------------------------
    # One bar set per sector, in list order. NULL for a sector the API left
    # out because the country has no data in it.
    sector_bar_data_r <- shiny::reactive({
      api_data <- theme_data_r()
      iso3 <- country_r()

      all_groups <- available_groups_from_api(api_data)
      income_groups <- intersect(income_group_codes, all_groups)
      region_groups <- setdiff(all_groups, income_group_codes)

      sector_means <- tibble::as_tibble(
        api_data$percentile_rank_sector_mean %||% tibble::tibble()
      )
      sectors_present <- .norm_sector(sector_means$sector %||% character())

      bar_data <- lapply(theme$sectors, function(sec) {
        if (!.norm_sector(sec) %in% sectors_present) {
          return(NULL)
        }
        prep_bar_input_country_vs_groups(
          api_data = api_data,
          sector = sec,
          country_code = iso3,
          include_groups = c(income_groups, region_groups),
          prefer_sector_means = TRUE,
          performance_tier = .get_sector_performance_tier(api_data, sec)
        )
      })

      list(
        bar_data = bar_data,
        region_groups = region_groups,
        income_code = get_income_code_from_api(api_data)
      )
    })

    # Shared by every panel, so bars compare across sectors: 20% headroom above
    # the highest value, capped at 1.
    x_limits_r <- shiny::reactive({
      values <- suppressWarnings(
        as.numeric(unlist(lapply(sector_bar_data_r()$bar_data, `[[`, "value")))
      )
      values <- values[is.finite(values)]
      c(0, if (length(values)) min(1, max(values) * 1.2) else 1)
    })

    output$grid_title <- shiny::renderText({
      paste0(country_name_r(), " vs Income Groups & Region — Sector Averages")
    })

    lapply(seq_along(theme$sectors), function(i) {
      sector <- theme$sectors[[i]]

      output[[paste0("sector_plot_", i)]] <- shiny::renderPlot(
        {
          bdr <- sector_bar_data_r()
          bar_data <- bdr$bar_data[[i]]
          shiny::validate(
            shiny::need(!is.null(bar_data), paste("No", sector, "data for this country."))
          )
          limits <- x_limits_r()
          plot_bar_chart_comparison_against_groups(
            data = bar_data,
            subcategory = sector,
            country_name = country_r(),
            country_income_code = bdr$income_code %||% NA_character_,
            regions_master = regions_master,
            value_accuracy = 1,
            reorder = TRUE,
            y_min = limits[[1]],
            y_max = limits[[2]]
          ) +
            # The panel header already names the sector
            ggplot2::labs(title = NULL)
        },
        res = 96
      )

      open_sector <- function() {
        shiny::updateSelectInput(session, "sector", selected = sector)
        shiny::updateTabsetPanel(session, "view", selected = "indicators")
      }
      shiny::observeEvent(input[[paste0("open_sector_", i)]], open_sector())
      shiny::observeEvent(input[[paste0("sector_click_", i)]], open_sector())
    })

    output$sector_summary_text <- shiny::renderUI({
      bdr <- sector_bar_data_r()
      has_data <- !vapply(bdr$bar_data, is.null, logical(1))

      outperformance <- compute_sector_outperformance(
        bar_data_list = bdr$bar_data[has_data],
        sectors = theme$sectors[has_data],
        income_group_code = bdr$income_code %||% NA_character_,
        region_codes = bdr$region_groups
      )

      shiny::div(
        class = "sector-summary-box",
        shiny::tags$h5(
          class = "sector-summary-title",
          ctx_info("sector-average", label = "Performance summary")
        ),
        shiny::HTML(paste0(
          "<p>", format_sector_summary_html(country_name_r(), outperformance), "</p>"
        ))
      )
    })

    output$performance_legend_box <- shiny::renderUI({
      legend_html <- paste0(
        "<ul class='performance-legend-list'>",
        "<li><span class='legend-color' style='background-color: ", cpf_palette$country_beat_none, ";'></span>",
        "Does not outperform income group or region</li>",
        "<li><span class='legend-color' style='background-color: ", cpf_palette$country_beat_one, ";'></span>",
        "Outperforms income group or region</li>",
        "<li><span class='legend-color' style='background-color: ", cpf_palette$country_beat_both, ";'></span>",
        "Outperforms both income group and region</li>",
        "</ul>"
      )

      shiny::div(
        class = "performance-legend-box",
        # Titled so the info marker has somewhere to sit: this legend is where
        # "why is the country bar that colour?" actually gets asked.
        shiny::tags$h5(
          class = "sector-summary-title",
          ctx_info("peer-comparison", label = "Country bar colour")
        ),
        shiny::HTML(legend_html)
      )
    })

    # --- Indicators view and data drawer ---------------------------------------
    selected_sector_r <- shiny::reactive({
      input$sector %||% theme$sectors[[1]]
    })

    # One table for the chart and the drawer: raw values and percentile ranks,
    # in the theme's list order.
    df_ind_unified <- shiny::reactive({
      sector <- selected_sector_r()
      d <- prep_indicator_wide_merged_three_groups(
        api_data = theme_data_r(),
        sector = sector,
        country_code = country_r()
      )
      shiny::validate(shiny::need(nrow(d) > 0, paste("No", sector, "data for this country.")))
      d |>
        apply_indicator_ordering(indicator_order = theme$indicators[[sector]]) |>
        apply_subcategory_ordering(subcategory_order = theme$sub_categories[[sector]])
    })

    output$plot_indicators <- ggiraph::renderGirafe({
      # clientData is not namespaced: the key carries the output's full id
      width_key <- paste0("output_", session$ns("plot_indicators"), "_width")
      plot_indicator_bars_three_groups(
        data = extract_data_for_plot(df_ind_unified()),
        subcategory = selected_sector_r(),
        country_code = country_r(),
        bar_width = 0.70,
        plot_width_px = session$clientData[[width_key]] %||% PLOT_MIN_WIDTH_PX,
        interactive = TRUE
      )
    })

    output$table_indicators <- DT::renderDT(
      {
        df_ind_table <- extract_data_for_table(df_ind_unified())

        # Attach the Data360 indicator id so the renderer can link each name
        if (!is.null(theme$indicator_ids)) {
          df_ind_table <- df_ind_table |>
            dplyr::mutate(indicator_short = as.character(.data$indicator_short)) |>
            dplyr::left_join(theme$indicator_ids, by = "indicator_short")
        }

        render_indicator_table_three_groups(df_ind_table, plot_width_px = 400)
      }
    )

    drawer_open <- shiny::reactiveVal(FALSE)

    shiny::observeEvent(input$toggle_data_drawer, {
      # shinyjs namespaces the id itself inside a module
      if (drawer_open()) {
        shinyjs::removeClass(id = "data_drawer", class = "open")
      } else {
        shinyjs::addClass(id = "data_drawer", class = "open")
      }
      drawer_open(!drawer_open())
    })

    shiny::observeEvent(input$close_data_drawer, {
      shinyjs::removeClass(id = "data_drawer", class = "open")
      drawer_open(FALSE)
    })
  })
}
```

Notes on what changed relative to the old `app_server()` body, so a reviewer can check nothing was lost:
- `renderDT()` no longer receives `options = list(...)`: DT ignored them (it warns `renderDataTable ignores ... arguments when expr yields a datatable object`); `render_indicator_table_three_groups()` sets the table options itself.
- The old sidebar's leading `hr()` sat under the country select, which now lives in the header, so the Sectors view's help starts without a rule.
- Every panel keeps its y-axis labels (the plot function's default `show_y_axis = TRUE`). Today the right-hand panels hide them, which widens their plot area and draws the same value as a longer bar.

- [ ] **Step 6: Replace the server with the shell**

Replace the whole of `R/app_server.R` with:

```r
#' @title App Server
#' @keywords internal
app_server <- function(input, output, session, masters) {
  # --- Reactive ISO3 (from the country dropdown in the header) ---------------
  iso_r <- shiny::reactive({
    iso <- input$iso %||% "SEN"
    # Simple validation (dropdown ensures it's a valid ISO3)
    if (!nchar(iso) == 3) {
      return("SEN")
    }
    toupper(iso)
  })

  # The first theme only, until the theme tabs are added.
  theme <- masters$themes_master[[1]]
  theme_server(
    theme$id,
    theme = theme,
    country_r = iso_r,
    countries = masters$countries,
    regions_master = masters$regions_master,
    income_group_codes = masters$income_group_codes
  )
}
```

(This drops the old `library(dplyr)`, `library(ggplot2)`, `library(gridExtra)` block with the rest of the body.)

- [ ] **Step 7: Rebuild the page shell**

Four edits in `R/app_ui.R`.

(a) Replace `app_ui <- function(request) {` with `app_ui <- function(request, masters) {`.

(b) Replace

```r
    tags$head(
      tags$style(HTML(
```

with

```r
    shiny::tags$head(
      shiny::tags$style(shiny::HTML(
```

(The bare calls only resolved because Shiny happens to be attached when the app runs; the tests do not attach it. CLAUDE.md already asks for `shiny::`.)

(c) Inside the CSS string, directly after the `.legend-color { … }` rule (the rule ending `border: 1px solid rgba(0, 0, 0, 0.1);` and `}`), before the closing `"`, insert:

```css

        /* === Header: title and the shared country selection === */
        .page-header {
          display: flex;
          align-items: center;
          justify-content: space-between;
          gap: 16px;
          position: relative;
          z-index: 20; /* country dropdown above the plots, below the drawer */
        }

        .header-country .form-group {
          display: flex;
          align-items: center;
          gap: 8px;
          margin: 0;
        }

        .header-country label {
          color: white;
          font-weight: 600;
          margin: 0;
        }

        /* === Sectors view: one panel per sector === */
        .sectors-view {
          display: flex;
          align-items: flex-start;
          gap: 20px;
          margin: 0px -12px;
          padding: 16px 12px 24px 12px;
        }

        .sectors-main {
          flex: 3;
          overflow-x: auto;
        }

        .sectors-main h3 {
          color: #002244;
          font-size: 16px;
          font-weight: 700;
          text-align: center;
          margin: 0 0 12px 0;
        }

        .sectors-side {
          flex: 1;
          min-width: 200px;
          max-width: 260px;
          padding-top: 4px;
        }

        .sector-grid {
          display: grid;
          grid-template-columns: repeat(2, minmax(0, 1fr));
          gap: 12px 16px;
        }

        .sector-panel {
          border: 1px solid #BDBDBD;
          border-radius: 4px;
          padding: 8px 8px 0 8px;
          background: white;
        }

        .sector-panel:hover,
        .sector-panel:focus-within {
          border-color: #1E4D8C;
        }

        .sector-panel-header {
          display: flex;
          align-items: center;
          justify-content: space-between;
          gap: 8px;
        }

        .sector-panel-header h4 {
          color: #002244;
          font-size: 15px;
          font-weight: 700;
          margin: 0;
        }

        .sector-link {
          background: none;
          border: none;
          color: #1E4D8C;
          font-weight: 600;
          padding: 2px 4px;
        }

        .sector-link:hover {
          text-decoration: underline;
        }

        .sector-link:focus-visible {
          outline: 2px solid #1E4D8C;
          outline-offset: 2px;
        }

        .sector-panel .shiny-plot-output {
          cursor: pointer;
        }

        .grid-footnote {
          display: flex;
          justify-content: space-between;
          font-size: 11px;
          color: #616161;
          margin-top: 8px;
        }

        /* === Empty state: the theme has no data for the country === */
        .empty-state {
          background-color: #F5F5F5;
          border-left: 4px solid #95A5A6;
          border-radius: 4px;
          padding: 12px 16px;
          margin: 12px 0;
          color: #616161;
        }
```

(The hex values are the ones the existing CSS in this file already uses; the file's CSS has always carried literals.)

(d) Replace everything from the line `    # Enhanced title panel using custom header` to the end of the file with:

```r
    # Header: title, and the country selection every theme shares
    shiny::div(
      class = "page-header",
      shiny::h1(
        ctx_info("overview", label = "Planet Diagnostics - World Bank")
      ),
      shiny::div(
        class = "header-country",
        shiny::selectInput(
          inputId = "iso",
          label = "Country",
          choices = stats::setNames(
            masters$countries$country_code, # ISO3 codes as values
            masters$countries$country_name # Country names as labels
          ),
          selected = "SEN",
          width = "260px"
        )
      )
    ),
    # The first theme only, until the theme tabs are added.
    theme_ui(masters$themes_master[[1]]$id, masters$themes_master[[1]])
  )
}
```

(The static select replaces the server-rendered `country_selector_ui`, which fired a second `/get_data` at every session start while `input$iso` went from `NULL` to `"SEN"`.)

- [ ] **Step 8: Pass the masters to the UI and source the module**

In `app.R`:
- directly after `source(file.path("R", "excel_plots.R"),         chdir = TRUE)`, add `source(file.path("R", "mod_theme.R"),           chdir = TRUE)`;
- replace `  ui     = app_ui,` with `  ui     = function(request) app_ui(request, masters = masters),`.

In `R/run_app.R`, replace `    ui = app_ui,` with `    ui = function(request) app_ui(request, masters = masters),`.

- [ ] **Step 9: Remove the compact-grid branch the old grid needed**

In `R/excel_plots.R`, `plot_bar_chart_comparison_against_groups()`:
- replace

```r
#' @param bar_slot_pt Numeric or NULL: when set, pins each bar row (bar + gap) to this
#'   many points of height, making the plot more compact. Returns a gtable instead of a
#'   ggplot when this is set. Default NULL returns a plain ggplot.
#' @return ggplot object (or gtable when bar_slot_pt is set)
```

with

```r
#' @return ggplot object
```

- delete the signature line `  bar_slot_pt = NULL,`
- delete the block

```r
  if (!is.null(bar_slot_pt)) {
    g <- ggplot2::ggplotGrob(p)
    panel_row <- g$layout$t[g$layout$name == "panel"]
    g$heights[panel_row] <- grid::unit(nrow(d) * bar_slot_pt, "pt")
    return(g)
  }

```

so the function ends with `  return(p)` and `}`.

- [ ] **Step 10: Run the whole suite**

Run: `& "C:\Program Files\R\R-4.5.2\bin\Rscript.exe" --vanilla -e "testthat::test_dir('tests/testthat')"`
Expected: `[ FAIL 0 | … | PASS 62 ]` (a WARN about a package built under R 4.5.3 may appear; see Global Constraints). A search of `R/` for `gridExtra`, `grid::` or `bar_slot_pt` finds nothing.

- [ ] **Step 11: Check the app by hand against today's production API**

Run: `& "C:\Program Files\R\R-4.5.2\bin\Rscript.exe" --no-init-file -e "shiny::runApp('app.R', launch.browser = TRUE)"`
Check (after confirming which cpf-api build prod runs; see Global Constraints):
- the header shows the title and a **Country** select; the log shows exactly one `GET …/get_data?country=SEN&theme=planet` per page load;
- four sector panels in two equal columns, identical x ticks, y-axis labels on every panel, the title above and the footnote below as text;
- Tab to a "View indicators →" button and press Enter: the Indicators sub-tab opens on that sector; clicking a plot does the same;
- "View Data" opens the drawer; ×, and "View Data" again, close it;
- the country dropdown opens above the plots.
Stop the app with Ctrl+C.

- [ ] **Step 12: Commit**

```bash
git add R/mod_theme.R R/app_server.R R/app_ui.R R/excel_plots.R app.R R/run_app.R tests/testthat/helper-fixtures.R tests/testthat/test-mod-theme.R tests/testthat/test-app-ui.R
git commit -m "feat: theme module with one panel per sector and a header country select"
```

---

### Task 7: One tab per theme

**Files:**
- Modify: `R/app_ui.R` (CSS, title, body)
- Modify: `R/app_server.R`
- Modify: `tests/testthat/test-app-ui.R`
- Test: `tests/testthat/test-app-server.R`

**Interfaces:**
- Consumes: `theme_ui()`, `theme_server()` (Task 6); `masters$themes_master` in tab order (Task 3).
- Produces: top-level `tabsetPanel(id = "theme")` whose tab values are theme ids; one `theme_server()` per theme.

- [ ] **Step 1: Write the failing tests**

In `tests/testthat/test-app-ui.R`, insert before the test `"the methodology bundle is included once"`:

```r
test_that("each theme gets a tab, in the registry's order", {
  html <- page_html()
  planet <- regexpr('data-value="planet"', html, fixed = TRUE)
  infrastructure <- regexpr('data-value="infrastructure"', html, fixed = TRUE)
  expect_gt(planet, 0)
  expect_gt(infrastructure, planet)
})

test_that("the page title names no theme", {
  expect_match(page_html(), "Country Diagnostics - World Bank", fixed = TRUE)
})

```

Create `tests/testthat/test-app-server.R`:

```r
test_that("the server starts one dashboard per theme", {
  fetched <- new.env()
  fetched$themes <- character()
  local_app_bindings(fetch_cpf_api_data = function(country_code, theme) {
    fetched$themes <- c(fetched$themes, theme)
    fx_get_data(theme)
  })

  masters <- fx_masters()
  server <- function(input, output, session) {
    app_server(input, output, session, masters = masters)
  }
  shiny::testServer(server, {
    session$setInputs(iso = "SEN")
  })

  # testServer renders every output, hidden or not, so both themes fetch here.
  # In a browser only the visible theme does; check that by hand.
  expect_setequal(unique(fetched$themes), c("planet", "infrastructure"))
})
```

(`testServer()` refuses `args` for a non-module server, hence the closure.)

- [ ] **Step 2: Run them to verify they fail**

Run: `& "C:\Program Files\R\R-4.5.2\bin\Rscript.exe" --vanilla -e "testthat::test_dir('tests/testthat')"`
Expected: FAIL — the tab test (`planet` is `-1`), the title test, and the server test (only `"planet"` fetched).

- [ ] **Step 3: Put every theme in a tab, with a theme-neutral title**

In `R/app_ui.R`:

(a) Inside the CSS string, directly after the `.empty-state { … }` rule added in Task 6, before the closing `"`, insert:

```css

        /* === Theme tabs: the top navigation level, on a dark band === */
        /* Scoped with child selectors so the Sectors / Indicators sub-tabs */
        /* inside each theme keep the .nav-tabs styles above. */
        .theme-tabs > .tabbable > .nav-tabs {
          background-color: #002244;
          border-bottom: none;
          margin: -6px -12px 12px -12px;
          padding: 0 20px;
        }

        .theme-tabs > .tabbable > .nav-tabs > li > a {
          color: rgba(255, 255, 255, 0.75);
          border-bottom: 3px solid transparent;
        }

        .theme-tabs > .tabbable > .nav-tabs > li > a:hover,
        .theme-tabs > .tabbable > .nav-tabs > li > a:focus {
          color: white;
          background-color: rgba(255, 255, 255, 0.08);
        }

        .theme-tabs > .tabbable > .nav-tabs > li.active > a,
        .theme-tabs > .tabbable > .nav-tabs > li.active > a:hover,
        .theme-tabs > .tabbable > .nav-tabs > li.active > a:focus {
          color: white;
          background-color: transparent;
          border-bottom: 3px solid #4A90D9;
        }
```

(b) Replace `        ctx_info("overview", label = "Planet Diagnostics - World Bank")` with `        ctx_info("overview", label = "Country Diagnostics - World Bank")`.

(c) Replace

```r
    # The first theme only, until the theme tabs are added.
    theme_ui(masters$themes_master[[1]]$id, masters$themes_master[[1]])
```

with

```r
    # One tab per theme, in the registry's order; each holds a whole dashboard
    shiny::div(
      class = "theme-tabs",
      do.call(
        shiny::tabsetPanel,
        c(
          list(id = "theme"),
          unname(lapply(masters$themes_master, function(theme) {
            shiny::tabPanel(theme$name, value = theme$id, theme_ui(theme$id, theme))
          }))
        )
      )
    )
```

- [ ] **Step 4: Start one dashboard per theme**

In `R/app_server.R`, replace

```r
  # The first theme only, until the theme tabs are added.
  theme <- masters$themes_master[[1]]
  theme_server(
    theme$id,
    theme = theme,
    country_r = iso_r,
    countries = masters$countries,
    regions_master = masters$regions_master,
    income_group_codes = masters$income_group_codes
  )
}
```

with

```r
  # One dashboard per theme. Each fetches its data only once its tab is shown.
  lapply(masters$themes_master, function(theme) {
    theme_server(
      theme$id,
      theme = theme,
      country_r = iso_r,
      countries = masters$countries,
      regions_master = masters$regions_master,
      income_group_codes = masters$income_group_codes
    )
  })
  invisible(NULL)
}
```

- [ ] **Step 5: Run the whole suite**

Run: `& "C:\Program Files\R\R-4.5.2\bin\Rscript.exe" --vanilla -e "testthat::test_dir('tests/testthat')"`
Expected: `[ FAIL 0 | … | PASS 66 ]`. The duplicate-id test now covers two themes, which is the real check that every id is namespaced.

- [ ] **Step 6: Check the app by hand**

Against **today's production API** (`& "C:\Program Files\R\R-4.5.2\bin\Rscript.exe" --no-init-file -e "shiny::runApp('app.R', launch.browser = TRUE)"`): a single **Planet** tab on the dark band under the header, title "Country Diagnostics - World Bank", everything else as in Task 6.

The multi-theme checks run on the DEV chain, before any PROD promotion (spec → Verification):

(a) **On the DEV chain** — the main pre-production check. After this branch is merged into `DEV` (rollout step 3 on DEV), the DEV report content redeploys with `CPF_USE_DEV_API=true` against `dev-cpf-api`. Until rollout step 4 on DEV it shows a single Planet tab served through `/themes`; once Infrastructure is listed in `themes.yaml` on `DEV` only (step 4 on DEV), run the checks below in the DEV app. The PR `DEV` → `main` waits until they pass. To run the same code by hand against `dev-cpf-api`, set `$env:CPF_USE_DEV_API = "true"` before the command above.

(b) **Optional, on the local chain** from the spec's Verification section (offline work, or a draft theme not yet on `DEV`): a local `cpf-indicator-selection` checkout listing a three-indicator Infrastructure draft → cpf-data360-sync rendered to a folder board → cpf-api on that board → this app with `$env:CPF_API_URL = "http://127.0.0.1:8000"` (and any non-empty `CONNECT_API_KEY`) before the same command.

In either, check:
- one tab per theme, in `/themes` order;
- the log shows one `/indicators?theme=` per theme at startup, and no `/countries` or `/income_groups` call after startup;
- switching to a theme fetches once; switching back does not fetch again; changing the country fetches only for the visible theme;
- the country carries over between themes; each theme keeps its own sector, sub-tab and drawer;
- income-group bars are `#5DA5DA` in every theme, including sectors Planet does not have;
- a sparse country shows a "No … data for this country." message on the affected panel, and a country with no data in a theme shows "No {Theme} data is available for {Country}.".

- [ ] **Step 7: Commit**

```bash
git add R/app_ui.R R/app_server.R tests/testthat/test-app-ui.R tests/testthat/test-app-server.R
git commit -m "feat: one tab per theme under a theme-neutral page title"
```

---

### Task 8: DEV banner

**Files:**
- Modify: `R/utils.R` (after `get_cpf_base_url()`)
- Modify: `R/app_ui.R` (CSS, header title)
- Modify: `tests/testthat/test-api-client.R`, `tests/testthat/test-app-ui.R`

No new file, so `app.R`'s `source()` lines stay as they are.

**Interfaces:**
- Consumes: `get_cpf_base_url()`'s parsing of `CPF_USE_DEV_API` and its `CPF_API_URL` override (Task 2); the page header and `page_html()` (Tasks 6–7).
- Produces: `is_dev_api()` — internal; `TRUE` when `CPF_USE_DEV_API` is true/1/yes (as `get_cpf_base_url()` parses it) or `CPF_API_URL` is non-empty. `app_ui()` renders the header badge `DEV — test data` (class `env-badge`) only when it is `TRUE` (spec → §4, "DEV banner").

- [ ] **Step 1: Write the failing tests**

At the end of `tests/testthat/test-api-client.R`, add:

```r

test_that("is_dev_api() is TRUE for the dev endpoint or an overridden API", {
  withr::local_envvar(CPF_USE_DEV_API = NA, CPF_API_URL = NA)
  expect_false(is_dev_api())
  withr::local_envvar(CPF_USE_DEV_API = "Yes")
  expect_true(is_dev_api())
  withr::local_envvar(CPF_USE_DEV_API = "false", CPF_API_URL = "http://127.0.0.1:8000")
  expect_true(is_dev_api())
})
```

At the end of `tests/testthat/test-app-ui.R`, add:

```r

test_that("the DEV badge is absent against the production API", {
  withr::local_envvar(CPF_USE_DEV_API = NA, CPF_API_URL = NA)
  expect_no_match(page_html(), 'class="env-badge"', fixed = TRUE)
})

test_that("the DEV badge shows against the dev API", {
  withr::local_envvar(CPF_USE_DEV_API = "true", CPF_API_URL = NA)
  html <- page_html()
  expect_match(html, 'class="env-badge"', fixed = TRUE)
  expect_match(html, "DEV \u2014 test data", fixed = TRUE)
})
```

(`NA` unsets a variable for the test, so a `CPF_USE_DEV_API` set on this machine cannot leak in. The tests match `class="env-badge"`, not `env-badge`: the CSS in `<head>` names the class on every page.)

- [ ] **Step 2: Run them to verify they fail**

Run: `& "C:\Program Files\R\R-4.5.2\bin\Rscript.exe" --vanilla -e "testthat::test_dir('tests/testthat')"`
Expected: FAIL — `could not find function "is_dev_api"` in `test-api-client.R`, and "the DEV badge shows against the dev API" in `test-app-ui.R`. The "absent" test already passes.

- [ ] **Step 3: Add `is_dev_api()`**

In `R/utils.R`, directly after the closing `}` of `get_cpf_base_url()` (the line after `  url`), add:

```r

#' Is the app reading a non-production API?
#'
#' `TRUE` when `CPF_USE_DEV_API` selects the dev endpoint (parsed as in
#' [get_cpf_base_url()]) or `CPF_API_URL` points the app at another API, e.g. a
#' local one. `app_ui()` then shows the DEV badge in the header.
#'
#' @return `TRUE` or `FALSE`.
#' @keywords internal
is_dev_api <- function() {
  use_dev <- tolower(Sys.getenv("CPF_USE_DEV_API", "FALSE")) %in% c("true", "1", "yes")
  use_dev || nzchar(Sys.getenv("CPF_API_URL"))
}
```

- [ ] **Step 4: Show the badge in the header**

In `R/app_ui.R`:

(a) Inside the CSS string, directly after the theme-tab rules added in Task 7 (the rule ending `border-bottom: 3px solid #4A90D9;` and `}`), before the closing `"`, insert:

```css

        /* === DEV badge: the page is served from a non-production API === */
        .env-badge {
          display: inline-block;
          margin-left: 12px;
          padding: 2px 8px;
          border-radius: 4px;
          background-color: #F39C12;
          color: #002244;
          font-size: 13px;
          font-weight: 700;
          letter-spacing: 0;
          vertical-align: middle;
        }
```

(`#F39C12` is `cpf_palette$warning` and `#002244` is `cpf_palette$wb_blue_dark`, both existing tokens; no new colour. Their contrast ratio is about 7.3:1.)

(b) Replace

```r
      shiny::h1(
        ctx_info("overview", label = "Country Diagnostics - World Bank")
      ),
```

with

```r
      shiny::h1(
        ctx_info("overview", label = "Country Diagnostics - World Bank"),
        # Test data must never pass for production: see is_dev_api()
        if (is_dev_api()) shiny::span(class = "env-badge", "DEV \u2014 test data")
      ),
```

(`htmltools` drops the `NULL` child against the production API, so the header is unchanged there. `\u2014` keeps the source ASCII; it renders as the em dash.)

- [ ] **Step 5: Run the whole suite**

Run: `& "C:\Program Files\R\R-4.5.2\bin\Rscript.exe" --vanilla -e "testthat::test_dir('tests/testthat')"`
Expected: `[ FAIL 0 | … | PASS 72 ]`

- [ ] **Step 6: Check the app by hand**

Run the app with `$env:CPF_USE_DEV_API = "true"` before `& "C:\Program Files\R\R-4.5.2\bin\Rscript.exe" --no-init-file -e "shiny::runApp('app.R', launch.browser = TRUE)"`: the header shows the amber `DEV — test data` badge beside the title, and the log shows the DEV endpoint. Then `Remove-Item Env:CPF_USE_DEV_API` and run it again: no badge. After the merge into `DEV`, the DEV report content shows the badge too (Task 7, Step 6 (a)); the PROD content never does.

- [ ] **Step 7: Commit**

```bash
git add R/utils.R R/app_ui.R tests/testthat/test-api-client.R tests/testthat/test-app-ui.R
git commit -m "feat: show a DEV badge in the header when the app reads a non-production API"
```

---

### Task 9: Documentation, version and manifest

**Files:**
- Modify: `DESCRIPTION`, `CLAUDE.md`, `.github/copilot-instructions.md`, `README.md`
- Regenerate: `NAMESPACE`, `man/` (via roxygen), `manifest.json`

- [ ] **Step 1: Regenerate the roxygen output**

Check first that no `R/TMP.R` exists (`devtools::document()` loads every file in `R/`). Then run:

`& "C:\Program Files\R\R-4.5.2\bin\Rscript.exe" --vanilla -e "devtools::document()"`

Expected: `NAMESPACE` gains `export(get_themes)`; `man/` gains `build_themes_master.Rd`, `get_themes.Rd`, `is_dev_api.Rd`, `load_app_masters.Rd`, `load_themes_master.Rd`, `theme_server.Rd`, `theme_ui.Rd`, and the plot-function pages lose `subcategory_colors` / `bar_slot_pt`. The "Could not resolve link to topic "-1,1"" and `CPF_CONTEXT_KEYS` warnings come from docs that predate this work; leave them.

- [ ] **Step 2: Bump the version and describe the app**

In `DESCRIPTION` replace

```
Title: Planet Diagnostics Shiny App
Version: 0.1.0
```

with

```
Title: Country Diagnostics Shiny App
Version: 0.2.0
```

and replace the `Description:` line with

```
Description: A Shiny app that shows a country's indicators for each theme (Planet, Infrastructure, ...) against income-group and regional peer benchmarks, using data from the CPF API.
```

(The package name `PlanetDiagnosticsApp` stays: `methodology_snapshot_path()` looks the package up by that name.)

- [ ] **Step 3: Update CLAUDE.md**

Make these edits; leave everything else as it is.

1. **Project Overview**, first paragraph: replace `It visualises Planet-pillar indicators for a selected country, comparing performance against income-group and regional peer benchmarks.` with
   `It visualises each **theme**'s indicators (Planet today, Infrastructure next) for a selected country, comparing performance against income-group and regional peer benchmarks. Each theme is a tab with the same views, built from that theme's own indicator list — see [specs/2026-09-25-multi-theme-design.md](specs/2026-09-25-multi-theme-design.md).`
   In the next paragraph replace `the master lists of countries, regions, income groups and indicators` with `the master lists of countries, regions, income groups, themes and indicators`.

2. **Repository Layout**:
   - replace the `constants.R` line comment with `# PLOT_MIN_WIDTH_PX, Data360 URL, ISO3 remaps, FALLBACK_THEME`;
   - after the `utils.R` line add `│   ├── themes_master.R    # Theme registry + load_app_masters(): startup reference data`;
   - after the `methodology_assets.R` line add `│   ├── mod_theme.R        # One theme's dashboard as a Shiny module: sidebar, sub-tabs, drawer`;
   - replace the `app_ui.R` line comment with `# Page shell: inline CSS, header (title + country), one tab per theme`;
   - replace the `app_server.R` line comment with `# Country reactive + one theme_server() per theme`;
   - after the `inst/` block's last line add `├── tests/testthat/        # testthat suite — fixtures only, no network` and `├── specs/                 # Design specs and implementation plans (not bundled)`.

3. **Architecture & Data Flow** — replace the text from `**At startup** (` down to (not including) `The v1 \`env = "dev" | "prod"\` argument is gone` with:

   ````markdown
   **At startup** (`load_app_masters()`, called by `app.R` and `run_app()`):

   | Call | Endpoint | Used for |
   |------|----------|----------|
   | `read_countries_api()` | `/countries` | The country dropdown in the header |
   | `get_regions_master()` | `/regions` | Telling region bars apart from income-group bars (colouring) |
   | `get_income_groups()` | `/income_groups` | Income bars HIC → UMC → LMC → LIC, dropping `INX` |
   | `load_themes_master()` → `get_themes()` | `/themes` | The theme tabs, in order. A 404 (the API predates themes) falls back to Planet only |
   | `load_themes_master()` → `get_indicators_master(theme)` | `/indicators?theme=<id>` | Each theme's sectors, sub-categories and display order; Data360 links |
   | `load_methodology_context()` | `${CPF_METHODOLOGY_URL}/index.html` | Contextual help, embedded in the page; falls back to `inst/methodology-context.json` |

   **Per theme and country** — each theme's `theme_server()` makes one `/get_data?country=<ISO3>&theme=<id>` call, and only while its tab is shown. It supplies *both* income-group and region benchmarks:

   ```
   fetch_cpf_api_data(country_code, theme)
      └─► list($values, $percentile_rank, $percentile_rank_sector_mean, $distance, $theme)
               │
      ┌────────┴──────────────────────────────────┐
      ▼                                           ▼
   prep_bar_input_country_vs_groups()   prep_indicator_wide_merged_three_groups()
     (once per sector in the theme)               │  + apply_*_ordering() from themes_master
      │                          ┌────────────────┴────────────────┐
      ▼                          ▼                                 ▼
   plot_bar_chart_comparison  extract_data_for_plot()     extract_data_for_table()
     _against_groups()           ▼                                 ▼
      │                   plot_indicator_bars_       render_indicator_table_
      ▼                     three_groups()             three_groups()
   output$sector_plot_<i>        ▼                                 ▼
     (renderPlot, one per  output$plot_indicators          output$table_indicators
      sector panel)           (renderGirafe)                   (renderDT)
   ```
   ````

4. **UI shape** — replace its three bullets with:

   ```markdown
   - **Header**: the title "Country Diagnostics - World Bank" and the country `selectInput("iso")`, shared by every theme.
   - **Theme tabs** (`tabsetPanel(id = "theme")`): one tab per theme in `themes_master`, each holding `theme_ui()`:
     - **Sub-tab "Sectors"** (`sectors`): one panel per sector in a two-column CSS grid — each its own `plotOutput` with a "View indicators →" button — plus a narrative summary and a legend, both `renderUI`.
     - **Sub-tab "Indicators"** (`indicators`): the interactive `girafe` chart for the sector chosen in the sidebar.
     - **Data drawer**: a slide-out panel holding the raw-values `DT` table, toggled via `shinyjs::addClass` / `removeClass`; one per theme, inside the theme's tab.
   ```

5. **Core Functions → `R/utils.R` — API clients** — replace the `fetch_cpf_api_data` row with the first row below, and add the other two rows after it:

   ```markdown
   | `fetch_cpf_api_data(country_code, theme = "planet", ...)` | `/get_data?country=&theme=` | list with `$values`, `$percentile_rank`, `$percentile_rank_sector_mean`, `$distance`, `$theme`; errors if the echoed theme differs (a missing echo is accepted only for `planet`) |
   | `get_themes()` | `/themes` | `theme_id`, `theme_name`, `order`; `NULL` when the API predates themes |
   | `get_indicators_master(theme = NULL)` | `/indicators?theme=` | one theme's indicator list, in list order |
   ```

   and delete the old `get_indicators_master()` row. After the `get_cpf_base_url(use_dev)` row add `| \`is_dev_api()\` | — | \`TRUE\` when \`CPF_USE_DEV_API\` is true/1/yes or \`CPF_API_URL\` is set; \`app_ui()\` then shows the DEV badge |`. Below the table add: `The new and changed clients go through the internal \`cpf_api_get(path, query)\`; httr2 raises classed conditions (\`httr2_http_404\`) on HTTP errors, so catch by class.`

6. **Core Functions → data prep** — replace the `apply_indicator_ordering()` / `apply_subcategory_ordering()` row with:
   `| \`apply_indicator_ordering(data, indicator_order)\` / \`apply_subcategory_ordering(data, subcategory_order)\` | Order one sector's rows / facets by the theme's list order (vectors from \`themes_master\`); unlisted items go last |`

7. **Core Functions** — after the `R/utils.R` data-prep table, add:

   ```markdown
   ### `R/themes_master.R`

   | Function | Purpose |
   |----------|---------|
   | `build_themes_master(themes, indicators_by_theme)` | Pure: theme list + per-theme indicator lists → registry keyed by theme id, in tab order (`id`, `name`, `sectors`, `sub_categories`, `indicators`, `indicator_ids`) |
   | `load_themes_master()` | The same from the API; a single Planet theme when `/themes` is missing |
   | `load_app_masters()` | Everything loaded once at startup: `countries`, `regions_master`, `income_group_codes`, `themes_master` |

   ### `R/mod_theme.R`

   | Function | Purpose |
   |----------|---------|
   | `theme_ui(id, theme)` | One theme's sidebar, Sectors / Indicators sub-tabs and data drawer |
   | `theme_server(id, theme, country_r, countries, regions_master, income_group_codes, fetch_data)` | Its reactive pipeline; `fetch_data` defaults to `fetch_cpf_api_data` and is replaced in tests |
   | `sector_grid_ui(ns, sectors)` | The sector panels; ids use the sector's position because names are free text |
   ```

8. **Core Functions → `R/excel_plots.R`** — in the `plot_bar_chart_comparison_against_groups()` row replace `ggplot, or a gtable when \`bar_slot_pt\` is set` with `ggplot`.

9. **Other role colours** — replace the row `| Income-group benchmark | sector colour | \`#5DA5DA\` |` with `| Income-group benchmark | \`cpf_palette$income_group\` | \`#5DA5DA\` |`, and replace the paragraph starting `All four sectors currently map to the same blue` with:
   `Income-group bars use \`cpf_palette$income_group\` in every theme and sector. The per-sector tokens (\`cpf_palette$agriculture\` …) and \`cpf_subcategory_colors\` only feed the exported scale helpers; their comments ("green", "yellow-gold", "orange") are stale — the hex values are authoritative. Never key a colour by sector name: sector names differ per theme.`

10. **Rules** — in the y-axis bullet, replace `The sector grid is passed \`[0, global_max × 1.2]\` from \`app_server.R\`, computed across all four panels at once so they stay comparable; left unset, it falls back to its own adaptive range.` with:
    `Each theme's sector panels share x-limits \`[0, max × 1.2]\` (capped at 1), computed in \`theme_server()\` across all of that theme's panels, and every panel shows its y-axis labels, so bar lengths compare across panels. Left unset, \`plot_bar_chart_comparison_against_groups()\` falls back to its own adaptive range.`

11. **Development Workflow** — after step 3 in the code block add:

    ```bash
    # 4. Run the tests — fixtures only, no network, no API key
    Rscript --vanilla -e "testthat::test_dir('tests/testthat')"
    ```

    and replace the sentence `\`run_app()\` is the package-install path, but it starts the server **without** \`regions_master\` / \`indicators_master\`, so region bars lose their distinct colour.` with `\`run_app()\` is the package-install path; like \`app.R\`, it loads everything through \`load_app_masters()\`. Run the tests with \`testthat::test_dir()\`, not \`devtools::test()\`, which sources the gitignored \`R/TMP.R\`.`

    In the **Environment variables** table, append `; dev also shows the \`DEV — test data\` badge in the header` to the `CPF_USE_DEV_API` row's purpose, and after that row add `| \`CPF_API_URL\` | no | Overrides both endpoints, e.g. \`http://127.0.0.1:8000\` for a local cpf-api; also shows the DEV badge |`.

12. **Loading model** — replace `It currently loads, in order:` and the list after it with `It currently loads, in order: \`constants.R\`, \`viz_design.R\`, \`utils.R\`, \`themes_master.R\`, \`methodology_assets.R\`, \`methodology.R\`, \`excel_plots.R\`, \`mod_theme.R\`, \`app_ui.R\`, \`app_server.R\`.` (keep the sentence about `run_app.R` and `TMP.R`). Replace the paragraph starting `Shiny still attaches itself` with: `Shiny still attaches itself when the app runs — \`loadSupport()\` runs \`require(shiny)\` *before* it checks for the guard file — but the tests do not attach it, so a bare \`tags\` / \`HTML\` call fails there. Namespace everything as \`shiny::\`.`

13. **Coding Conventions** — replace `(currently \`0.0.2\`)` with `(currently \`0.2.0\`)`.

14. **Adding New Visualisations** — in step 3 replace `Wire it into \`app_server.R\`` with `Wire it into \`theme_server()\` in \`R/mod_theme.R\``; in step 4 replace `Add the matching output to \`app_ui.R\`` with `Add the matching output to \`theme_ui()\`, namespaced with \`ns()\`, inside the theme's tab`.

15. **Common Pitfalls**:
    - replace the bullet starting `**The 2×2 grid's clickable sectors**` with these three bullets:
      - `**Lazy fetching depends on layout.** A theme calls \`/get_data\` only once its tab is shown, because Shiny suspends hidden outputs. An output placed outside the theme's tab, an \`observe()\` that reads the data reactive, or \`outputOptions(suspendWhenHidden = FALSE)\` makes every theme fetch at page load.`
      - `**\`session$clientData\` is not namespaced.** Inside a module, read an output's width as \`session$clientData[[paste0("output_", session$ns(id), "_width")]]\`. \`shinyjs\` does the opposite: it namespaces ids itself, so pass the bare id.`
      - `**\`testServer()\` renders every output**, hidden or not, and \`update*()\` calls do nothing there. It cannot show that fetching is lazy — check the request log by hand — and a test of an \`update*()\` call must replace it with \`testthat::local_mocked_bindings(..., .package = "shiny")\`.`
    - in the `**\`DESCRIPTION\` Imports drift**` bullet replace `\`gridExtra\`, \`grid\` and \`grDevices\` are used in \`R/\` but absent from \`Imports:\`` with `\`grDevices\` is used in \`R/\` but absent from \`Imports:\` (\`gridExtra\` and \`grid\` are no longer used)`;
    - in the `**\`library()\` calls survive**` bullet replace `in \`R/utils.R\`, \`R/excel_plots.R\` and \`R/app_server.R\`` with `in \`R/utils.R\` and \`R/excel_plots.R\``.
    - in the `**\`manifest.json\`**` bullet replace `must be regenerated before each Posit Connect deployment` with `must be regenerated on the feature branch whenever the bundle changes, and travels with the PRs (into \`DEV\`, then \`DEV\` → \`main\`)`.

16. **Development Workflow** — directly before `## Coding Conventions`, add:

    ```markdown
    ### Environments and branches

    Two git-backed Posit Connect contents run this app (see the spec's "Environments" section):

    | Content | Tracks | Set on the content | Reads |
    |---------|--------|--------------------|-------|
    | DEV | `DEV` | `CPF_USE_DEV_API=true` | `dev-cpf-api` (the `dev_*` pins); the header shows the `DEV — test data` badge |
    | PROD | `main` | `CPF_USE_DEV_API` unset | `cpf-api`; no badge |

    `is_dev_api()` in `R/utils.R` decides the badge: `TRUE` when `CPF_USE_DEV_API` is true/1/yes or `CPF_API_URL` is set.

    Branch from `DEV` and open the PR into `DEV` (CI green); Connect redeploys the DEV content, and the change is checked there. Promote with a PR `DEV` → `main`, which redeploys PROD. Never deploy PROD before the DEV app has been checked. Hotfixes branch from `main`, PR into `main`, then `main` is merged back into `DEV`. `manifest.json` is regenerated on the feature branch and travels with the PRs.
    ```

- [ ] **Step 4: Update `.github/copilot-instructions.md`**

1. **Project Context**: replace `The app compares country-level Planet indicators against income-group and regional peer benchmarks` with `The app compares country-level indicators, one tab per theme (Planet, Infrastructure, …), against income-group and regional peer benchmarks`.
2. **Colour rules**: replace the table and the bold sentence under it with:

   ```markdown
   | Role | Hex | Variable |
   |------|-----|----------|
   | Country bar, by tier (beat both / one / neither) | `#f1959bff` / `#ea4c46ff` / `#a32c1fff` | `cpf_palette$country_beat_both` / `$country_beat_one` / `$country_beat_none` |
   | Income-group benchmark (every theme and sector) | `#5DA5DA` | `cpf_palette$income_group` |
   | Region benchmark | `#BFBD3Bff` | `cpf_palette$region` |
   | Fallback | `#A0CBE8` | `cpf_palette$fallback` |

   **Source all colours from `cpf_palette`** (defined in `R/viz_design.R`). Do not hard-code hex strings in new functions, and never key a colour by sector name: sector names differ per theme.
   ```

3. **Text wrapping**: replace `(\`session$clientData$output_<id>_width\`)` with `(\`session$clientData[[paste0("output_", session$ns(id), "_width")]]\` inside a module)`.
4. **File Responsibilities**: add rows `| \`R/themes_master.R\` | Theme registry and startup reference data (\`load_app_masters()\`) |` and `| \`R/mod_theme.R\` | One theme's dashboard as a Shiny module — UI and reactive pipeline |`; change the `R/app_ui.R` row to `Page shell only — CSS, header, one tab per theme` and the `R/app_server.R` row to `Country reactive and one \`theme_server()\` per theme — no plotting logic`.
5. **Loading model**: replace the list after `\`app.R\` currently sources, in order:` with `\`constants.R\`, \`viz_design.R\`, \`utils.R\`, \`themes_master.R\`, \`methodology_assets.R\`, \`methodology.R\`, \`excel_plots.R\`, \`mod_theme.R\`, \`app_ui.R\`, \`app_server.R\`.`
6. **Shiny Patterns**: replace the code block with:

   ```r
   # Inside theme_server(): data for one theme at a time
   api_data_r <- shiny::reactive({
     fetch_data(country_r(), theme = theme$id)
   })

   # Responsive plot width inside a module: clientData is not namespaced
   output$plot_indicators <- ggiraph::renderGirafe({
     width_key <- paste0("output_", session$ns("plot_indicators"), "_width")
     plot_indicator_bars_three_groups(
       data = extract_data_for_plot(df_ind_unified()),
       subcategory = selected_sector_r(),
       country_code = country_r(),
       plot_width_px = session$clientData[[width_key]] %||% PLOT_MIN_WIDTH_PX
     )
   })
   ```

7. **API & Data**: replace the first three bullets with:

   ```markdown
   - The CPF API base URL comes from `get_cpf_base_url()`, which reads `CPF_USE_DEV_API` (prod by default). Off prod, `is_dev_api()` makes `app_ui()` show the `DEV — test data` badge.
   - Branch from `DEV` and open PRs into `DEV`; the DEV Connect content (`CPF_USE_DEV_API=true`) tracks `DEV`, the PROD content tracks `main`. Promotion is a PR `DEV` → `main`, after the DEV app has been checked.
   - Every data call names a theme: `fetch_cpf_api_data(country_code, theme)`, `get_indicators_master(theme)`. Display order always comes from `/indicators` (`themes_master`), never from `/get_data` row order.
   - Authentication uses the `CONNECT_API_KEY` environment variable.
   ```

8. **Do Not Suggest**: add the bullets `- Hard-coded sector or theme names in app code — they come from \`themes_master\`.` and `- \`devtools::test()\` / \`load_all()\` for running tests — they source the gitignored \`R/TMP.R\`; use \`testthat::test_dir('tests/testthat')\`.`

- [ ] **Step 5: Update README.md (the parts that describe this repository)**

1. Lines 3-6 (the opening paragraph): replace with

   ```markdown
   The user-facing **Shiny app** for the World Bank's CPF diagnostics. For a selected
   country it renders each theme's indicators — Planet today, Infrastructure next, one tab per
   theme — against income-group and regional peer benchmarks: a grid of sector panels, an
   interactive per-indicator chart, and a slide-out drawer holding the underlying values.
   ```

2. **Quick start**: after `# 3. Run the app` and its command, add

   ```bash

   # 4. Run the tests (no API key needed)
   Rscript --vanilla -e "testthat::test_dir('tests/testthat')"
   ```

3. **Runtime request path** diagram: replace `App->>API: GET /countries, /regions, /income_groups, /indicators` with `App->>API: GET /countries, /regions, /income_groups, /themes, /indicators?theme=`; replace `U->>App: pick a country` with `U->>App: pick a country and a theme tab`; replace `App->>API: GET /get_data?country=ISO3` with `App->>API: GET /get_data?country=ISO3&theme=ID`; replace `App-->>U: sector grid, indicator chart, data drawer` with `App-->>U: sector panels, indicator chart, data drawer`.
4. **Contracts** table: replace `five HTTP endpoints` with `six HTTP endpoints`.
5. **3. The API surface**: replace the paragraph and table with

   ```markdown
   **3. The API surface.** `cpf-report` calls six endpoints, each with an
   `Authorization: Key $CONNECT_API_KEY` header. `/themes` and the `theme` parameter arrive
   with the multi-theme API ([design](specs/2026-09-25-multi-theme-design.md)); against an older
   API, `/themes` returns 404 and the app runs with Planet only.

   | Endpoint | Called from | Used for |
   |---|---|---|
   | `GET /get_data?country=<ISO3>&theme=<id>` | `fetch_cpf_api_data()` | everything in a theme's tab; returns `values`, `percentile_rank`, `percentile_rank_sector_mean`, `distance`, and a `theme` echo the app checks |
   | `GET /themes` | `get_themes()` | the theme tabs and their order |
   | `GET /indicators?theme=<id>` | `get_indicators_master()` | each theme's sectors, sub-categories and display order; Data360 links |
   | `GET /countries` | `read_countries_api()` | the country dropdown |
   | `GET /regions` | `get_regions_master()` | telling region bars from income-group bars (colouring) |
   | `GET /income_groups` | `get_income_groups()` | ordering income bars HIC → UMC → LMC → LIC |
   ```

6. **Change propagation** diagram: replace

   ```
       E --> F{"New sector, or needs a specific position?"}
       F -->|no| G["App picks it up on the next page load<br/>— new indicator renders last in its sector"]
       F -->|yes| H["Update INDICATOR_ORDER / SUB_CATEGORY_ORDER<br/>in R/constants.R, redeploy the app"]
   ```

   with

   ```
       E --> F{"New sector, new theme, or a change of order?"}
       F -->|no| G["App picks it up on the next page load<br/>— a new indicator renders last in its sector until the app restarts"]
       F -->|yes| H["Restart the cpf-report content on Connect<br/>(the theme registry is read at app startup)"]
   ```

   and in the table below it replace the row starting `| Add / remove an indicator |` with
   `| Add / remove an indicator | \`cpf-indicator-selection\` | sync render → **API restart** → app reload (app **restart** for a new sector or a new order) | only the sync render, on its cadence |`,
   and add this row directly after it, so the runbook exists before the first new theme (spec → Rollout, step 4):
   `| Add a theme | \`cpf-indicator-selection\` (file, \`themes.yaml\` entry, \`CODEOWNERS\` line) | sync render → **grant the API viewer access to the two new pins** → **API restart** → **app restart** | only the sync render; until the grant the API skips the theme |`.
7. **Known sharp edges**, item 5: replace it with

   ```markdown
   5. **Display order is fixed when the app starts.** The theme registry (`themes_master`),
      which holds each theme's sectors and the order of its sub-categories and indicators, is
      read from `/indicators` at startup. Until the app restarts, a new indicator renders last
      in its sector, and a new sector or theme does not appear at all.
   ```

8. **Environment variables, by repository** → **`cpf-report`** table: after the `CPF_USE_DEV_API` row add `| \`CPF_API_URL\` | *unset* | overrides both endpoints, e.g. a local cpf-api |`. In **Verifying the chain locally**, replace step 4's comment with `# 4. in cpf-report — CPF_API_URL=http://127.0.0.1:8000 (and any non-empty CONNECT_API_KEY), then run the app`. Leave the rest of the System architecture section (chain diagram, selection and pin contracts, the other repositories' variables, sharp edge #2) to rollout step 6 in the spec.
9. **Repository layout** block: after the `utils.R` line add `│   ├── themes_master.R      # theme registry + startup reference data (load_app_masters)`; after the `viz_design.R` line add `│   ├── mod_theme.R          # one theme's dashboard as a Shiny module`; change the `app_ui.R` comment to `# page shell: inline CSS, header, one tab per theme` and the `app_server.R` comment to `# country reactive + one theme_server() per theme`; after the `app.R` line add `├── tests/testthat/          # testthat suite — fixtures only, no network` and `├── specs/                   # design specs and implementation plans`.

10. **Quick start**: replace `Set \`CPF_USE_DEV_API=true\` to point the app at the dev API instead of prod.` with `Set \`CPF_USE_DEV_API=true\` to point the app at the dev API instead of prod; the header then shows a \`DEV — test data\` badge.` In the **`cpf-report`** environment-variables table, append `; also shows the DEV badge` to the `CPF_USE_DEV_API` row.
11. **Known sharp edges**, item 6: replace `and this app has a dev/prod API switch.` with `and this app runs as two contents — DEV tracks \`DEV\` with \`CPF_USE_DEV_API=true\`, PROD tracks \`main\`.`
12. **Deployment**: replace `Deployed to Posit Connect. Regenerate the manifest before each deployment — and note that` with

    ```markdown
    Deployed to Posit Connect as two git-backed contents: **DEV** tracks the `DEV` branch with
    `CPF_USE_DEV_API=true` (so it reads `dev-cpf-api` and shows the `DEV — test data` badge), and
    **PROD** tracks `main`. Branch from `DEV`, PR into `DEV`, check the DEV app once Connect has
    redeployed it, then promote with a PR `DEV` → `main`. Hotfixes branch from `main`, PR into
    `main`, then `main` is merged back into `DEV`.

    Regenerate the manifest on the feature branch — it travels with the PRs — and note that
    ```

- [ ] **Step 6: Run the suite one last time**

Run: `& "C:\Program Files\R\R-4.5.2\bin\Rscript.exe" --vanilla -e "testthat::test_dir('tests/testthat')"`
Expected: `[ FAIL 0 | … | PASS 72 ]`

- [ ] **Step 7: Commit the code-facing docs**

```bash
git add DESCRIPTION NAMESPACE man CLAUDE.md .github/copilot-instructions.md README.md
git commit -m "docs: document themes, the module layout and the test suite; bump to 0.2.0"
```

- [ ] **Step 8: Regenerate the manifest on the feature branch — check the R version first**

The manifest is regenerated here, on `feat/multi-theme`, and travels with the PRs into `DEV` and on to `main`. The committed `manifest.json` pins R **4.6.1** (`"platform"`), but this machine's R 4.6.1 has no packages installed; the app's packages live in the R 4.5 user library. Ask the user which R the manifest should be generated with before running anything, because Connect must offer that version. Then, with that R and from the repository root:

```r
rsconnect::writeManifest(dependencyResolution = "library")
```

Check the result: `gridExtra` is no longer under `packages`, `testthat` is absent, `R/mod_theme.R` and `R/themes_master.R` are under `files`, and nothing under `tests/` or `specs/` is. Then:

```bash
git add manifest.json
git commit -m "docs: update manifest"
```

Do not deploy by hand. Deployment is rollout step 3 in the spec: merging the PR into `DEV` redeploys the DEV content, which is checked there (Task 7, Step 6 (a); Task 8, Step 6); the PR `DEV` → `main` then promotes it to PROD, once the Planet team has confirmed its list order.

---

## After the tasks

- The spec's **Verification** section lists the end-to-end checks; the manual steps in Tasks 4, 6, 7 and 8 cover this repository's part. The DEV chain is the main pre-production check; the local chain is optional.
- **PRs:** `feat/multi-theme` → `DEV`; once the DEV app has been checked, `DEV` → `main`.
- **Before promoting to PROD** (spec → Rollout, step 3; sequence 3 on DEV → 4 on DEV → 3 on PROD): Infrastructure is listed on the DEV chain (rollout step 4 on DEV), the DEV app has passed the checks in Task 7, Step 6 (a) with both themes, and the Planet team confirms the order of the Planet indicator list, because the app now follows it (Task 4).
- Noticed and deliberately left alone (listed in the spec's "Known issues"): `sector_color()` / `palette_sequential()` have the same atomic-vector lookup crash; the performance summary inserts sector and country names into HTML unescaped; the three untouched API clients keep their dead `>= 400` branches.
