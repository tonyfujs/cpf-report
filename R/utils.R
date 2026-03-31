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
#' the dev or production API. Defaults to "TRUE" (use dev API) for backward compatibility.
#'
#' @param use_dev character or logical. If not provided, reads from `CPF_USE_DEV_API` env var.
#'   Accepts "true", "1", "yes" (case-insensitive) for dev, anything else for prod.
#'
#' @return character: the root base URL for the CPF API (no endpoint path appended)
#' @export
get_cpf_base_url <- function(use_dev = Sys.getenv("CPF_USE_DEV_API", "TRUE")) {
  use_dev_bool <- tolower(as.character(use_dev)) %in% c("true", "1", "yes")

  if (use_dev_bool) {
    "https://datanalytics-int.worldbank.org/dev-cpf-api"
  } else {
    "https://datanalytics-int.worldbank.org/cpf-api"
  }
}

#' Fetch CPF API data with httr2 and an Authorization header
#'
#' @param country_code ISO3, e.g. "USA"
#' @param benchmark one of "income_group" or "region"
#' @param base_url API root URL (no endpoint path). Defaults to URL determined by CPF_USE_DEV_API env var.
#' @param api_key API key (defaults to CONNECT_API_KEY env var)
#' @param auth_scheme "Key" (default) or "Bearer"
#' @param timeout_sec request timeout in seconds
#' @return parsed JSON (list/data frames), with elements like $tables, $bar_chart, ...
#' @export
fetch_cpf_api_data <- function(
  country_code,
  benchmark = c("income_group", "region"),
  base_url = get_cpf_base_url(),
  api_key = Sys.getenv("CONNECT_API_KEY"),
  auth_scheme = c("Key", "Bearer"),
  timeout_sec = 20
) {
  benchmark <- match.arg(benchmark)
  auth_scheme <- match.arg(auth_scheme)

  if (!nzchar(api_key)) {
    stop("No API key found. Set CONNECT_API_KEY or pass api_key explicitly.")
  }

  # Normalize base URL: remove trailing slashes
  base_url_norm <- sub("/+$", "", base_url)

  # Build request with safe query assembly and Authorization header
  req <- request(base_url_norm) |>
    req_url_path_append("get_data") |>
    req_url_query(country = toupper(country_code), benchmark = benchmark) |>
    req_headers(Authorization = paste(auth_scheme, api_key)) |>
    req_user_agent("PlanetDiagnostics/1.0 (+R httr2)") |>
    req_timeout(timeout_sec)

  # Optional: simple retry for transient errors (timeouts, 5xx)
  req <- req_retry(req, max_tries = 2)

  # Perform and parse JSON
  resp <- req_perform(req)
  if (resp_status(resp) >= 400) {
    body_txt <- tryCatch(resp_body_string(resp), error = function(e) {
      "<no body>"
    })
    stop(sprintf(
      "CPF API error: HTTP %s\nURL: %s\nBody: %s",
      resp_status(resp),
      req$url,
      body_txt
    ))
  }

  resp_body_json(resp, simplifyVector = TRUE)
}

#' Fetch the master list of regions from the CPF API
#'
#' @param base_url API root URL (no endpoint path). Defaults to URL determined by
#'   `CPF_USE_DEV_API` env var.
#' @param api_key API key (defaults to `CONNECT_API_KEY` env var).
#' @param auth_scheme `"Key"` (default) or `"Bearer"`.
#' @param timeout_sec request timeout in seconds.
#'
#' @return tibble with one row per region (columns depend on API response,
#'   typically `region_code` and `region_name`).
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
    httr2::req_retry(max_tries = 2)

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

