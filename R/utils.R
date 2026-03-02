# utils.R
# Data access + transformations used by plots.R and the Shiny app (no plotting here)

#' @keywords internal
#' @import dplyr tidyr stringr purrr tibble pins arrow
NULL

suppressPackageStartupMessages({
  library(dplyr)
  library(tidyr)
  library(stringr)
  library(purrr)
  library(tibble)
  library(pins)
  library(arrow)
})

# --- Pin readers --------------------------------------------------------------

#' Connect to Posit Connect board via env vars
#' @export
#' @return pins board
get_board <- function() pins::board_connect(auth = "envvar")

#' Read the planet indicators pin (long format)
#' @export
#' @param board pins board (optional)
#' @param pin_name character
#' @return tibble
read_planet_pin <- function(
  board = NULL,
  pin_name = "tfujs/data360_planet_indicators"
) {
  if (is.null(board)) {
    board <- get_board()
  }
  df <- pins::pin_read(board, pin_name)
  tibble::as_tibble(df)
}

#' Read the WBG Countries pin (metadata: iso3, income, region, etc.)
#' @export
#' @param board pins board (optional)
#' @param pin_name character
#' @return tibble
read_countries_pin <- function(
  board = NULL,
  pin_name = "jwalzergoldfeld/WBG_Countries"
) {
  if (is.null(board)) {
    board <- get_board()
  }
  df <- pins::pin_read(board, pin_name)
  tibble::as_tibble(df)
}

# --- Metadata helpers ---------------------------------------------------------

#' Minimal indicator metadata from planet pin
#' @export
#' @param planet tibble with indicator_code, INDICATOR_NAME, sub_category
#' @return tibble(indicator_code, INDICATOR_NAME, sub_category)
get_indicator_meta <- function(planet) {
  stopifnot(all(
    c("indicator_code", "INDICATOR_NAME", "sub_category") %in% names(planet)
  ))
  planet %>%
    distinct(indicator_code, INDICATOR_NAME, sub_category)
}

# --- General helpers ----------------------------------------------------------

slugify_name <- function(indicator_name) {
  indicator_name %>%
    tolower() %>%
    str_replace_all("[^a-z0-9]+", "_") %>%
    str_trim("both") %>%
    str_remove("^_|_$")
}

compute_benchmark_metrics <- function(obs_values, country_value) {
  obs_values <- obs_values[!is.na(obs_values)]
  if (length(obs_values) == 0 || is.na(country_value)) {
    return(list(BenchmarkingScore = NA_real_, PercentileRank = NA_real_))
  }
  pr <- (sum(obs_values < country_value, na.rm = TRUE) / length(obs_values)) *
    100
  list(BenchmarkingScore = pr / 100, PercentileRank = pr)
}

# --- Table for the circular plot ---------------------------------------------

