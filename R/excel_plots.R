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
#' @param regions_master A data frame with at least a `region_code` column listing
#'   all valid region codes (as returned by `get_regions_master()`). When provided,
#'   any bar whose `name` matches a value in `region_code` is coloured with
#'   `cpf_palette$region` instead of the subcategory colour.
#' @param subcategory_colors Named character vector mapping subcategory -> hex color.
#' @param bar_width Numeric: bar width (default 0.72).
#' @param show_values Logical: print values above bars (default TRUE).
#' @param value_accuracy Numeric: rounding for value labels (default 0.01).
#' @param reorder Logical: place income groups (HIC, UMI, LMI, LIC) first, others next,
#'   and the country last (default TRUE).
#' @return ggplot object
#'
#' @examples
#' df <- tibble::tibble(
#'  name  = c("HIC","UMI","LMI","LIC","LCN","MEX"),
#'  value = c(0.62, 0.48, 0.41, 0.33, 0.45, 0.57)
#' )
#' plot_bar_chart_comparison_against_groups(df, subcategory = "Environment", country_name = "MEX")
#'
#'
#' @export
plot_bar_chart_comparison_against_groups <- function(
  data,
  subcategory,
  country_name = NULL,
  regions_master = NULL,
  subcategory_colors = cpf_subcategory_colors,
  bar_width = 0.72,
  show_values = TRUE,
  value_accuracy = 0.01,
  reorder = TRUE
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
      value = suppressWarnings(as.numeric(.data[["value"]]))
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
  # Priority: country (red) > region (purple) > subcategory default
  d <- d %>%
    dplyr::mutate(
      fill = dplyr::case_when(
        .data$is_country ~ country_fill,
        .data$name %in% region_codes ~ region_fill,
        TRUE ~ fill_default
      )
    )

  # --- Ordering: income groups first, others, country last --------------------
  if (isTRUE(reorder)) {
    income_order <- c("HIC", "UMI", "LMI", "LIC")
    have_income <- income_order[income_order %in% d$name]
    have_country <- d$name[isTRUE(d$is_country)]
    have_other <- setdiff(d$name, c(have_income, have_country))
    ord <- c(have_income, have_other, have_country)
    if (length(ord) > 0) {
      d$name <- factor(d$name, levels = ord)
    }
  }

  # --- Axis handling: [0,1] gets fixed scale; otherwise adaptive --------------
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

  # --- Build plot --------------------------------------------------------------
  p <- ggplot2::ggplot(
    d,
    ggplot2::aes(x = name, y = value_display, fill = fill)
  ) +
    ggplot2::geom_col(
      width = bar_width,
      color = "grey20",
      linewidth = 0.25,
      na.rm = TRUE,
      show.legend = FALSE
    ) +
    {
      if (isTRUE(show_values)) {
        ggplot2::geom_text(
          ggplot2::aes(
            y = .data$value_display + 0.04,
            label = dplyr::if_else(
              is.na(.data$value),
              "",
              scales::number(.data$value, accuracy = value_accuracy)
            )
          ),
          vjust = 0,
          size = 3,
          na.rm = TRUE
        )
      } else {
        ggplot2::geom_blank()
      }
    } +
    ggplot2::geom_text(
      ggplot2::aes(
        y = 0.01,
        label = dplyr::if_else(is.na(.data$value), "N/A", "")
      ),
      vjust = 0,
      size = 3,
      color = cpf_palette$neutral_mid,
      na.rm = FALSE
    ) +
    ggplot2::scale_fill_identity() +
    ggplot2::scale_y_continuous(
      limits = y_limits,
      breaks = seq(0, 1, by = 0.25),
      labels = y_labels,
      expand = expand_y
    ) +
    ggplot2::labs(
      x = NULL,
      y = NULL,
      title = subcat_clean,
      subtitle = NULL,
      caption = NULL
    ) +
    cpf_theme()

  return(p)
}

