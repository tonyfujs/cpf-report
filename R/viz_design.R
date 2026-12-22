# viz_design.R ─ CPF / PlanetDiagnosticsApp Design System
#
# This module is the single source of truth for:
#   - Canonical colour palettes   (cpf_palette, cpf_subcategory_colors)
#   - ggplot2 theme               (cpf_theme)
#   - ggplot2 scale helpers       (cpf_scale_fill_sectors, cpf_scale_color_sectors)
#   - Programmatic palette tools  (palette_diverging, palette_sequential, palette_categorical)
#   - Palette preview utilities   (show_cpf_palette)
#
# Usage in other modules:
#   source("R/viz_design.R")           # during development
#   PlanetDiagnosticsApp::cpf_theme()  # after package installation
#
# Do NOT put data-fetching or plot-building logic here.
# ──────────────────────────────────────────────────────────────────────────────

# ── 1. Canonical Colour Palette ───────────────────────────────────────────────

#' CPF canonical colour tokens
#'
#' A named list of every fixed hex colour used across the app: the charts and
#' the page alike. Always source colours from this object rather than writing
#' a colour in plot code or CSS. In CSS, use the token's custom property,
#' `var(--cpf-<token>)` with underscores as hyphens, which
#' [cpf_palette_css_vars()] defines on the page: changing a value here then
#' restyles every chart and every tab.
#'
#' @format A named list of character scalars.
#'
#' @examples
#' cpf_palette$country       # "#a32c1fff"  country highlight (red)
#' cpf_palette$region        # "#BFBD3Bff"  region benchmark (yellow)
#' cpf_palette$wb_blue_dark  # "#002244"    ink, and the page header
#'
#' @export
cpf_palette <- list(
  # ── Role colours ─────────────────────────────────
  country = "#a32c1fff", # country highlight bar (red)
  country_beat_both = "#f1959bff", # lightest red: beat both income & region
  country_beat_one = "#ea4c46ff", # medium red: beat income OR region
  country_beat_none = "#a32c1fff", # darkets red: beat neither  
  region = "#BFBD3Bff", # region benchmark (yellow)
  income_group = "#5DA5DA", # income-group benchmark, in every theme and sector (blue)
  peer = "#9E9E9E", # a peer country's dot in the Distribution view (grey)
  peer_both = "#7B5EA7", # a highlighted peer in both the region and the income group (purple)
  fallback = "#A0CBE8", # fallback for unknown subcategory (light blue)

  # ── Sector colours ────────────────────────────────
  # Only the exported scale helpers read these; the app's plots do not
  agriculture = "#5DA5DA",
  water = "#5DA5DA",
  environment = "#5DA5DA",
  climate_change = "#5DA5DA",

  # ── Sequential / neutral tones ───────────────────
  neutral_light = "#F5F5F5",
  neutral_mid = "#BDBDBD",
  neutral_dark = "#616161",
  white = "#FFFFFF", # chart and card backgrounds; text on the dark header
  black = "#000000", # bar value labels, facet strip text

  # ── World Bank brand blues ────────────────────────
  wb_blue_dark = "#002244",
  wb_blue_mid = "#1E4D8C",
  wb_blue_light = "#4A90D9",

  # ── Accent / alert colours ────────────────────────
  positive = "#27AE60", # good performance
  negative = "#C0392B", # poor performance
  warning = "#F39C12", # caution
  missing = "#95A5A6", # N/A / no data (grey)

  # ── Page chrome: the contextual-help layer (CTX_CSS) ─
  slate_mid = "#9AA7B8", # info marker outline, dotted underline, close button
  slate_dark = "#5A6B80", # info marker glyph
  text_body = "#424242", # a popover's body text
  code_background = "#F0F2F5", # inline code in a popover
  rule_light = "#EEEEEE", # the rule above a popover's link
  link_on_dark = "#A8C8EC" # "click for more" on the dark tooltip
)