#' Fetch the master list of indicators from the CPF API
#'
#' @param base_url API root URL (no endpoint path). Defaults to URL determined by
#'   `CPF_USE_DEV_API` env var.
#' @param api_key API key (defaults to `CONNECT_API_KEY` env var).
#' @param auth_scheme `"Key"` (default) or `"Bearer"`.
#' @param timeout_sec request timeout in seconds.
#'
#' @return tibble with one row per indicator (columns depend on API response,
#'   typically including `indicator_short`, `indicator_full`, `sector`,
#'   and `direction`).
#'
#' @examples
#' \dontrun{
#' indicators <- get_indicators_master()
#' }
#'
#' @export
get_indicators_master <- function(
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
    httr2::req_url_path_append("indicators") |>
    httr2::req_headers(Authorization = paste(auth_scheme, api_key)) |>
    httr2::req_user_agent("PlanetDiagnostics/1.0 (+R httr2)") |>
    httr2::req_timeout(timeout_sec) |>
    httr2::req_retry(max_tries = 2)

  resp <- httr2::req_perform(req)
  if (httr2::resp_status(resp) >= 400) {
    body_txt <- tryCatch(httr2::resp_body_string(resp), error = function(e) {
      "<no body>"
    })
    stop(sprintf(
      "CPF API error fetching /indicators: HTTP %s\nURL: %s\nBody: %s",
      httr2::resp_status(resp),
      req$url,
      body_txt
    ))
  }

  tibble::as_tibble(httr2::resp_body_json(resp, simplifyVector = TRUE))
}

# --- Pin helpers for country metadata -----------------------------------------

#' Connect to Posit Connect board via environment variables
#' @export
#' @return pins board
get_board <- function() {
  pins::board_connect(auth = "envvar")
}

#' Read the WBG Countries pin (metadata: iso3, income level, region, etc.)
#' @export
#' @param board pins board (optional; if NULL, calls get_board())
#' @param pin_name character
#' @return tibble with country metadata (excludes regional/income aggregates)
read_countries_pin <- function(
  board = NULL,
  pin_name = "jwalzergoldfeld/WBG_Countries"
) {
  if (is.null(board)) {
    board <- get_board()
  }
  df <- pins::pin_read(board, pin_name)

  # Filter to only actual countries: exclude aggregates by checking that
  # income level ID is not NA and region ID is not NA
  df %>%
    tibble::as_tibble() %>%
    dplyr::filter(
      !is.na(incomeLevel.id),
      incomeLevel.id != "NA",
      !is.na(region.id),
      region.id != "NA"
    )
}

#' Get the income level code for a country
#'
#' @param country_code ISO3 code (e.g., "USA", "ETH")
#' @param countries_df tibble from read_countries_pin() (optional)
#' @return character: income level code (e.g., "HIC", "UMC", "LMC", "LIC") or NA
#' @export
get_country_income_level <- function(country_code, countries_df = NULL) {
  if (is.null(countries_df)) {
    countries_df <- read_countries_pin()
  }

  country_code <- toupper(country_code)

  row <- countries_df %>%
    filter(toupper(id) == !!country_code) %>%
    slice(1)

  if (nrow(row) == 0) {
    warning("Country code '", country_code, "' not found in WBG_Countries pin")
    return(NA_character_)
  }

  row$incomeLevel.id[[1]]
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

# Return available "mean_pr_*" groups from bar_chart
# e.g., c("HIC","LMI","UMI","LIC","LCN")
#' @export
available_groups_from_api <- function(api_data) {
  bc <- tibble::as_tibble(api_data$bar_chart %||% tibble())
  if (!nrow(bc)) {
    return(character(0))
  }
  cols <- names(bc)
  grp <- grep("^mean_pr_", cols, value = TRUE)
  sort(unique(sub("^mean_pr_", "", grp)))
}

# Apply canonical indicator ordering per sector
# Orders by indicator_short codes as defined in INDICATOR_ORDER.
# Filters to only indicators in the list (if defined), and appends any unlisted indicators at the end.
# If no custom order exists for the sector, returns data unchanged.
#' @keywords internal
apply_indicator_ordering <- function(data, sector) {
  # Support both data frames that have indicator_short column
  if (!"indicator_short" %in% names(data)) {
    return(data)
  }

  # Get the custom ordering for this sector (if it exists)
  custom_order <- INDICATOR_ORDER[[sector]]

  # If no custom order defined or it's empty, return data unchanged
  if (is.null(custom_order) || length(custom_order) == 0) {
    return(data)
  }

  # Filter to indicators present in data
  available <- unique(data$indicator_short)
  ordered_available <- intersect(custom_order, available)
  unlisted_available <- setdiff(available, custom_order)

  # Combine: ordered first, then unlisted at the end
  final_order <- c(ordered_available, unlisted_available)

  # Filter data to include only indicators in final_order, then reorder
  data |>
    dplyr::filter(.data$indicator_short %in% final_order) |>
    dplyr::mutate(
      indicator_short = factor(.data$indicator_short, levels = final_order)
    ) |>
    dplyr::arrange(.data$indicator_short)
}

# --- Inputs for your plotting functions ---------------------------------------

# 1) Country vs groups (6 bars): HIC, UMI, LMI, LIC, LCN (if present), <country>
# Prefer sector means when present; fallback to indicator-level averaging
#' @export
prep_bar_input_country_vs_groups <- function(
  api_data,
  sector,
  country_code,
  include_groups = c("HIC", "UMI", "LMI", "LIC", "LCN"),
  prefer_sector_means = TRUE
) {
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
        out <- tibble::tibble(
          name = c(group_names, iso3),
          value = c(unname(vals[group_names]), vals[["COUNTRY"]]),
          is_country = c(rep(FALSE, length(group_names)), TRUE)
        )
        return(out)
      }
    }
  }

  # If no sector means available, return empty/error
  stop(
    "bar_chart_sector_means is not present in API response for sector: ",
    sector
  )
}

