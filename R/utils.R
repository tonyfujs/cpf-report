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

# Map WBG_Countries region to planet regional aggregate code used in REF_AREA_ID
# Supports both flattened (region.value) and nested (region$list) shapes and trims whitespace.
# Returns one of: "EAS","ECS","LCN","MEA","NAC","SAS","SSA" or NA
get_region_code_for_iso <- function(iso3, countries) {
  iso3 <- toupper(as.character(iso3))

  stopifnot(is.data.frame(countries))
  if (!nrow(countries)) {
    return(NA_character_)
  }

  # Try to locate the row for this ISO3
  row <- tryCatch(
    {
      countries[which(toupper(countries$id) == iso3)[1], , drop = FALSE]
    },
    error = function(e) NULL
  )

  if (is.null(row) || nrow(row) == 0) {
    return(NA_character_)
  }

  # Extract region name and id, robust to flattened vs nested schema
  region_value <- NA_character_
  region_id <- NA_character_

  # Case 1: flattened columns like region.value / region.id
  if ("region.value" %in% names(row)) {
    region_value <- row[["region.value"]]
    if (is.character(region_value)) region_value <- trimws(region_value)
  }
  if ("region.id" %in% names(row)) {
    region_id <- row[["region.id"]]
    if (is.character(region_id)) region_id <- trimws(region_id)
  }

  # Case 2: nested list-column named `region`
  if (("region" %in% names(row)) && is.list(row$region)) {
    r <- row$region[[1]]
    if (is.list(r)) {
      if (!is.null(r$value) && is.character(r$value)) {
        region_value <- trimws(r$value)
      }
      if (!is.null(r$id) && is.character(r$id)) {
        region_id <- trimws(r$id)
      }
    }
  }

  # Normalize common variants in value
  norm <- function(x) {
    x <- trimws(tolower(as.character(x)))
    x <- gsub("\\s+", " ", x)
    x
  }
  region_value_norm <- norm(region_value)

  # Map by region "value" (human label) first
  value_to_code <- c(
    "east asia & pacific" = "EAS",
    "europe & central asia" = "ECS",
    "latin america & caribbean" = "LCN",
    "middle east & north africa" = "MEA",
    "north america" = "NAC",
    "south asia" = "SAS",
    "sub-saharan africa" = "SSA"
  )
  code <- unname(value_to_code[region_value_norm])

  # Fallback: map by region "id" from the Countries API (e.g., SSF -> SSA)
  if (is.na(code) || length(code) == 0) {
    id_to_code <- c(
      "EAS" = "EAS",
      "ECS" = "ECS",
      "LCN" = "LCN",
      "MEA" = "MEA",
      "NAC" = "NAC",
      "SAS" = "SAS",
      "SSF" = "SSA" # Sub-Saharan Africa (WB region id) -> SSA (planet aggregate code)
    )
    if (!is.na(region_id) && nzchar(region_id)) {
      code <- unname(id_to_code[toupper(region_id)])
    }
  }

  # Final guard
  if (is.null(code) || length(code) == 0 || is.na(code)) {
    return(NA_character_)
  }
  code
}

