library(dplyr)
library(tidyr)
library(stringr)
library(forcats)
library(ggplot2)
library(scales)

#' Bar chart comparing country vs groups (income/region/others)
#'
#' @param data A data frame with one row per bar.
#'   Required columns (flexible):
#'     - name-like: one of c("name","group_code","group","Group","code","id","label")
#'     - value-like: one of c("value","agg_value","score","y","val")
#'   Optional:
#'     - is_country: logical; if absent, set via `country_name`.
#' @param subcategory Character: the sector's display label, used as the plot
#'   title exactly as written, e.g. "Climate change" or "ICT and digital".
#' @param country_name Character or NULL: which row name is the country to highlight (red).
#'   Ignored if `is_country` column is present.
#' @param country_income_code Character or NULL: the country's income group code
#'   (e.g., "HIC", "UMC", "LMC", "LIC"). When provided, a star (★) is added to
#'   the matching income group bar label to indicate it is the country's peer income group.
#' @param regions_master A data frame with at least a `region_id` column listing
#'   all valid region codes (as returned by `get_regions_master()`). When provided,
#'   any bar whose `name` matches a value in `region_id` is coloured with
#'   `cpf_palette$region` instead of the income-group colour
#'   (`cpf_palette$income_group`).
#' @param bar_width Numeric: bar width (default 0.72).
#' @param show_values Logical: print values above bars (default TRUE).
#' @param show_y_axis Logical: print y-axis labels (row group names) (default TRUE).
#' @param value_accuracy Numeric: rounding for value labels (default 0.01).
#' @param reorder Logical: place income groups (HIC, UMC, LMC, LIC) first, others next,
#'   and the country last (default TRUE).
#' @param y_min Numeric or NULL: minimum y-axis limit (default NULL for adaptive).
#' @param y_max Numeric or NULL: maximum y-axis limit (default NULL for adaptive).
#' @return ggplot object
#'
#' @examples
#' df <- tibble::tibble(
#'  name  = c("HIC","UMC","LMC","LIC","LCN","MEX"),
#'  value = c(0.62, 0.48, 0.41, 0.33, 0.45, 0.57)
#' )
#' plot_bar_chart_comparison_against_groups(
#'   df,
#'   subcategory = "Environment",
#'   country_name = "MEX",
#'   country_income_code = "HIC"
#' )  # HIC bar will be labeled "HIC *"
#'
#'
#' @export
plot_bar_chart_comparison_against_groups <- function(
  data,
  subcategory,
  country_name = NULL,
  country_income_code = NULL,
  regions_master = NULL,
  bar_width = 0.9,
  show_values = TRUE,
  show_y_axis = TRUE,
  value_accuracy = 1,
  reorder = TRUE,
  y_min = NULL,
  y_max = NULL,
  plot_margin_top_pt = 6,
  plot_margin_bottom_pt = 4
) {
  # Income-group bars share one colour in every theme and sector
  fill_default <- cpf_palette$income_group
  country_fill <- cpf_palette$country
  region_fill <- cpf_palette$region

  # Derive the set of region codes from regions_master (if provided)
  region_codes <- if (
    !is.null(regions_master) & "region_id" %in% names(regions_master)
  ) {
    unique(regions_master$region_id)
  } else {
    character(0)
  }

  d <- tibble::as_tibble(data) %>%
    dplyr::transmute(
      name = .data[["name"]],
      value = suppressWarnings(as.numeric(.data[["value"]])),
      fill_color = if ("fill_color" %in% names(data)) {
        as.character(.data[["fill_color"]])
      } else {
        NA_character_
      }
    )

  # Keep an is_country column if provided; otherwise derive from `country_name`
  if ("is_country" %in% names(data)) {
    d$is_country <- as.logical(data$is_country)
  } else {
    d$is_country <- if (!is.null(country_name)) {
      dplyr::coalesce(d$name == country_name, FALSE)
    } else {
      FALSE
    }
  }

  # Mark which bar is the country's income group
  d <- d %>%
    dplyr::mutate(
      is_country_income_group = if (
        length(country_income_code) == 1 && !is.na(country_income_code)
      ) {
        dplyr::coalesce(.data$name == country_income_code, FALSE)
      } else {
        FALSE
      }
    )

  # --- Minimum bar height for visibility ----------------------------------------
  d <- d %>%
    dplyr::mutate(
      value_display = dplyr::case_when(
        is.na(.data$value) ~ NA_real_,
        abs(.data$value) < 0.03 & .data$value != 0 ~ sign(.data$value) * 0.03,
        TRUE ~ .data$value
      )
    )

  # --- Color assignment -------------------------------------------------------
  # Priority: country performance tier (from fill_color) > region (purple) > subcategory default
  d <- d %>%
    dplyr::mutate(
      fill = dplyr::case_when(
        !is.na(.data$fill_color) ~ .data$fill_color,
        .data$name %in% region_codes ~ region_fill,
        TRUE ~ fill_default
      )
    )

  # --- Ordering: income groups first, others, country last --------------------
  if (isTRUE(reorder)) {
    income_order <- c("HIC", "UMC", "LMC", "LIC")
    have_income <- income_order[income_order %in% d$name]
    have_country <- d$name[isTRUE(d$is_country)]
    have_other <- setdiff(d$name, c(have_income, have_country))
    ord <- c(have_income, have_other, have_country)
    if (length(ord) > 0) {
      d$name <- factor(d$name, levels = ord)
    }
  }

  # Add asterisk marker in front of country's income group (for display only)
  d <- d %>%
    dplyr::mutate(
      name_label = dplyr::if_else(
        .data$is_country_income_group,
        paste0("*", .data$name),
        as.character(.data$name)
      )
    )
  
  # Make name_label a factor with the same ordering as name, but with asterisks in the labels
  if (is.factor(d$name)) {
    original_levels <- levels(d$name)
    # Determine which levels have the asterisk marker
    display_levels <- ifelse(
      original_levels %in% d$name[d$is_country_income_group],
      paste0("*", original_levels),
      original_levels
    )
    d$name_label <- factor(d$name_label, levels = display_levels)
  }

  # --- Axis handling: use manual limits if provided; otherwise adaptive -------
  if (!is.null(y_min) && !is.null(y_max)) {
    # Manual limits provided: use them directly (expected in [0, 1] scale)
    y_limits <- c(y_min, y_max)
    y_labels <- scales::label_number(accuracy = value_accuracy)
    expand_y <- ggplot2::expansion(mult = c(0.02, 0.08))
  } else {
    # Adaptive scaling based on data range
    ymax <- suppressWarnings(max(d$value, na.rm = TRUE))
    ymin <- suppressWarnings(min(d$value, na.rm = TRUE))
    all_finite <- is.finite(ymax) && is.finite(ymin)

    if (all_finite && ymax <= 1 && ymin >= 0) {
      y_limits <- c(0, 1.05)
      y_labels <- scales::label_number(accuracy = 0.01)
      expand_y <- ggplot2::expansion(mult = c(0.02, 0.08))
    } else {
      rng <- if (all_finite) ymax - ymin else 1
      pad <- max(0.06 * rng, 0.02)
      lo <- if (all_finite) min(0, ymin - pad) else 0
      hi <- if (all_finite) ymax + pad else 1
      y_limits <- c(lo, hi)
      y_labels <- scales::label_number(accuracy = value_accuracy)
      expand_y <- ggplot2::expansion(mult = c(0.02, 0.08))
    }
  }

  # --- Build plot --------------------------------------------------------------
  p <- ggplot2::ggplot(
    d,
    ggplot2::aes(y = .data$name_label, x = value_display, fill = fill)
  ) +
    ggplot2::geom_col(
      width = bar_width,
      color = NA,
      linewidth = 0.25,
      na.rm = FALSE,
      show.legend = FALSE
    ) +
    {
      if (isTRUE(show_values)) {
        ggplot2::geom_text(
          ggplot2::aes(
            x = dplyr::if_else(.data$value > 0.8, .data$value_display - 0.03, .data$value_display + 0.045),
            label = dplyr::if_else(
              is.na(.data$value),
              "",
              scales::number(.data$value * 100, accuracy = value_accuracy)
            ),
            hjust = dplyr::if_else(.data$value > 0.8, 1, 0)
          ),
          color = cpf_palette$black,
          size = 3.2,
          fontface = "bold",
          na.rm = TRUE,
          show.legend = FALSE
        )
      } else {
        ggplot2::geom_blank()
      }
    } +
    ggplot2::geom_text(
      ggplot2::aes(
        x = 0.015,
        label = dplyr::if_else(is.na(.data$value), "N/A", "")
      ),
      hjust = 0,
      size = 2.8,
      color = cpf_palette$neutral_mid,
      na.rm = FALSE
    ) +
    ggplot2::scale_fill_identity() +
    ggplot2::scale_y_discrete(expand = ggplot2::expansion(mult = 0, add = 0)) +
    ggplot2::scale_x_continuous(
      limits = y_limits,
      breaks = seq(0, 1, by = 0.25),
      labels = scales::label_number(scale = 100, accuracy = 1),
      expand = expand_y
    ) +
    ggplot2::labs(
      x = NULL,
      y = NULL,
      title = subcategory,
      subtitle = NULL,
      caption = NULL
    ) +
    cpf_theme() +
    ggplot2::theme(
      plot.title = ggplot2::element_text(
        margin = ggplot2::margin(t = plot_margin_top_pt / 2, b = 10, l = 8, r = 8)
      ),
      plot.margin = ggplot2::margin(t = plot_margin_top_pt, r = 12, b = plot_margin_bottom_pt, l = 12, unit = "pt"),
      panel.grid.major.x = ggplot2::element_blank(),
      panel.grid.major.y = ggplot2::element_blank(),
      axis.text.y = if (isTRUE(show_y_axis)) {
        ggplot2::element_text(size = 12 * 0.9, colour = cpf_palette$neutral_dark)
      } else {
        ggplot2::element_blank()
      }
    )

  return(p)
}