#' The palette as CSS custom properties
#'
#' One `:root` rule that defines `--cpf-<token>` for every entry of
#' [cpf_palette], with underscores as hyphens (`wb_blue_dark` becomes
#' `--cpf-wb-blue-dark`). [app_ui()] puts it first on the page, so the page's
#' CSS names every colour as `var(--cpf-<token>)` and follows the palette.
#'
#' @param palette A named list of colours.
#' @return A character string of CSS.
#' @keywords internal
cpf_palette_css_vars <- function(palette = cpf_palette) {
  paste0(
    ":root {\n",
    paste0(
      "  --cpf-", gsub("_", "-", names(palette), fixed = TRUE), ": ", unlist(palette), ";",
      collapse = "\n"
    ),
    "\n}"
  )
}


#' Default sector → hex colour mapping
#'
#' Named vector used by [cpf_scale_fill_sectors()] and
#' [cpf_scale_color_sectors()]. Covers the four Planet sectors only; the app's
#' plots colour income-group bars with `cpf_palette$income_group` instead.
#'
#' @format Named character vector.
#'
#' @examples
#' cpf_subcategory_colors[["Agriculture"]]
#' # [1] "#4CAF50"
#'
#' @export
cpf_subcategory_colors <- c(
  "Agriculture" = cpf_palette$agriculture,
  "Water" = cpf_palette$water,
  "Environment" = cpf_palette$environment,
  "Climate Change" = cpf_palette$climate_change
)


# ── 2. ggplot2 Theme ──────────────────────────────────────────────────────────

#' CPF / Planet Diagnostics ggplot2 theme
#'
#' A polished `theme_minimal`-based theme tuned for the bar-chart visualisations
#' in this app. Use it as a drop-in replacement for ad-hoc `theme()` calls.
#'
#' @param base_size Numeric. Base font size in points (default 12).
#' @param title_size Numeric. Plot title size (default `base_size * 1.35`).
#' @param legend_position Character. One of `"right"`, `"bottom"`, `"none"` (default `"right"`).
#' @param grid Character. Which grid lines to keep: `"y"` (default), `"xy"`, or `"none"`.
#' @param axis_text_angle Numeric. X-axis text rotation in degrees (default 0).
#' @param legend_compact Logical. If TRUE (default), use compact legend sizing (key_width=0.5cm, key_height=0.4cm, spacing_x=0.2cm). If FALSE, use default sizes.
#'
#' @return A `ggplot2::theme` object.
#'
#' @examples
#' library(ggplot2)
#' ggplot(mtcars, aes(factor(cyl), mpg)) +
#'   geom_col() +
#'   cpf_theme()
#'
#' @export
cpf_theme <- function(
  base_size = 12,
  title_size = NULL,
  legend_position = "right",
  grid = c("y", "xy", "none"),
  axis_text_angle = 0,
  legend_compact = TRUE
) {
  grid <- match.arg(grid)
  if (is.null(title_size)) {
    title_size <- round(base_size * 1.35)
  }

  major_x <- if (grid == "xy") {
    ggplot2::element_line(colour = "#E0E0E0", linewidth = 0.4)
  } else {
    ggplot2::element_blank()
  }
  major_y <- if (grid == "none") {
    ggplot2::element_blank()
  } else {
    ggplot2::element_line(colour = "#E0E0E0", linewidth = 0.4)
  }

  hjust_x <- if (axis_text_angle > 10) 1 else 0.5
  vjust_x <- if (axis_text_angle > 10) 1 else 0.5

  ggplot2::theme_minimal(base_size = base_size) +
    ggplot2::theme(
      # Title & subtitle
      plot.title = ggplot2::element_text(
        size = title_size,
        face = "bold",
        hjust = 0.5,
        colour = cpf_palette$wb_blue_dark,
        margin = ggplot2::margin(t = 12, b = 8, l = 8, r = 8)
      ),
      plot.subtitle = ggplot2::element_text(
        size = base_size * 1.1,
        hjust = 0.5,
        colour = cpf_palette$neutral_dark,
        margin = ggplot2::margin(b = 12)
      ),
      plot.caption = ggplot2::element_text(
        size = base_size * 0.8,
        colour = cpf_palette$neutral_mid,
        hjust = 1
      ),
      plot.margin = ggplot2::margin(t = 6, r = 12, b = 6, l = 12, unit = "pt"),
      plot.background = ggplot2::element_rect(fill = cpf_palette$white, colour = NA),

      # Panel
      panel.background = ggplot2::element_rect(fill = cpf_palette$white, colour = NA),
      panel.grid.major.x = major_x,
      panel.grid.major.y = major_y,
      panel.grid.minor = ggplot2::element_blank(),

      # Axes
      axis.title = ggplot2::element_text(
        size = base_size * 0.95,
        colour = cpf_palette$neutral_dark,
        face = "bold"
      ),
      axis.text = ggplot2::element_text(
        size = base_size * 0.9,
        colour = cpf_palette$neutral_dark
      ),
      axis.text.x = ggplot2::element_text(
        angle = axis_text_angle,
        hjust = hjust_x,
        vjust = vjust_x,
        size = base_size * 0.9
      ),
      axis.ticks = ggplot2::element_blank(),

      # Legend
      legend.position = legend_position,
      legend.title = ggplot2::element_text(
        size = base_size * 0.95,
        face = "bold"
      ),
      legend.text = ggtext::element_textbox_simple(
        size = base_size * 0.85,
        margin = ggplot2::margin(t = 6, b = 6, l = 2, r = 0, unit = "pt"),
        width = ggplot2::unit(1, "cm")
      ),
      legend.background = ggplot2::element_rect(fill = NA, colour = NA),
      legend.margin = ggplot2::margin(l = 6, t = 8, b = 8, r = 4),
      legend.key.width = if (legend_compact) ggplot2::unit(0.4, "cm") else ggplot2::unit(1.2, "em"),
      legend.key.height = if (legend_compact) ggplot2::unit(1.4, "cm") else ggplot2::unit(1.2, "em"),
      legend.spacing.y = if (legend_compact) ggplot2::unit(0.3, "cm") else ggplot2::unit(0.5, "em"),

      # Strip (for facets)
      strip.text = ggplot2::element_text(
        size = base_size * 0.9,
        face = "bold",
        colour = cpf_palette$black
      ),
      strip.background = ggplot2::element_rect(
        fill = cpf_palette$neutral_mid,
        colour = NA
      )
    )
}


