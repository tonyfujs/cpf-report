# Data access + transformations used by the API-driven Shiny app (no pins; no plotting here)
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
})

# --- Fetch JSON from the CPF API ----------------------------------------------

#' Fetch CPF API data with httr2 and an Authorization header
#'
#' @param country_code ISO3, e.g. "USA"
#' @param benchmark one of "income_group" or "region"
#' @param base_url API base endpoint (no query params)
#' @param api_key API key (defaults to CONNECT_API_KEY env var)
#' @param auth_scheme "Key" (default) or "Bearer"
#' @param timeout_sec request timeout in seconds
#' @return parsed JSON (list/data frames), with elements like $tables, $bar_chart, ...
#' @export
fetch_cpf_api_data <- function(
    country_code,
    benchmark   = c("income_group", "region"),
    base_url    = "https://datanalytics-int.worldbank.org/cpf-api/get_data",
    api_key     = Sys.getenv("CONNECT_API_KEY"),
    auth_scheme = c("Key", "Bearer"),
    timeout_sec = 20
) {
  benchmark   <- match.arg(benchmark)
  auth_scheme <- match.arg(auth_scheme)

  if (!nzchar(api_key)) {
    stop("No API key found. Set CONNECT_API_KEY or pass api_key explicitly.")
  }

  # Normalize base URL: remove trailing slashes so paths don't become //cpf-api/...
  base_url_norm <- sub("/+$", "", base_url)

  # Build request with safe query assembly and Authorization header
  req <- request(base_url_norm) |>
    req_url_query(country = toupper(country_code), benchmark = benchmark) |>
    req_headers(Authorization = paste(auth_scheme, api_key)) |>
    req_user_agent("PlanetDiagnostics/1.0 (+R httr2)") |>
    req_timeout(timeout_sec)

  # Optional: simple retry for transient errors (timeouts, 5xx)
  req <- req_retry(req, max_tries = 2)

  # Perform and parse JSON
  resp <- req_perform(req)
  if (resp_status(resp) >= 400) {
    body_txt <- tryCatch(resp_body_string(resp), error = function(e) "<no body>")
    stop(sprintf("CPF API error: HTTP %s\nURL: %s\nBody: %s",
                 resp_status(resp), req$url, body_txt))
  }

  resp_body_json(resp, simplifyVector = TRUE)
}

# --- Helpers ------------------------------------------------------------------

# Scale vector from 0..100 to 0..1 only if needed
.scale_0_100_to_0_1_if_needed <- function(x) {
  mx <- suppressWarnings(max(x, na.rm = TRUE))
  if (is.finite(mx) && mx > 1.5) x / 100 else x
}

# Normalize a "sector" label to match API (case/space-insensitive)
.norm_sector <- function(x) {
  x %>%
    stringr::str_replace_all("_", " ") %>%
    stringr::str_squish() %>%
    stringr::str_to_lower()
}

# Return available "mean_pr_*" groups from bar_chart
# e.g., c("HIC","LMI","UMI","LIC","LCN")
#' @export
available_groups_from_api <- function(api_data) {
  bc <- tibble::as_tibble(api_data$bar_chart %||% tibble())
  if (!nrow(bc)) return(character(0))
  cols <- names(bc)
  grp <- grep("^mean_pr_", cols, value = TRUE)
  sort(unique(sub("^mean_pr_", "", grp)))
}

# --- Inputs for your plotting functions ---------------------------------------

# 1) Country vs groups (6 bars): HIC, UMI, LMI, LIC, LCN (if present), <country>
# Prefer sector means when present; fallback to indicator-level averaging
#' @export
prep_bar_input_country_vs_groups <- function(api_data,
                                             sector,
                                             country_code,
                                             include_groups = c("HIC", "UMI", "LMI", "LIC", "LCN"),
                                             prefer_sector_means = TRUE) {
  iso3 <- toupper(country_code)
  sector_key <- .norm_sector(sector)

  include_groups <- unique(include_groups)

  # Try sector means first
  if (isTRUE(prefer_sector_means)) {
    sm <- tibble::as_tibble(api_data$bar_chart_sector_means %||% tibble())
    if (nrow(sm)) {
      row <- sm %>%
        mutate(.sector_key = .norm_sector(sector)) %>%
        filter(.sector_key == !!sector_key) %>%
        slice(1)

      if (nrow(row)) {
        vals <- list(
          HIC = row$mean_pr_HIC %||% NA_real_,
          UMI = row$mean_pr_UMI %||% NA_real_,
          LMI = row$mean_pr_LMI %||% NA_real_,
          LIC = row$mean_pr_LIC %||% NA_real_,
          LCN = row$mean_pr_LCN %||% NA_real_,  # present in sample
          COUNTRY = row$country_pr %||% NA_real_
        ) %>% unlist(use.names = TRUE)

        vals <- .scale_0_100_to_0_1_if_needed(vals)

        group_names <- intersect(include_groups, names(vals))
        out <- tibble::tibble(
          name       = c(group_names, iso3),
          value      = c(unname(vals[group_names]), vals[["COUNTRY"]]),
          is_country = c(rep(FALSE, length(group_names)), TRUE)
        )
        return(out)
      }
    }
  }

  # If no sector means available, return empty/error
  stop("bar_chart_sector_means is not present in API response for sector: ", sector)
}