#' Bars for indicators with three comparisons: country vs income group vs region
#'
#' @param data A tibble with columns:
#'   - indicator: character
#'   - country: numeric (expected range [-1,1], will be scaled to [-100,100])
#'   - income_group: numeric (expected range [-1,1], will be scaled to [-100,100])
#'   - region: numeric (expected range [-1,1], will be scaled to [-100,100])
#'   - sub_category: character (subcategory label; values can be NULL, will be coalesced to "Other")
#' @param subcategory Character: the sector's display label, used in the title
#'   exactly as written, e.g. "Environment" or "ICT and digital"
#' @param country_code Character, ISO3 code (for display purposes)
#' @param bar_width Numeric bar width
#' @param plot_width_px Numeric: actual pixel width of the plot area (from Shiny). Used to calculate smart wrapping.
#' @param interactive Logical: if TRUE (default), returns a `girafe` interactive
#'   object with hover tooltips showing the plotted value. If FALSE, returns a
#'   plain ggplot object.
#'
#' @examples
#' df_three <- tibble::tibble(
#'   indicator = c(
#'     "Crop yield",
#'     "Water stress",
#'     "CO2 intensity"
#'   ),
#'   country = c(22, -18, 5),
#'   income_group = c(40, -10, 12),
#'   region = c(35, -8, 10),
#'   sub_category = c("Production", "Water", "Energy")
#' )
#'
#' plot_indicator_bars_three_groups(
#'   df_three,
#'   subcategory = "Environment",
#'   country_code = "MEX",
#'   interactive = FALSE
#' )
#'
#' @return A `girafe` object when `interactive = TRUE`, otherwise a ggplot object.
#' @export
plot_indicator_bars_three_groups <- function(
  data,
  subcategory,
  country_code,
  bar_width = 0.45,
  plot_width_px = 750,
  interactive = TRUE
) {
  # Income-group bars share one colour in every theme and sector
  group_fill <- cpf_palette$income_group
  country_fill <- cpf_palette$country
  region_fill <- cpf_palette$region

  # --- Validate expected columns ----------------------------------------
  required_cols <- c("indicator", "country", "income_group", "region", "sub_category")
  
  if (
    !all(required_cols %in% names(data))
  ) {
    stop("Input must contain columns: ", paste(required_cols, collapse = ", "))
  }

  # Filter out indicators where country value is NA (hide entire indicator set)
  d_filtered <- tibble::as_tibble(data) %>%
    dplyr::filter(!is.na(country))

  d <- d_filtered %>%
    tidyr::pivot_longer(
      cols = c(country, income_group, region),
      names_to = "group_type",
      values_to = "score"
    ) %>%
    dplyr::mutate(
      # Scale values from [-1, 1] to [-100, 100]
      score = score * 100,
      # For each indicator, determine if it's negative-leaning or positive-leaning
      # by looking at the median of that indicator across all groups
      indicator_median = median(score, na.rm = TRUE)
    ) %>%
    dplyr::mutate(
      score_display = dplyr::case_when(
        is.na(score) ~ NA_real_,
        abs(score) < 1.0 ~ dplyr::if_else(
          direction == "higher_is_better",
          1.0,  # positive direction for higher_is_better
          -1.0  # negative direction for lower_is_better
        ),
        TRUE ~ score
      ),
      group_display = dplyr::case_when(
        group_type == "country" ~ paste0("Country\n(", country_code, ")"),
        group_type == "income_group" ~ paste0(
          "Income Group\n(",
          income_group_code,
          ")"
        ),
        group_type == "region" ~ paste0("Region\n(", region_code, ")"),
        TRUE ~ NA_character_
      ),
      tooltip = dplyr::if_else(
        is.na(score),
        paste0(group_type, ": N/A"),
        paste0(
          dplyr::case_when(
            group_type == "country" ~ paste0("Country (", country_code, ")"),
            group_type == "income_group" ~ paste0(
              "Income Group (",
              income_group_code,
              ")"
            ),
            group_type == "region" ~ paste0("Region (", region_code, ")"),
            TRUE ~ group_type
          ),
          ": ",
          scales::number(score, accuracy = 0.01)
        )
      )
    ) %>%
    dplyr::filter(!is.na(group_display))

  # Extract unique code values for use in factor levels
  inc_code <- unique(na.omit(d$income_group_code))[1]
  reg_code <- unique(na.omit(d$region_code))[1]

  # Calculate wrap width based on pixel width and number of indicators
  available_width_px <- max(plot_width_px - 150, 400)
  n_indicators <- dplyr::n_distinct(data$indicator)
  width_per_indicator_px <- available_width_px / n_indicators
  chars_available <- (width_per_indicator_px / 9) * 0.85
  wrap_width <- max(as.integer(chars_available), 12)

  title_available_width_px <- max(plot_width_px - 50, 400)
  title_wrap_width <- max(as.integer(title_available_width_px / 8), 30)

  title_text <- stringr::str_wrap(
    paste0(subcategory, " Indicators vs. Peer Countries — Benchmarking scores"),
    width = title_wrap_width
  )

  d <- d %>%
    dplyr::mutate(
      group_display = factor(
        group_display,
        levels = c(
          paste0("Country\n(", country_code, ")"),
          paste0("Income Group\n(", inc_code, ")"),
          paste0("Region\n(", reg_code, ")")
        )
      ),
      indicator_display = stringr::str_wrap(indicator, width = wrap_width)
    )

  # Preserve the original indicator order from the factor when creating indicator_f
  # by using the original factor levels
  indicator_levels <- if (is.factor(d$indicator)) {
    levels(d$indicator)
  } else {
    unique(d$indicator)
  }
  indicator_display_levels <- unique(d$indicator_display[match(
    indicator_levels,
    d$indicator
  )])

  d <- d %>%
    dplyr::mutate(
      indicator_f = factor(
        indicator_display,
        levels = indicator_display_levels
      ),
      fill_key = group_type,
      # Preserve factor levels when replacing NA values with "Other"
      sub_category = forcats::fct_na_value_to_level(sub_category, level = "Other")
    )

  # Determine if we should use faceting (only if we have multiple distinct subcategories)
  use_facets <- dplyr::n_distinct(d$sub_category) > 1

  # --- Adaptive y-scale: zoom to data range, reference lines at [-100, 100] ------
  score_vals <- d$score[is.finite(d$score)]
  if (length(score_vals) > 0) {
    data_min <- min(score_vals)
    data_max <- max(score_vals)
    # Add 20% padding beyond the data range so bars don't touch the edges
    data_range <- max(data_max - data_min, 20)
    pad <- data_range * 0.25
    y_lo <- max(-100, data_min - pad)
    y_hi <- min(100, data_max + pad)
    # Ensure we always show at least zero
    y_lo <- min(y_lo, 0)
    y_hi <- max(y_hi, 0)
    # Ensure a meaningful minimum range so bars aren't overly exaggerated
    if ((y_hi - y_lo) < 40) {
      mid <- (y_lo + y_hi) / 2
      y_lo <- max(-100, mid - 20)
      y_hi <- min(100, mid + 20)
    }
  } else {
    y_lo <- -100
    y_hi <- 100
  }
  y_limits <- c(y_lo, y_hi)

  fill_vals <- c(
    "country" = country_fill,
    "income_group" = group_fill,
    "region" = region_fill
  )

  # --- Plot (side-by-side/dodged with three bars per indicator) ---------------
  p <- ggplot2::ggplot(
    d,
    ggplot2::aes(x = indicator_f, y = score_display, fill = fill_key)
  ) +
    # Reference lines at theoretical bounds (shown when within visible range)
    {
      ref_lines <- list()
      if (y_lo <= -100) {
        ref_lines <- c(
          ref_lines,
          list(
            ggplot2::geom_hline(
              yintercept = -100,
              linetype = "dashed",
              color = cpf_palette$neutral_light,
              linewidth = 0.5
            )
          )
        )
      }
      if (y_hi >= 100) {
        ref_lines <- c(
          ref_lines,
          list(
            ggplot2::geom_hline(
              yintercept = 100,
              linetype = "dashed",
              color = cpf_palette$neutral_light,
              linewidth = 0.5
            )
          )
        )
      }
      ref_lines
    } +
    ggiraph::geom_col_interactive(
      ggplot2::aes(
        tooltip = tooltip,
        data_id = paste(indicator_f, group_type, sep = "_")
      ),
      position = ggplot2::position_dodge(width = 0.8),
      width = bar_width,
      color = NA,
      linewidth = 0.3,
      na.rm = TRUE
    ) +
    ggplot2::scale_fill_manual(
      values = fill_vals,
      labels = c(
        "country" = paste0("Country (", country_code, ")"),
        "income_group" = paste0("Income Group (", inc_code, ")"),
        "region" = paste0("Region (", reg_code, ")")
      ),
      name = NULL
    ) +
    ggplot2::geom_text(
      ggplot2::aes(
        y = 12,
        label = dplyr::if_else(is.na(.data$score), "N/A", "")
      ),
      position = ggplot2::position_dodge(width = 0.8),
      vjust = 0,
      size = 2.8,
      color = cpf_palette$neutral_mid,
      na.rm = FALSE
    ) +
    ggplot2::scale_x_discrete(
      expand = ggplot2::expansion(add = c(0.5, 0.5))
    ) +
    ggplot2::scale_y_continuous(
      limits = y_limits,
      breaks = seq(-100, 100, by = 25),
      labels = scales::label_number(accuracy = 1),
      expand = ggplot2::expansion(mult = c(0.02, 0.06))
    ) +
    # Add faceting by sub_category if available and multiple categories exist
    {
      if (use_facets) {
        ggplot2::facet_wrap(~sub_category, scales = "free_x", space = "free_x", nrow = 1)
      } else {
        list()
      }
    } +
    ggplot2::labs(
      x = NULL,
      y = NULL,
      title = title_text,
      subtitle = NULL,
      caption = NULL
    ) +
    cpf_theme(legend_position = "right")

  if (!isTRUE(interactive)) {
    return(p)
  }

  ggiraph::girafe(
    ggobj = p,
    width_svg = plot_width_px / 96,
    height_svg = 600 / 96,
    options = list(
      ggiraph::opts_tooltip(
        css = paste0(
          paste0("background-color: ", cpf_palette$white, ";"),
          paste0("color: ", cpf_palette$neutral_dark, ";"),
          paste0("border: 1px solid ", cpf_palette$neutral_mid, ";"),
          "border-radius: 4px;",
          "padding: 6px 10px;",
          "font-size: 13px;",
          "box-shadow: 2px 2px 6px rgba(0,0,0,0.15);"
        ),
        use_fill = FALSE
      ),
      ggiraph::opts_hover(css = "opacity: 0.8;"),
      ggiraph::opts_sizing(rescale = TRUE)
    )
  )
}

