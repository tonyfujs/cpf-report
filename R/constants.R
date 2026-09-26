#' Constants used across the Planet Diagnostics app
#' @keywords internal

# Minimum plot width in pixels to ensure readable labels and proper spacing
PLOT_MIN_WIDTH_PX <- 750

# Base URL for Data360 indicator pages. The indicator page for a given Data360
# indicator id is this base plus the id, e.g. .../indicator/FAO_CP_23014
DATA360_INDICATOR_URL_BASE <- "https://data360.worldbank.org/en/int/indicator/"

# The theme an API that predates themes serves, and the one a request without a
# `theme` parameter gets. Also the app's only theme when GET /themes is missing.
FALLBACK_THEME <- list(theme_id = "planet", theme_name = "Planet")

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
# Uses indicator_short codes (not full names) to be robust against name changes.
# Missing indicators are automatically skipped.
# Format: named list where each name is a sector, each value is a character vector of indicator_short codes.
INDICATOR_ORDER <- list(
  Environment = c(
    "forest_area",
    "tree_cover_loss",
    "deforestation_our_world_data",
    "key_ecosystems_hectares",
    "hazardous_air_exposure_pct",
    "protected_land_water_area_share",
    "marine_protected_areas",
    "ocean_health_index"
  ),
  Agriculture = c(), # Empty: use natural order
  Water = c(), # Empty: use natural order
  `Climate change` = c() # Empty: use natural order
)

# Subcategory ordering per sector
# Defines the left-to-right display order for faceted subcategories in indicator plots.
# If a subcategory is not listed, it appears at the end in natural order.
# Format: named list where each name is a sector, each value is a character vector of subcategory names.
SUB_CATEGORY_ORDER <- list(
  Agriculture = c("Food and Nutrition", "Production", "Jobs"),
  Environment = c(),    # Empty: use natural order
  Water = c(),          # Empty: use natural order
  `Climate change` = c() # Empty: use natural order
)
