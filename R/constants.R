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
