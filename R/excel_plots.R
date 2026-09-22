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
#' @param subcategory Character: sub-category to color non-country bars, e.g.,
#'   "Agriculture", "Water", "Environment", "Climate change".
#'   Variants like "climate_change" are accepted.
#' @param country_name Character or NULL: which row name is the country to highlight (red).
#'   Ignored if `is_country` column is present.
#' @param country_income_code Character or NULL: the country's income group code
#'   (e.g., "HIC", "UMC", "LMC", "LIC"). When provided, a star (★) is added to
#'   the matching income group bar label to indicate it is the country's peer income group.
#' @param regions_master A data frame with at least a `region_code` column listing
#'   all valid region codes (as returned by `get_regions_master()`). When provided,
#'   any bar whose `name` matches a value in `region_code` is coloured with
#'   `cpf_palette$region` instead of the subcategory colour.
#' @param subcategory_colors Named character vector mapping subcategory -> hex color.
#' @param bar_width Numeric: bar width (default 0.72).
#' @param show_values Logical: print values above bars (default TRUE).
#' @param show_y_axis Logical: print y-axis labels (row group names) (default TRUE).
#' @param value_accuracy Numeric: rounding for value labels (default 0.01).
#' @param reorder Logical: place income groups (HIC, UMC, LMC, LIC) first, others next,
#'   and the country last (default TRUE).
#' @param y_min Numeric or NULL: minimum y-axis limit (default NULL for adaptive).
#' @param y_max Numeric or NULL: maximum y-axis limit (default NULL for adaptive).
#' @param bar_slot_pt Numeric or NULL: when set, pins each bar row (bar + gap) to this
#'   many points of height, making the plot more compact. Returns a gtable instead of a
#'   ggplot when this is set. Default NULL returns a plain ggplot.
#' @return ggplot object (or gtable when bar_slot_pt is set)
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
  subcategory_colors = cpf_subcategory_colors,
  bar_width = 0.9,
  show_values = TRUE,
  show_y_axis = TRUE,
  value_accuracy = 1,
  reorder = TRUE,
  y_min = NULL,
  y_max = NULL,
  bar_slot_pt = NULL,
  plot_margin_top_pt = 6,
  plot_margin_bottom_pt = 4
) {
  # --- Resolve subcategory label & color --------------------------------------
  subcat_clean <- subcategory %>%
    stringr::str_replace_all("_", " ") %>%
    stringr::str_to_title()

  fill_default <- subcategory_colors[[subcat_clean]]
  if (is.null(fill_default)) {
    fill_default <- cpf_palette$fallback
  }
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
          color = "black",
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
      title = subcat_clean,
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

  if (!is.null(bar_slot_pt)) {
    g <- ggplot2::ggplotGrob(p)
    panel_row <- g$layout$t[g$layout$name == "panel"]
    g$heights[panel_row] <- grid::unit(nrow(d) * bar_slot_pt, "pt")
    return(g)
  }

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
#' @param subcategory Character, e.g. "Environment", "Water"
#' @param country_code Character, ISO3 code (for display purposes)
#' @param subcategory_colors Named vector assigning hex colors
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
#'   subcategory = "environment",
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
  subcategory_colors = cpf_subcategory_colors,
  bar_width = 0.45,
  plot_width_px = 750,
  interactive = TRUE
) {
  # ...existing code...
  subcat_clean <- subcategory %>%
    stringr::str_replace_all("_", " ") %>%
    stringr::str_to_title()

  group_fill <- subcategory_colors[[subcat_clean]]
  if (is.null(group_fill)) {
    group_fill <- cpf_palette$fallback
  }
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
    paste0(subcat_clean, " Indicators vs. Peer Countries by Percentile"),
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
      sub_category = forcats::fct_explicit_na(sub_category, na_level = "Other")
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
          "background-color: white;",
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