#' Prepare one-row-per-indicator table for circular plot
#' @export
#' @param country_code ISO3 (e.g., "YEM")
#' @param exclude_social logical
#' @param board pins board (optional)
#' @return tibble(Group, Indicator, column_name, BenchmarkingScore, PercentileRank)
process_planet_indicators <- function(
  country_code,
  exclude_social = FALSE,
  board = NULL
) {
  if (is.null(board)) {
    board <- get_board()
  }
  df <- read_planet_pin(board)

  # Map sub_category to UI groups
  category_mapping <- c(
    "agriculture" = "Agriculture",
    "water" = "Water",
    "environment" = "Environment",
    "climate_change" = "Climate change",
    "social_development" = "Social Development"
  )

  processed <- df %>%
    mutate(
      Group = category_mapping[sub_category],
      column_name = slugify_name(INDICATOR_NAME),
      Indicator = INDICATOR_NAME,
      OBS_VALUE = suppressWarnings(as.numeric(OBS_VALUE)),
      TIME_PERIOD = suppressWarnings(as.numeric(TIME_PERIOD)),
      indicator_code = indicator_code
    )

  if (exclude_social) {
    processed <- processed %>% filter(Group != "Social Development")
  }

  # latest per (Group, Indicator, REF_AREA_ID)
  processed <- processed %>%
    group_by(Group, Indicator, column_name, REF_AREA_ID) %>%
    slice_max(TIME_PERIOD, with_ties = FALSE) %>%
    ungroup()

  # Country slice
  country_data <- processed %>%
    filter(REF_AREA_ID == toupper(country_code)) %>%
    select(
      Group,
      Indicator,
      column_name,
      indicator_code,
      country_value = OBS_VALUE
    )

  # Compute percentile + score vs. all countries for same indicator & group
  result <- purrr::map_dfr(seq_len(nrow(country_data)), function(i) {
    row <- country_data[i, ]
    all_vals <- processed %>%
      filter(Group == row$Group, Indicator == row$Indicator) %>%
      pull(OBS_VALUE)
    met <- compute_benchmark_metrics(all_vals, row$country_value)
    tibble(
      Group = row$Group,
      Indicator = row$Indicator,
      column_name = row$column_name,
      BenchmarkingScore = met$BenchmarkingScore,
      PercentileRank = met$PercentileRank
    )
  }) %>%
    filter(!is.na(BenchmarkingScore)) %>%
    arrange(Group)

  result
}

# --- Country name lookup ------------------------------------------------------

#' Resolve country name from ISO3 code using WBG_Countries pin
#' @export
#' @param iso3 character vector of ISO3 codes
#' @param board pins board (optional)
#' @param pin_name pin name for countries table
#' @return character vector of country names
get_name_from_code <- function(
  iso3,
  board = NULL,
  pin_name = "jwalzergoldfeld/WBG_Countries"
) {
  iso3 <- as.character(iso3)
  if (length(iso3) == 0) {
    return(character(0))
  }
  if (is.null(board)) {
    board <- tryCatch(get_board(), error = function(e) NULL)
  }
  countries <- NULL
  if (!is.null(board)) {
    countries <- tryCatch(pin_read(board, pin_name), error = function(e) NULL)
  }
  if (is.null(countries)) {
    return(rep(NA_character_, length(iso3)))
  }
  countries <- as.data.frame(countries, stringsAsFactors = FALSE)
  if (!("id" %in% names(countries)) || !("name" %in% names(countries))) {
    return(rep(NA_character_, length(iso3)))
  }
  map <- setNames(
    as.character(countries$name),
    toupper(as.character(countries$id))
  )
  out <- unname(map[toupper(iso3)])
  out[is.na(out)] <- NA_character_
  out
}

# --- Year selection for each indicator ---------------------------------------

#' Select year per indicator for a country using coverage rule
#' @export
#' @param planet long tibble with indicator_code, REF_AREA_ID, TIME_PERIOD, OBS_VALUE
#' @param countries WBG_Countries tibble (has id, region.value)
#' @param iso country ISO3
#' @param coverage_min integer threshold (default 80)
#' @param fallback_year integer fallback (default 2010)
#' @return tibble(indicator_code, selected_year, latest_year_for_country, coverage_nonagg)
compute_selected_years <- function(
  planet,
  countries,
  iso,
  coverage_min = 80L,
  fallback_year = 2010L
) {
  stopifnot(all(
    c("indicator_code", "REF_AREA_ID", "TIME_PERIOD", "OBS_VALUE") %in%
      names(planet)
  ))
  stopifnot(all(c("id", "region.value") %in% names(countries)))

  nonagg_iso <- countries %>%
    filter(region.value != "Aggregates") %>%
    transmute(REF_AREA_ID = toupper(id)) %>%
    distinct()

  planet_cy <- planet %>%
    filter(!is.na(OBS_VALUE)) %>%
    mutate(REF_AREA_ID = toupper(REF_AREA_ID)) %>%
    group_by(indicator_code, REF_AREA_ID, TIME_PERIOD) %>%
    summarise(OBS_VALUE = mean(OBS_VALUE, na.rm = TRUE), .groups = "drop")

  latest_year_tbl <- planet_cy %>%
    filter(REF_AREA_ID == toupper(iso)) %>%
    group_by(indicator_code) %>%
    summarise(latest_year_for_country = max(TIME_PERIOD), .groups = "drop")

  coverage_tbl <- planet_cy %>%
    inner_join(nonagg_iso, by = "REF_AREA_ID") %>%
    inner_join(latest_year_tbl, by = "indicator_code") %>%
    filter(TIME_PERIOD == latest_year_for_country) %>%
    group_by(indicator_code, latest_year_for_country) %>%
    summarise(coverage_nonagg = n_distinct(REF_AREA_ID), .groups = "drop")

  latest_year_tbl %>%
    left_join(
      coverage_tbl,
      by = c("indicator_code", "latest_year_for_country")
    ) %>%
    mutate(
      selected_year = if_else(
        !is.na(coverage_nonagg) & coverage_nonagg >= coverage_min,
        latest_year_for_country,
        fallback_year
      )
    ) %>%
    select(
      indicator_code,
      selected_year,
      latest_year_for_country,
      coverage_nonagg
    ) %>%
    arrange(indicator_code)
}

