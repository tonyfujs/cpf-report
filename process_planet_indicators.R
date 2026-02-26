library(dplyr)
library(stringr)
library(purrr)
library(tibble)
library(pins)
library(arrow)


# --- Helper Functions ---------------------------------------------------------

slugify_name <- function(indicator_name) {
  indicator_name %>%
    tolower() %>%
    str_replace_all("[^a-z0-9]+", "_") %>%
    str_trim("both") %>%
    str_remove("^_|_$")
}

compute_benchmark_metrics <- function(obs_values, yemen_value) {
  # Remove NAs
  obs_values <- obs_values[!is.na(obs_values)]
  
  if (length(obs_values) == 0 || is.na(yemen_value)) {
    return(list(
      BenchmarkingScore = NA_real_,
      PercentileRank = NA_real_
    ))
  }
  
  # Compute percentile rank - what % of countries score lower than Yemen
  percentile_rank <- (sum(obs_values < yemen_value, na.rm = TRUE) / length(obs_values)) * 100
  # Use percentile rank as the normalized BenchmarkingScore (0-1)
  benchmarking_score <- percentile_rank / 100
  list(
    BenchmarkingScore = benchmarking_score,
    PercentileRank = percentile_rank
  )
}

# --- Main Processing Function -------------------------------------------------
process_planet_indicators <- function(country_code, exclude_social = FALSE) {

  # Connect to Posit Cloud board using environment variables
  board <- board_connect(auth = "envvar")


  # Read from pin
  df <- pin_read(board, "tfujs/data360_planet_indicators")


  # Map sub_category to Group
  category_mapping <- c(
    "agriculture" = "Agriculture",
    "water" = "Water",
    "environment" = "Environment",
    "climate_change" = "Climate change",
    "social_development" = "Social Development"
  )
  
  # Process data
  processed <- df %>%
    mutate(
      Group = category_mapping[sub_category],
      column_name = slugify_name(INDICATOR_NAME),
      Indicator = INDICATOR_NAME,
      OBS_VALUE = as.numeric(OBS_VALUE),
      TIME_PERIOD = as.numeric(TIME_PERIOD),
      indicator_code = indicator_code
    )
  
  # Exclude social development if requested
  if (exclude_social) {
    processed <- processed %>%
      filter(Group != "Social Development")
  }
  
  processed <- processed %>%
    group_by(Group, Indicator, column_name, REF_AREA_ID) %>%
    slice_max(TIME_PERIOD, with_ties = FALSE) %>%
    ungroup()
  
  # Get Yemen data
  country_data <- processed %>%
    filter(REF_AREA_ID == country_code) %>%
    select(Group, Indicator, column_name, indicator_code, yemen_value = OBS_VALUE)
  
  # Compute benchmarks for each indicator
  result <- map_df(seq_len(nrow(country_data)), function(i) {
    row <- country_data[i, ]
    
    # Get all countries' values for this indicator
    all_values <- processed %>%
      filter(Group == row$Group, Indicator == row$Indicator) %>%
      pull(OBS_VALUE)
    
    # Compute metrics
    metrics <- compute_benchmark_metrics(all_values, row$yemen_value)
    
    # Return row with computed metrics
    tibble(
      Group = row$Group,
      Indicator = row$Indicator,
      column_name = row$column_name,
      BenchmarkingScore = metrics$BenchmarkingScore,
      PercentileRank = metrics$PercentileRank
    )
  })
  
  # Remove rows with NA BenchmarkingScore
  result <- result %>%
    filter(!is.na(BenchmarkingScore))
  
  # Arrange by Group
  result <- result %>%
    arrange(Group)
    
  return(result)
}

get_name_from_code <- function(iso3, board = NULL, pin_name = "jwalzergoldfeld/WBG_Countries") {
  iso3 <- as.character(iso3)
  if (length(iso3) == 0) return(character(0))

  if (is.null(board)) {
    board <- tryCatch(board_connect(auth = "envvar"), error = function(e) NULL)
  }

  countries <- NULL
  if (!is.null(board)) {
    countries <- tryCatch(pin_read(board, pin_name), error = function(e) NULL)
  }
  if (is.null(countries)) return(rep(NA_character_, length(iso3)))

  countries <- as.data.frame(countries, stringsAsFactors = FALSE)
  if (!("id" %in% names(countries)) || !("name" %in% names(countries))) {
    return(rep(NA_character_, length(iso3)))
  }

  print(paste("iso3", iso3))
  cat(iso3)

  map <- setNames(as.character(countries$name), toupper(as.character(countries$id)))
  out <- unname(map[toupper(iso3)])
  out[is.na(out)] <- NA_character_
  print(paste("out", out))
  cat(out)
  out
}