# ── 3. Scale Helpers ──────────────────────────────────────────────────────────

#' ggplot2 fill scale for CPF sectors
#'
#' Convenience wrapper around `scale_fill_manual()` that maps sector names to
#' canonical CPF colours. Works for any column that contains sector labels.
#'
#' @param name Character. Legend title (default `NULL`).
#' @param labels Named character vector of label overrides (optional).
#' @param ... Additional arguments passed to `ggplot2::scale_fill_manual()`.
#'
#' @return A `ggplot2::Scale` object.
#'
#' @examples
#' library(ggplot2)
#' df <- data.frame(sector = names(cpf_subcategory_colors), value = c(0.6, 0.4, 0.7, 0.5))
#' ggplot(df, aes(sector, value, fill = sector)) +
#'   geom_col() +
#'   cpf_scale_fill_sectors()
#'
#' @export
cpf_scale_fill_sectors <- function(name = NULL, labels = NULL, ...) {
  args <- list(
    values = cpf_subcategory_colors,
    name = name,
    ...
  )
  if (!is.null(labels)) {
    args$labels <- labels
  }
  do.call(ggplot2::scale_fill_manual, args)
}


#' ggplot2 colour scale for CPF sectors
#'
#' Like `cpf_scale_fill_sectors()` but for the `colour` aesthetic.
#'
#' @param name Character. Legend title (default `NULL`).
#' @param ... Additional arguments passed to `ggplot2::scale_colour_manual()`.
#'
#' @return A `ggplot2::Scale` object.
#'
#' @examples
#' library(ggplot2)
#' df <- data.frame(sector = names(cpf_subcategory_colors), x = 1:4, y = c(0.6, 0.4, 0.7, 0.5))
#' ggplot(df, aes(x, y, colour = sector)) +
#'   geom_point(size = 4) +
#'   cpf_scale_color_sectors()
#'
#' @export
cpf_scale_color_sectors <- function(name = NULL, ...) {
  ggplot2::scale_colour_manual(
    values = cpf_subcategory_colors,
    name = name,
    ...
  )
}