# --- Build the comparison table used by plotting -----------------------------

#' Build income-group comparison (wide) for the selected year
#' Uses precomputed aggregates present in the planet pin (no recomputation).
#' @export
#' @param planet long tibble
#' @param selections output of compute_selected_years()
#' @param iso ISO3
#' @param indicator_meta optional tibble to add INDICATOR_NAME
#' @param income_codes character vector of aggregate codes to include
#' @return tibble(indicator_code, selected_year, ISO, LMC, UMC, HIC, LIC, MIC, LMY, INDICATOR_NAME?)
build_income_comparison <- function(
  planet,
  selections,
  iso,
  indicator_meta = NULL,
  income_codes = c("LMC", "UMC", "HIC", "LIC", "MIC", "LMY")
) {
  stopifnot(all(c("indicator_code", "selected_year") %in% names(selections)))
  stopifnot(all(
    c("indicator_code", "REF_AREA_ID", "TIME_PERIOD", "OBS_VALUE") %in%
      names(planet)
  ))

  planet_cy <- planet %>%
    filter(!is.na(OBS_VALUE)) %>%
    mutate(REF_AREA_ID = toupper(REF_AREA_ID)) %>%
    group_by(indicator_code, REF_AREA_ID, TIME_PERIOD) %>%
    summarise(OBS_VALUE = mean(OBS_VALUE, na.rm = TRUE), .groups = "drop")

  country_vals <- selections %>%
    left_join(
      planet_cy %>%
        filter(REF_AREA_ID == toupper(iso)) %>%
        rename(selected_year = TIME_PERIOD, !!toupper(iso) := OBS_VALUE),
      by = c("indicator_code", "selected_year")
    ) %>%
    select(indicator_code, selected_year, !!sym(toupper(iso)))

  agg_vals_long <- planet_cy %>%
    filter(REF_AREA_ID %in% income_codes) %>%
    rename(group_code = REF_AREA_ID, value = OBS_VALUE)

  agg_vals <- selections %>%
    inner_join(
      agg_vals_long,
      by = c("indicator_code", "selected_year" = "TIME_PERIOD")
    ) %>%
    select(indicator_code, selected_year, group_code, value) %>%
    distinct() %>%
    pivot_wider(names_from = group_code, values_from = value)

  out <- country_vals %>%
    left_join(agg_vals, by = c("indicator_code", "selected_year"))

  if (
    !is.null(indicator_meta) &&
      all(c("indicator_code", "INDICATOR_NAME") %in% names(indicator_meta))
  ) {
    out <- out %>%
      left_join(
        indicator_meta %>% distinct(indicator_code, INDICATOR_NAME),
        by = "indicator_code"
      ) %>%
      relocate(INDICATOR_NAME, .after = indicator_code)
  }

  out %>% arrange(indicator_code)
}


