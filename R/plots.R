# plots.R
# Plot functions that consume outputs created by utils.R

#' @keywords internal
#' @import ggplot2 dplyr tidyr stringr forcats scales
NULL

suppressPackageStartupMessages({
  library(dplyr)
  library(tidyr)
  library(stringr)
  library(forcats)
  library(ggplot2)
  library(scales)
})

# --- Circular barplot ---------------------------------------------------------

#' Circular barplot of percentile ranks (all groups)
#' @export
#' @param data tibble with Group, Indicator, PercentileRank (0–100)
#' @param exclude_social logical
#' @param wrap_width integer
#' @return ggplot
plot_circular_bar <- function(data, exclude_social = TRUE, wrap_width = 20) {
  d <- data %>% filter(!is.na(PercentileRank))
  if (exclude_social) {
    d <- d %>% filter(Group != "Social Development")
  }

  group_levels <- c("Agriculture", "Water", "Environment", "Climate change")
  group_colors <- c(
    "Agriculture" = "#8CD17E",
    "Water" = "#A0CBE8",
    "Environment" = "#F1CE63",
    "Climate change" = "#F4B084"
  )

  d <- d %>%
    mutate(Group = factor(Group, levels = group_levels)) %>%
    arrange(Group, desc(PercentileRank), Indicator) %>%
    mutate(Indicator_wrapped = stringr::str_wrap(Indicator, width = wrap_width))

  d$id <- seq_along(d$Indicator)
  n <- nrow(d)
  d$angle <- 90 - 360 * (d$id - 0.5) / n
  d$angle <- as.numeric(d$angle)
  d$hjust <- ifelse(d$angle < -90, 1, 0)
  d$angle <- ifelse(d$angle < -90, d$angle + 180, d$angle)

  ymax <- max(d$PercentileRank, na.rm = TRUE) + 15
  label_radius <- ymax + 4
  label_size <- max(2, min(4, 60 / n))

  ggplot(d, aes(x = factor(id), y = PercentileRank, fill = Group)) +
    geom_bar(stat = "identity", width = 1, color = "white") +
    geom_point(
      aes(y = PercentileRank, fill = Group),
      shape = 21,
      size = 11,
      stroke = 0.5,
      color = "white"
    ) +
    geom_text(
      aes(
        y = label_radius - 2,
        angle = angle,
        label = Indicator_wrapped,
        hjust = hjust
      ),
      size = label_size,
      lineheight = 0.95,
      show.legend = FALSE
    ) +
    geom_text(
      aes(y = PercentileRank, label = round(PercentileRank, 0)),
      color = "black",
      fontface = "bold",
      size = 6
    ) +
    geom_segment(
      aes(
        x = as.factor(id),
        xend = as.factor(id),
        y = PercentileRank + 9,
        yend = label_radius - 10
      ),
      inherit.aes = FALSE,
      color = "gray",
      linewidth = 0.4
    ) +
    coord_polar(start = 0) +
    ylim(-100, ymax + 6) +
    scale_fill_manual(
      values = group_colors,
      limits = group_levels,
      drop = FALSE
    ) +
    theme_minimal(base_size = 14) +
    theme(
      legend.position = "right",
      legend.title = element_blank(),
      axis.text.y = element_blank(),
      axis.ticks = element_blank(),
      axis.title = element_blank(),
      panel.grid = element_blank(),
      plot.title = element_text(size = 20, hjust = 0.5, face = "bold"),
      axis.text.x = element_blank()
    ) +
    labs(title = "Percentile Rank by Indicator (Circular Barplot)")
}

# --- Single-group polar bar ---------------------------------------------------

#' Polar bar for a single group (one sub-category)
#' @export
#' @param df_group tibble for a single Group; needs BenchmarkingScore (0–1) and Indicator
#' @return ggplot
plot_single_group <- function(df_group) {
  colors <- list(
    Agriculture = "#8CD17E",
    Water = "#A0CBE8",
    Environment = "#F1CE63",
    `Climate change` = "#F4B084"
  )
  grp <- unique(df_group$Group)
  cl <- colors[[grp]]
  df_group <- df_group %>% filter(BenchmarkingScore != "N/A")
  df_group$BenchmarkingScore <- as.numeric(df_group$BenchmarkingScore) * 100
  df_group$Indicator_wrapped <- stringr::str_wrap(
    df_group$Indicator,
    width = 18
  )

  ggplot(df_group, aes(x = Indicator_wrapped, y = BenchmarkingScore)) +
    geom_bar(stat = "identity", position = "stack", fill = cl) +
    theme_minimal() +
    coord_polar(clip = "off") +
    scale_fill_identity() +
    scale_y_continuous(
      limits = c(0, 100),
      breaks = seq(20, 100, 20),
      labels = paste0(seq(20, 100, 20), "%"),
      expand = c(0, 0)
    ) +
    geom_hline(yintercept = seq(0, 100, 20), color = "#E4E2E2", size = 0.3) +
    theme(
      legend.position = "none",
      axis.text.y = element_blank(),
      axis.ticks = element_blank(),
      axis.title = element_blank(),
      panel.grid.minor = element_blank(),
      axis.text.x = element_text(
        size = 10,
        face = "bold",
        vjust = 1.2,
        hjust = 1,
        angle = 0,
        margin = grid::unit(c(6, 0, 0, 0), "pt")
      ),
      plot.margin = grid::unit(rep(2, 4), "cm")
    )
}

