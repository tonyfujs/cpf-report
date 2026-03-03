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
    countries <- tryCatch(pins::pin_read(board, pin_name), error = function(e) {
      NULL
    })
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
    dplyr::filter(.data$`region.value` != "Aggregates") %>%
    dplyr::transmute(REF_AREA_ID = toupper(.data$id)) %>%
    dplyr::distinct()

  planet_cy <- planet %>%
    dplyr::filter(!is.na(.data$OBS_VALUE)) %>%
    dplyr::mutate(REF_AREA_ID = toupper(.data$REF_AREA_ID)) %>%
    dplyr::group_by(
      .data$indicator_code,
      .data$REF_AREA_ID,
      .data$TIME_PERIOD
    ) %>%
    dplyr::summarise(
      OBS_VALUE = mean(.data$OBS_VALUE, na.rm = TRUE),
      .groups = "drop"
    )

  latest_year_tbl <- planet_cy %>%
    dplyr::filter(.data$REF_AREA_ID == toupper(iso)) %>%
    dplyr::group_by(.data$indicator_code) %>%
    dplyr::summarise(
      latest_year_for_country = max(.data$TIME_PERIOD),
      .groups = "drop"
    )

  coverage_tbl <- planet_cy %>%
    dplyr::inner_join(nonagg_iso, by = "REF_AREA_ID") %>%
    dplyr::inner_join(latest_year_tbl, by = "indicator_code") %>%
    dplyr::filter(.data$TIME_PERIOD == .data$latest_year_for_country) %>%
    dplyr::group_by(.data$indicator_code, .data$latest_year_for_country) %>%
    dplyr::summarise(
      coverage_nonagg = dplyr::n_distinct(.data$REF_AREA_ID),
      .groups = "drop"
    )

  latest_year_tbl %>%
    dplyr::left_join(
      coverage_tbl,
      by = c("indicator_code", "latest_year_for_country")
    ) %>%
    dplyr::mutate(
      selected_year = .data$latest_year_for_country,
      use_window = dplyr::if_else(
        !is.na(.data$coverage_nonagg) & .data$coverage_nonagg >= coverage_min,
        "year", # enough country coverage → use annual aggregates
        "post_2010_avg" # sparse coverage → use post-2010 averages (Option B)
      )
    ) %>%
    dplyr::select(
      .data$indicator_code,
      .data$selected_year,
      .data$latest_year_for_country,
      .data$coverage_nonagg,
      .data$use_window
    ) %>%
    dplyr::arrange(.data$indicator_code)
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
#' @return tibble(indicator_code, selected_year, ISO, LMC, UMC, HIC, LIC, INDICATOR_NAME?)

