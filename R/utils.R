# --- Pin helpersp (no pins; no plotting here)
#' @keywords internal
#' @import dplyr tidyr stringr tibble jsonlite
NULL

suppressPackageStartupMessages({
  library(dplyr)
  library(tidyr)
  library(stringr)
  library(tibble)
  library(jsonlite)
  library(httr2)
  library(pins)
})

# --- Country code normalization -----------------------------------------------

#' Map standard ISO3 code to tables API code
#'
#' @description
#' Converts a standard ISO3 country code (what users select in the dropdown)
#' to the code used in the tables API response. Uses the `COUNTRY_CODE_TO_TABLES_API`
#' dictionary from `constants.R` to handle API discrepancies.
#'
#' @param iso3_code Character, standard ISO3 code (e.g., "ROU")
#'
#' @return Character, the corresponding tables API code (e.g., "ROM" if mapped,
#'   otherwise returns the original code unchanged)
#'
#' @keywords internal
#' @examples
#' iso3_to_tables_api_code("ROU")  # Returns "ROM"
#' iso3_to_tables_api_code("USA")  # Returns "USA" (no mapping needed)
#'
iso3_to_tables_api_code <- function(iso3_code) {
  if (iso3_code %in% names(COUNTRY_CODE_TO_TABLES_API)) {
    COUNTRY_CODE_TO_TABLES_API[[iso3_code]]
  } else {
    iso3_code
  }
}

# --- Fetch JSON from the CPF API ----------------------------------------------

#' Determine CPF API base URL based on environment variable
#'
#' @description
#' Reads the `CPF_USE_DEV_API` environment variable to determine whether to use
#' the dev or production API. Defaults to production when the variable is unset.
#'
#' `CPF_API_URL`, when set, overrides both endpoints — e.g. a local cpf-api for
#' the end-to-end check in the spec's Verification section.
#'
#' @param use_dev character or logical. If not provided, reads from `CPF_USE_DEV_API` env var.
#'   Accepts "true", "1", "yes" (case-insensitive) for dev, anything else for prod.
#'
#' @return character: the root base URL for the CPF API (no endpoint path appended)
#' @export
get_cpf_base_url <- function(use_dev = Sys.getenv("CPF_USE_DEV_API", "FALSE")) {
  api_url <- Sys.getenv("CPF_API_URL")
  if (nzchar(api_url)) {
    message("[CPF API] Using CPF_API_URL: ", api_url)
    return(api_url)
  }

  use_dev_bool <- tolower(as.character(use_dev)) %in% c("true", "1", "yes")

  if (use_dev_bool) {
    url <- "https://datanalytics-int.worldbank.org/dev-cpf-api"
    message("[CPF API] Using DEV endpoint: ", url)
  } else {
    url <- "https://datanalytics-int.worldbank.org/cpf-api"
    message("[CPF API] Using PROD endpoint: ", url)
  }
  url
}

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
    httr2::req_retry(max_tries = 2, retry_on_failure = TRUE)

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

#' Fetch the master list of income groups from the CPF API
#'
#' @param base_url API root URL (no endpoint path). Defaults to URL determined by
#'   `CPF_USE_DEV_API` env var.
#' @param api_key API key (defaults to `CONNECT_API_KEY` env var).
#' @param auth_scheme `"Key"` (default) or `"Bearer"`.
#' @param timeout_sec request timeout in seconds.
#'
#' @return tibble with one row per income group (columns: `income_group_id`,
#'   `income_group_name`).
#'
#' @examples
#' \dontrun{
#' income_groups <- get_income_groups()
#' }
#'
#' @export
get_income_groups <- function(
  base_url = get_cpf_base_url(),
  api_key = Sys.getenv("CONNECT_API_KEY"),
  auth_scheme = c("Key", "Bearer"),
  timeout_sec = 20
) {
  auth_scheme <- match.arg(auth_scheme)

  if (!nzchar(api_key)) {
    stop("No API key found. Set CONNECT_API_KEY or pass api_key explicitly.")
  }

  base_url_norm <- sub("/+$", "", base_url)

  req <- httr2::request(base_url_norm) |>
    httr2::req_url_path_append("income_groups") |>
    httr2::req_headers(Authorization = paste(auth_scheme, api_key)) |>
    httr2::req_user_agent("PlanetDiagnostics/1.0 (+R httr2)") |>
    httr2::req_timeout(timeout_sec) |>
    httr2::req_retry(max_tries = 2, retry_on_failure = TRUE)

  message("[CPF API] Fetching /income_groups -> ", req$url)
  resp <- httr2::req_perform(req)
  if (httr2::resp_status(resp) >= 400) {
    body_txt <- tryCatch(httr2::resp_body_string(resp), error = function(e) {
      "<no body>"
    })
    stop(sprintf(
      "CPF API error fetching /income_groups: HTTP %s\nURL: %s\nBody: %s",
      httr2::resp_status(resp),
      req$url,
      body_txt
    ))
  }

  tibble::as_tibble(httr2::resp_body_json(resp, simplifyVector = TRUE))
}