# Vertical offsets that keep dots with close x positions apart. Works in
# pixels: `x` is each dot's position, `r` the dot radius, `max_offset` how far
# a centre may sit from the strip's centre line. Dots keep their x; a dot that
# fits nowhere stays on the centre line and overlaps. `fixed` dots are placed
# first, so they stay on the centre line.
#' @keywords internal
.swarm_offsets <- function(x, r, max_offset, fixed = rep(FALSE, length(x))) {
  steps <- seq_len(floor(max_offset / r)) * r
  candidates <- c(0, as.vector(rbind(steps, -steps)))
  offsets <- numeric(length(x))
  placed <- integer()
  for (i in order(!fixed, x)) {
    near <- placed[abs(x[placed] - x[i]) < 2 * r]
    is_free <- vapply(
      candidates,
      function(o) all((x[near] - x[i])^2 + (offsets[near] - o)^2 >= (2 * r)^2),
      logical(1)
    )
    if (any(is_free)) {
      offsets[i] <- candidates[which(is_free)[1]]
    }
    placed <- c(placed, i)
  }
  offsets
}

# Values rounded as the data drawer rounds them (no decimals from 1,000 up,
# two below), without trailing zeros
#' @keywords internal
.format_peer_value <- function(x) {
  ifelse(
    abs(x) >= 1000,
    scales::comma(x, accuracy = 1),
    scales::comma(x, accuracy = 0.01, drop0trailing = TRUE)
  )
}

# The three means of the Distribution view, in table order: each one's label
# and marker fill. The chart and the sidebar legend both read them here, so
# the two cannot drift apart.
#' @keywords internal
.peer_means <- function() {
  list(
    names = c(
      region = "Region mean",
      income_group = "Income-group mean",
      world = "World mean"
    ),
    fills = c(
      region = cpf_palette$region,
      income_group = cpf_palette$income_group,
      # Not a grey: the peer dots are grey
      world = cpf_palette$wb_blue_dark
    )
  )
}

# How the country compares with a mean, by the indicator's direction: "better",
# "worse" or "equal", and NA when either value is missing. Both distribution
# views take their marks from here, so they cannot disagree.
#' @keywords internal
.peer_verdict <- function(country_value, mean_value, direction) {
  # One direction may go with several means, hence no if_else()
  lower <- direction == "lower_is_better"
  better <- (lower & country_value < mean_value) | (!lower & country_value > mean_value)
  dplyr::case_when(
    country_value == mean_value ~ "equal",
    better ~ "better",
    !better ~ "worse"
  )
}

# Each verdict's mark, the mark's colour, and its wording in a sentence
# ("Senegal does better than the region mean").
#' @keywords internal
.peer_verdicts <- function() {
  list(
    marks = c(better = "\u2713", worse = "\u2717", equal = "="),
    colours = c(
      better = cpf_palette$positive,
      worse = cpf_palette$negative,
      equal = cpf_palette$neutral_dark
    ),
    words = c(
      better = "does better than",
      worse = "does worse than",
      equal = "equals"
    )
  )
}

# The indicators a `focus` selects, out of `ids`: one sub-topic's
# ("group:<id>,<id>", the sub-topic those indicators belong to) or a single one
# ("indicator:<id>"). A sub-topic is named by several of its indicators because
# a country may lack some of them: any one that is in `ids` selects it. NULL
# when it selects none, whatever it is: the value comes from the browser.
#' @keywords internal
.peer_focus <- function(focus, ids, sub_topics) {
  parts <- if (is.character(focus) && length(focus) == 1) {
    strsplit(focus, ":", fixed = TRUE)[[1]]
  }
  if (length(parts) != 2) {
    return(NULL)
  }
  shown <- switch(
    parts[1],
    indicator = intersect(parts[2], ids),
    group = {
      named <- strsplit(parts[2], ",", fixed = TRUE)[[1]]
      ids[sub_topics %in% sub_topics[ids %in% named]]
    }
  )
  if (length(shown)) shown
}