build_income_comparison <- function(
  planet,
  selections,
  iso,
  indicator_meta = NULL,
  income_codes = c("LMC", "UMC", "HIC", "LIC")
) {
  stopifnot(all(
    c("indicator_code", "selected_year", "use_window") %in% names(selections)
  ))
  stopifnot(all(
    c("indicator_code", "REF_AREA_ID", "TIME_PERIOD", "OBS_VALUE") %in%
      names(planet)
  ))

  iso3 <- toupper(iso)

  # Normalize once
  planet_cy <- planet %>%
    dplyr::filter(!is.na(.data$OBS_VALUE)) %>%
    dplyr::mutate(
      REF_AREA_ID = toupper(.data$REF_AREA_ID),
      TIME_PERIOD = suppressWarnings(as.numeric(.data$TIME_PERIOD))
    ) %>%
    dplyr::group_by(
      .data$indicator_code,
      .data$REF_AREA_ID,
      .data$TIME_PERIOD
    ) %>%
    dplyr::summarise(
      OBS_VALUE = mean(.data$OBS_VALUE, na.rm = TRUE),
      .groups = "drop"
    )

  # Country values (always at selected_year)
  country_vals <- selections %>%
    dplyr::left_join(
      planet_cy %>%
        dplyr::filter(.data$REF_AREA_ID == iso3) %>%
        dplyr::rename(
          selected_year = .data$TIME_PERIOD,
          !!iso3 := .data$OBS_VALUE
        ),
      by = c("indicator_code", "selected_year")
    ) %>%
    dplyr::select(
      .data$indicator_code,
      .data$selected_year,
      !!rlang::sym(iso3),
      .data$use_window
    )

  # Prepare aggregate values depending on window
  # Annual path
  agg_annual <- planet_cy %>%
    dplyr::filter(.data$REF_AREA_ID %in% income_codes) %>%
    dplyr::rename(group_code = .data$REF_AREA_ID, value = .data$OBS_VALUE)

  # Fallback (post-2010) path: pull from rows labelled as such (if present)
  has_window <- all(c("AGG_TYPE", "WINDOW") %in% names(planet))
  agg_post2010 <- if (has_window) {
    planet %>%
      dplyr::mutate(REF_AREA_ID = toupper(.data$REF_AREA_ID)) %>%
      dplyr::filter(
        .data$REF_AREA_ID %in% income_codes,
        .data$WINDOW == "post_2010_avg",
        .data$TIME_PERIOD == 2010
      ) %>% # sentinel year for the fallback block
      dplyr::transmute(
        indicator_code = .data$indicator_code,
        selected_year = 2010,
        group_code = .data$REF_AREA_ID,
        value = .data$OBS_VALUE
      )
  } else {
    planet[0, c("indicator_code", "selected_year", "group_code", "value")] # empty
  }

  # Build a single aggregates table keyed by (indicator_code, selected_year/group_code)
  # For indicators using "year", pull from agg_annual at the selected_year.
  # For indicators using "post_2010_avg", pull from agg_post2010 (selected_year hard-coded to 2010).
  agg_from_annual <- selections %>%
    dplyr::filter(.data$use_window == "year") %>%
    dplyr::inner_join(
      agg_annual,
      by = "indicator_code"
    ) %>%
    dplyr::filter(.data$TIME_PERIOD == .data$selected_year) %>%
    dplyr::select(
      .data$indicator_code,
      .data$selected_year,
      .data$group_code,
      .data$value
    )

  agg_from_post2010 <- selections %>%
    dplyr::filter(.data$use_window == "post_2010_avg") %>%
    dplyr::inner_join(
      agg_post2010,
      by = c("indicator_code", "selected_year") # selected_year = 2010 on agg_post2010
    ) %>%
    dplyr::select(
      .data$indicator_code,
      .data$selected_year,
      .data$group_code,
      .data$value
    )

  agg_vals <- dplyr::bind_rows(agg_from_annual, agg_from_post2010) %>%
    dplyr::distinct(
      .data$indicator_code,
      .data$selected_year,
      .data$group_code,
      .data$value
    )

  # Wide layout for aggregates
  agg_wide <- tidyr::pivot_wider(
    agg_vals,
    names_from = .data$group_code,
    values_from = .data$value
  ) %>%
    dplyr::select(
      .data$indicator_code,
      .data$selected_year,
      dplyr::all_of(income_codes)
    )

  # Final table
  out <- country_vals %>%
    dplyr::left_join(agg_wide, by = c("indicator_code", "selected_year"))

  if (
    !is.null(indicator_meta) &&
      all(c("indicator_code", "INDICATOR_NAME") %in% names(indicator_meta))
  ) {
    out <- out %>%
      dplyr::left_join(
        indicator_meta %>%
          dplyr::distinct(.data$indicator_code, .data$INDICATOR_NAME),
        by = "indicator_code"
      ) %>%
      dplyr::relocate(.data$INDICATOR_NAME, .after = .data$indicator_code)
  }

  out %>% dplyr::arrange(.data$indicator_code)
}


# --- Logging helpers ----------------------------------------------------------

planet_debug_enabled <- function() {
  isTRUE(getOption("planet.debug")) || Sys.getenv("PLANET_DEBUG", "0") == "1"
}

planet_log <- function(..., .sep = " ") {
  if (planet_debug_enabled()) message("[planet] ", paste(..., sep = .sep))
}

planet_log_print <- function(title, x) {
  if (!planet_debug_enabled()) {
    return(invisible(NULL))
  }
  planet_log(title)
  planet_log(paste(capture.output(print(x)), collapse = "\n"))
  invisible(NULL)
}

# --- Diagnostics: Environment aggregates availability ------------------------