#' Fetch the master list of regions from the CPF API
#'
#' @param base_url API root URL (no endpoint path). Defaults to URL determined by
#'   `CPF_USE_DEV_API` env var.
#' @param api_key API key (defaults to `CONNECT_API_KEY` env var).
#' @param auth_scheme `"Key"` (default) or `"Bearer"`.
#' @param timeout_sec request timeout in seconds.
#'
#' @return tibble with one row per region (columns: `region_id`,
#'   `region_name`).
#'
#' @examples
#' \dontrun{
#' regions <- get_regions_master()
#' }
#'
#' @export
get_regions_master <- function(
  base_url = get_cpf_base_url(),
  api_key = Sys.getenv("CONNECT_API_KEY"),
  auth_scheme = c("Key", "Bearer"),
  timeout_sec = 20
) {
  auth_scheme <- match.arg(auth_scheme)

  if (!nzchar(api_key)) {
    stop("No API key found. Set CONNECT_API_KEY or pass api_key explicitly.")
  }

  base_url_norm <- sub("/+$", "", base_url)

  req <- httr2::request(base_url_norm) |>
    httr2::req_url_path_append("regions") |>
    httr2::req_headers(Authorization = paste(auth_scheme, api_key)) |>
    httr2::req_user_agent("PlanetDiagnostics/1.0 (+R httr2)") |>
    httr2::req_timeout(timeout_sec) |>
    httr2::req_retry(max_tries = 2, retry_on_failure = TRUE)

  message("[CPF API] Fetching /regions -> ", req$url)
  resp <- httr2::req_perform(req)
  if (httr2::resp_status(resp) >= 400) {
    body_txt <- tryCatch(httr2::resp_body_string(resp), error = function(e) {
      "<no body>"
    })
    stop(sprintf(
      "CPF API error fetching /regions: HTTP %s\nURL: %s\nBody: %s",
      httr2::resp_status(resp),
      req$url,
      body_txt
    ))
  }

  tibble::as_tibble(httr2::resp_body_json(resp, simplifyVector = TRUE))
}

#' Fetch the master list of countries from the CPF API
#'
#' @description
#' Retrieves all countries with their metadata including region and income group
#' classifications from the CPF API `/countries` endpoint.
#'
#' @param base_url API root URL (no endpoint path). Defaults to URL determined by
#'   `CPF_USE_DEV_API` env var.
#' @param api_key API key (defaults to `CONNECT_API_KEY` env var).
#' @param auth_scheme `"Key"` (default) or `"Bearer"`.
#' @param timeout_sec request timeout in seconds.
#'
#' @return tibble with one row per country (columns: `country_code`,
#'   `country_name`, `region_code`, `region`, `income_group_code`,
#'   `income_group`).
#'
#' @examples
#' \dontrun{
#' countries <- read_countries_api()
#' }
#'
#' @export
read_countries_api <- function(
  base_url = get_cpf_base_url(),
  api_key = Sys.getenv("CONNECT_API_KEY"),
  auth_scheme = c("Key", "Bearer"),
  timeout_sec = 20
) {
  auth_scheme <- match.arg(auth_scheme)

  if (!nzchar(api_key)) {
    stop("No API key found. Set CONNECT_API_KEY or pass api_key explicitly.")
  }

  base_url_norm <- sub("/+$", "", base_url)

  req <- httr2::request(base_url_norm) |>
    httr2::req_url_path_append("countries") |>
    httr2::req_headers(Authorization = paste(auth_scheme, api_key)) |>
    httr2::req_user_agent("PlanetDiagnostics/1.0 (+R httr2)") |>
    httr2::req_timeout(timeout_sec) |>
    httr2::req_retry(max_tries = 2, retry_on_failure = TRUE)

  message("[CPF API] Fetching /countries -> ", req$url)
  resp <- httr2::req_perform(req)
  if (httr2::resp_status(resp) >= 400) {
    body_txt <- tryCatch(httr2::resp_body_string(resp), error = function(e) {
      "<no body>"
    })
    stop(sprintf(
      "CPF API error fetching /countries: HTTP %s\nURL: %s\nBody: %s",
      httr2::resp_status(resp),
      req$url,
      body_txt
    ))
  }

  tibble::as_tibble(httr2::resp_body_json(resp, simplifyVector = TRUE))
}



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

# --- Pin helpers for country metadata -----------------------------------------


