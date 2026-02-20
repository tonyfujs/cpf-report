# --- Libraries ----------------------------------------------------------------
# library(arrow)
library(dplyr)
library(stringr)
library(purrr)
library(tibble)
library(pins)


# --- Helper Functions ---------------------------------------------------------

#' Slugify indicator names to column_name format
#'
#' @param indicator_name Character string of indicator name
#' @return Character string in snake_case format
slugify_name <- function(indicator_name) {
  indicator_name %>%
    tolower() %>%
    str_replace_all("[^a-z0-9]+", "_") %>%
    str_trim("both") %>%
    str_remove("^_|_$")
}

#' Compute benchmarking score and percentile rank
#'
#' @param obs_values Numeric vector of OBS_VALUE for all countries for an indicator
#' @param yemen_value Numeric value for Yemen for that indicator
#' @return List with BenchmarkingScore (0-1) and PercentileRank (percentile)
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

#' Process planet indicators data for a specific country
#'
#' Reads the planet indicators arrow file, filters for a specific country,
#' and computes benchmark scores based on that country's performance
#' relative to other countries.
#'
#' @param country_code Character, ISO country code (e.g., "YEM" for Yemen)
#' @param arrow_file Path to the arrow file
#' @param exclude_social Logical, exclude Social Development category (default FALSE)
#' @return Data frame with columns: Group, Indicator, column_name, 
#'         BenchmarkingScore, PercentileRank
#'
#' @examples
#' \dontrun{
#'   df <- process_planet_indicators("YEM")
#'   head(df)
#' }
process_planet_indicators <- function(
    country_code = "YEM",
    # arrow_file = here::here("data360_planet_indicators.arrow"),
    exclude_social = FALSE) {
  
  # Check if arrow file exists
  # if (!file.exists(arrow_file)) {
  #   stop(sprintf("Arrow file not found: %s", arrow_file))
  # }
  
  # Read arrow file
  # cat("Reading arrow file...\n")
  # table <- arrow::read_ipc_file(arrow_file)
  # df <- as.data.frame(table)

  print("here0")

  # Connect to Posit Cloud board using environment variables
  board <- board_connect(auth = "envvar")

  print("here1")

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
  cat("Processing data...\n")
  processed <- df %>%
    # Map categories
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
    # Get latest year data for each country/indicator
    group_by(Group, Indicator, column_name, REF_AREA_ID) %>%
    slice_max(TIME_PERIOD, with_ties = FALSE) %>%
    ungroup()
  
  # Get Yemen data
  yemen_data <- processed %>%
    filter(REF_AREA_ID == country_code) %>%
    select(Group, Indicator, column_name, indicator_code, yemen_value = OBS_VALUE)
  
  # Compute benchmarks for each indicator
  cat("Computing benchmark scores...\n")
  result <- map_df(seq_len(nrow(yemen_data)), function(i) {
    row <- yemen_data[i, ]
    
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
  
  cat(sprintf("Successfully processed %d indicators\n", nrow(result)))
  
  return(result)
}

# --- Example Usage (commented out for sourcing) ----------------------------
# 
# # Process Yemen data
# yemen_df <- process_planet_indicators(country_code = "YEM")
# 
# # View results
# head(yemen_df, 10)
# 
# # Save to CSV
# write.csv(yemen_df, "yemen_planet_indicators.csv", row.names = FALSE)
