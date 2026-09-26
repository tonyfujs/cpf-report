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