#' Get the income level code for a country
#'
#' @param country_code ISO3 code (e.g., "USA", "ETH")
#' @param countries_df tibble from read_countries_api() (optional)
#' @return character: income level code (e.g., "HIC", "UMC", "LMC", "LIC") or NA
#' @export
get_country_income_level <- function(country_code, countries_df = NULL) {
  if (is.null(countries_df)) {
    countries_df <- read_countries_api()
  }

  country_code_upper <- toupper(country_code)

  row <- countries_df %>%
    dplyr::filter(toupper(.data$country_code) == !!country_code_upper) %>%
    dplyr::slice(1)

  if (nrow(row) == 0) {
    warning("Country code '", country_code, "' not found in CPF API countries endpoint")
    return(NA_character_)
  }

  row$income_group_code[[1]]
}

# --- Helpers ------------------------------------------------------------------

# Scale vector from 0..100 to 0..1 only if needed
.scale_0_100_to_0_1_if_needed <- function(x) {
  mx <- suppressWarnings(max(x, na.rm = TRUE))
  if (is.finite(mx) && mx > 1.5) x / 100 else x
}

#' Apply polarity-aware transformation to percentile ranks
#'
#' @description
#' Transforms percentile ranks based on indicator polarity (direction).
#' For "higher_is_better" indicators, keeps 0-1 scale. For "lower_is_better"
#' indicators, inverts to negative scale (-1 to 0), so that:
#'   - 0.9 (90th percentile) appears as -0.1 (bad when lower is better)
#'   - 0.01 (1st percentile) appears as -0.99 (good when lower is better)
#'
#' @param percentile_rank numeric vector of percentile ranks (0-1 scale)
#' @param direction character, one of "higher_is_better" or "lower_is_better"
#'
#' @return
#' numeric vector of transformed values ready for visualization:
#'   - 0 to 1 for "higher_is_better"
#'   - 0 to -1 for "lower_is_better"
#'
#' @examples
#' # Higher is better: 0.9 (90th percentile) -> 0.9
#' transform_percentile_by_polarity(0.9, "higher_is_better")
#'
#' # Lower is better: 0.9 (90th percentile) -> -0.1 (bad when lower is better)
#' transform_percentile_by_polarity(0.9, "lower_is_better")
#'
#' # Lower is better: 0.01 (1st percentile) -> -0.99 (good when lower is better)
#' transform_percentile_by_polarity(0.01, "lower_is_better")
#'
#' @export
transform_percentile_by_polarity <- function(percentile_rank, direction) {
  direction <- match.arg(
    direction,
    choices = c("higher_is_better", "lower_is_better")
  )

  if (direction == "higher_is_better") {
    # Keep 0-1 scale as-is: positive bars stretch upward
    return(percentile_rank)
  } else {
    # For lower_is_better: invert to negative (0 to -1)
    # 0.9 becomes -0.1 (bad when lower is better)
    # 0.01 becomes -0.99 (good when lower is better)
    return(percentile_rank - 1)
  }
}

# Build a lookup table: indicator_short -> direction
# Returns a named character vector for fast lookup
.build_direction_lookup <- function(graphs) {
  gr <- tibble::as_tibble(graphs %||% tibble())
  if (!nrow(gr)) {
    return(setNames(character(0), character(0)))
  }
  setNames(gr$direction, gr$indicator_short)
}

# Normalize a "sector" label to match API (case/space-insensitive)
.norm_sector <- function(x) {
  x %>%
    stringr::str_replace_all("_", " ") %>%
    stringr::str_squish() %>%
    stringr::str_to_lower()
}

# Extract the country's relative performance tier for a given sector
# Returns one of: "beat_both", "beat_income_group", "beat_region", "beat_none"
#' @keywords internal
.get_sector_performance_tier <- function(api_data, sector) {
  psm <- tibble::as_tibble(api_data$percentile_rank_sector_mean %||% tibble())
  if (!nrow(psm)) {
    return(NA_character_)
  }

  sector_key <- .norm_sector(sector)
  row <- psm %>%
    dplyr::mutate(.sector_key = .norm_sector(sector)) %>%
    dplyr::filter(.sector_key == !!sector_key) %>%
    dplyr::slice(1)

  if (nrow(row) == 0) {
    return(NA_character_)
  }

  as.character(row$country_relative_performance[1])
}

# Return available "mean_pr_*" groups from percentile_rank
# e.g., c("HIC","LMI","UMI","LIC","LCN")
#' @export
available_groups_from_api <- function(api_data) {
  pr <- tibble::as_tibble(api_data$percentile_rank %||% tibble())
  if (!nrow(pr)) {
    return(character(0))
  }
  cols <- names(pr)
  grp <- grep("^mean_pr_", cols, value = TRUE)
  sort(unique(sub("^mean_pr_", "", grp)))
}

# Extract the country's income group code from v2 API response
#' @keywords internal
get_income_code_from_api <- function(api_data) {
  psm <- tibble::as_tibble(api_data$percentile_rank_sector_mean %||% tibble())
  if (nrow(psm) > 0 && "income_group" %in% names(psm)) {
    as.character(psm$income_group[1])
  } else {
    NA_character_
  }
}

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

# --- Inputs for your plotting functions ---------------------------------------