# 2) Indicators from bar_chart array: use percentile ranks instead of raw values
# 3) Indicators from bar_chart array: use percentile ranks instead of raw values
# Works with both income groups (HIC, UMI, LMI, LIC) and regions (e.g., LCN)
# Applies polarity transformation: higher_is_better -> 0-1, lower_is_better -> 0 to -1
# Used for the Indicators tab visualization
#' @export
prep_indicator_wide_from_tables <- function(
  api_data,
  sector,
  country_code,
  group_label = "group_benchmark",
  countries_df = NULL
) {
  iso3 <- toupper(country_code)
  sector_key <- .norm_sector(sector)

  bc <- tibble::as_tibble(api_data$bar_chart %||% tibble())
  if (!nrow(bc)) {
    stop("bar_chart is not present in API response.")
  }

  # Map group_label to the appropriate mean_pr_* column
  if (group_label == "income_group") {
    # Get the country's income level from the countries pin
    country_income <- get_country_income_level(iso3, countries_df)

    if (is.na(country_income)) {
      stop(
        "Country '",
        iso3,
        "' not found in WBG_Countries pin or has no income level."
      )
    }

    # Map pin income codes (HIC, UMC, LMC, LIC) to API codes (HIC, UMI, LMI, LIC)
    # Note: pin uses UMC/LMC, API uses UMI/LMI
    group_code <- INCOME_CODE_MAPPING[country_income]

    if (is.na(group_code)) {
      stop(
        "Country income level '",
        country_income,
        "' not recognized in mapping."
      )
    }

    # Verify the mapped group is available in bar_chart
    group_col <- paste0("mean_pr_", group_code)
    if (!group_col %in% names(bc)) {
      stop(
        "Mapped income group '",
        group_code,
        "' not available in bar_chart. Available: ",
        paste(
          gsub("^mean_pr_", "", names(bc)[grepl("^mean_pr_", names(bc))]),
          collapse = ", "
        )
      )
    }
  } else if (group_label == "region") {
    # Extract the region code from bar_chart: it's the one mean_pr_* column
    # that is NOT one of the income codes (HIC, UMI, LMI, LIC)
    all_mean_pr_cols <- grep("^mean_pr_", names(bc), value = TRUE)
    income_codes <- c("HIC", "UMI", "LMI", "LIC")
    mean_pr_income <- paste0("mean_pr_", income_codes)
    region_cols <- setdiff(all_mean_pr_cols, mean_pr_income)

    if (length(region_cols) == 0) {
      stop(
        "No region column found in bar_chart. Available: ",
        paste(gsub("^mean_pr_", "", all_mean_pr_cols), collapse = ", ")
      )
    }

    # Use the first (typically only) region column
    group_col <- region_cols[1]
    group_code <- sub("^mean_pr_", "", group_col)
  } else {
    # Assume group_label is a direct group code
    group_code <- group_label
  }

  group_col <- paste0("mean_pr_", group_code)
  if (!group_col %in% names(bc)) {
    stop(
      "Requested group code '",
      group_code,
      "' not available. Columns present: ",
      paste(
        gsub("^mean_pr_", "", names(bc)[grepl("^mean_pr_", names(bc))]),
        collapse = ", "
      )
    )
  }

  # Extract graphs data with direction info and sub_category
  graphs_df <- tibble::as_tibble(api_data$graphs %||% tibble()) %>%
    select(indicator_short, direction, sub_category)

  d <- bc %>%
    mutate(.sector_key = .norm_sector(sector)) %>%
    filter(.sector_key == !!sector_key) %>%
    transmute(
      indicator = indicator_full,
      indicator_short = indicator_short,
      country = country_pr,
      "{group_label}" := .data[[group_col]],
      group_code = !!group_code,
      group_label_type = !!group_label
    ) %>%
    filter(!(is.na(country) & is.na(.data[[group_label]]))) %>%
    # Join with graphs to get direction
    left_join(graphs_df, by = "indicator_short") %>%
    # Warn about missing direction info and remove those rows
    {
      missing_dirs <- filter(., is.na(direction))
      if (nrow(missing_dirs) > 0) {
        warning(
          "Removed indicators missing direction info from graphs: ",
          paste(unique(missing_dirs$indicator_short), collapse = ", ")
        )
      }
      filter(., !is.na(direction))
    } %>%
    # Apply polarity transformation to both country and group percentiles (0-1 scale)
    mutate(
      country := mapply(
        transform_percentile_by_polarity,
        country,
        direction,
        SIMPLIFY = TRUE
      ),
      "{group_label}" := mapply(
        transform_percentile_by_polarity,
        .data[[group_label]],
        direction,
        SIMPLIFY = TRUE
      )
    ) %>%
    select(-indicator_short, -direction) %>%
    rename(sub_category = sub_category)

  d
}