# ── 4. Programmatic Palette Builders ─────────────────────────────────────────

#' Diverging palette for percentile scores
#'
#' Returns a diverging colour ramp suitable for the `[−1, 1]` percentile scale
#' used in indicator plots. Negative values trend towards red; positive towards
#' blue-green; zero is neutral grey.
#'
#' @param n Integer. Number of colours to return (≥ 3, default 7).
#' @param low Character. Hex for the low (−1) end (default warm red).
#' @param mid Character. Hex for the midpoint / zero (default light grey).
#' @param high Character. Hex for the high (+1) end (default teal-green).
#'
#' @return Character vector of `n` hex colour codes.
#'
#' @examples
#' pal <- palette_diverging(n = 9)
#' show_cpf_palette(pal)
#'
#' @export
palette_diverging <- function(
  n = 7,
  low = "#C0392B",
  mid = "#F5F5F5",
  high = "#27AE60"
) {
  if (n < 3) {
    stop("`n` must be >= 3 for a diverging palette.")
  }
  grDevices::colorRampPalette(c(low, mid, high))(n)
}


#' Sequential single-hue palette for a CPF sector
#'
#' Returns `n` colours ranging from near-white to the canonical sector colour.
#' Useful for heat-map or choropleth-style encodings within a sector.
#'
#' @param sector Character. One of `"Agriculture"`, `"Water"`, `"Environment"`,
#'   `"Climate Change"`, or `"wb_blue"` (World Bank brand blue). Case-insensitive.
#' @param n Integer. Number of colours to return (default 5).
#' @param light_end Character. Hex for the light end of the ramp (default near-white).
#'
#' @return Character vector of `n` hex colour codes.
#'
#' @examples
#' pal <- palette_sequential("Water", n = 6)
#' show_cpf_palette(pal)
#'
#' @export
palette_sequential <- function(
  sector = "Agriculture",
  n = 5,
  light_end = "#F7F7F7"
) {
  sector_map <- c(
    "agriculture" = cpf_palette$agriculture,
    "water" = cpf_palette$water,
    "environment" = cpf_palette$environment,
    "climate change" = cpf_palette$climate_change,
    "wb_blue" = cpf_palette$wb_blue_mid
  )
  key <- tolower(sector)
  dark_end <- sector_map[[key]]
  if (is.null(dark_end)) {
    warning("Unknown sector '", sector, "'. Using fallback colour.")
    dark_end <- cpf_palette$fallback
  }
  grDevices::colorRampPalette(c(light_end, dark_end))(n)
}


#' Accessible categorical palette
#'
#' Returns up to 8 perceptually distinct, colourblind-friendly colours for
#' categorical data. Based on the Paul Tol "Bright" scheme, adjusted to align
#' with CPF brand colours where possible.
#'
#' @param n Integer. Number of colours to return (1–8).
#' @param include_cpf Logical. If `TRUE` (default), replaces the first two
#'   entries with CPF's country red and region purple for consistency.
#'
#' @return Character vector of `n` hex colour codes.
#'
#' @examples
#' pal <- palette_categorical(n = 5)
#' show_cpf_palette(pal)
#'
#' @export
palette_categorical <- function(n = 4, include_cpf = TRUE) {
  # Paul Tol Bright — accessible for most colourblindness types
  tol_bright <- c(
    "#4477AA", # blue
    "#EE6677", # red
    "#228833", # green
    "#CCBB44", # yellow
    "#66CCEE", # cyan
    "#AA3377", # purple
    "#BBBBBB", # grey
    "#000000" # black
  )

  if (include_cpf) {
    tol_bright[1] <- cpf_palette$country # red
    tol_bright[2] <- cpf_palette$region # purple
  }

  if (n > length(tol_bright)) {
    stop(
      "palette_categorical() supports at most ",
      length(tol_bright),
      " colours. ",
      "For more, use palette_diverging() or a continuous ramp."
    )
  }
  tol_bright[seq_len(n)]
}