# 1) Country vs groups (6 bars): HIC, UMC, LMC, LIC, LCN (if present), <country>
# Prefer sector means when present; fallback to indicator-level averaging
#' @export
prep_bar_input_country_vs_groups <- function(
  api_data,
  sector,
  country_code,
  include_groups = c("HIC", "UMC", "LMC", "LIC", "LCN"),
  prefer_sector_means = TRUE,
  performance_tier = NULL
) {
  iso3 <- toupper(country_code)
  sector_key <- .norm_sector(sector)

  include_groups <- unique(include_groups)

  # Try sector means first
  if (isTRUE(prefer_sector_means)) {
    sm <- tibble::as_tibble(api_data$percentile_rank_sector_mean %||% tibble())
    if (nrow(sm)) {
      row <- sm %>%
        mutate(.sector_key = .norm_sector(sector)) %>%
        filter(.sector_key == !!sector_key) %>%
        slice(1)

      if (nrow(row)) {
        # Dynamically extract all mean_pr_* columns instead of hardcoding
        mean_pr_cols <- grep("^mean_pr_", names(row), value = TRUE)
        vals_list <- setNames(
          lapply(mean_pr_cols, function(col) row[[col]] %||% NA_real_),
          sub("^mean_pr_", "", mean_pr_cols)
        )

        # Add country percentile rank
        vals_list[["COUNTRY"]] <- row$country_pr %||% NA_real_

        vals <- unlist(vals_list, use.names = TRUE)
        vals <- .scale_0_100_to_0_1_if_needed(vals)

        group_names <- intersect(include_groups, names(vals))

        # Map performance tier to country fill color
        country_fill <- if (!is.na(performance_tier)) {
          switch(performance_tier,
            beat_both = cpf_palette$country_beat_both,
            beat_income_group = cpf_palette$country_beat_one,
            beat_region = cpf_palette$country_beat_one,
            beat_none = cpf_palette$country_beat_none,
            cpf_palette$country # fallback default
          )
        } else {
          cpf_palette$country
        }

        out <- tibble::tibble(
          name = c(group_names, iso3),
          value = c(unname(vals[group_names]), vals[["COUNTRY"]]),
          is_country = c(rep(FALSE, length(group_names)), TRUE),
          fill_color = c(rep(NA_character_, length(group_names)), country_fill)
        )
        return(out)
      }
    }
  }

  # If no sector means available, return error
  stop(
    "percentile_rank_sector_mean is not present in API response for sector: ",
    sector
  )
}

# 2) Indicators from percentile_rank array: use percentile ranks
# Works with both income groups (HIC, UMC, LMC, LIC) and regions (e.g., LCN)
# Applies polarity transformation: higher_is_better -> 0-1, lower_is_better -> 0 to -1
# Used for the Indicators tab visualization
#' @export
prep_indicator_wide_from_tables <- function(
  api_data,
  sector,
  country_code,
  group_label = "group_benchmark"
) {
  iso3 <- toupper(country_code)
  sector_key <- .norm_sector(sector)

  pr <- tibble::as_tibble(api_data$percentile_rank %||% tibble())
  if (!nrow(pr)) {
    stop("percentile_rank is not present in API response.")
  }

  # Map group_label to the appropriate mean_pr_* column
  if (group_label == "income_group") {
    # Income group is embedded in the API response
    group_code <- get_income_code_from_api(api_data)
    if (is.na(group_code)) {
      stop("Country '", iso3, "' income group not found in API response.")
    }
    group_col <- paste0("mean_pr_", group_code)
    if (!group_col %in% names(pr)) {
      stop(
        "Mapped income group '", group_code, "' not available in percentile_rank. Available: ",
        paste(gsub("^mean_pr_", "", names(pr)[grepl("^mean_pr_", names(pr))]), collapse = ", ")
      )
    }
  } else if (group_label == "region") {
    # The region code is the non-income mean_pr_* column
    all_mean_pr_cols <- grep("^mean_pr_", names(pr), value = TRUE)
    region_cols <- setdiff(all_mean_pr_cols, paste0("mean_pr_", c("HIC", "UMC", "LMC", "LIC")))
    if (length(region_cols) == 0) {
      stop(
        "No region column found in percentile_rank. Available: ",
        paste(gsub("^mean_pr_", "", all_mean_pr_cols), collapse = ", ")
      )
    }
    group_col <- region_cols[1]
    group_code <- sub("^mean_pr_", "", group_col)
  } else {
    # Assume group_label is a direct group code
    group_code <- group_label
    group_col <- paste0("mean_pr_", group_code)
    if (!group_col %in% names(pr)) {
      stop(
        "Requested group code '", group_code, "' not available. Columns present: ",
        paste(gsub("^mean_pr_", "", names(pr)[grepl("^mean_pr_", names(pr))]), collapse = ", ")
      )
    }
  }

  # v2 percentile_rank already contains direction and sub_category — no graphs join needed
  d <- pr %>%
    dplyr::mutate(.sector_key = .norm_sector(sector)) %>%
    dplyr::filter(.sector_key == !!sector_key) %>%
    dplyr::transmute(
      indicator = indicator_full,
      indicator_short = indicator_short,
      country = country_pr,
      "{group_label}" := .data[[group_col]],
      group_code = !!group_code,
      group_label_type = !!group_label,
      direction = direction,
      sub_category = sub_category
    ) %>%
    dplyr::filter(!(is.na(country) & is.na(.data[[group_label]]))) %>%
    {
      missing_dirs <- dplyr::filter(., is.na(direction))
      if (nrow(missing_dirs) > 0) {
        warning(
          "Removed indicators missing direction info: ",
          paste(unique(missing_dirs$indicator_short), collapse = ", ")
        )
      }
      dplyr::filter(., !is.na(direction))
    } %>%
    dplyr::mutate(
      country := mapply(
        transform_percentile_by_polarity, country, direction, SIMPLIFY = TRUE
      ),
      "{group_label}" := mapply(
        transform_percentile_by_polarity, .data[[group_label]], direction, SIMPLIFY = TRUE
      )
    ) %>%
    dplyr::select(-direction)

  d
}