# 4) Merge income group and region data into a single wide comprehensive table
# Returns both raw values (from tables) and percentile ranks (from bar_chart)
# Used for the merged indicators tab visualization with three bars per indicator
# AND the raw values table display alongside the plot
#' @export
prep_indicator_wide_merged_three_groups <- function(
  api_data_income,
  api_data_region,
  sector,
  country_code,
  countries_df = NULL
) {
  iso3 <- toupper(country_code)
  sector_key <- .norm_sector(sector)

  # Get country's income code for mapping
  country_income <- get_country_income_level(iso3, countries_df)
  if (!is.na(country_income)) {
    income_code <- INCOME_CODE_MAPPING[country_income] %||% NA_character_
  } else {
    income_code <- NA_character_
  }

  # Extract region code from region API
  all_mean_pr_cols <- grep(
    "^mean_pr_",
    names(api_data_region$bar_chart %||% list()),
    value = TRUE
  )
  income_codes <- c("HIC", "UMI", "LMI", "LIC")
  mean_pr_income <- paste0("mean_pr_", income_codes)
  region_cols <- setdiff(all_mean_pr_cols, mean_pr_income)
  region_code <- if (length(region_cols) > 0) {
    sub("^mean_pr_", "", region_cols[1])
  } else {
    NA_character_
  }

  # ===== RAW VALUES (from tables array) =====

  # Extract and filter tables from income_group API
  tables_income <- tibble::as_tibble(api_data_income$tables %||% tibble()) %>%
    mutate(.sector_key = .norm_sector(sector)) %>%
    filter(.sector_key == !!sector_key) %>%
    select(indicator_full, indicator_short, country_value, group_mean_value)

  # Extract and filter tables from region API
  tables_region <- tibble::as_tibble(api_data_region$tables %||% tibble()) %>%
    mutate(.sector_key = .norm_sector(sector)) %>%
    filter(.sector_key == !!sector_key) %>%
    select(indicator_full, indicator_short, group_mean_value) %>%
    rename(region_value_raw = group_mean_value)

  # Merge raw values: inner join on indicator_short
  df_raw <- tables_income %>%
    rename(
      country_value_raw = country_value,
      income_group_value_raw = group_mean_value
    ) %>%
    inner_join(
      tables_region %>% select(indicator_short, region_value_raw),
      by = "indicator_short"
    )

  # ===== PERCENTILE VALUES (from bar_chart array) =====

  # Get income group percentile data
  df_income_pct <- prep_indicator_wide_from_tables(
    api_data = api_data_income,
    sector = sector,
    country_code = iso3,
    group_label = "income_group",
    countries_df = countries_df
  )

  # Get region percentile data
  df_region_pct <- prep_indicator_wide_from_tables(
    api_data = api_data_region,
    sector = sector,
    country_code = iso3,
    group_label = "region",
    countries_df = countries_df
  )

  # Merge percentile values: left join from income (ensures we have all indicators)
  df_pct <- df_income_pct %>%
    rename(income_group_code = group_code) %>%
    left_join(
      df_region_pct %>%
        rename(region_code = group_code) %>%
        select(indicator, region, region_code),
      by = "indicator"
    ) %>%
    select(
      indicator,
      country,
      income_group,
      income_group_code,
      region,
      region_code,
      sub_category
    ) %>%
    rename(
      indicator_full = indicator,
      country_value_pct = country,
      income_group_value_pct = income_group,
      region_value_pct = region
    )

  # ===== MERGE RAW + PERCENTILE =====
  # Merge on indicator_full with left join from percentile data: keep all indicators
  # present in bar_chart (plot data). Raw values from tables are optional.
  # This prevents table-only indicators from polluting the result.
  d <- df_pct %>%
    select(
      indicator_full,
      country_value_pct,
      income_group_value_pct,
      income_group_code,
      region_value_pct,
      region_code,
      sub_category
    ) %>%
    left_join(
      df_raw %>%
        select(
          indicator_full,
          indicator_short,
          country_value_raw,
          income_group_value_raw,
          region_value_raw
        ),
      by = "indicator_full"
    ) %>%
    select(
      indicator_full,
      indicator_short,
      country_value_raw,
      country_value_pct,
      income_group_code,
      income_group_value_raw,
      income_group_value_pct,
      region_code,
      region_value_raw,
      region_value_pct,
      sub_category
    ) %>%
    # Fill in codes if they're NA (ensure consistent coding across all rows)
    mutate(
      income_group_code = income_group_code %||% !!income_code,
      region_code = region_code %||% !!region_code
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
      indicator = indicator_full,
      indicator_short,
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
    # Map short codes back to full names in the correct order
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
      sub_category
    )

  # Mirror extract_data_for_plot(): set indicator_full as a factor so the table
  # can be sorted by sub_category then factor level to match the plot order.
  # When indicator_short is already a factor (e.g. Environment with custom
  # INDICATOR_ORDER), use its levels to determine display order.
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

  result %>%
    dplyr::select(-indicator_short)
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

  .sector_noun <- function(n) if (n == 1) "sector" else "sectors"

  income_code <- outperformance$income_code
  region_code <- outperformance$region_code
  income <- outperformance$income_outperform
  region <- outperformance$region_outperform

  # Income sentence
  income_sentence <- if (!is.na(income_code)) {
    if (length(income) == 0) {
      paste0(
        "<strong>", country_name, "</strong> does not outperform its ",
        "peer income group (<strong>", income_code, "</strong>) in any sector."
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
        "</strong>) in any sector."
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