#' Income-group benchmark palette
#'
#' Returns a named character vector of colours for the standard WB income
#' group codes. Useful when mapping income groups to fills in multi-group charts.
#'
#' @return Named character vector: `c(HIC=..., UMC=..., LMC=..., LIC=...)`.
#'
#' @examples
#' pal <- palette_income_groups()
#' pal["HIC"]
#'
#' @export
palette_income_groups <- function() {
  c(
    HIC = "#1A6DAF", # dark blue  — high income
    UMC = "#5DA5DA", # mid blue   — upper-middle income
    LMC = "#9DC6E0", # light blue — lower-middle income
    LIC = "#D6EAF8" # near-white — low income
  )
}


# ── 5. Palette Preview ────────────────────────────────────────────────────────

#' Preview a colour palette in the RStudio Plots pane
#'
#' Renders a horizontal swatch of colours labelled with their hex codes.
#' Primarily a development/exploration tool.
#'
#' @param palette Character vector of hex colours.
#' @param labels Character vector of labels (default: hex codes).
#' @param title Character. Plot title (default `"Colour Palette"`).
#'
#' @return Invisibly returns a `ggplot` object.
#'
#' @examples
#' show_cpf_palette(palette_diverging(7))
#' show_cpf_palette(cpf_subcategory_colors)
#'
#' @export
show_cpf_palette <- function(
  palette,
  labels = NULL,
  title = "Colour Palette"
) {
  n <- length(palette)
  if (n == 0) {
    stop("palette must have at least one colour.")
  }

  hex <- if (!is.null(names(palette))) names(palette) else as.character(palette)
  cols <- as.character(palette)
  labels <- if (!is.null(labels)) labels else hex

  d <- data.frame(
    x = seq_len(n),
    label = labels,
    hex = cols,
    stringsAsFactors = FALSE
  )

  # Contrast-aware text colour (white on dark, dark on light)
  luminance <- function(hex) {
    rgb <- grDevices::col2rgb(hex) / 255
    0.2126 * rgb[1] + 0.7152 * rgb[2] + 0.0722 * rgb[3]
  }
  d$text_col <- ifelse(
    vapply(cols, luminance, numeric(1)) > 0.45,
    "#222222",
    "#FFFFFF"
  )

  p <- ggplot2::ggplot(d, ggplot2::aes(x = x, y = 1, fill = hex)) +
    ggplot2::geom_tile(width = 0.95, height = 0.85) +
    ggplot2::geom_text(
      ggplot2::aes(label = label, colour = text_col),
      size = 3.2,
      angle = 45,
      hjust = 0.5,
      vjust = 0.5
    ) +
    ggplot2::scale_fill_identity() +
    ggplot2::scale_colour_identity() +
    ggplot2::scale_x_continuous(
      breaks = NULL,
      expand = ggplot2::expansion(add = 0.3)
    ) +
    ggplot2::scale_y_continuous(breaks = NULL) +
    ggplot2::labs(x = NULL, y = NULL, title = title) +
    cpf_theme(grid = "none", legend_position = "none") +
    ggplot2::theme(
      axis.text = ggplot2::element_blank(),
      axis.ticks = ggplot2::element_blank(),
      plot.margin = ggplot2::margin(10, 10, 10, 10)
    )

  print(p)
  invisible(p)
}


# ── 6. Colour Utility Helpers ─────────────────────────────────────────────────

#' Resolve a sector name to its canonical hex colour
#'
#' Normalises common spelling variants (underscores, lowercase) and returns
#' the colour from `cpf_subcategory_colors`. Falls back to `cpf_palette$fallback`
#' with a warning if the sector is unrecognised.
#'
#' @param sector Character scalar, e.g. `"climate_change"`, `"Climate Change"`.
#'
#' @return Single hex colour string.
#'
#' @examples
#' sector_color("climate_change")  # "#F4A261"
#' sector_color("Water")           # "#5DA5DA"
#'
#' @export
sector_color <- function(sector) {
  clean <- sector |>
    stringr::str_replace_all("_", " ") |>
    stringr::str_to_title()
  col <- cpf_subcategory_colors[[clean]]
  if (is.null(col)) {
    warning("Unknown sector '", sector, "'. Returning fallback colour.")
    return(cpf_palette$fallback)
  }
  col
}