# 4) Merge income group and region data into a single wide comprehensive table
# Uses v2 API response: a single api_data contains both income group and region data.
# Returns raw values (from $values) and percentile ranks (from $percentile_rank).
# Used for the merged indicators tab visualization with three bars per indicator
# AND the raw values table display alongside the plot
#' @export
prep_indicator_wide_merged_three_groups <- function(
  api_data,
  sector,
  country_code
) {
  iso3 <- toupper(country_code)
  sector_key <- .norm_sector(sector)

  # ---- Determine income group code ----
  # v2 API includes the country's income group in percentile_rank_sector_mean
  income_code <- get_income_code_from_api(api_data)
  if (is.na(income_code)) {
    stop("Country '", iso3, "' income group not found in API response.")
  }

  pr <- tibble::as_tibble(api_data$percentile_rank %||% tibble())
  if (!nrow(pr)) {
    stop("percentile_rank is not present in API response.")
  }

  # Determine region code: the non-income mean_pr_* column
  all_mean_pr_cols <- grep("^mean_pr_", names(pr), value = TRUE)
  income_pr_cols <- paste0("mean_pr_", c("HIC", "UMC", "LMC", "LIC"))
  region_pr_cols <- setdiff(all_mean_pr_cols, income_pr_cols)
  region_code <- if (length(region_pr_cols) > 0) {
    sub("^mean_pr_", "", region_pr_cols[1])
  } else {
    NA_character_
  }

  # ===== RAW VALUES (from values array) =====
  vals <- tibble::as_tibble(api_data$values %||% tibble())
  if (nrow(vals) > 0) {
    df_raw <- vals %>%
      dplyr::mutate(.sector_key = .norm_sector(sector)) %>%
      dplyr::filter(.sector_key == !!sector_key) %>%
      dplyr::select(
        indicator_full,
        indicator_short,
        country_value_raw = country_value,
        income_group_value_raw = group_mean_income_group,
        region_value_raw = group_mean_region,
        country_best_year
      )
  } else {
    df_raw <- tibble::tibble(
      indicator_full = character(),
      indicator_short = character(),
      country_value_raw = numeric(),
      income_group_value_raw = numeric(),
      region_value_raw = numeric(),
      country_best_year = character()
    )
  }

  # ===== PERCENTILE VALUES (from percentile_rank array) =====
  if (is.na(income_code)) {
    stop("Could not determine income group code for '", iso3, "'.")
  }

  income_col <- paste0("mean_pr_", income_code)
  if (!income_col %in% names(pr)) {
    stop(
      "Income group column '", income_col, "' not found in percentile_rank. Available: ",
      paste(gsub("^mean_pr_", "", all_mean_pr_cols), collapse = ", ")
    )
  }

  region_col <- if (!is.na(region_code)) paste0("mean_pr_", region_code) else NULL

  df_pct <- pr %>%
    dplyr::mutate(
      .sector_key = .norm_sector(sector),
      # Use short label when available, fall back to indicator_full
      indicator_label = dplyr::coalesce(label, indicator_full)
    ) %>%
    dplyr::filter(.sector_key == !!sector_key) %>%
    dplyr::filter(!(is.na(country_pr) & is.na(.data[[income_col]]))) %>%
    dplyr::mutate(
      country_value_pct = mapply(
        transform_percentile_by_polarity, country_pr, direction, SIMPLIFY = TRUE
      ),
      income_group_value_pct = mapply(
        transform_percentile_by_polarity, .data[[income_col]], direction, SIMPLIFY = TRUE
      ),
      region_value_pct = if (!is.null(region_col)) {
        mapply(
          transform_percentile_by_polarity, .data[[region_col]], direction, SIMPLIFY = TRUE
        )
      } else {
        NA_real_
      },
      income_group_code = !!income_code,
      region_code = !!region_code
    ) %>%
    dplyr::select(
      indicator_full,
      indicator_label,
      indicator_short,
      sub_category,
      direction,
      country_value_pct,
      income_group_code,
      income_group_value_pct,
      region_code,
      region_value_pct
    )

  # ===== MERGE RAW + PERCENTILE =====
  # Left join from percentile data: keeps all plot indicators; raw values are optional.
  d <- df_pct %>%
    dplyr::left_join(
      df_raw %>%
        dplyr::select(
          indicator_full,
          country_value_raw,
          income_group_value_raw,
          region_value_raw,
          country_best_year
        ),
      by = "indicator_full"
    ) %>%
    dplyr::select(
      indicator_full,
      indicator_label,
      indicator_short,
      country_value_raw,
      country_value_pct,
      income_group_code,
      income_group_value_raw,
      income_group_value_pct,
      region_code,
      region_value_raw,
      region_value_pct,
      sub_category,
      direction,
      country_best_year
    )

  d
}

