# Fixture data shaped like the CPF API's responses. Deliberately awkward:
# themes arrive out of tab order, both themes have a "Water" sector and a
# `safe_water` indicator, sub-categories interleave, and list order is not
# alphabetical.

fx_themes <- tibble::tibble(
  theme_id = c("infrastructure", "planet"),
  theme_name = c("Infrastructure", "Planet"),
  order = c(2L, 1L)
)

fx_indicators <- list(
  planet = tibble::tibble(
    short_name = c("forest_area", "water_stress", "safe_water"),
    full_name = c("Forest area", "Level of water stress", "Safely managed drinking water"),
    sector = c("Environment", "Water", "Water"),
    sub_category = c("Green", "Water resources", "WASH"),
    direction = c("higher_is_better", "lower_is_better", "higher_is_better"),
    label = c("Forest area", "Water stress", "Safe water"),
    indicator_id = c("WB_WDI_AG_LND_FRST_ZS", "WB_WDI_ER_H2O_FWST_ZS", "WB_WDI_SH_H2O_SMDW_ZS")
  ),
  infrastructure = tibble::tibble(
    short_name = c(
      "elec_access", "renewable_share", "clean_cooking",
      "safe_water", "internet_users", "mobile_broadband"
    ),
    full_name = c(
      "Access to electricity", "Renewable electricity share", "Access to clean cooking",
      "Safely managed drinking water", "Individuals using the Internet", "Mobile broadband subscriptions"
    ),
    sector = c("Energy", "Energy", "Energy", "Water", "ICT and digital", "ICT and digital"),
    sub_category = c("Access", "Generation", "Access", "WASH", "Access", "Access"),
    direction = "higher_is_better",
    label = c(
      "Electricity access", "Renewables", "Clean cooking",
      "Safe water", "Internet users", "Mobile broadband"
    ),
    indicator_id = c(
      "WB_WDI_EG_ELC_ACCS_ZS", "WB_WDI_EG_ELC_RNEW_ZS", "WB_WDI_EG_CFT_ACCS_ZS",
      "WB_WDI_SH_H2O_SMDW_ZS", "WB_WDI_IT_NET_USER_ZS", "ITU_MOBILE_BB"
    )
  )
)

# A /get_data response for one theme and one Senegal-like country (LMC, SSF).
# Rows are sorted by sector then indicator, as the API sorts them. A sector in
# `drop_sector` is left out entirely, as the API does when the country has no
# data in it. `peers = FALSE` gives the response of an API that predates
# `peer_values`.
fx_get_data <- function(theme_id, drop_sector = NULL, peers = TRUE) {
  ind <- fx_indicators[[theme_id]]
  ind <- ind[!ind$sector %in% drop_sector, , drop = FALSE]
  ind <- ind[order(ind$sector, ind$short_name), , drop = FALSE]
  country_pr <- seq(0.2, 0.6, length.out = nrow(ind))
  sectors <- unique(ind$sector)

  api_data <- list(
    theme = theme_id,
    values = tibble::tibble(
      sector = ind$sector,
      indicator_short = ind$short_name,
      indicator_full = ind$full_name,
      label = ind$label,
      direction = ind$direction,
      country_best_year = "2022",
      country_value = country_pr * 100,
      group_mean_income_group = 45,
      group_mean_region = 40,
      group_mean_world = 50
    ),
    percentile_rank = tibble::tibble(
      sector = ind$sector,
      indicator_short = ind$short_name,
      indicator_full = ind$full_name,
      label = ind$label,
      direction = ind$direction,
      sub_category = ind$sub_category,
      country_best_year = "2022",
      country_pr = country_pr,
      mean_pr_HIC = 0.7,
      mean_pr_LIC = 0.3,
      mean_pr_LMC = 0.45,
      mean_pr_UMC = 0.55,
      mean_pr_SSF = 0.4
    ),
    percentile_rank_sector_mean = tibble::tibble(
      sector = sectors,
      income_group = "LMC",
      country_relative_performance = "beat_income_group",
      mean_pr_HIC = 70,
      mean_pr_LMC = 45,
      mean_pr_UMC = 55,
      mean_pr_LIC = 30,
      mean_pr_SSF = 40,
      country_pr = 50
    ),
    distance = tibble::tibble()
  )
  if (!peers) {
    api_data$values$group_mean_world <- NULL
    return(api_data)
  }

  # The pool behind the means, per indicator: Senegal itself, Kenya (in both
  # of Senegal's groups), Mali (region only), India (income group only) and
  # Mexico (neither). Mali and India are not in fx_masters()$countries.
  api_data$peer_values <- tibble::tibble(
    indicator_short = rep(ind$short_name, each = 5),
    country_code = rep(c("SEN", "KEN", "MLI", "IND", "MEX"), times = nrow(ind)),
    value = as.vector(rbind(country_pr * 100, 35, 10, 60, 90)),
    percentile_rank = as.vector(rbind(country_pr, 0.4, 0.1, 0.7, 0.95)),
    region_code = rep(c("SSF", "SSF", "SSF", "SAS", "LCN"), times = nrow(ind)),
    income_group_code = rep(c("LMC", "LMC", "LIC", "LMC", "UMC"), times = nrow(ind))
  )
  api_data
}

# What load_app_masters() returns, built from the fixtures. A function because
# build_themes_master() is sourced after this helper runs.
fx_masters <- function() {
  list(
    countries = tibble::tibble(
      country_code = c("KEN", "MEX", "SEN"),
      country_name = c("Kenya", "Mexico", "Senegal"),
      region_code = c("SSF", "LCN", "SSF"),
      region = c("Sub-Saharan Africa", "Latin America & Caribbean", "Sub-Saharan Africa"),
      income_group_code = c("LMC", "UMC", "LMC"),
      income_group = c("Lower middle income", "Upper middle income", "Lower middle income")
    ),
    regions_master = tibble::tibble(
      region_id = c("LCN", "SSF"),
      region_name = c("Latin America & Caribbean", "Sub-Saharan Africa")
    ),
    income_group_codes = c("HIC", "UMC", "LMC", "LIC"),
    themes_master = build_themes_master(fx_themes, fx_indicators)
  )
}