#' Peer distributions for the indicators of one sector
#'
#' One panel per indicator, each on its own value axis. Every country in the
#' selected country's region or income group is one grey dot on a single strip;
#' the selected country is a red diamond. Triangles under the strip mark the
#' region, income-group and world means. A table beside the strip gives the
#' country's value and, for each mean, how many countries it covers, its value
#' and a mark saying whether the country does better or worse than it.
#'
#' Consecutive indicators of one sub-topic form a group. The sub-topic is named
#' once, in capitals over a dark rule, above the first panel of its group. A
#' sector with a single sub-topic has no such headings.
#'
#' With a `focus`, the chart shows one sub-topic or one indicator alone, with
#' strips about three times taller, so that fewer dots overlap. Nothing else
#' changes size, and a sub-topic keeps its heading.
#'
#' The interactive chart has a round button at the right end of each heading
#' and of each indicator's line, and "Show all indicators" when a subset is
#' shown. Each carries a `data-focus` attribute holding the `focus` it asks for
#' (`"all"` for every indicator). The chart does not act on a click itself: the
#' page's script passes the value on, and the chart is drawn again with it. A
#' button's circle can take the keyboard's focus (`tabindex`), and has a
#' `role` and an `aria-label` that say what it does.
#'
#' The chart has no legend of its own: the page shows one in the sidebar. A
#' single line under the chart explains the marks the table does not name, for
#' an image of the chart alone.
#'
#' Each peer dot carries a `data-membership` attribute (`"region"`,
#' `"income_group"`, or `"region income_group both"`), which the page's CSS
#' uses to colour one group without redrawing the chart.
#'
#' @param data The list [prep_peer_distribution()] returns. Panels follow the
#'   row order of `data$indicators`, so sort it by `sub_category` first: a
#'   sub-topic whose rows are apart is named once for each run of them.
#' @param subcategory Character: the sector's display label, used in the title
#'   exactly as written.
#' @param country_name Character: the selected country's name, used in the
#'   title and the table.
#' @param plot_width_px Numeric: pixel width of the plot area (from Shiny).
#'   The chart is laid out in pixels for this width.
#' @param interactive Logical: if TRUE (default), returns a `girafe` object in
#'   which hovering a dot names the country and highlights it in every panel,
#'   and hovering a triangle names the mean. If FALSE, returns a plain ggplot
#'   object.
#' @param focus `NULL` (default) to show every indicator. To enlarge a subset,
#'   `"group:<indicator_short>"` for the sub-topic that indicator belongs to,
#'   or `"indicator:<indicator_short>"` for that indicator alone. A group may
#'   name several indicators of its sub-topic, separated by commas: the
#'   sub-topic is shown as long as `data` has one of them. Any other value, or
#'   no indicator that is in `data`, shows every indicator.
#'
#' @examples
#' peers <- list(
#'   indicators = tibble::tibble(
#'     indicator_short = "safe_water", indicator_label = "Safe water",
#'     indicator_full = "Safely managed drinking water (% of population)",
#'     sub_category = "WASH", direction = "higher_is_better",
#'     country_best_year = "2022", country_value = 30
#'   ),
#'   dots = tibble::tibble(
#'     indicator_short = "safe_water",
#'     country_code = c("SEN", "KEN", "MLI", "IND"),
#'     country_name = c("Senegal", "Kenya", "Mali", "India"),
#'     value = c(30, 20, 10, 60),
#'     membership = c("both", "both", "region", "income_group"),
#'     is_selected = c(TRUE, FALSE, FALSE, FALSE)
#'   ),
#'   means = tibble::tibble(
#'     indicator_short = "safe_water",
#'     kind = c("region", "income_group", "world"),
#'     value = c(20, 37, 50),
#'     n = c(3, 3, 5)
#'   )
#' )
#' plot_peer_distribution(peers, "Water", "Senegal", interactive = FALSE)
#' plot_peer_distribution(
#'   peers, "Water", "Senegal",
#'   interactive = FALSE, focus = "indicator:safe_water"
#' )
#'
#' @return A `girafe` object when `interactive = TRUE`, otherwise a ggplot object.
#' @export
plot_peer_distribution <- function(
  data,
  subcategory,
  country_name,
  plot_width_px = 750,
  interactive = TRUE,
  focus = NULL
) {
  # --- What to show ------------------------------------------------------------
  # Every indicator, or the subset `focus` selects, which is drawn enlarged.
  # Whether sub-topics are named is settled on the whole sector first, so an
  # enlarged sub-topic keeps its heading.
  sub_topics <- dplyr::coalesce(as.character(data$indicators$sub_category), "Other")
  has_groups <- dplyr::n_distinct(sub_topics) > 1
  shown <- .peer_focus(focus, as.character(data$indicators$indicator_short), sub_topics)
  enlarged <- !is.null(shown)
  if (enlarged) {
    data <- lapply(data, function(d) d[d$indicator_short %in% shown, ])
  }

  # --- Layout, in pixels -----------------------------------------------------
  # Both scales run in pixels and each panel is drawn at a fixed pixel size,
  # so every number below is a distance on screen: x from the strip's left
  # edge, y from the panel's bottom.
  px <- function(x) ggplot2::unit(x * 0.75, "pt") # a CSS pixel is 0.75pt
  pt <- function(x) x / ggplot2::.pt # font size in points, as a ggplot size
  # A text's width in pixels, in the font ggiraph draws with. Measured 64 times
  # larger and scaled down: at its own size each letter's width is rounded to a
  # whole pixel, which puts a long text out by 10px or more.
  font <- ggiraph::validated_fonts()$sans
  text_px <- function(x, size, weight = "normal") {
    if (length(x) == 0) {
      return(numeric(0)) # systemfonts fails on an empty vector
    }
    systemfonts::string_width(x, family = font, weight = weight, size = size, res = 96 * 64) / 64
  }
  # As much of each text as `room` pixels hold: all of it, or its beginning and
  # an ellipsis, or nothing when fewer than 12 characters would be left
  fit_text <- function(text, room, size) {
    fit_one <- function(text, room) {
      if (text_px(text, size) <= room) {
        return(text)
      }
      cut <- paste0(substring(text, 1, seq_len(nchar(text))), "\u2026")
      n <- sum(text_px(cut, size) <= room)
      if (n < 12) "" else cut[n]
    }
    mapply(fit_one, text, room, USE.NAMES = FALSE)
  }
  width_px <- max(plot_width_px, 600)
  margin_px <- 14 # left and right of the panels
  # The table's last column is as wide as its longest value: about 7px a digit
  values <- c(data$indicators$country_value, data$means$value)
  value_labels <- .format_peer_value(values[!is.na(values)])
  value_px <- max(
    45,
    7 * nchar(gsub("[,.]", "", value_labels)) + 3.5 * nchar(gsub("[^,.]", "", value_labels))
  )
  table_px <- 231 + value_px # the table right of the strip: 276 for most values
  pad_px <- 14 # keeps the outermost dots inside the strip
  axis_px <- 16 # tick labels
  lane_px <- 26 # the mean markers, between the axis and the strip
  strip_px <- if (enlarged) 110 else 38 # room for the dots to spread
  cue_px <- 14 # the direction cue, above the strip
  header_px <- 18 # the panel's header line, above the cue
  rule_px <- 8 # between the header and the rule that opens the panel
  group_px <- 26 # a sub-topic's heading and the space over it, above that rule
  button_r <- 8 # the round buttons at the right end of a heading or header line
  dot_r <- 4.5
  mean_size <- 3 # a mean's triangle: about 13px wide ...
  mean_stroke <- 0.85 # ... with an outline of about 1.2px
  gap_px <- 10 # between panels
  top_px <- 57 # title and outer margin
  bottom_px <- 33 # key line and outer margin

  panel_w <- width_px - 2 * margin_px
  strip_w <- panel_w - table_px
  strip_bottom <- axis_px + lane_px + 3
  strip_mid <- strip_bottom + strip_px / 2
  strip_top <- strip_bottom + strip_px
  cue_y <- strip_top + 4 + cue_px / 2
  header_y <- strip_top + 4 + cue_px + header_px / 2
  # A panel's height. The one that opens a group of indicators is group_px taller.
  panel_h <- strip_top + 4 + cue_px + header_px + rule_px
  # Each kind of mean has its own row in the lane, so close means stay visible
  mean_y <- axis_px + c(region = 18, income_group = 12, world = 6)
  # Table: one row for the country, then one per mean
  table_x <- strip_w + 22
  table_rows <- strip_top + 8 - 17 * (0:3)
  mark_x <- table_x + 5
  marker_x <- table_x + 21
  name_x <- table_x + 33
  button_x <- panel_w - button_r
  heading_y <- panel_h + 10 # the middle of a sub-topic's heading

  ink <- cpf_palette$wb_blue_dark
  mean_names <- .peer_means()$names
  mean_fills <- .peer_means()$fills
  verdicts <- .peer_verdicts()

  # --- Data ------------------------------------------------------------------
  indicators <- data$indicators |>
    dplyr::mutate(
      indicator_short = as.character(.data$indicator_short),
      year = dplyr::if_else(
        .data$country_best_year == ">2010",
        "&gt;2010 average",
        .data$country_best_year
      ),
      # A sub-topic is named once, above the first of its run of indicators. A
      # sector with a single sub-topic has no headings, as the indicator chart
      # has no facets for it.
      sub_topic = dplyr::coalesce(as.character(.data$sub_category), "Other"),
      starts_group = has_groups &
        .data$sub_topic != dplyr::lag(.data$sub_topic, default = ""),
      height = panel_h + dplyr::if_else(.data$starts_group, group_px, 0)
    )
  panels <- indicators$indicator_short
  as_panel <- function(d) {
    d |>
      dplyr::mutate(
        indicator_short = factor(as.character(.data$indicator_short), levels = panels)
      )
  }

  # The rule that opens each panel: dark and thicker where a group starts
  rules <- indicators |>
    dplyr::transmute(
      .data$indicator_short,
      colour = dplyr::if_else(.data$starts_group, ink, cpf_palette$neutral_mid),
      linewidth = dplyr::if_else(.data$starts_group, 0.5, 0.25)
    ) |>
    as_panel()
  # Both ends of each panel's y scale. The panels differ in height, so the
  # scale is free and these rows pin it: a unit stays a pixel in every panel.
  y_ends <- indicators |>
    dplyr::reframe(y = c(0, .data$height), .by = "indicator_short") |>
    as_panel()

  # Each panel's value range, to turn a value into a pixel position
  ranges <- dplyr::bind_rows(
    data$dots[c("indicator_short", "value")],
    data$means[c("indicator_short", "value")],
    dplyr::transmute(indicators, .data$indicator_short, value = .data$country_value)
  ) |>
    dplyr::summarise(
      lo = min(.data$value, na.rm = TRUE),
      hi = max(.data$value, na.rm = TRUE),
      .by = "indicator_short"
    )
  with_x <- function(d) {
    d |>
      dplyr::left_join(ranges, by = "indicator_short") |>
      dplyr::mutate(
        x = pad_px +
          dplyr::if_else(.data$hi > .data$lo, (.data$value - .data$lo) / (.data$hi - .data$lo), 0.5) *
            (strip_w - 2 * pad_px)
      )
  }

  dots <- data$dots |>
    with_x() |>
    dplyr::left_join(indicators[c("indicator_short", "year")], by = "indicator_short") |>
    dplyr::mutate(
      y = strip_mid +
        .swarm_offsets(
          .data$x,
          r = dot_r,
          max_offset = strip_px / 2 - dot_r,
          fixed = .data$is_selected
        ),
      .by = "indicator_short"
    ) |>
    dplyr::mutate(
      tooltip = paste0(
        "<b>", htmltools::htmlEscape(.data$country_name), "</b><br>",
        .format_peer_value(.data$value), " \u00b7 ", .data$year
      ),
      # What the highlight rules in app_ui() match: a country in both groups
      # answers to either group's name
      membership = dplyr::if_else(
        .data$membership == "both",
        "region income_group both",
        .data$membership
      )
    ) |>
    as_panel()

  country <- indicators |>
    dplyr::filter(!is.na(.data$country_value)) |>
    dplyr::transmute(.data$indicator_short, .data$direction, value = .data$country_value) |>
    with_x()

  means <- data$means |>
    with_x() |>
    dplyr::left_join(
      dplyr::transmute(
        country,
        .data$indicator_short,
        .data$direction,
        country_value = .data$value
      ),
      by = "indicator_short"
    ) |>
    dplyr::mutate(
      kind = factor(.data$kind, levels = names(mean_names)),
      y = unname(mean_y[as.character(.data$kind)]),
      fill = unname(mean_fills[as.character(.data$kind)]),
      # The country against this mean, by the indicator's direction
      verdict = .peer_verdict(.data$country_value, .data$value, .data$direction),
      mark = unname(verdicts$marks[.data$verdict]),
      mark_colour = unname(verdicts$colours[.data$verdict]),
      label = unname(mean_names[as.character(.data$kind)]),
      # In the table the count follows the name, 4px after it; the tooltip spells it out
      n_label = paste0("(n=", .data$n, ")"),
      n_x = name_x + text_px(.data$label, 9) + 4,
      count_label = paste0(.data$n, dplyr::if_else(.data$n == 1, " country", " countries")),
      value_label = .format_peer_value(.data$value),
      tooltip = paste0(
        "<b>", .data$label, "</b><br>",
        .data$value_label, " \u00b7 ", .data$count_label
      )
    ) |>
    # A mean the API does not give leaves no gap in the table
    dplyr::arrange(.data$kind) |>
    dplyr::mutate(row_y = table_rows[dplyr::row_number() + 1], .by = "indicator_short") |>
    as_panel()
  country <- as_panel(country)

  ticks <- ranges |>
    dplyr::filter(.data$indicator_short %in% panels) |>
    dplyr::reframe(
      value = if (.data$hi > .data$lo) {
        scales::breaks_extended(5)(c(.data$lo, .data$hi))
      } else {
        .data$lo
      },
      .by = c("indicator_short", "lo", "hi")
    ) |>
    dplyr::filter(.data$value >= .data$lo, .data$value <= .data$hi) |>
    dplyr::select("indicator_short", "value") |>
    with_x() |>
    dplyr::mutate(
      label = scales::label_number(
        scale_cut = scales::cut_short_scale(),
        big.mark = ","
      )(.data$value),
      .by = "indicator_short"
    ) |>
    as_panel()

  # The cue's arrow is drawn, not typed: as a glyph it renders small and low.
  # Its head is at the strip's end where better is; the text follows its tail.
  arrow_px <- 12
  cues <- indicators |>
    dplyr::transmute(
      .data$indicator_short,
      lower = .data$direction == "lower_is_better",
      label = dplyr::if_else(.data$lower, "LOWER IS BETTER", "HIGHER IS BETTER"),
      arrow_head = dplyr::if_else(.data$lower, 0, strip_w),
      arrow_tail = dplyr::if_else(.data$lower, arrow_px, strip_w - arrow_px),
      x = dplyr::if_else(.data$lower, arrow_px + 5, strip_w - arrow_px - 5),
      hjust = dplyr::if_else(.data$lower, 0, 1)
    ) |>
    as_panel()

  # --- Panel headers and key -------------------------------------------------
  # One line: the indicator and its year, then as much of the full name (which
  # usually carries the unit) as the line has room for. The sub-topic is in the
  # group's heading. The line is drawn inside the panel, not as a facet strip,
  # so its height is a constant and not a font metric.
  headers <- indicators |>
    dplyr::mutate(
      detail = paste0(" \u00b7 ", .data$year),
      # The line ends with a button, or with the way back when no heading holds it
      taken = dplyr::if_else(enlarged & !.data$starts_group & dplyr::row_number() == 1, 150, 24),
      # What the name, the year and the dash leave for the full name. Measured,
      # not estimated: the text must stop short of the button.
      room = panel_w -
        .data$taken -
        text_px(.data$indicator_label, 10.5, "bold") -
        text_px(paste0(gsub("&gt;", ">", .data$detail, fixed = TRUE), " \u2014 "), 10.5),
      full = dplyr::if_else(
        .data$indicator_full == .data$indicator_label,
        "",
        fit_text(.data$indicator_full, .data$room, 8.5)
      ),
      header = paste0(
        "**", htmltools::htmlEscape(.data$indicator_label), "**",
        "<span style='color:", cpf_palette$neutral_dark, "'>", .data$detail,
        dplyr::if_else(
          .data$full == "",
          "",
          paste0(
            " \u2014 <span style='font-size:8.5pt'>",
            htmltools::htmlEscape(.data$full),
            "</span>"
          )
        ),
        "</span>"
      )
    ) |>
    as_panel()

  # The page's legend is in the sidebar. This one line stays with the chart, for
  # an image of it alone: it says what the table beside each strip does not.
  swatch <- function(glyph, colour) {
    paste0("<span style='color:", colour, "'>", glyph, "</span>")
  }
  key_gap <- paste0(" ", swatch("|", cpf_palette$neutral_mid), " ")
  key <- paste0(
    swatch("\u25cf", cpf_palette$peer), " Peer country", key_gap,
    swatch(paste0("**", verdicts$marks[["better"]], "**"), verdicts$colours[["better"]]),
    " Does better than the mean", key_gap,
    swatch(paste0("**", verdicts$marks[["worse"]], "**"), verdicts$colours[["worse"]]),
    " Does worse"
  )

  # --- Plot ------------------------------------------------------------------
  p <- ggplot2::ggplot() +
    ggplot2::geom_blank(data = y_ends, ggplot2::aes(x = 0, y = .data$y)) +
    ggplot2::geom_segment(
      data = rules,
      ggplot2::aes(colour = .data$colour, linewidth = .data$linewidth),
      x = 0,
      xend = panel_w,
      y = panel_h,
      yend = panel_h
    ) +
    # The sub-topic, over the rule that opens its group
    ggplot2::geom_text(
      data = as_panel(indicators[indicators$starts_group, ]),
      ggplot2::aes(label = toupper(.data$sub_topic)),
      x = 0,
      y = panel_h + 5,
      hjust = 0,
      vjust = 0,
      size = pt(10.5),
      fontface = "bold",
      colour = ink
    ) +
    # Tick lines cross the strip only: the lane under it is for the means
    ggplot2::geom_segment(
      data = ticks,
      ggplot2::aes(x = .data$x, xend = .data$x),
      y = strip_bottom,
      yend = strip_top,
      colour = cpf_palette$neutral_mid,
      linewidth = 0.25
    ) +
    ggplot2::geom_text(
      data = ticks,
      ggplot2::aes(x = .data$x, label = .data$label),
      y = axis_px / 2 - 1,
      size = pt(8.5),
      colour = cpf_palette$neutral_dark
    ) +
    ggplot2::annotate(
      "rect",
      xmin = 0,
      xmax = strip_w,
      ymin = strip_bottom,
      ymax = strip_top,
      fill = cpf_palette$neutral_light
    ) +
    ggtext::geom_richtext(
      data = headers,
      ggplot2::aes(label = .data$header),
      x = 0,
      y = header_y,
      hjust = 0,
      size = pt(10.5),
      colour = ink,
      fill = NA,
      label.colour = NA,
      label.padding = ggplot2::unit(0, "pt")
    ) +
    ggplot2::geom_text(
      data = cues,
      ggplot2::aes(x = .data$x, label = .data$label, hjust = .data$hjust),
      y = cue_y,
      size = pt(8.5),
      fontface = "bold",
      colour = ink
    ) +
    ggplot2::geom_segment(
      data = cues,
      ggplot2::aes(x = .data$arrow_tail, xend = .data$arrow_head),
      y = cue_y,
      yend = cue_y,
      arrow = ggplot2::arrow(length = px(4), type = "closed"),
      arrow.fill = ink,
      colour = ink,
      linewidth = 0.5
    ) +
    # The country's guide line, down through the means
    ggplot2::geom_segment(
      data = country,
      ggplot2::aes(x = .data$x, xend = .data$x),
      y = axis_px + 1,
      yend = strip_mid,
      colour = cpf_palette$country,
      linewidth = 0.5
    ) +
    ggiraph::geom_point_interactive(
      data = dots[!dots$is_selected, ],
      ggplot2::aes(
        x = .data$x,
        y = .data$y,
        tooltip = .data$tooltip,
        data_id = .data$country_code,
        `data-membership` = .data$membership
      ),
      extra_interactive_params = "data-membership",
      shape = 21,
      size = 2.6,
      stroke = 0.4,
      alpha = 0.6,
      fill = cpf_palette$peer,
      colour = adjust_lightness(cpf_palette$peer, -0.2)
    ) +
    # The means, world first so the region's marker is on top where they meet.
    # A tooltip and no data_id: hovering one names it and marks no country.
    ggiraph::geom_point_interactive(
      data = means[order(means$kind, decreasing = TRUE), ],
      ggplot2::aes(x = .data$x, y = .data$y, fill = .data$fill, tooltip = .data$tooltip),
      shape = 24,
      size = mean_size,
      stroke = mean_stroke,
      colour = ink
    ) +
    ggiraph::geom_point_interactive(
      data = dots[dots$is_selected, ],
      ggplot2::aes(
        x = .data$x,
        y = .data$y,
        tooltip = .data$tooltip,
        data_id = .data$country_code
      ),
      shape = 23,
      size = 4.2,
      stroke = 1,
      fill = cpf_palette$country,
      colour = cpf_palette$white
    ) +
    # Table, country row: marker, name, value
    ggplot2::geom_point(
      data = country,
      x = marker_x,
      y = table_rows[1],
      shape = 23,
      size = 2.6,
      stroke = 0.6,
      fill = cpf_palette$country,
      colour = cpf_palette$white
    ) +
    ggplot2::geom_text(
      data = country,
      x = name_x,
      y = table_rows[1],
      label = stringr::str_trunc(country_name, 28),
      hjust = 0,
      size = pt(9),
      fontface = "bold",
      colour = ink
    ) +
    ggplot2::geom_text(
      data = country,
      ggplot2::aes(label = .format_peer_value(.data$value)),
      x = panel_w,
      y = table_rows[1],
      hjust = 1,
      size = pt(9),
      fontface = "bold",
      colour = ink
    ) +
    # Table, one row per mean: mark, marker, name, count, value
    ggplot2::geom_text(
      data = means,
      ggplot2::aes(y = .data$row_y, label = .data$mark, colour = .data$mark_colour),
      x = mark_x,
      size = pt(12),
      fontface = "bold",
      na.rm = TRUE
    ) +
    ggplot2::geom_point(
      data = means,
      ggplot2::aes(y = .data$row_y, fill = .data$fill),
      x = marker_x,
      shape = 24,
      # A little smaller than in the lane, to sit with the 9pt text
      size = mean_size * 0.8,
      stroke = mean_stroke * 0.8,
      colour = ink
    ) +
    ggplot2::geom_text(
      data = means,
      ggplot2::aes(y = .data$row_y, label = .data$label),
      x = name_x,
      hjust = 0,
      size = pt(9),
      colour = ink
    ) +
    ggplot2::geom_text(
      data = means,
      ggplot2::aes(x = .data$n_x, y = .data$row_y, label = .data$n_label),
      hjust = 0,
      size = pt(8.5),
      colour = cpf_palette$neutral_dark
    ) +
    ggplot2::geom_text(
      data = means,
      ggplot2::aes(y = .data$row_y, label = .data$value_label),
      x = panel_w,
      hjust = 1,
      size = pt(9),
      colour = ink
    ) +
    ggplot2::scale_fill_identity() +
    ggplot2::scale_colour_identity() +
    ggplot2::scale_linewidth_identity() +
    ggplot2::scale_x_continuous(limits = c(0, panel_w), expand = c(0, 0)) +
    ggplot2::scale_y_continuous(expand = c(0, 0)) +
    ggplot2::coord_cartesian(clip = "off") +
    ggplot2::facet_wrap(~indicator_short, ncol = 1, scales = "free_y") +
    ggplot2::labs(
      x = NULL,
      y = NULL,
      title = paste0(
        subcategory, " \u2014 ", country_name,
        " among its regional and income-group peers"
      ),
      caption = key
    ) +
    cpf_theme(legend_position = "none", grid = "none") +
    ggplot2::theme(
      axis.text.x = ggplot2::element_blank(),
      axis.text.y = ggplot2::element_blank(),
      plot.caption = ggtext::element_markdown(
        size = 8.5,
        hjust = 0,
        colour = cpf_palette$neutral_dark,
        margin = ggplot2::margin(t = 8)
      ),
      strip.text = ggplot2::element_blank(),
      strip.background = ggplot2::element_blank(),
      panel.spacing.y = px(gap_px),
      panel.widths = px(panel_w),
      panel.heights = px(indicators$height),
      plot.margin = ggplot2::margin(t = 6, r = margin_px * 0.75, b = 6, l = margin_px * 0.75)
    )

  if (!isTRUE(interactive)) {
    return(p)
  }

  # --- Buttons -----------------------------------------------------------------
  # One on each heading and each indicator's line, to show it alone, and the way
  # back on the first line of an enlarged view. A button only carries the focus
  # it asks for, in `data-focus`: the page's script (distribution_focus_js())
  # sends it to the server, which draws the chart again. A tooltip and no
  # data_id, as for the means: hovering a button fades no dot. In each panel
  # the rows run from the top line down: the keyboard reaches the buttons in
  # the order they are drawn.
  buttons <- dplyr::bind_rows(
    indicators |>
      dplyr::slice(1) |>
      dplyr::filter(enlarged) |>
      dplyr::transmute(
        .data$indicator_short,
        y = dplyr::if_else(.data$starts_group, heading_y, header_y),
        focus = "all",
        name = paste("Show all", subcategory, "indicators")
      ),
    # Not on the heading of a sub-topic already shown alone
    indicators |>
      # A sub-topic is named by all of its indicators: another country may
      # lack the first of them
      dplyr::mutate(
        members = paste(.data$indicator_short, collapse = ","),
        .by = "sub_topic"
      ) |>
      dplyr::filter(.data$starts_group, !enlarged) |>
      dplyr::transmute(
        .data$indicator_short,
        y = heading_y,
        focus = paste0("group:", .data$members),
        name = paste("Enlarge", .data$sub_topic)
      ),
    # Not on an indicator already shown alone
    indicators |>
      dplyr::filter(!enlarged | nrow(indicators) > 1) |>
      dplyr::transmute(
        .data$indicator_short,
        y = header_y,
        focus = paste0("indicator:", .data$indicator_short),
        name = paste("Enlarge", .data$indicator_label)
      )
  ) |>
    # The tooltip is read as HTML, the name (aria-label) as text
    dplyr::mutate(tooltip = htmltools::htmlEscape(.data$name)) |>
    as_panel()
  enlarge <- buttons[buttons$focus != "all", ]
  back <- buttons[buttons$focus == "all", ]
  button_aes <- function(...) {
    ggplot2::aes(..., tooltip = .data$tooltip, `data-focus` = .data$focus)
  }
  # The icons are drawn: as glyphs they depend on the font, and render badly
  icon <- function(data, mapping, ...) {
    ggiraph::geom_segment_interactive(
      data = data,
      mapping = mapping,
      extra_interactive_params = "data-focus",
      colour = ink,
      linewidth = 0.4,
      ...
    )
  }
  p <- p +
    # The circle is the button for the keyboard too: it alone takes the focus
    ggiraph::geom_point_interactive(
      data = buttons,
      button_aes(y = .data$y, tabindex = 0, role = "button", `aria-label` = .data$name),
      extra_interactive_params = c("data-focus", "tabindex", "role", "aria-label"),
      x = button_x,
      shape = 21,
      size = 5.3, # 16px across
      stroke = 0.4,
      fill = cpf_palette$neutral_light,
      colour = cpf_palette$neutral_mid
    ) +
    # Enlarge: a diagonal arrow with two heads
    icon(
      enlarge,
      button_aes(y = .data$y - 3.5, yend = .data$y + 3.5),
      x = button_x - 3.5,
      xend = button_x + 3.5,
      arrow = ggplot2::arrow(length = px(3), ends = "both", type = "closed"),
      arrow.fill = ink
    ) +
    # The way back: a cross, and the words beside it
    icon(
      back,
      button_aes(y = .data$y - 3, yend = .data$y + 3),
      x = button_x - 3,
      xend = button_x + 3
    ) +
    icon(
      back,
      button_aes(y = .data$y + 3, yend = .data$y - 3),
      x = button_x - 3,
      xend = button_x + 3
    ) +
    ggiraph::geom_text_interactive(
      data = back,
      button_aes(y = .data$y),
      extra_interactive_params = "data-focus",
      x = button_x - button_r - 6,
      label = "Show all indicators",
      hjust = 1,
      size = pt(9),
      fontface = "bold",
      colour = ink
    )

  ggiraph::girafe(
    ggobj = p,
    width_svg = width_px / 96,
    height_svg = (top_px +
      sum(indicators$height) +
      (length(panels) - 1) * gap_px +
      bottom_px) /
      96,
    options = .peer_girafe_options()
  )
}