# 2) Indicators (wide): columns = indicator, <country>, <group>
# Values from bar_chart PRs; optionally rescale to [-1,1] for your second plot
#' @export
prep_indicator_wide_country_vs_group <- function(api_data,
                                                 sector,
                                                 country_code,
                                                 group_code,          # e.g., "HIC","UMI","LMI","LIC","LCN"
                                                 rescale_minus1_1 = TRUE) {
  iso3 <- toupper(country_code)
  sector_key <- .norm_sector(sector)

  bc <- tibble::as_tibble(api_data$bar_chart %||% tibble())
  if (!nrow(bc)) {
    stop("bar_chart is not present in API response.")
  }

  group_col <- paste0("mean_pr_", group_code)
  if (!group_col %in% names(bc)) {
    stop("Requested group_code '", group_code, "' not available. Columns present: ",
         paste(gsub("^mean_pr_", "", names(bc)[grepl("^mean_pr_", names(bc))]), collapse = ", "))
  }

  d <- bc %>%
    mutate(.sector_key = .norm_sector(sector)) %>%
    filter(.sector_key == !!sector_key) %>%
    transmute(
      indicator = indicator_full,
      "{iso3}"  := country_pr,
      "{group_code}" := .data[[group_col]]
    )

  # If any accidental 0..100 appears, scale to 0..1
  mx <- suppressWarnings(max(c(d[[iso3]], d[[group_code]]), na.rm = TRUE))
  if (is.finite(mx) && mx > 1.5) {
    d <- d %>%
      mutate(across(all_of(c(iso3, group_code)), ~ .x / 100))
  }

  if (isTRUE(rescale_minus1_1)) {
    d <- d %>%
      mutate(across(all_of(c(iso3, group_code)), ~ .x * 2 - 1))
  }

  # Drop rows where both are NA
  d %>%
    filter(!(is.na(.data[[iso3]]) & is.na(.data[[group_code]])))
}

# 3) Indicators from tables array: country_value vs group_mean_value
# Uses the `tables` array which has raw country and group mean values
# group_label: arbitrary name for the group column (e.g., "income_group", "region")
#' @export
prep_indicator_wide_from_tables <- function(api_data,
                                             sector,
                                             country_code,
                                             group_label = "group_benchmark",
                                             rescale_minus1_1 = TRUE) {
  iso3 <- toupper(country_code)
  sector_key <- .norm_sector(sector)

  tbl <- tibble::as_tibble(api_data$tables %||% tibble())
  if (!nrow(tbl)) {
    stop("tables is not present in API response.")
  }

  d <- tbl %>%
    mutate(.sector_key = .norm_sector(sector)) %>%
    filter(.sector_key == !!sector_key) %>%
    transmute(
      indicator = indicator_full,
      "{iso3}"         := country_value,
      "{group_label}"  := group_mean_value
    )

  # Scale 0..100 to 0..1 if needed
  mx <- suppressWarnings(max(c(d[[iso3]], d[[group_label]]), na.rm = TRUE))
  if (is.finite(mx) && mx > 1.5) {
    d <- d %>%
      mutate(across(all_of(c(iso3, group_label)), ~ .x / 100))
  }

  if (isTRUE(rescale_minus1_1)) {
    d <- d %>%
      mutate(across(all_of(c(iso3, group_label)), ~ .x * 2 - 1))
  }

  # Drop rows where both are NA
  d %>%
    filter(!(is.na(.data[[iso3]]) & is.na(.data[[group_label]])))
}