planet_debug_enabled <- function() {
  isTRUE(getOption("planet.debug")) || Sys.getenv("PLANET_DEBUG", "0") == "1"
}

planet_log <- function(..., .sep = " ") {
  if (planet_debug_enabled()) message("[planet] ", paste(..., sep = .sep))
}

# Pretty tibble printer to logs (reuses your planet_debug_enabled/planet_log)
planet_log_print <- function(title, x) {
  if (!planet_debug_enabled()) return(invisible(NULL))
  planet_log(title)
  planet_log(paste(capture.output(print(x)), collapse = "\n"))
  invisible(NULL)
}

.normalize_subcat <- function(x) {
  x %>%
    stringr::str_to_lower() %>%
    stringr::str_replace_all("[^a-z0-9]+", "_") %>%
    stringr::str_replace_all("_+", "_") %>%
    stringr::str_replace("^_|_$", "")
}

#' Diagnose availability of Environment income-group aggregates (LMC/UMC/HIC/LIC)
#' @export
diagnose_environment_aggregates <- function(
  board = NULL,
  planet = NULL,
  indicator_meta = NULL,
  aggregates = c("LMC", "UMC", "HIC", "LIC")
) {
  if (is.null(board)) {
    board <- tryCatch(get_board(), error = function(e) NULL)
  }
  if (is.null(planet)) {
    if (is.null(board)) stop("diagnose_environment_aggregates(): no board and no planet provided.")
    planet <- read_planet_pin(board)
  }
  if (is.null(indicator_meta)) {
    indicator_meta <- get_indicator_meta(planet)
  }

  env_indicators <- indicator_meta %>%
    dplyr::mutate(sub_category_norm = .normalize_subcat(.data$sub_category)) %>%
    dplyr::filter(.data$sub_category_norm == "environment") %>%
    dplyr::distinct(.data$indicator_code, .data$INDICATOR_NAME)

  if (nrow(env_indicators) == 0) {
    planet_log("diagnose_environment_aggregates(): No Environment indicators found in indicator_meta.")
    return(list(
      rows = tibble::tibble(),
      coverage_by_year = tibble::tibble(),
      aggregate_missing_rate = tibble::tibble(),
      indicator_missing_rate = tibble::tibble(),
      presence_matrix = tibble::tibble()
    ))
  }

  planet_cy <- planet %>%
    dplyr::mutate(
      REF_AREA_ID = toupper(.data$REF_AREA_ID),
      OBS_VALUE = suppressWarnings(as.numeric(.data$OBS_VALUE))
    ) %>%
    dplyr::group_by(.data$indicator_code, .data$REF_AREA_ID, .data$TIME_PERIOD) %>%
    dplyr::summarise(OBS_VALUE = mean(.data$OBS_VALUE, na.rm = TRUE), .groups = "drop")

  env_rows <- planet_cy %>%
    dplyr::semi_join(env_indicators, by = "indicator_code") %>%
    dplyr::filter(.data$REF_AREA_ID %in% aggregates) %>%
    dplyr::left_join(env_indicators, by = "indicator_code") %>%
    dplyr::select(.data$indicator_code, .data$INDICATOR_NAME, .data$TIME_PERIOD, .data$REF_AREA_ID, .data$OBS_VALUE) %>%
    dplyr::arrange(.data$indicator_code, .data$TIME_PERIOD, .data$REF_AREA_ID)

  if (nrow(env_rows) == 0) {
    return(list(
      rows = tibble::tibble(),
      coverage_by_year = tibble::tibble(),
      aggregate_missing_rate = tibble::tibble(),
      indicator_missing_rate = tibble::tibble(),
      presence_matrix = tibble::tibble()
    ))
  }

  coverage_by_year <- env_rows %>%
    dplyr::group_by(.data$indicator_code, .data$INDICATOR_NAME, .data$TIME_PERIOD) %>%
    dplyr::summarise(
      groups_present = dplyr::n_distinct(.data$REF_AREA_ID[!is.na(.data$OBS_VALUE)]),
      groups_missing = 4L - groups_present,
      missing_list   = paste(setdiff(aggregates, unique(.data$REF_AREA_ID[!is.na(.data$OBS_VALUE)])), collapse = ", "),
      present_list   = paste(sort(unique(.data$REF_AREA_ID[!is.na(.data$OBS_VALUE)])), collapse = ", "),
      .groups = "drop"
    ) %>%
    dplyr::arrange(.data$indicator_code, .data$TIME_PERIOD)

  aggregate_missing_rate <- env_rows %>%
    dplyr::mutate(has_val = !is.na(.data$OBS_VALUE)) %>%
    tidyr::complete(.data$indicator_code, .data$TIME_PERIOD, .data$REF_AREA_ID = aggregates) %>%
    dplyr::mutate(has_val = ifelse(is.na(.data$has_val), FALSE, .data$has_val)) %>%
    dplyr::group_by(.data$REF_AREA_ID) %>%
    dplyr::summarise(
      n_total_cells = dplyr::n(),
      n_missing = sum(!.data$has_val),
      pct_missing = round(100 * .data$n_missing / .data$n_total_cells, 1),
      .groups = "drop"
    ) %>%
    dplyr::arrange(dplyr::desc(.data$pct_missing), .data$REF_AREA_ID)

  indicator_missing_rate <- env_rows %>%
    dplyr::mutate(has_val = !is.na(.data$OBS_VALUE)) %>%
    tidyr::complete(.data$indicator_code, .data$INDICATOR_NAME, .data$TIME_PERIOD, .data$REF_AREA_ID = aggregates) %>%
    dplyr::mutate(has_val = ifelse(is.na(.data$has_val), FALSE, .data$has_val)) %>%
    dplyr::group_by(.data$indicator_code, .data$INDICATOR_NAME) %>%
    dplyr::summarise(
      cells_total   = dplyr::n(),  # years × aggregates
      cells_missing = sum(!.data$has_val),
      pct_missing   = round(100 * .data$cells_missing / .data$cells_total, 1),
      worst_offender = {
        tmp <- dplyr::summarise(dplyr::cur_data(), m = sum(!.data$has_val), .by = .data$REF_AREA_ID)
        paste(tmp$REF_AREA_ID[which.max(tmp$m)], collapse = ",")
      },
      .groups = "drop"
    ) %>%
    dplyr::arrange(dplyr::desc(.data$pct_missing), .data$indicator_code)

  presence_matrix <- env_rows %>%
    dplyr::mutate(has_val = !is.na(.data$OBS_VALUE)) %>%
    tidyr::complete(.data$indicator_code, .data$INDICATOR_NAME, .data$TIME_PERIOD, .data$REF_AREA_ID = aggregates) %>%
    dplyr::mutate(has_val = ifelse(is.na(.data$has_val), FALSE, .data$has_val)) %>%
    dplyr::group_by(.data$indicator_code, .data$INDICATOR_NAME, .data$TIME_PERIOD) %>%
    dplyr::summarise(
      n_aggs_present = sum(.data$has_val),
      missing_list = paste(setdiff(aggregates, .data$REF_AREA_ID[.data$has_val]), collapse = ", "),
      .groups = "drop"
    ) %>%
    dplyr::arrange(.data$indicator_code, .data$TIME_PERIOD) %>%
    tidyr::pivot_wider(
      names_from = .data$TIME_PERIOD,
      values_from = .data$n_aggs_present,
      values_fill = 0
    )

  list(
    rows = env_rows,
    coverage_by_year = coverage_by_year,
    aggregate_missing_rate = aggregate_missing_rate,
    indicator_missing_rate = indicator_missing_rate,
    presence_matrix = presence_matrix
  )
}