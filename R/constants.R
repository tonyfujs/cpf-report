#' Constants used across the Planet Diagnostics app
#' @keywords internal

# Minimum plot width in pixels to ensure readable labels and proper spacing
PLOT_MIN_WIDTH_PX <- 750

# Country code mapping dictionary — standard ISO3 to tables API codes
# Maps standard ISO3 codes (what users select in the dropdown) to the
# codes used in the tables API response, to reconcile API inconsistencies.
# e.g., ROU (standard ISO3 for Romania) -> ROM (tables API)
COUNTRY_CODE_TO_TABLES_API <- list(
  AND = "ADO", # Andorra
  COD = "ZAR", # Congo, Dem. Rep. (DRC)
  IMN = "IMY", # Isle of Man
  ROU = "ROM", # Romania
  TLS = "TMP" # Timor-Leste
)

# Indicator ordering per sector
# Defines the display order for indicators in tables and plots.
# Missing indicators are automatically skipped.
# Format: named list where each name is a sector, each value is a character vector of indicator names.
INDICATOR_ORDER <- list(
  Environment = c(
    "Forest area (% of land area)",
    "Tree cover loss",
    "Hectares of key ecosystems (globally)",
    "Deforestation (Our World in Data)",
    "Percentage of people exposed to hazardous air quality",
    "Percentage of terrestrial and aquatic areas that are protected",
    "Marine protected areas (% of territorial waters)",
    "Ocean Health Global Index Scores"
  ),
  Agriculture = c(),     # Empty: use natural order
  Water = c(),           # Empty: use natural order
  `Climate change` = c() # Empty: use natural order
)