#' Add simulated aggregate values for Environment indicators only
#' Ensures >= 2 non-NA series (country + at least one peer), ideally fills LMC/UMC/HIC/LIC and Region.
#' @param comparison wide table from build_income_comparison() already extended with Region column (if present)
#' @param indicator_meta tibble from get_indicator_meta()
#' @param iso ISO3
#' @param countries WBG_Countries tibble (needed to get region code if not already present)
#' @param seed_base integer to make results deterministic but different from other sims
#' @return comparison tibble with Environment rows having simulated aggregates where missing
add_env_simulated_aggregates <- function(
  comparison,
  indicator_meta,
  iso,
  countries,
  seed_base = 20260304L
) {
  # Defensive: required columns
  iso3 <- toupper(iso)
  needed <- c(
    "indicator_code",
    "selected_year",
    iso3,
    "LMC",
    "UMC",
    "HIC",
    "LIC"
  )
  for (nm in needed) {
    if (!nm %in% names(comparison)) {
      comparison[[nm]] <- if (nm %in% c("indicator_code", "selected_year")) {
        comparison[[nm]]
      } else {
        NA_real_
      }
    }
  }

  # Ensure region column exists (placeholder if absent)
  reg_code <- tryCatch(
    get_region_code_for_iso(iso3, countries),
    error = function(e) NA_character_
  )
  if (
    !is.na(reg_code) && nzchar(reg_code) && !(reg_code %in% names(comparison))
  ) {
    # Default region placeholder: mean of income groups (same logic you used)
    comparison[[reg_code]] <- rowMeans(
      comparison[, c("LMC", "UMC", "HIC", "LIC")],
      na.rm = TRUE
    )
    comparison[[reg_code]][is.nan(comparison[[reg_code]])] <- NA_real_
  }

  # Determine the Environment indicators to target
  env_codes <- indicator_meta %>%
    dplyr::mutate(sub_category_l = stringr::str_to_lower(sub_category)) %>%
    dplyr::filter(sub_category_l == "environment") %>%
    dplyr::pull(indicator_code) %>%
    unique()

  if (length(env_codes) == 0) {
    return(comparison)
  }

  # Which aggregate columns should we try to fill? (income + region if present)
  income_cols <- c("LMC", "UMC", "HIC", "LIC")
  extras <- setdiff(
    names(comparison),
    c("indicator_code", "selected_year", "INDICATOR_NAME", iso3, income_cols)
  )
  # Typically extras contains the region code like "SSA"
  agg_cols <- c(income_cols, extras)

  # Work on a copy
  out <- comparison

  # Deterministic per indicator + country: stable across runs
  ensure_numeric <- function(x) suppressWarnings(as.numeric(x))

  for (i in seq_len(nrow(out))) {
    if (!(out$indicator_code[i] %in% env_codes)) {
      next
    }

    # Count available non-NA series among iso + aggregates
    vals_now <- ensure_numeric(unlist(
      out[i, c(iso3, agg_cols)],
      use.names = FALSE
    ))
    non_na <- sum(!is.na(vals_now))
    if (non_na >= 2) {
      next
    } # enough peers exist; skip

    # Build a deterministic seed from indicator_code + iso + base
    key <- paste0(out$indicator_code[i], "::", iso3, "::", seed_base)
    # Use digest if available; else simple fallback
    seed <- tryCatch(
      {
        if (requireNamespace("digest", quietly = TRUE)) {
          as.integer(substr(digest::digest(key, algo = "xxhash64"), 1, 8), 16L)
        } else {
          # crude deterministic fallback
          sum(utf8ToInt(key)) * 7919
        }
      },
      error = function(e) {
        sum(utf8ToInt(key)) * 7919
      }
    )
    set.seed(seed %% .Machine$integer.max)

    # Choose a base level from whatever we have: mean of existing aggs, else country, else global median across comparison for this indicator, else 1
    row_vals <- ensure_numeric(unlist(
      out[i, c(agg_cols, iso3)],
      use.names = FALSE
    ))
    base <- suppressWarnings(mean(row_vals, na.rm = TRUE))
    if (is.nan(base)) {
      country_v <- ensure_numeric(out[[iso3]][i])
      if (!is.na(country_v)) {
        base <- country_v
      } else {
        # try global median across same indicator (any group)
        same_ind <- out$indicator_code == out$indicator_code[i]
        all_vals <- ensure_numeric(unlist(
          out[same_ind, c(iso3, agg_cols)],
          use.names = FALSE
        ))
        base <- suppressWarnings(stats::median(all_vals, na.rm = TRUE))
        if (is.nan(base)) base <- 1
      }
    }

    # Generate a small jittered profile around base for each aggregate col that is NA
    # Shape: mildly different per aggregate, bounded non-negative
    mult <- c(LMC = 0.92, UMC = 1.00, HIC = 1.08, LIC = 0.85)
    # If there are extras (e.g., region), assign a slightly above-base multiplier
    for (ex in extras) {
      mult[[ex]] <- 1.02
    }

    for (col in agg_cols) {
      if (is.na(out[[col]][i])) {
        # jitter each value by ±5% around the multiplier
        m <- if (!is.null(mult[[col]])) mult[[col]] else 1.0
        jitter <- stats::runif(1, min = -0.05, max = 0.05)
        sim_val <- max(0, base * m * (1 + jitter))
        out[[col]][i] <- sim_val
      }
    }

    # After filling, we now have many peers; nothing else required.
  }

  out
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
    filter(`region.value` != "Aggregates") %>%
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
#' @return tibble(indicator_code, selected_year, ISO, LMC, UMC, HIC, LIC, INDICATOR_NAME?)
build_income_comparison <- function(
  planet,
  selections,
  iso,
  indicator_meta = NULL,
  income_codes = c("LMC", "UMC", "HIC", "LIC")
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