# normalize sub_category to be robust to spaces/underscores/punctuation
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
    if (is.null(board)) {
      stop(
        "diagnose_environment_aggregates(): no board and no planet provided."
      )
    }
    planet <- read_planet_pin(board)
  }
  if (is.null(indicator_meta)) {
    indicator_meta <- get_indicator_meta(planet)
  }

  env_indicators <- indicator_meta %>%
    mutate(sub_category_norm = .normalize_subcat(sub_category)) %>%
    filter(sub_category_norm == "environment") %>%
    distinct(indicator_code, INDICATOR_NAME)

  if (nrow(env_indicators) == 0) {
    planet_log(
      "diagnose_environment_aggregates(): No Environment indicators found in indicator_meta."
    )
    return(list(
      rows = tibble(),
      coverage_by_year = tibble(),
      aggregate_missing_rate = tibble(),
      indicator_missing_rate = tibble(),
      presence_matrix = tibble()
    ))
  }

  planet_cy <- planet %>%
    mutate(
      REF_AREA_ID = toupper(REF_AREA_ID),
      OBS_VALUE = suppressWarnings(as.numeric(OBS_VALUE))
    ) %>%
    group_by(indicator_code, REF_AREA_ID, TIME_PERIOD) %>%
    summarise(OBS_VALUE = mean(OBS_VALUE, na.rm = TRUE), .groups = "drop")

  env_rows <- planet_cy %>%
    semi_join(env_indicators, by = "indicator_code") %>%
    filter(REF_AREA_ID %in% aggregates) %>%
    left_join(env_indicators, by = "indicator_code") %>%
    select(
      indicator_code,
      INDICATOR_NAME,
      TIME_PERIOD,
      REF_AREA_ID,
      OBS_VALUE
    ) %>%
    arrange(indicator_code, TIME_PERIOD, REF_AREA_ID)

  if (nrow(env_rows) == 0) {
    return(list(
      rows = tibble(),
      coverage_by_year = tibble(),
      aggregate_missing_rate = tibble(),
      indicator_missing_rate = tibble(),
      presence_matrix = tibble()
    ))
  }

  # 1) Coverage by indicator-year
  coverage_by_year <- env_rows %>%
    group_by(indicator_code, INDICATOR_NAME, TIME_PERIOD) %>%
    summarise(
      groups_present = n_distinct(REF_AREA_ID[!is.na(OBS_VALUE)]),
      groups_missing = 4L - groups_present,
      missing_list = paste(
        setdiff(aggregates, unique(REF_AREA_ID[!is.na(OBS_VALUE)])),
        collapse = ", "
      ),
      present_list = paste(
        sort(unique(REF_AREA_ID[!is.na(OBS_VALUE)])),
        collapse = ", "
      ),
      .groups = "drop"
    ) %>%
    arrange(indicator_code, TIME_PERIOD)

  # 2) Aggregate-level missingness across all indicator-years
  aggregate_missing_rate <- env_rows %>%
    mutate(has_val = !is.na(OBS_VALUE)) %>%
    tidyr::complete(indicator_code, TIME_PERIOD, REF_AREA_ID = aggregates) %>%
    mutate(has_val = ifelse(is.na(has_val), FALSE, has_val)) %>%
    group_by(REF_AREA_ID) %>%
    summarise(
      n_total_cells = n(),
      n_missing = sum(!has_val),
      pct_missing = round(100 * n_missing / n_total_cells, 1),
      .groups = "drop"
    ) %>%
    arrange(desc(pct_missing), REF_AREA_ID)

  # 3) Indicator-level missingness across groups and years
  indicator_missing_rate <- env_rows %>%
    mutate(has_val = !is.na(OBS_VALUE)) %>%
    tidyr::complete(
      indicator_code,
      INDICATOR_NAME,
      TIME_PERIOD,
      REF_AREA_ID = aggregates
    ) %>%
    mutate(has_val = ifelse(is.na(has_val), FALSE, has_val)) %>%
    group_by(indicator_code, INDICATOR_NAME) %>%
    summarise(
      cells_total = n(), # years × aggregates
      cells_missing = sum(!has_val),
      pct_missing = round(100 * cells_missing / cells_total, 1),
      worst_offender = {
        tmp <- summarise(cur_data(), m = sum(!has_val), .by = REF_AREA_ID)
        paste(tmp$REF_AREA_ID[which.max(tmp$m)], collapse = ",")
      },
      .groups = "drop"
    ) %>%
    arrange(desc(pct_missing), indicator_code)

  # 4) Presence matrix (indicator × year) with number of aggregates present
  presence_matrix <- env_rows %>%
    mutate(has_val = !is.na(OBS_VALUE)) %>%
    tidyr::complete(
      indicator_code,
      INDICATOR_NAME,
      TIME_PERIOD,
      REF_AREA_ID = aggregates
    ) %>%
    mutate(has_val = ifelse(is.na(has_val), FALSE, has_val)) %>%
    group_by(indicator_code, INDICATOR_NAME, TIME_PERIOD) %>%
    summarise(
      n_aggs_present = sum(has_val),
      missing_list = paste(
        setdiff(aggregates, REF_AREA_ID[has_val]),
        collapse = ", "
      ),
      .groups = "drop"
    ) %>%
    arrange(indicator_code, TIME_PERIOD) %>%
    tidyr::pivot_wider(
      names_from = TIME_PERIOD,
      values_from = n_aggs_present,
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
