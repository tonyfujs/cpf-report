# themes_master.R — the theme registry and the app's startup reference data.
#
# A theme is one indicator list, owned by one team. The registry records, per
# theme, its sectors, sub-categories and indicators in the list's own order,
# which is display order everywhere in the app. It is built once at startup
# from GET /themes and GET /indicators?theme=<id>, and never from /get_data,
# whose rows the API sorts alphabetically.

#' Build the theme registry
#'
#' Pure function: it makes no API calls.
#'
#' @param themes Data frame with `theme_id`, `theme_name` and `order`, as
#'   returned by [get_themes()].
#' @param indicators_by_theme Named list with one data frame per theme id, as
#'   returned by [get_indicators_master()]: one row per indicator in the theme's
#'   list order, with at least `short_name`, `sector` and `sub_category`.
#'
#' @return Named list keyed by theme id, in tab order. Each element is a list
#'   with `id`, `name`, `sectors` (in order of first appearance),
#'   `sub_categories` and `indicators` (lists keyed by sector, in list order),
#'   and `indicator_ids` (a tibble of `indicator_short` and `indicator_id`, or
#'   `NULL` when the API sends no Data360 ids). A theme with no indicators is
#'   dropped with a warning.
#' @keywords internal
build_themes_master <- function(themes, indicators_by_theme) {
  themes <- tibble::as_tibble(themes)
  themes <- themes[order(themes$order), , drop = FALSE]

  # Theme ids become Shiny module namespaces and DOM ids.
  bad_id <- !grepl("^[a-z][a-z0-9_]*$", themes$theme_id)
  if (any(bad_id)) {
    stop(
      "Invalid theme id(s): ", paste(themes$theme_id[bad_id], collapse = ", "),
      ". Use lower-case letters, digits and underscores, starting with a letter.",
      call. = FALSE
    )
  }
  if (anyDuplicated(themes$theme_id)) {
    stop("Duplicate theme ids in the theme list.", call. = FALSE)
  }

  registry <- Map(
    .build_theme,
    themes$theme_id,
    themes$theme_name,
    indicators_by_theme[themes$theme_id]
  )
  registry <- Filter(Negate(is.null), registry)
  if (!length(registry)) {
    stop("No theme has any indicators.", call. = FALSE)
  }
  registry
}

# One registry entry. Returns NULL for a theme without indicators.
.build_theme <- function(theme_id, theme_name, indicators) {
  ind <- tibble::as_tibble(indicators %||% tibble::tibble())
  if (!nrow(ind)) {
    warning("Theme '", theme_id, "' has no indicators and is not shown.", call. = FALSE)
    return(NULL)
  }
  missing_cols <- setdiff(c("short_name", "sector", "sub_category"), names(ind))
  if (length(missing_cols)) {
    stop(
      "Indicators for theme '", theme_id, "' lack column(s): ",
      paste(missing_cols, collapse = ", "),
      call. = FALSE
    )
  }

  sectors <- unique(as.character(ind$sector))
  by_sector <- function(col) {
    stats::setNames(
      lapply(sectors, function(s) unique(as.character(ind[[col]][ind$sector == s]))),
      sectors
    )
  }

  list(
    id = theme_id,
    name = theme_name,
    sectors = sectors,
    sub_categories = by_sector("sub_category"),
    indicators = by_sector("short_name"),
    indicator_ids = if ("indicator_id" %in% names(ind)) {
      tibble::tibble(
        indicator_short = as.character(ind$short_name),
        indicator_id = as.character(ind$indicator_id)
      )
    } else {
      NULL
    }
  )
}

#' Load the theme registry from the CPF API
#'
#' Against an API that predates themes (no `/themes` endpoint), falls back to a
#' single Planet theme built from `/indicators` without a theme parameter.
#'
#' @return See [build_themes_master()].
#' @keywords internal
load_themes_master <- function() {
  themes <- get_themes()
  if (is.null(themes)) {
    message("[CPF] Falling back to a single '", FALLBACK_THEME$theme_name, "' theme")
    themes <- tibble::tibble(
      theme_id = FALLBACK_THEME$theme_id,
      theme_name = FALLBACK_THEME$theme_name,
      order = 1L
    )
    indicators_by_theme <- stats::setNames(
      list(get_indicators_master()),
      FALLBACK_THEME$theme_id
    )
  } else {
    indicators_by_theme <- stats::setNames(
      lapply(themes$theme_id, function(id) get_indicators_master(theme = id)),
      themes$theme_id
    )
  }
  build_themes_master(themes, indicators_by_theme)
}

#' Load the reference data the app needs, once per process
#'
#' Called by `app.R` and [run_app()] before the app starts, so no session
#' repeats these requests.
#'
#' @return List with `countries` (sorted by name), `regions_master`,
#'   `income_group_codes` (those of HIC, UMC, LMC and LIC the API knows, in that
#'   order) and `themes_master` (see [build_themes_master()]).
#' @keywords internal
load_app_masters <- function() {
  countries <- read_countries_api()
  list(
    countries = countries[order(countries$country_name), , drop = FALSE],
    regions_master = get_regions_master(),
    income_group_codes = intersect(
      c("HIC", "UMC", "LMC", "LIC"),
      get_income_groups()$income_group_id
    ),
    themes_master = load_themes_master()
  )
}