# 7) Extract plot data (percentile-ranked values) from unified indicator table
# For use by plot_indicator_bars_three_groups()
#' @keywords internal
extract_data_for_plot <- function(df_unified) {
  # Preserve indicator ordering by using indicator_short as source of truth
  result <- df_unified %>%
    select(
      indicator = indicator_label,
      indicator_short,
      direction,
      country = country_value_pct,
      income_group = income_group_value_pct,
      income_group_code,
      region = region_value_pct,
      region_code,
      sub_category
    )

  # If indicator_short is a factor, use its levels to determine indicator ordering
  # This ensures the plot respects the canonical ordering by short code
  if (is.factor(df_unified$indicator_short)) {
    factor_levels <- levels(df_unified$indicator_short)
    # Map short codes back to labels in the correct order
    indicator_full_in_order <- result %>%
      dplyr::distinct(indicator_short, indicator) %>%
      dplyr::arrange(factor(indicator_short, levels = factor_levels)) %>%
      dplyr::pull(indicator)

    result$indicator <- factor(
      result$indicator,
      levels = unique(indicator_full_in_order)
    )
  }

  result %>%
    dplyr::select(-indicator_short)
}

# 8) Extract table data (raw values) from unified indicator table
# For use by render_indicator_table_three_groups()
#' @keywords internal
extract_data_for_table <- function(df_unified) {
  result <- df_unified %>%
    select(
      indicator_full,
      indicator_short,
      country_value = country_value_raw,
      income_group_code,
      income_group_value = income_group_value_raw,
      region_code,
      region_value = region_value_raw,
      sub_category,
      country_best_year
    )

  # Mirror extract_data_for_plot(): set indicator_full as a factor so the table
  # can be sorted by sub_category then factor level to match the plot order.
  # When indicator_short is already a factor (as apply_indicator_ordering()
  # leaves it), use its levels to determine display order.
  # Otherwise fall back to the original row order (preserving the API response
  # order, which is what the plot uses via unique(d$indicator)).
  if (is.factor(df_unified$indicator_short)) {
    factor_levels <- levels(df_unified$indicator_short)
    indicator_full_in_order <- result %>%
      dplyr::distinct(indicator_short, indicator_full) %>%
      dplyr::arrange(factor(indicator_short, levels = factor_levels)) %>%
      dplyr::pull(indicator_full)
  } else {
    indicator_full_in_order <- unique(result$indicator_full)
  }

  result$indicator_full <- factor(
    result$indicator_full,
    levels = unique(indicator_full_in_order)
  )

  # indicator_short is retained so callers can join the Data360 indicator id
  # onto each row; render_indicator_table_three_groups() selects its display
  # columns explicitly, so the extra column is inert for display.
  result
}

# 8b) Build an HTML anchor linking an indicator label to its Data360 page.
# Vectorised and NA-safe: rows without an id fall back to the plain label.
# The label and the id are HTML-escaped because the table renders with
# escape = FALSE.
#' @keywords internal
data360_indicator_link <- function(label, indicator_id) {
  label_safe <- htmltools::htmlEscape(label)
  indicator_id <- as.character(indicator_id)

  ifelse(
    is.na(indicator_id) | !nzchar(indicator_id),
    label_safe,
    paste0(
      '<a href="',
      DATA360_INDICATOR_URL_BASE,
      htmltools::htmlEscape(indicator_id, attribute = TRUE),
      '" target="_blank" rel="noopener noreferrer">',
      label_safe,
      "</a>"
    )
  )
}

