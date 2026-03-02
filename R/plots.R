# plots.R
# Plot functions that consume outputs created by utils.R
# Instrumented with lightweight debugging helpers (planet_log).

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

# ---- Lightweight logger (toggle via options(planet.debug=TRUE) or PLANET_DEBUG=1) ----
if (!exists("planet_debug_enabled", mode = "function")) {
  planet_debug_enabled <- function() {
    isTRUE(getOption("planet.debug")) || Sys.getenv("PLANET_DEBUG", "0") == "1"
  }
}
if (!exists("planet_log", mode = "function")) {
  planet_log <- function(..., .sep = " ") {
    if (planet_debug_enabled()) message("[planet] ", paste(..., sep = .sep))
  }
}
if (!exists("planet_log_print", mode = "function")) {
  # Safely print data frames/tibbles to logs
  planet_log_print <- function(title, x) {
    if (!planet_debug_enabled()) {
      return(invisible(NULL))
    }
    planet_log(title)
    planet_log(paste(capture.output(print(x)), collapse = "\n"))
    invisible(NULL)
  }
}

# --- Circular barplot ---------------------------------------------------------

#' Circular barplot of percentile ranks (all groups)
#' @export
#' @param data tibble with Group, Indicator, PercentileRank (0–100)
#' @param exclude_social logical
#' @param wrap_width integer
#' @return ggplot
plot_circular_bar <- function(data, exclude_social = TRUE, wrap_width = 20) {
  if (planet_debug_enabled()) {
    planet_log("plot_circular_bar(): input rows =", nrow(data))
    if (!all(c("Group", "Indicator", "PercentileRank") %in% names(data))) {
      planet_log(
        "plot_circular_bar(): WARNING missing expected columns in data:",
        paste(
          setdiff(c("Group", "Indicator", "PercentileRank"), names(data)),
          collapse = ", "
        )
      )
    }
  }

  d <- data %>% filter(!is.na(PercentileRank))
  if (exclude_social) {
    d <- d %>% filter(Group != "Social Development")
  }

  if (planet_debug_enabled()) {
    by_grp <- d %>%
      count(Group, name = "n_indicators") %>%
      arrange(desc(n_indicators))
    planet_log_print(
      "plot_circular_bar(): indicators by group after filtering:",
      by_grp
    )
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
  d$angle <- 90 - 360 * (d$id - 0.5) / max(n, 1)
  d$angle <- as.numeric(d$angle)
  d$hjust <- ifelse(d$angle < -90, 1, 0)
  d$angle <- ifelse(d$angle < -90, d$angle + 180, d$angle)

  ymax <- max(d$PercentileRank, na.rm = TRUE) + 15
  label_radius <- ymax + 4
  label_size <- max(2, min(4, 60 / max(n, 1)))

  if (planet_debug_enabled()) {
    planet_log("plot_circular_bar(): n=", n, "ymax=", ymax)
  }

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
  if (planet_debug_enabled()) {
    grp <- unique(df_group$Group)
    planet_log(
      "plot_single_group(): group(s)=",
      paste(grp, collapse = ", "),
      "rows=",
      nrow(df_group)
    )
    na_bs <- sum(is.na(df_group$BenchmarkingScore))
    planet_log("plot_single_group(): NA BenchmarkingScore rows=", na_bs)
  }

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

  if (planet_debug_enabled()) {
    planet_log("plot_single_group(): usable indicators=", nrow(df_group))
  }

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
  # IMPORTANT: underscore forms to match meta; labels are prettified later.
  wanted_sections <- c("agriculture", "water", "climate_change", "environment")
  groups_keep <- c("LMC", "UMC", "HIC", "LIC")
  iso3 <- toupper(iso)

  # Optional: include MIC/LMY in normalization pool to avoid non_na_count < 2
  series_for_norm <- c(groups_keep, "MIC", "LMY", iso3)

  # --- Meta filter / section mapping ---
  meta_sections <- indicator_meta %>%
    mutate(sub_category_l = str_to_lower(sub_category)) %>%
    filter(sub_category_l %in% wanted_sections) %>%
    select(indicator_code, sub_category_l)

  if (planet_debug_enabled()) {
    kept_meta <- meta_sections %>%
      mutate(sub_category_show = str_replace_all(sub_category_l, "_", " ")) %>%
      count(sub_category_show, name = "n_indicators") %>%
      arrange(desc(n_indicators))
    planet_log_print(
      "faceted: indicators kept by sub-category after meta filter:",
      kept_meta
    )

    # Explicit signal if Climate change ends up with 0 after filter
    n_clim <- kept_meta %>%
      filter(sub_category_show == "climate change") %>%
      pull(n_indicators)
    if (length(n_clim) == 0 || is.na(n_clim) || n_clim == 0) {
      planet_log(
        "faceted: Climate change has 0 indicators after meta filter (check sub_category values)"
      )
    }
  }

  comp_w <- comparison %>%
    inner_join(meta_sections, by = "indicator_code")

  # --- Determine series available for display & normalization
  series_keep <- c(groups_keep, iso3)
  have_series <- intersect(series_keep, names(comp_w))
  have_for_norm <- intersect(series_for_norm, names(comp_w))

  if (length(have_series) < 2L) {
    stop(
      "Not enough series present (need at least the country and one income group)."
    )
  }
  if (planet_debug_enabled()) {
    planet_log(
      "faceted: series available for display:",
      paste(have_series, collapse = ", ")
    )
    planet_log(
      "faceted: series used for normalization:",
      paste(have_for_norm, collapse = ", ")
    )
  }

  # --- Long + robust normalization (requires >= 2 non-NA series per indicator)
  comp_long <- comp_w %>%
    select(indicator_code, sub_category_l, all_of(have_for_norm)) %>%
    pivot_longer(
      cols = all_of(have_for_norm),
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

  if (planet_debug_enabled()) {
    # Detail for Environment: which indicators had how many non-NA series at normalization
    env_detail <- comp_long %>%
      dplyr::filter(.data$sub_category_l == "environment") %>%
      dplyr::group_by(.data$indicator_code) %>%
      dplyr::summarise(
        non_na_count = unique(.data$non_na_count),
        v_min = unique(.data$v_min),
        v_max = unique(.data$v_max),
        groups_non_na = paste0(
          sort(unique(.data$group_code[!is.na(.data$value)])),
          collapse = ", "
        ),
        groups_missing = paste0(
          sort(setdiff(
            unique(.data$group_code),
            unique(.data$group_code[!is.na(.data$value)])
          )),
          collapse = ", "
        ),
        .groups = "drop"
      ) %>%
      dplyr::arrange(non_na_count, indicator_code)

    planet_log_print(
      "faceted: Environment per-indicator availability at selected years:",
      env_detail
    )
  }

  # --- Only keep groups we display (plus country)
  comp_long_disp <- comp_long %>%
    filter(group_code %in% c(groups_keep, iso3))

  # --- Aggregate to bars
  agg <- comp_long_disp %>%
    group_by(sub_category_l, group_code) %>%
    summarise(
      agg_value = mean(value_norm, na.rm = TRUE),
      n_indicators = n_distinct(indicator_code[!is.na(value_norm)]),
      .groups = "drop"
    ) %>%
    mutate(
      agg_value = ifelse(is.nan(agg_value), NA_real_, agg_value) # avoid NaN bars
    )

  # --- Order & aesthetics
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
      facet_label = sub_category_l %>%
        str_replace_all("_", " ") %>%
        str_to_title(),
      fill_key = if_else(group_code == iso3, "COUNTRY", facet_label)
    )

  # --- Diagnostics: normalization dropouts & NA bars
  if (planet_debug_enabled()) {
    drop_summary <- comp_long_disp %>%
      mutate(is_dropped = is.na(value_norm)) %>%
      group_by(sub_category_l) %>%
      summarise(
        indicators_with_data = n_distinct(indicator_code[!is.na(value_norm)]),
        indicators_total = n_distinct(indicator_code),
        pct_dropped = round(
          100 * (1 - indicators_with_data / pmax(indicators_total, 1)),
          1
        ),
        .groups = "drop"
      ) %>%
      arrange(desc(pct_dropped)) %>%
      mutate(sub_category = str_replace_all(sub_category_l, "_", " ")) %>%
      select(sub_category, indicators_with_data, indicators_total, pct_dropped)

    planet_log_print(
      "faceted: normalization drop-out by sub-category:",
      drop_summary
    )

    na_bars <- agg %>%
      mutate(is_na = is.na(agg_value)) %>%
      group_by(facet_label) %>%
      summarise(
        groups_na = paste(as.character(group_code[is_na]), collapse = ", "),
        .groups = "drop"
      )
    planet_log_print("faceted: NA bars (per facet):", na_bars)
  }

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
      subtitle = "Per-indicator min–max across {LMC, UMC, HIC, LIC, (MIC, LMY for normalization), country}; bars are the mean across indicators"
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