# The girafe options of the two peer charts, plot_peer_distribution() and
# plot_peer_lanes(): a white tooltip; hovering a country outlines it wherever
# it is drawn and fades every other mark that has an id; no selection.
#' @keywords internal
.peer_girafe_options <- function() {
  list(
    ggiraph::opts_tooltip(
      css = paste0(
        paste0("background-color: ", cpf_palette$white, ";"),
        paste0("color: ", cpf_palette$neutral_dark, ";"),
        paste0("border: 1px solid ", cpf_palette$neutral_mid, ";"),
        "border-radius: 4px;",
        "padding: 6px 10px;",
        "font-size: 13px;",
        "box-shadow: 2px 2px 6px rgba(0,0,0,0.15);"
      ),
      use_fill = FALSE
    ),
    ggiraph::opts_hover(
      css = paste0("stroke: ", cpf_palette$wb_blue_dark, "; stroke-width: 2px;")
    ),
    ggiraph::opts_hover_inv(css = "opacity: 0.35;"),
    # Clicking a dot would otherwise recolour it as "selected"
    ggiraph::opts_selection(type = "none"),
    ggiraph::opts_sizing(rescale = TRUE)
  )
}

# The lanes of plot_peer_lanes(), top to bottom, and the chart's height. The
# module sizes each chart's output from it, so the two cannot drift apart. All
# in pixels; `mid_px` is a lane's centre, measured up from the bottom of the
# panel, which holds the axis band, the lanes and the direction cue.
#' @keywords internal
.peer_lanes <- function(has_income_group = TRUE) {
  mean_names <- .peer_means()$names
  lanes <- tibble::tibble(
    key = c("country", "region", "region_mean", "income_group", "income_group_mean", "world_mean"),
    label = c(
      "Selected country", "Region peers", mean_names[["region"]],
      "Income-group peers", mean_names[["income_group"]], mean_names[["world"]]
    ),
    # A peers' lane has room for its beeswarm; a single mark needs less
    height_px = c(34, 64, 34, 64, 34, 34)
  )
  if (!has_income_group) {
    lanes <- lanes[!lanes$key %in% c("income_group", "income_group_mean"), ]
  }
  axis_px <- 22 # the tick labels, under the lanes
  cue_px <- 20 # the direction cue, above them
  margin_px <- 6 # above and below the panel
  top_px <- axis_px + sum(lanes$height_px)
  lanes$mid_px <- top_px - cumsum(lanes$height_px) + lanes$height_px / 2
  panel_px <- top_px + cue_px
  list(
    lanes = lanes,
    axis_px = axis_px,
    cue_px = cue_px,
    margin_px = margin_px,
    panel_px = panel_px,
    chart_px = panel_px + 2 * margin_px
  )
}