# --- Faceted income vs country bars ------------------------------------------

#' Faceted bars: mean of per-indicator 0–1 normalized values
#' One facet per sub-category. Four income groups share facet color; country has accent.
#' @export
#' @param comparison wide table from build_income_comparison()
#' @param indicator_meta tibble from get_indicator_meta()
#' @param iso ISO3
#' @return list(plot = ggplot, data = aggregated tibble)
make_faceted_income_country_barchart <- function(
  comparison,
  indicator_meta,
  iso
) {
  wanted_sections <- c("agriculture", "water", "climate_change", "environment")
  groups_keep <- c("LMC", "UMC", "HIC", "LIC")
  iso3 <- toupper(iso)

  meta_sections <- indicator_meta %>%
    mutate(
      facet_label = sub_category_l %>%
        str_replace_all("_", " ") %>%
        str_to_title(),
      fill_key = if_else(group_code == iso3, "COUNTRY", facet_label)
    ) %>%
    filter(sub_category_l %in% wanted_sections) %>%
    select(indicator_code, sub_category_l)

  comp_w <- comparison %>%
    inner_join(meta_sections, by = "indicator_code")

  series_keep <- c(groups_keep, iso3)
  have_series <- intersect(series_keep, names(comp_w))
  if (length(have_series) < 2L) {
    stop(
      "Not enough series present (need at least the country and one income group)."
    )
  }

  # Long + robust normalization (requires >= 2 non-NA series per indicator)
  comp_long <- comp_w %>%
    select(indicator_code, sub_category_l, all_of(have_series)) %>%
    pivot_longer(
      cols = all_of(have_series),
      names_to = "group_code",
      values_to = "value"
    ) %>%
    group_by(indicator_code) %>%
    mutate(
      non_na_count = sum(!is.na(value)),
      v_min = suppressWarnings(min(value, na.rm = TRUE)),
      v_max = suppressWarnings(max(value, na.rm = TRUE)),
      rng = ifelse(is.finite(v_max - v_min), v_max - v_min, NA_real_),
      value_norm = dplyr::case_when(
        non_na_count < 2 ~ NA_real_,
        is.na(rng) | rng <= 0 ~ NA_real_,
        TRUE ~ (value - v_min) / rng
      )
    ) %>%
    ungroup()

  agg <- comp_long %>%
    filter(group_code %in% series_keep) %>%
    group_by(sub_category_l, group_code) %>%
    summarise(
      agg_value = mean(value_norm, na.rm = TRUE),
      n_indicators = n_distinct(indicator_code[!is.na(value_norm)]),
      .groups = "drop"
    )

  desired_order <- c("HIC", iso3, "UMC", "LMC", "LIC")
  present_order <- c(
    desired_order[desired_order %in% unique(agg$group_code)],
    setdiff(unique(agg$group_code), desired_order)
  )
  agg <- agg %>%
    group_by(sub_category_l) %>%
    mutate(group_code = factor(group_code, levels = present_order)) %>%
    ungroup() %>%
    mutate(
      facet_label = str_to_title(sub_category_l),
      fill_key = if_else(group_code == iso3, "COUNTRY", facet_label)
    )

  facet_colors <- c(
    "Agriculture" = "#4CAF50",
    "Climate Change" = "#F4A261",
    "Environment" = "#F4D35E",
    "Water" = "#5DA5DA"
  )
  country_color <- "#E74C3C"
  fill_values <- c(facet_colors, COUNTRY = country_color)

  p <- ggplot(agg, aes(x = group_code, y = agg_value, fill = fill_key)) +
    geom_col(width = 0.75, color = "grey20", linewidth = 0.25, na.rm = TRUE) +
    geom_text(
      aes(
        label = ifelse(is.na(agg_value), "", number(agg_value, accuracy = 0.01))
      ),
      vjust = -0.35,
      size = 3,
      na.rm = TRUE
    ) +
    scale_fill_manual(values = fill_values, guide = "none") +
    facet_wrap(~facet_label, scales = "fixed", nrow = 1) +
    scale_y_continuous(
      limits = c(0, 1.05),
      labels = label_number(accuracy = 0.1),
      expand = expansion(mult = c(0.02, 0.08))
    ) +
    labs(
      x = NULL,
      y = "Normalized value (0–1; mean across indicators)",
      title = paste0(
        "Comparison by sub-category — ",
        iso3,
        " vs income aggregates"
      ),
      subtitle = "Per-indicator min–max across {LMC, UMC, HIC, LIC, country}; bars are the mean across indicators"
    ) +
    theme_minimal(base_size = 12) +
    theme(
      strip.text = element_text(face = "bold"),
      panel.grid.major.x = element_blank(),
      panel.grid.minor = element_blank(),
      axis.text.x = element_text(size = 10),
      plot.title.position = "plot"
    )

  list(plot = p, data = agg)
}
