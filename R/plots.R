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

  series_for_norm <- c(groups_keep, iso3)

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
  desired_order <- c("HIC", "UMC", "LMC", "LIC", iso3)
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


# --- Normalized indicator plot with IQR band (reference-centered, polarity applied) ----
# Bars show country position on a standardized axis [-1, 1] where 0 = reference mean.
# The IQR (p25–p75) of the reference group is drawn as a band behind each bar.
# IMPORTANT: All standardization is done upstream. This function ONLY:
#   - applies polarity (flip),
#   - clamps values (optional),
#   - and draws the plot.
#
# Required columns in `data` (one row per indicator):
#   - indicator_code: character
#   - indicator_label: character (will be wrapped for display)
#   - score_std_raw: numeric  (country standardized position BEFORE polarity)
#   - band_p25_std_raw: numeric (ref p25 standardized BEFORE polarity)
#   - band_p75_std_raw: numeric (ref p75 standardized BEFORE polarity)
#
# Optional columns:
#   - Group: character (for color grouping; e.g., "Agriculture", "Water", ...)
#   - polarity: numeric in {+1, -1}. If absent, we use polarity_map or default +1.
#
# Notes:
#   - Standardization upstream should implement: mean as center; ±2*IQR -> ±1 scaling;
#     and a percent-of-center fallback if IQR == 0, then clamp to a sensible range.
#   - This function will still clip to [-1, 1] for display if clamp=TRUE.
#
# @export
# @param data tibble; see required columns above.
# @param polarity_map named numeric vector c(indicator_code = +1/-1). Used only if
#                     data$polarity is missing. Default: all +1.
# @param title,subtitle,caption character; plot annotations. Defaults are informative.
# @param sort_by one of c("score_desc","abs_desc","alpha","as_is"). Controls row order.
# @param wrap_width integer; label wrap width for indicator labels (default 40).
# @param clamp logical; if TRUE, clamp bars/bands to [-1, 1] (default TRUE).
# @param band_alpha numeric in [0,1]; fill alpha for IQR band (default 0.35).
# @param band_height numeric in (0,1]; relative band height per row (default 0.6).
# @param better_color color for positive bars (default "#3CB371").
# @param worse_color  color for negative bars (default "#E57373").
# @param zero_line_color color for reference line at x=0 (default "grey40").
# @param show_points logical; draw a point at the bar tip (default TRUE).
# @param point_size numeric; size of the tip point (default 2.5).
# @param group_colors named vector for Group fill (optional). If provided, the band color
#                     will follow the group color with alpha; else a neutral is used.
# @return ggplot object
# --- Normalized indicator plot with IQR band (reference-centered, polarity applied) ----
# Bars show country position on a standardized axis [-1, 1] where 0 = reference mean.
# IQR (p25–p75) is drawn as a band. All standardization is upstream.
#
# scale_mode:
#   - "absolute": inputs in [0,1] BEFORE polarity; flip as (1 - x) if polarity == -1.
#                 Axis is [0,1]. No zero/reference line by default.
#   - "relative": inputs on [-1,1] BEFORE polarity; flip as (x * polarity).
#                 Axis is [-1,1]. Vertical zero line is drawn.
#
# Thickness:
#   - bar_as_rect = TRUE draws a thicker bar rectangle with height bar_height (row-relative).
#   - band_height controls the IQR band's thickness; keep band_height > bar_height.
#
# scale_mode:
#   - "absolute": inputs ∈ [0,1] BEFORE polarity; flip as (1 - x) if polarity == -1; axis [0,1]
#   - "relative": inputs ∈ [-1,1] BEFORE polarity; multiply by polarity; axis [-1,1]
#   - "signed_absolute": inputs ∈ [0,1] BEFORE polarity; map to a signed axis by indicator type:
#         positive (polarity=+1): x = +A             in [0, +1]
#         negative (polarity=-1): x = - (1 - A)      in [-1,  0]
#     Band is mapped the same way (p25, p75).
#
#
# Required columns in `data`:
#   indicator_code, indicator_label, score_std_raw, band_p25_std_raw, band_p75_std_raw
#
plot_indicator_normalized_iqr <- function(
  data,
  polarity_map = NULL,
  title = NULL,
  subtitle = NULL,
  caption = NULL,
  sort_by = c("score_desc", "abs_desc", "alpha", "as_is"),
  wrap_width = 32,
  clamp = TRUE,
  # Colors
  better_color = "#2E8B57",
  worse_color = "#D96666",
  zero_line_color = "grey55",
  group_colors = NULL,
  # Axis/labels
  show_axis_text = FALSE,
  show_axis_title = FALSE,
  label_compact = TRUE,
  title_compact = TRUE,
  margin_compact = TRUE,
  label_prefix = NULL,
  # Scale mode (NEW option "signed_absolute")
  scale_mode = c("signed_absolute", "absolute", "relative"),
  # Geometry thickness
  bar_as_rect = TRUE,
  bar_height = 0.24, # thicker than before
  bar_linewidth = 3.2, # used only when bar_as_rect = FALSE
  band_height = 0.32, # thinner than before but still > bar_height
  band_alpha = 0.26,
  show_points = TRUE,
  point_size = 2.6,
  show_zero_line = NULL # default depends on scale_mode
) {
  scale_mode <- match.arg(scale_mode)
  sort_by <- match.arg(sort_by)

  required_cols <- c(
    "indicator_code",
    "indicator_label",
    "score_std_raw",
    "band_p25_std_raw",
    "band_p75_std_raw"
  )
  missing_cols <- setdiff(required_cols, names(data))
  if (length(missing_cols) > 0) {
    stop(
      "plot_indicator_normalized_iqr(): missing columns: ",
      paste(missing_cols, collapse = ", ")
    )
  }

  d <- tibble::as_tibble(data)

  # Resolve polarity
  if (!"polarity" %in% names(d)) {
    if (is.null(polarity_map)) {
      polarity_map <- numeric(0)
    }
    d$polarity <- dplyr::coalesce(polarity_map[d$indicator_code], 1)
  } else {
    d$polarity <- dplyr::case_when(
      is.na(d$polarity) ~ 1,
      d$polarity >= 0 ~ 1,
      TRUE ~ -1
    )
  }

  # Map to plotting x-domain depending on mode
  if (scale_mode == "relative") {
    # Inputs on [-1,1] BEFORE polarity
    d <- d %>%
      dplyr::mutate(
        score = .data$score_std_raw * .data$polarity,
        band_min_raw = pmin(.data$band_p25_std_raw, .data$band_p75_std_raw) *
          .data$polarity,
        band_max_raw = pmax(.data$band_p25_std_raw, .data$band_p75_std_raw) *
          .data$polarity
      )
    clamp_fun <- function(x) pmax(pmin(x, 1), -1)
    x_limits <- c(-1, 1)
    draw_zero <- if (is.null(show_zero_line)) TRUE else isTRUE(show_zero_line)
  } else if (scale_mode == "absolute") {
    # Inputs in [0,1] BEFORE polarity; higher is better after flip by (1 - x) when polarity=-1
    d <- d %>%
      dplyr::mutate(
        score = dplyr::if_else(
          .data$polarity == -1,
          1 - .data$score_std_raw,
          .data$score_std_raw
        ),
        band_a = dplyr::if_else(
          .data$polarity == -1,
          1 - .data$band_p25_std_raw,
          .data$band_p25_std_raw
        ),
        band_b = dplyr::if_else(
          .data$polarity == -1,
          1 - .data$band_p75_std_raw,
          .data$band_p75_std_raw
        ),
        band_min_raw = pmin(.data$band_a, .data$band_b),
        band_max_raw = pmax(.data$band_a, .data$band_b)
      )
    clamp_fun <- function(x) pmax(pmin(x, 1), 0)
    x_limits <- c(0, 1)
    draw_zero <- if (is.null(show_zero_line)) FALSE else isTRUE(show_zero_line)
  } else {
    # scale_mode == "signed_absolute"
    # Inputs in [0,1] BEFORE polarity. Place positives on right half, negatives on left half,
    # with better performance to the RIGHT in each half.
    d <- d %>%
      dplyr::mutate(
        score = dplyr::case_when(
          .data$polarity == 1 ~ .data$score_std_raw, # [0, +1]
          .data$polarity == -1 ~ -(1 - .data$score_std_raw) # [-1,  0]
        ),
        # Map band p25/p75 similarly
        band_p25_map = dplyr::case_when(
          .data$polarity == 1 ~ .data$band_p25_std_raw,
          .data$polarity == -1 ~ -(1 - .data$band_p25_std_raw)
        ),
        band_p75_map = dplyr::case_when(
          .data$polarity == 1 ~ .data$band_p75_std_raw,
          .data$polarity == -1 ~ -(1 - .data$band_p75_std_raw)
        ),
        band_min_raw = pmin(.data$band_p25_map, .data$band_p75_map),
        band_max_raw = pmax(.data$band_p25_map, .data$band_p75_map)
      )
    clamp_fun <- function(x) pmax(pmin(x, 1), -1)
    x_limits <- c(-1, 1)
    draw_zero <- if (is.null(show_zero_line)) TRUE else isTRUE(show_zero_line)
  }

  # Clamp for display
  if (isTRUE(clamp)) {
    d <- d %>%
      dplyr::mutate(
        score_clamped = clamp_fun(.data$score),
        band_xmin = clamp_fun(.data$band_min_raw),
        band_xmax = clamp_fun(.data$band_max_raw),
        clipped = (.data$score != .data$score_clamped)
      )
  } else {
    d <- d %>%
      dplyr::mutate(
        score_clamped = .data$score,
        band_xmin = .data$band_min_raw,
        band_xmax = .data$band_max_raw,
        clipped = FALSE
      )
  }

  # Labels
  ww <- if (label_compact) max(22, wrap_width - 6) else wrap_width
  d <- d %>%
    dplyr::mutate(
      indicator_wrapped = stringr::str_wrap(.data$indicator_label, width = ww),
      indicator_wrapped = if (!is.null(label_prefix)) {
        paste0(label_prefix, " ", indicator_wrapped)
      } else {
        indicator_wrapped
      }
    )

  # Order
  d <- d %>%
    dplyr::mutate(
      .order_key = dplyr::case_when(
        sort_by == "score_desc" ~ -(.data$score_clamped),
        sort_by == "abs_desc" ~ -abs(.data$score_clamped),
        sort_by == "alpha" ~ 0,
        TRUE ~ dplyr::row_number()
      )
    )
  if (sort_by == "alpha") {
    d <- d %>% dplyr::arrange(.data$indicator_wrapped)
  } else if (sort_by != "as_is") {
    d <- d %>% dplyr::arrange(.data$.order_key, .data$indicator_wrapped)
  }

  d <- d %>%
    dplyr::mutate(
      indicator_f = forcats::fct_rev(factor(.data$indicator_wrapped))
    )

  # Colors
  has_group <- "Group" %in% names(d)
  if (!has_group) {
    d$Group <- "All"
  }
  if (!is.null(group_colors) && all(unique(d$Group) %in% names(group_colors))) {
    d$band_fill <- group_colors[d$Group]
  } else {
    d$band_fill <- "#A0CBE8"
  }

  # In "relative" mode use diverging bar colors; in absolute/signed_absolute we can use 1 color
  d$bar_col <- if (scale_mode == "relative") {
    ifelse(d$score_clamped >= 0, better_color, worse_color)
  } else {
    better_color
  }

  band_half <- pmin(pmax(band_height, 0.05), 0.95) / 2
  bar_half <- pmin(pmax(bar_height, 0.03), band_height - 0.02) / 2

  p <- ggplot2::ggplot(d) +
    # IQR band (thinner than before, still > bar)
    ggplot2::geom_rect(
      ggplot2::aes(
        xmin = .data$band_xmin,
        xmax = .data$band_xmax,
        ymin = as.numeric(.data$indicator_f) - band_half,
        ymax = as.numeric(.data$indicator_f) + band_half,
        fill = .data$Group
      ),
      alpha = band_alpha,
      color = NA,
      inherit.aes = FALSE
    ) +
    # Divider at 0 (type splitter for signed/relative, off for absolute unless requested)
    {
      if (draw_zero) {
        ggplot2::geom_vline(
          xintercept = 0,
          color = zero_line_color,
          linewidth = 0.45
        )
      } else {
        ggplot2::geom_blank()
      }
    } +
    # Country bar (thicker rectangle)
    {
      if (isTRUE(bar_as_rect)) {
        ggplot2::geom_rect(
          ggplot2::aes(
            xmin = if (scale_mode == "absolute") {
              x_limits[1]
            } else {
              pmin(0, .data$score_clamped)
            },
            xmax = .data$score_clamped,
            ymin = as.numeric(.data$indicator_f) - bar_half,
            ymax = as.numeric(.data$indicator_f) + bar_half
          ),
          inherit.aes = FALSE,
          fill = d$bar_col,
          color = NA
        )
      } else {
        ggplot2::geom_segment(
          ggplot2::aes(
            x = if (scale_mode == "absolute") x_limits[1] else 0,
            xend = .data$score_clamped,
            y = .data$indicator_f,
            yend = .data$indicator_f,
            color = .data$bar_col
          ),
          linewidth = bar_linewidth,
          lineend = "round",
          inherit.aes = FALSE,
          show.legend = FALSE
        )
      }
    } +
    # Tip point
    {
      if (isTRUE(show_points)) {
        ggplot2::geom_point(
          ggplot2::aes(x = .data$score_clamped, y = .data$indicator_f),
          shape = 21,
          size = point_size,
          stroke = 0.3,
          fill = "white",
          color = "grey20",
          inherit.aes = FALSE
        )
      } else {
        ggplot2::geom_blank()
      }
    } +
    ggplot2::scale_color_identity() +
    {
      if (!is.null(group_colors)) {
        ggplot2::scale_fill_manual(values = group_colors, guide = "none")
      } else {
        ggplot2::scale_fill_discrete(guide = "none")
      }
    } +
    ggplot2::scale_x_continuous(
      limits = x_limits,
      breaks = if (show_axis_text) pretty(x_limits, n = 5) else NULL,
      labels = if (show_axis_text) {
        scales::label_number(accuracy = 0.1)
      } else {
        NULL
      },
      expand = ggplot2::expansion(mult = c(0.02, 0.02))
    ) +
    ggplot2::labs(
      x = if (show_axis_title) {
        if (scale_mode == "relative") {
          "Relative to reference"
        } else {
          "Achievement (standardized)"
        }
      } else {
        NULL
      },
      y = NULL,
      title = if (title_compact) {
        (title %||% "")
      } else {
        (title %||% "Indicators vs reference")
      },
      subtitle = subtitle,
      caption = caption
    ) +
    ggplot2::theme_minimal(base_size = 12) +
    ggplot2::theme(
      panel.grid.minor = ggplot2::element_blank(),
      panel.grid.major.y = ggplot2::element_blank(),
      axis.text.y = ggplot2::element_text(
        size = if (label_compact) 9.6 else 10.5,
        lineheight = if (label_compact) 0.92 else 1.0
      ),
      axis.text.x = if (show_axis_text) {
        ggplot2::element_text(size = 9)
      } else {
        ggplot2::element_blank()
      },
      axis.title.x = if (show_axis_title) {
        ggplot2::element_text(size = 10)
      } else {
        ggplot2::element_blank()
      },
      plot.title = ggplot2::element_text(
        size = if (title_compact) 12.5 else 14,
        face = "bold"
      ),
      plot.title.position = "plot",
      plot.margin = if (margin_compact) {
        grid::unit(c(4, 8, 4, 6), "pt")
      } else {
        grid::unit(c(10, 12, 10, 12), "pt")
      }
    ) +
    ggplot2::guides(fill = "none")

  return(p)
}

`%||%` <- function(a, b) if (is.null(a)) b else a