#' One indicator's peers, one lane per group
#'
#' The Distribution 2 view draws one of these per indicator. Each lane holds
#' one group on the indicator's own value axis: the selected country (a red
#' diamond), the countries of its region, the region mean, the countries of its
#' income group, the income-group mean and the world mean (triangles). A
#' country in both groups has a dot in both peer lanes; the selected country is
#' drawn in its own lane only. The peers of a lane spread as a beeswarm, so
#' equal or close values stay visible.
#'
#' The value of the country and of each mean is printed beside its mark. A cue
#' at the end of the axis where "better" is says which way is better. Every
#' colour comes from [cpf_palette]; the means' names and fills from the
#' Distribution view's.
#'
#' The dots carry no `data-membership` attribute: the Distribution view's
#' highlight rules key on it, and would colour these dots too.
#'
#' @param data The list [prep_peer_distribution()] returns, for one indicator:
#'   `indicators` has one row.
#' @param country_name Character: the selected country's name, for its tooltip.
#' @param plot_width_px Numeric: pixel width of the chart (from Shiny).
#' @param has_income_group Logical: FALSE for a country without an income
#'   group, which leaves out the two income-group lanes.
#' @param interactive Logical: if TRUE (default), returns a `girafe` object in
#'   which hovering a dot names the country and marks it in both peer lanes,
#'   and hovering a triangle names the mean. If FALSE, returns a ggplot object.
#'
#' @examples
#' peers <- list(
#'   indicators = tibble::tibble(
#'     indicator_short = "safe_water", indicator_label = "Safe water",
#'     indicator_full = "Safely managed drinking water (% of population)",
#'     sub_category = "WASH", direction = "higher_is_better",
#'     country_best_year = "2022", country_value = 30
#'   ),
#'   dots = tibble::tibble(
#'     indicator_short = "safe_water",
#'     country_code = c("SEN", "KEN", "MLI", "IND"),
#'     country_name = c("Senegal", "Kenya", "Mali", "India"),
#'     value = c(30, 20, 10, 60),
#'     membership = c("both", "both", "region", "income_group"),
#'     is_selected = c(TRUE, FALSE, FALSE, FALSE)
#'   ),
#'   means = tibble::tibble(
#'     indicator_short = "safe_water",
#'     kind = c("region", "income_group", "world"),
#'     value = c(20, 37, 50),
#'     n = c(3, 3, 5)
#'   )
#' )
#' plot_peer_lanes(peers, "Senegal", interactive = FALSE)
#'
#' @return A `girafe` object when `interactive = TRUE`, otherwise a ggplot object.
#' @export
plot_peer_lanes <- function(
  data,
  country_name,
  plot_width_px = 750,
  has_income_group = TRUE,
  interactive = TRUE
) {
  # --- Layout, in pixels -----------------------------------------------------
  # Both axes run in pixels and the panel has a fixed size, so every number
  # below is a distance on screen: x from the panel's left edge, y from its
  # bottom. The lane labels sit in the plot's left margin.
  layout <- .peer_lanes(has_income_group)
  lanes <- layout$lanes
  lane_mid <- stats::setNames(lanes$mid_px, lanes$key)
  px <- function(x) ggplot2::unit(x * 0.75, "pt") # a CSS pixel is 0.75pt
  pt <- function(x) x / ggplot2::.pt # font size in points, as a ggplot size
  width_px <- max(plot_width_px, 500)
  label_px <- 150 # the lane labels, left of the panel
  right_px <- 14
  pad_px <- 12 # keeps the outermost dots inside the panel
  dot_r <- 5 # half the distance between two dots of the beeswarm
  panel_w <- width_px - label_px - right_px
  lanes_bottom <- layout$axis_px
  lanes_top <- layout$axis_px + sum(lanes$height_px)
  # How far a dot may sit from its lane's centre line
  swarm_px <- lanes$height_px[lanes$key == "region"] / 2 - dot_r - 2

  ink <- cpf_palette$wb_blue_dark
  mean_style <- .peer_means()
  peer_fills <- c(region = cpf_palette$region, income_group = cpf_palette$income_group)
  # The fills alone are faint on white: a darker outline of the same hue
  peer_outlines <- vapply(peer_fills, adjust_lightness, character(1), amount = -0.25)

  # --- Data ------------------------------------------------------------------
  indicator <- data$indicators[1, ]
  year <- as.character(indicator$country_best_year)
  year <- if (identical(year, ">2010")) "&gt;2010 average" else year
  values <- c(data$dots$value, data$means$value, indicator$country_value)
  values <- values[is.finite(values)]
  lo <- if (length(values)) min(values) else 0
  hi <- if (length(values)) max(values) else 0
  to_x <- function(v) {
    pad_px + (if (hi > lo) (v - lo) / (hi - lo) else 0.5) * (panel_w - 2 * pad_px)
  }
  tooltip <- function(name, value) {
    paste0(
      "<b>", htmltools::htmlEscape(name), "</b><br>",
      .format_peer_value(value), " \u00b7 ", year
    )
  }

  # A peer in both groups is drawn in both lanes; the country in neither
  others <- data$dots[!data$dots$is_selected & is.finite(data$dots$value), , drop = FALSE]
  peer_lanes <- intersect(c("region", "income_group"), lanes$key)
  peers <- dplyr::bind_rows(lapply(peer_lanes, function(lane) {
    d <- others[others$membership %in% c(lane, "both"), c("country_code", "country_name", "value")]
    d$lane <- rep(lane, nrow(d))
    d
  })) |>
    dplyr::mutate(
      x = to_x(.data$value),
      y = unname(lane_mid[.data$lane]) +
        .swarm_offsets(.data$x, r = dot_r, max_offset = swarm_px),
      .by = "lane"
    ) |>
    dplyr::mutate(
      fill = unname(peer_fills[.data$lane]),
      outline = unname(peer_outlines[.data$lane]),
      tooltip = tooltip(.data$country_name, .data$value)
    )

  country <- tibble::tibble(
    value = indicator$country_value,
    country_code = data$dots$country_code[data$dots$is_selected][1]
  ) |>
    dplyr::filter(is.finite(.data$value)) |>
    dplyr::mutate(
      x = to_x(.data$value),
      y = unname(lane_mid[["country"]]),
      tooltip = tooltip(country_name, .data$value)
    )

  mean_lanes <- c(region = "region_mean", income_group = "income_group_mean", world = "world_mean")
  means <- data$means |>
    dplyr::filter(is.finite(.data$value)) |>
    dplyr::mutate(lane = unname(mean_lanes[.data$kind])) |>
    dplyr::filter(.data$lane %in% lanes$key) |>
    dplyr::mutate(
      x = to_x(.data$value),
      y = unname(lane_mid[.data$lane]),
      fill = unname(mean_style$fills[.data$kind]),
      tooltip = paste0(
        "<b>", unname(mean_style$names[.data$kind]), "</b><br>",
        .format_peer_value(.data$value), " \u00b7 ", .data$n,
        dplyr::if_else(.data$n == 1, " country", " countries")
      )
    )

  # The value beside each single mark: right of it, or left of it where it
  # would run past the panel (about 7px a character)
  value_labels <- dplyr::bind_rows(
    dplyr::transmute(country, .data$x, .data$y, .data$value, is_country = TRUE),
    dplyr::transmute(means, .data$x, .data$y, .data$value, is_country = FALSE)
  ) |>
    dplyr::mutate(
      label = .format_peer_value(.data$value),
      right = .data$x + 10 + 7 * nchar(.data$label) <= panel_w,
      x = dplyr::if_else(.data$right, .data$x + 10, .data$x - 10),
      hjust = dplyr::if_else(.data$right, 0, 1)
    )

  # About one gridline every 120px, as many as the chart's width allows
  breaks <- if (hi > lo) scales::breaks_extended(max(4, round(panel_w / 120)))(c(lo, hi)) else lo
  breaks <- breaks[breaks >= lo & breaks <= hi]
  ticks <- tibble::tibble(
    x = to_x(breaks),
    label = scales::label_number(scale_cut = scales::cut_short_scale(), big.mark = ",")(breaks)
  )

  # The cue's arrow is drawn, not typed: as a glyph it renders small and low.
  # Its head is at the end where better is; the text follows its tail.
  arrow_px <- 12
  lower <- identical(as.character(indicator$direction), "lower_is_better")
  cue <- tibble::tibble(
    label = if (lower) "LOWER IS BETTER" else "HIGHER IS BETTER",
    x = if (lower) arrow_px + 5 else panel_w - arrow_px - 5,
    hjust = if (lower) 0 else 1,
    head = if (lower) 0 else panel_w,
    tail = if (lower) arrow_px else panel_w - arrow_px
  )
  cue_y <- lanes_top + layout$cue_px / 2

  # --- Plot ------------------------------------------------------------------
  p <- ggplot2::ggplot() +
    # Gridlines cross the lanes only; the axis band under them holds the labels
    ggplot2::geom_segment(
      data = ticks,
      ggplot2::aes(x = .data$x, xend = .data$x),
      y = lanes_bottom,
      yend = lanes_top,
      colour = cpf_palette$neutral_mid,
      linewidth = 0.25
    ) +
    ggplot2::annotate(
      "segment",
      x = 0,
      xend = panel_w,
      y = lanes_bottom,
      yend = lanes_bottom,
      colour = cpf_palette$neutral_mid,
      linewidth = 0.4
    ) +
    ggplot2::geom_text(
      data = ticks,
      ggplot2::aes(x = .data$x, label = .data$label),
      y = lanes_bottom / 2,
      size = pt(8.5),
      colour = cpf_palette$neutral_dark
    ) +
    ggplot2::geom_text(
      data = lanes,
      ggplot2::aes(y = .data$mid_px, label = .data$label),
      x = -12,
      hjust = 1,
      size = pt(9.5),
      colour = cpf_palette$neutral_dark
    ) +
    ggplot2::geom_text(
      data = cue,
      ggplot2::aes(x = .data$x, label = .data$label, hjust = .data$hjust),
      y = cue_y,
      size = pt(8.5),
      fontface = "bold",
      colour = ink
    ) +
    ggplot2::geom_segment(
      data = cue,
      ggplot2::aes(x = .data$tail, xend = .data$head),
      y = cue_y,
      yend = cue_y,
      arrow = ggplot2::arrow(length = px(4), type = "closed"),
      arrow.fill = ink,
      colour = ink,
      linewidth = 0.5
    ) +
    # The country's guide, through every lane, to compare it with each group
    ggplot2::geom_segment(
      data = country,
      ggplot2::aes(x = .data$x, xend = .data$x),
      y = lanes_bottom,
      yend = lanes_top,
      colour = cpf_palette$country,
      linewidth = 0.3,
      alpha = 0.6
    ) +
    ggiraph::geom_point_interactive(
      data = peers,
      ggplot2::aes(
        x = .data$x,
        y = .data$y,
        fill = .data$fill,
        colour = .data$outline,
        tooltip = .data$tooltip,
        data_id = .data$country_code
      ),
      shape = 21,
      size = 2.6,
      stroke = 0.4,
      alpha = 0.85
    ) +
    # A tooltip and no data_id: hovering a mean names it and marks no country
    ggiraph::geom_point_interactive(
      data = means,
      ggplot2::aes(x = .data$x, y = .data$y, fill = .data$fill, tooltip = .data$tooltip),
      shape = 24,
      size = 3,
      stroke = 0.85,
      colour = ink
    ) +
    ggiraph::geom_point_interactive(
      data = country,
      ggplot2::aes(
        x = .data$x,
        y = .data$y,
        tooltip = .data$tooltip,
        data_id = .data$country_code
      ),
      shape = 23,
      size = 4.2,
      stroke = 1,
      fill = cpf_palette$country,
      colour = cpf_palette$white
    ) +
    ggplot2::geom_text(
      data = value_labels[value_labels$is_country, ],
      ggplot2::aes(x = .data$x, y = .data$y, label = .data$label, hjust = .data$hjust),
      size = pt(8.5),
      fontface = "bold",
      colour = ink
    ) +
    ggplot2::geom_text(
      data = value_labels[!value_labels$is_country, ],
      ggplot2::aes(x = .data$x, y = .data$y, label = .data$label, hjust = .data$hjust),
      size = pt(8.5),
      colour = cpf_palette$neutral_dark
    ) +
    ggplot2::scale_fill_identity() +
    ggplot2::scale_colour_identity() +
    # Limits on the coordinates, not the scales: the lane labels, left of the
    # panel, must not be dropped
    ggplot2::coord_cartesian(
      xlim = c(0, panel_w),
      ylim = c(0, layout$panel_px),
      expand = FALSE,
      clip = "off"
    ) +
    ggplot2::labs(x = NULL, y = NULL) +
    cpf_theme(legend_position = "none", grid = "none") +
    ggplot2::theme(
      axis.text.x = ggplot2::element_blank(),
      axis.text.y = ggplot2::element_blank(),
      axis.ticks.length = ggplot2::unit(0, "pt"),
      panel.widths = px(panel_w),
      panel.heights = px(layout$panel_px),
      plot.margin = ggplot2::margin(
        t = layout$margin_px * 0.75,
        r = right_px * 0.75,
        b = layout$margin_px * 0.75,
        l = label_px * 0.75
      )
    )

  if (!isTRUE(interactive)) {
    return(p)
  }

  ggiraph::girafe(
    ggobj = p,
    width_svg = width_px / 96,
    height_svg = layout$chart_px / 96,
    options = .peer_girafe_options()
  )
}