#' Bars for indicators (side-by-side): country vs one comparison group
#'
#' @param data A tibble with columns:
#'   - indicator: character
#'   - <country_code>: numeric (expected range [-1,1])
#'   - <group_code>: numeric (expected range [-1,1])
#' @param subcategory Character, e.g. "Environment", "Water"
#' @param country_code Character, ISO3 code (must be a column name in data)
#' @param group_code Character, group code (must be a column name in data)
#' @param group_type One of "region" or "income"
#' @param subcategory_colors Named vector assigning hex colors
#' @param bar_width Numeric bar width
#'
#' @examples
#' df_ind <- tibble::tibble(
#'   indicator = c(
#'     "Crop yield",
#'     "Water stress",
#'     "CO2 intensity",
#'     "Irrigation efficiency",
#'     "Fertilizer use efficiency"
#'   ),
#'   MEX = c(0.22, -0.18, 0.05, 0.31, -0.12),
#'   LMI = c(0.40, -0.10, 0.12, 0.28, -0.05)
#' )
#'
#' plot_indicator_bars_country_vs_single_group(
#'   df_ind,
#'   subcategory = "environment",
#'   country_code = "MEX",
#'   group_code = "LMI",
#'   group_type = "income"
#' )
#'
#' @return ggplot object
#' @export
plot_indicator_bars_country_vs_single_group <- function(
  data,
  subcategory,
  country_code,
  group_code,
  group_type = c("region", "income"),
  subcategory_colors = cpf_subcategory_colors,
  bar_width = 0.70
) {
  group_type <- match.arg(group_type)

  # --- Resolve subcategory & colors ------------------------------------------
  subcat_clean <- subcategory %>%
    stringr::str_replace_all("_", " ") %>%
    stringr::str_to_title()

  group_fill <- subcategory_colors[[subcat_clean]]
  if (is.null(group_fill)) {
    group_fill <- cpf_palette$fallback
  }
  country_fill <- cpf_palette$country

  # --- Validate expected wide columns ----------------------------------------
  if (!all(c("indicator", country_code, group_code) %in% names(data))) {
    stop(
      "Input must contain columns: indicator, ",
      country_code,
      ", ",
      group_code
    )
  }

  d <- tibble::as_tibble(data) %>%
    tidyr::pivot_longer(
      cols = c(dplyr::all_of(country_code), dplyr::all_of(group_code)),
      names_to = "code",
      values_to = "score"
    ) %>%
    dplyr::mutate(
      who = dplyr::case_when(
        code == country_code ~ "Country",
        code == group_code ~ "Group",
        TRUE ~ NA_character_
      )
    ) %>%
    dplyr::filter(!is.na(who)) %>%
    dplyr::mutate(
      score_display = dplyr::case_when(
        is.na(score) ~ NA_real_,
        abs(score) < 0.03 & score != 0 ~ sign(score) * 0.03,
        TRUE ~ score
      ),
      who = factor(who, levels = c("Country", "Group")),
      indicator_display = {
        # Truncate at 25 chars, but extend if it creates duplicates
        truncated <- ifelse(
          nchar(indicator) > 25,
          paste0(substr(indicator, 1, 25), "..."),
          indicator
        )
        # Check for duplicates and extend truncation if needed
        dup_indices <- duplicated(truncated) |
          duplicated(truncated, fromLast = TRUE)
        ifelse(
          dup_indices & nchar(indicator) > 25,
          paste0(substr(indicator, 1, 35), "..."),
          truncated
        )
      },
      indicator_f = factor(
        indicator_display,
        levels = unique(indicator_display)
      ),
      fill_key = code
    )

  # --- Fixed y-scale in [-1, 1] ----------------------------------------------
  y_limits <- c(-1, 1)

  # Subtitle: "Region score" or "Income group score"
  group_label <- if (group_type == "region") "Region" else "Income group"
  subtitle_txt <- paste0(group_label, " score")

  fill_vals <- setNames(
    c(country_fill, group_fill),
    c(country_code, group_code)
  )

  # --- Plot (side-by-side/dodged) --------------------------------------------
  p <- ggplot2::ggplot(
    d,
    ggplot2::aes(x = indicator_f, y = score_display, fill = fill_key)
  ) +
    ggiraph::geom_col_interactive(
      ggplot2::aes(
        tooltip = tooltip,
        data_id = paste(indicator_f, group_type, sep = "_")
      ),
      position = ggplot2::position_dodge(width = 0.8),
      width = bar_width,
      color = "grey20",
      linewidth = 0.25,
      na.rm = TRUE
    ) +
    ggplot2::scale_fill_manual(values = fill_vals, name = NULL) +
    ggplot2::geom_text(
      ggplot2::aes(
        y = 0.1,
        label = dplyr::if_else(is.na(.data$score), "N/A", "")
      ),
      position = ggplot2::position_dodge(width = 0.8),
      vjust = 0,
      size = 3,
      color = cpf_palette$neutral_mid,
      na.rm = FALSE
    ) +
    ggplot2::scale_y_continuous(
      limits = y_limits,
      breaks = seq(-1, 1, by = 0.5),
      labels = scales::label_number(accuracy = 0.1),
      expand = ggplot2::expansion(mult = c(0.02, 0.06))
    ) +
    ggplot2::labs(
      x = NULL,
      y = NULL,
      title = subcat_clean,
      subtitle = subtitle_txt,
      caption = NULL
    ) +
    cpf_theme(axis_text_angle = 35)

  return(p)
}