# 8b) Peer distribution: every peer country's value, for one sector
#' Prepare one sector's peer distributions
#'
#' Splits the `peer_values` table of a `/get_data` response into what
#' [plot_peer_distribution()] draws: the peers of the selected country in its
#' region and in its income group, and the region, income-group and world means
#' the API computed from them. Nothing is recomputed here.
#'
#' @param api_data A `/get_data` response (see [fetch_cpf_api_data()]).
#' @param sector Character: the sector's display label.
#' @param country_code Character: ISO3 code of the selected country.
#' @param countries Countries master (`country_code`, `country_name`, `region`,
#'   `income_group`), used for country and group names.
#'
#' @return `NULL` when the response has no `peer_values` table (an API that
#'   predates it). Otherwise a list of three tibbles:
#'   - `indicators`: one row per indicator that has peer values
#'     (`indicator_short`, `indicator_label`, `indicator_full`, `sub_category`,
#'     `direction`, `country_best_year`, `country_value`);
#'   - `dots`: one row per country and strip (`indicator_short`, `strip`
#'     (`"region"` or `"income_group"`), `group_code`, `group_name`,
#'     `country_code`, `country_name`, `value`, `score`, `is_selected`). A
#'     country in both groups has one row per strip;
#'   - `lines`: one row per mean (`indicator_short`, `kind` (`"region"`,
#'     `"income_group"` or `"world"`), `group_code`, `value`). A strip is kept
#'     only where the API gives its mean.
#'
#' @examples
#' api_data <- list(
#'   values = tibble::tibble(
#'     sector = "Water", indicator_short = "safe_water",
#'     indicator_full = "Safely managed drinking water", label = "Safe water",
#'     direction = "higher_is_better", country_best_year = "2022",
#'     country_value = 30, group_mean_income_group = 35,
#'     group_mean_region = 25, group_mean_world = 50
#'   ),
#'   percentile_rank = tibble::tibble(
#'     indicator_short = "safe_water", sub_category = "WASH"
#'   ),
#'   peer_values = tibble::tibble(
#'     indicator_short = "safe_water",
#'     country_code = c("SEN", "KEN", "MEX"),
#'     value = c(30, 20, 100),
#'     percentile_rank = c(0.5, 0, 1),
#'     region_code = c("SSF", "SSF", "LCN"),
#'     income_group_code = c("LMC", "LMC", "UMC")
#'   )
#' )
#' countries <- tibble::tibble(
#'   country_code = c("SEN", "KEN"), country_name = c("Senegal", "Kenya"),
#'   region = "Sub-Saharan Africa", income_group = "Lower middle income"
#' )
#' prep_peer_distribution(api_data, "Water", "SEN", countries)
#'
#' @export
prep_peer_distribution <- function(api_data, sector, country_code, countries) {
  if (is.null(api_data$peer_values)) {
    return(NULL)
  }
  iso3 <- toupper(country_code)
  sector_key <- .norm_sector(sector)
  empty <- list(
    indicators = tibble::tibble(),
    dots = tibble::tibble(),
    lines = tibble::tibble()
  )

  peers <- tibble::as_tibble(api_data$peer_values)
  vals <- tibble::as_tibble(api_data$values %||% tibble::tibble())
  if (!nrow(peers) || !nrow(vals)) {
    return(empty)
  }

  # The selected country's own groups, as the API classified it
  own <- peers[peers$country_code == iso3, , drop = FALSE]
  vals <- vals |>
    dplyr::filter(
      .norm_sector(.data$sector) == sector_key,
      .data$indicator_short %in% peers$indicator_short
    )
  if (!nrow(own) || !nrow(vals)) {
    return(empty)
  }
  master <- countries[match(iso3, countries$country_code), , drop = FALSE]
  groups <- tibble::tibble(
    strip = c("region", "income_group"),
    group_code = c(own$region_code[1], own$income_group_code[1]),
    group_name = dplyr::coalesce(
      c(master$region %||% NA_character_, master$income_group %||% NA_character_),
      .data$group_code
    )
  )

  pr <- tibble::as_tibble(api_data$percentile_rank %||% tibble::tibble())
  sub_categories <- if (all(c("indicator_short", "sub_category") %in% names(pr))) {
    dplyr::distinct(pr, .data$indicator_short, .data$sub_category)
  } else {
    tibble::tibble(indicator_short = character(), sub_category = character())
  }

  lines <- vals |>
    dplyr::select(
      "indicator_short",
      region = "group_mean_region",
      income_group = "group_mean_income_group",
      world = "group_mean_world"
    ) |>
    tidyr::pivot_longer(-"indicator_short", names_to = "kind", values_to = "value") |>
    dplyr::filter(!is.na(.data$value)) |>
    dplyr::left_join(groups[c("strip", "group_code")], by = c(kind = "strip")) |>
    dplyr::mutate(group_code = dplyr::coalesce(.data$group_code, "World")) |>
    dplyr::select("indicator_short", "kind", "group_code", "value")

  dots <- dplyr::bind_rows(
    region = peers[peers$region_code %in% groups$group_code[1], , drop = FALSE],
    income_group = peers[peers$income_group_code %in% groups$group_code[2], , drop = FALSE],
    .id = "strip"
  ) |>
    # Only this sector's indicators, and only strips the API gives a mean for
    dplyr::semi_join(lines, by = c("indicator_short", strip = "kind")) |>
    dplyr::left_join(groups, by = "strip") |>
    dplyr::mutate(
      country_name = dplyr::coalesce(
        countries$country_name[match(.data$country_code, countries$country_code)],
        .data$country_code
      ),
      score = .data$percentile_rank * 100,
      is_selected = .data$country_code == iso3
    ) |>
    dplyr::select(
      "indicator_short", "strip", "group_code", "group_name",
      "country_code", "country_name", "value", "score", "is_selected"
    )

  indicators <- vals |>
    dplyr::left_join(sub_categories, by = "indicator_short") |>
    dplyr::transmute(
      .data$indicator_short,
      indicator_label = dplyr::coalesce(.data$label, .data$indicator_full),
      .data$indicator_full,
      .data$sub_category,
      .data$direction,
      country_best_year = as.character(.data$country_best_year),
      .data$country_value
    )

  list(indicators = indicators, dots = dots, lines = lines)
}