#' Lighten or darken a hex colour
#'
#' Adjusts the lightness of a colour in HSL space. Positive `amount` lightens;
#' negative `amount` darkens.
#'
#' @param hex Character. A hex colour string (e.g. `"#4CAF50"`).
#' @param amount Numeric in `[−1, 1]`. Positive values lighten; negative darken.
#'
#' @return A single hex colour string.
#'
#' @examples
#' adjust_lightness("#4CAF50", 0.3)   # lighter green
#' adjust_lightness("#4CAF50", -0.2)  # darker green
#'
#' @export
adjust_lightness <- function(hex, amount) {
  rgb_vals <- grDevices::col2rgb(hex) / 255
  hsl <- .rgb_to_hsl(rgb_vals[1], rgb_vals[2], rgb_vals[3])
  hsl[3] <- min(1, max(0, hsl[3] + amount))
  rgb_out <- .hsl_to_rgb(hsl[1], hsl[2], hsl[3])
  grDevices::rgb(rgb_out[1], rgb_out[2], rgb_out[3])
}

# Internal: RGB [0,1] → HSL [0,1]
.rgb_to_hsl <- function(r, g, b) {
  cmax <- max(r, g, b)
  cmin <- min(r, g, b)
  delta <- cmax - cmin
  l <- (cmax + cmin) / 2
  s <- if (delta == 0) 0 else delta / (1 - abs(2 * l - 1))
  h <- if (delta == 0) {
    0
  } else if (cmax == r) {
    (((g - b) / delta) %% 6) / 6
  } else if (cmax == g) {
    ((b - r) / delta + 2) / 6
  } else {
    ((r - g) / delta + 4) / 6
  }
  c(h, s, l)
}

# Internal: HSL [0,1] → RGB [0,1]
.hsl_to_rgb <- function(h, s, l) {
  c_val <- (1 - abs(2 * l - 1)) * s
  x_val <- c_val * (1 - abs((h * 6) %% 2 - 1))
  m_val <- l - c_val / 2
  sector_idx <- floor(h * 6)
  rgb_raw <- switch(
    as.character(sector_idx %% 6),
    "0" = c(c_val, x_val, 0),
    "1" = c(x_val, c_val, 0),
    "2" = c(0, c_val, x_val),
    "3" = c(0, x_val, c_val),
    "4" = c(x_val, 0, c_val),
    "5" = c(c_val, 0, x_val),
    c(0, 0, 0)
  )
  rgb_raw + m_val
}


#' Check WCAG contrast ratio between two hex colours
#'
#' Returns the WCAG 2.1 contrast ratio. A ratio ≥ 4.5 is required for small
#' text (AA); ≥ 3.0 for large text or UI components (AA Large).
#'
#' @param fg Character. Foreground colour hex.
#' @param bg Character. Background colour hex.
#'
#' @return Numeric contrast ratio.
#'
#' @examples
#' contrast_ratio("#FFFFFF", cpf_palette$wb_blue_dark)  # should be > 10
#' contrast_ratio("#FFFFFF", cpf_palette$environment)   # may be low — check!
#'
#' @export
contrast_ratio <- function(fg, bg) {
  rel_lum <- function(hex) {
    rgb <- grDevices::col2rgb(hex) / 255
    chan <- ifelse(rgb <= 0.04045, rgb / 12.92, ((rgb + 0.055) / 1.055)^2.4)
    0.2126 * chan[1] + 0.7152 * chan[2] + 0.0722 * chan[3]
  }
  l1 <- rel_lum(fg)
  l2 <- rel_lum(bg)
  (max(l1, l2) + 0.05) / (min(l1, l2) + 0.05)
}