#' Bars for indicators with three comparisons: country vs income group vs region
#'
#' @param data A tibble with columns:
#'   - indicator: character
#'   - country: numeric (expected range [-1,1])
#'   - income_group: numeric (expected range [-1,1])
#'   - region: numeric (expected range [-1,1])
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
#'   country = c(0.22, -0.18, 0.05),
#'   income_group = c(0.40, -0.10, 0.12),
#'   region = c(0.35, -0.08, 0.10)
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
  if (
    !all(c("indicator", "country", "income_group", "region") %in% names(data))
  ) {
    stop("Input must contain columns: indicator, country, income_group, region")
  }

  d <- tibble::as_tibble(data) %>%
    tidyr::pivot_longer(
      cols = c(country, income_group, region),
      names_to = "group_type",
      values_to = "score"
    ) %>%
    dplyr::mutate(
      score_display = dplyr::case_when(
        is.na(score) ~ NA_real_,
        abs(score) < 0.03 & score != 0 ~ sign(score) * 0.03,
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
      indicator_display = stringr::str_wrap(indicator, width = wrap_width),
      indicator_f = factor(
        indicator_display,
        levels = unique(indicator_display)
      ),
      fill_key = group_type
    )

  # --- Fixed y-scale in [-1, 1] ----------------------------------------------
  y_limits <- c(-1, 1)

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
    ggiraph::geom_col_interactive(
      ggplot2::aes(
        tooltip = tooltip,
        data_id = paste(indicator_f, group_type, sep = "_")
      ),
      position = ggplot2::position_dodge(width = 0.8),
      width = bar_width,
      color = "grey20",
      linewidth = 0.25,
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
        y = 0.1,
        label = dplyr::if_else(is.na(.data$score), "N/A", "")
      ),
      position = ggplot2::position_dodge(width = 0.8),
      vjust = 0,
      size = 3,
      color = cpf_palette$neutral_mid,
      na.rm = FALSE
    ) +
    ggplot2::scale_x_discrete(
      expand = ggplot2::expansion(add = c(0.5, 0.5))
    ) +
    ggplot2::scale_y_continuous(
      limits = y_limits,
      breaks = seq(-1, 1, by = 0.5),
      labels = NULL,
      expand = ggplot2::expansion(mult = c(0.02, 0.06))
    ) +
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
    height_svg = 450 / 96,
    options = list(
      ggiraph::opts_tooltip(
        css = paste0(
          "background-color: white;",
          "color: #333;",
          "border: 1px solid #ccc;",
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

  # Prepare display columns with smart numeric formatting
  display_data <- data %>%
    dplyr::select(
      indicator_full,
      country_value,
      income_group_value,
      region_value
    ) %>%
    dplyr::mutate(
      country_value = format_smart_numeric(country_value),
      income_group_value = format_smart_numeric(income_group_value),
      region_value = format_smart_numeric(region_value)
    )

  # Create interactive DT table
  DT::datatable(
    display_data,
    colnames = c(
      "Indicator",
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
          render = DT::JS(
            "function(data, type, row, meta) {",
            "  return '<div style=\"word-wrap: break-word; white-space: normal;\">' + data + '</div>';",
            "}"
          )
        ),
        # Numeric columns: right-aligned
        list(targets = 1L:3L, className = "dt-right")
      )
    ),
    class = "display compact"
  )
}

#' Smart numeric formatting helper
#'
#' Formats numeric values intelligently based on magnitude:
#' - Very large numbers (>1e6): Use thousand separators
#' - Medium numbers (100-1e6): Comma separation with 2 decimals
#' - Small numbers: 2 decimal places
#'
#' @param x A numeric value or vector
#' @param digits Default number of decimal places (2)
#'
#' @return A character string with formatted number
#' @keywords internal
format_smart_numeric <- function(x, digits = 2) {
  if (is.na(x)) {
    return("—")
  }

  if (abs(x) > 1e6) {
    format(round(x, 0), big.mark = ",", scientific = FALSE)
  } else if (abs(x) > 100) {
    format(round(x, 2), big.mark = ",", scientific = FALSE, trim = TRUE)
  } else {
    format(round(x, digits), nsmall = digits, scientific = FALSE, trim = TRUE)
  }
}