#' Extract percentile data from unified table for plot rendering
#'
#' Takes output from `prep_indicator_wide_merged_three_groups()` and extracts
#' the percentile-ranked columns, renaming them to match plot function expectations.
#'
#' @param unified_data A tibble from `prep_indicator_wide_merged_three_groups()`
#' @return A tibble with columns: indicator, country, income_group, income_group_code, region, region_code
#' Render interactive table of raw indicator values
#'
#' Creates a DT::datatable widget displaying raw measurement values for each indicator,
#' with columns for country value and peer benchmarks (income group and region).
#'
#' @param data A tibble with columns: indicator_full, country_value, income_group_code,
#'   income_group_value, region_code, region_value (from extract_data_for_table())
#'   Expected to already have sub_category as a factor with desired ordering applied.
#'   An optional `indicator_id` column (the Data360 indicator id) turns each
#'   indicator name into a link to its Data360 page; rows with a missing id, and
#'   data without the column at all, render as plain text.
#' @param plot_width_px Optional width in pixels for responsive sizing (default: 400)
#'
#' @return A DT::datatable object ready for Shiny `renderDT()`
#' @keywords internal
render_indicator_table_three_groups <- function(data, plot_width_px = 400) {
  if (nrow(data) == 0) {
    return(
      DT::datatable(
        tibble::tibble(),
        options = list(dom = "t", searching = FALSE, paging = FALSE),
        rownames = FALSE
      )
    )
  }

  # Get group codes from data
  income_code <- data$income_group_code[1]
  region_code <- data$region_code[1]

  # Prepare display columns (raw values, no formatting)
  # Sort by sub_category then indicator_full to match the plot's facet grouping order.
  # Sort first, then link: the arrange relies on indicator_full still being the
  # ordered factor set up by extract_data_for_table(), so overwriting it with
  # anchor HTML any earlier would silently change row order.
  display_data <- data %>%
    dplyr::arrange(.data$sub_category, .data$indicator_full)

  if ("indicator_id" %in% names(display_data)) {
    display_data <- display_data %>%
      dplyr::mutate(
        indicator_full = data360_indicator_link(
          as.character(.data$indicator_full),
          .data$indicator_id
        )
      )
  }

  display_data <- display_data %>%
    dplyr::select(
      indicator_full,
      country_best_year,
      country_value,
      income_group_value,
      region_value
    ) %>%
    dplyr::mutate(
      # ">2010" marks a row whose reference year failed the coverage test and
      # was replaced by a post-2010 average. Tag it so the contextual-help layer
      # can explain that in place — it is the table's least self-evident value.
      # The plain year needs no annotation, but the table renders with
      # escape = FALSE, so it is escaped here like every other cell.
      country_best_year = dplyr::if_else(
        trimws(as.character(.data$country_best_year)) == ">2010",
        ctx_annotation("coverage-window", ">2010"),
        htmltools::htmlEscape(as.character(.data$country_best_year))
      ),
      # Format numeric values: decimals if <1000, ones place if >=1000
      dplyr::across(
        c(country_value, income_group_value, region_value),
        ~ dplyr::case_when(
          is.na(.) ~ NA_character_,
          abs(.) >= 1000 ~ scales::comma(round(., 0), accuracy = 1),
          TRUE ~ scales::comma(round(., 2), accuracy = 0.01)
        )
      )
    )

  # Create interactive DT table
  DT::datatable(
    display_data,
    colnames = c(
      "Indicator",
      "Year",
      "Country",
      paste0("Income\n(", income_code, ")"),
      paste0("Region\n(", region_code, ")")
    ),
    rownames = FALSE,
    escape = FALSE,
    options = list(
      dom = "rt", # Search and table only
      pageLength = 100, # Show all rows
      searching = TRUE, # Enable search box
      ordering = TRUE, # Enable sorting
      autoWidth = FALSE,
      columnDefs = list(
        # Indicator column: wider with word wrap
        list(
          targets = 0,
          width = "45%",
          # Only wrap for display. For sort/filter/type, strip the anchor markup
          # so DataTables searches and sorts on the visible indicator name rather
          # than on the Data360 URL.
          render = DT::JS(
            "function(data, type, row, meta) {",
            "  if (type !== 'display') { return String(data).replace(/<[^>]*>/g, ''); }",
            "  return '<div style=\"word-wrap: break-word; white-space: normal;\">' + data + '</div>';",
            "}"
          )
        ),
        # Year column: centered. As with the indicator column, sort and filter
        # on the bare year rather than on the annotation markup.
        list(
          targets = 1,
          className = "dt-center",
          render = DT::JS(
            "function(data, type, row, meta) {",
            "  if (type !== 'display') {",
            "    // Strip the annotation markup, then decode the entities it carries",
            "    // (&amp; last, so &amp;gt; is not decoded twice).",
            "    return String(data).replace(/<[^>]*>/g, '')",
            "      .replace(/&gt;/g, '>').replace(/&lt;/g, '<').replace(/&amp;/g, '&');",
            "  }",
            "  return data;",
            "}"
          )
        ),
        # Numeric columns: right-aligned
        list(targets = 2L:4L, className = "dt-right")
      )
    ),
    class = "display compact"
  )
}