# 9) Compute which sectors a country outperforms its income group and region
# Returns a list with:
#   - income_outperform: sector names where country > income group
#   - region_outperform: sector names where country > region
#   - income_code: the income group code found in the data
#   - region_code: the region code found in the data
#' @keywords internal
compute_sector_outperformance <- function(bar_data_list, sectors, income_group_code, region_codes) {
  income_outperform <- character(0)
  region_outperform <- character(0)
  income_code_found <- income_group_code
  region_code_found <- NA_character_

  for (i in seq_along(sectors)) {
    sector <- sectors[[i]]
    bar_data <- bar_data_list[[i]]

    country_row <- bar_data[bar_data$is_country == TRUE, ]
    if (nrow(country_row) == 0 || is.na(country_row$value[1])) next
    country_val <- country_row$value[1]

    # Income group comparison
    if (!is.na(income_group_code)) {
      inc_row <- bar_data[bar_data$name == income_group_code & !bar_data$is_country, ]
      if (nrow(inc_row) > 0 && !is.na(inc_row$value[1]) && country_val > inc_row$value[1]) {
        income_outperform <- c(income_outperform, sector)
      }
    }

    # Region comparison — pick first regional bar present
    if (length(region_codes) > 0) {
      reg_row <- bar_data[bar_data$name %in% region_codes & !bar_data$is_country, ]
      if (nrow(reg_row) > 0 && !is.na(reg_row$value[1])) {
        if (is.na(region_code_found)) region_code_found <- reg_row$name[1]
        if (country_val > reg_row$value[1]) {
          region_outperform <- c(region_outperform, sector)
        }
      }
    }
  }

  list(
    income_outperform = income_outperform,
    region_outperform = region_outperform,
    income_code = income_code_found,
    region_code = region_code_found
  )
}

# 10) Format a natural-language HTML summary of sector outperformance
#     Returns a single character string with one or two sentences.
#' @keywords internal
format_sector_summary_html <- function(country_name, outperformance) {
  .join_sectors <- function(sectors) {
    n <- length(sectors)
    if (n == 0) return(NULL)
    if (n == 1) return(sectors)
    if (n == 2) return(paste(sectors, collapse = " and "))
    paste0(paste(sectors[-n], collapse = ", "), ", and ", sectors[n])
  }

  .sector_noun <- function(n) if (n == 1) "topic" else "topics"

  # Names and codes come from the API: escape them before they meet the markup
  country_name <- htmltools::htmlEscape(country_name)
  income_code <- htmltools::htmlEscape(outperformance$income_code)
  region_code <- htmltools::htmlEscape(outperformance$region_code)
  income <- htmltools::htmlEscape(outperformance$income_outperform)
  region <- htmltools::htmlEscape(outperformance$region_outperform)

  # Income sentence
  income_sentence <- if (!is.na(income_code)) {
    if (length(income) == 0) {
      paste0(
        "<strong>", country_name, "</strong> does not outperform its ",
        "peer income group (<strong>", income_code, "</strong>) in any topic."
      )
    } else {
      paste0(
        "<strong>", country_name, "</strong> outperforms its peer income group",
        " (<strong>", income_code, "</strong>) in the ",
        .join_sectors(income), " ", .sector_noun(length(income)), "."
      )
    }
  }

  # Region sentence
  region_sentence <- if (!is.na(region_code)) {
    if (length(region) == 0) {
      paste0(
        "It does not outperform its regional group (<strong>", region_code,
        "</strong>) in any topic."
      )
    } else {
      paste0(
        "It also outperforms its regional group (<strong>", region_code,
        "</strong>) in the ",
        .join_sectors(region), " ", .sector_noun(length(region)), "."
      )
    }
  }

  paste(c(income_sentence, region_sentence), collapse = " ")
}
