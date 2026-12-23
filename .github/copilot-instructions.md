# GitHub Copilot Instructions — PlanetDiagnosticsApp

This file configures Copilot's suggestions for the `cpf-report` repository.

Cross-repo architecture (the `cpf-indicator-selection` → `cpf-data360-sync` → `cpf-api` →
`cpf-report` chain) is documented in [README.md → System architecture](../README.md#system-architecture).

---

## Project Context

This is an **R package** that serves a **Shiny web application** for the World Bank's Systematic Country Diagnostic (SCD). The app compares country-level indicators, one tab per theme (Planet, Infrastructure, …), against income-group and regional peer benchmarks using percentile-ranked scores, visualised as ggplot2 bar charts.

**Naming:** the UI says *pillar* and *topic*; the code and API say *theme* and *sector*. Only user-visible text uses "topic" — ids, CSS classes, function names and the API's `sector` field keep "sector". The `cpf_*` / `CPF_*` names (code, env vars, `cpf-api`, `cpf-methodology`) also stay: only the app's title and prose say SCD. A theme with a single sector opens on its Indicators sub-tab.

**Stack**: R, Shiny, ggplot2, dplyr/tidyr/purrr (tidyverse), httr2, pins (Posit Connect), renv.

---

## R Coding Style

### General

- Follow the **tidyverse style guide** (<https://style.tidyverse.org>).
- Use the native pipe `|>` in scripts; `%>%` is acceptable in existing code that already uses it.
- Use `snake_case` for all variables, function names, and file names.
- Lines ≤ 100 characters.
- Use `TRUE` / `FALSE`, not `T` / `F`.

### Package Code (files under `R/`)

- **Never** call `library()` or `require()` inside package source files.
- Use **explicit namespacing** for all imports: `dplyr::mutate()`, `ggplot2::ggplot()`, etc.
- Every exported function needs a **roxygen2 header** with `@param`, `@return`, `@examples`, `@export`.
- `@examples` blocks must be self-contained and runnable without a live API — use `tibble::tibble()` mock data.
- After changing function signatures, remind the user to run `devtools::document()`.

### Data manipulation patterns

```r
# Prefer
data |>
  dplyr::filter(!is.na(value)) |>
  dplyr::mutate(score = value / max(value)) |>
  dplyr::group_by(group_code) |>
  dplyr::summarise(mean_score = mean(score, na.rm = TRUE))

# Avoid
data[!is.na(data$value), ]
data$score <- data$value / max(data$value)
```

---

## ggplot2 Conventions

### Preferred patterns

```r
# Use cpf_theme() from R/viz_design.R as the base theme
ggplot2::ggplot(d, ggplot2::aes(x = name, y = value, fill = fill_key)) +
  ggplot2::geom_col(width = 0.72, color = "grey20", linewidth = 0.25, na.rm = TRUE) +
  ggplot2::scale_fill_manual(values = fill_vals) +
  ggplot2::scale_y_continuous(limits = c(0, 1), expand = ggplot2::expansion(mult = c(0.02, 0.08))) +
  ggplot2::labs(x = NULL, y = NULL, title = "Title") +
  cpf_theme()
```

### Colour rules — do not deviate from these

| Role | Hex | Variable |
|------|-----|----------|
| Country bar, by tier (beat both / one / neither) | `#f1959bff` / `#ea4c46ff` / `#a32c1fff` | `cpf_palette$country_beat_both` / `$country_beat_one` / `$country_beat_none` |
| Income-group benchmark (every theme and sector) | `#5DA5DA` | `cpf_palette$income_group` |
| Region benchmark | `#BFBD3Bff` | `cpf_palette$region` |
| Peer country, Distribution view | `#9E9E9E` | `cpf_palette$peer` |
| Highlighted peer in both the region and the income group | `#7B5EA7` | `cpf_palette$peer_both` |
| Fallback | `#A0CBE8` | `cpf_palette$fallback` |

**Source all colours from `cpf_palette`** (defined in `R/viz_design.R`). Do not hard-code hex strings or colour names in new functions, and never key a colour by sector name: sector names differ per theme.

The page CSS follows the same palette. `cpf_palette_css_vars()` writes every token as a CSS custom property (`wb_blue_dark` → `--cpf-wb-blue-dark`), first in `<head>`. In CSS (`app_ui()`, `CTX_CSS`), write `var(--cpf-<token>)`, and a tint as `color-mix(in srgb, var(--cpf-<token>) 20%, transparent)`; only black shadows stay `rgba(0, 0, 0, a)`. A colour the palette lacks gets a token first (the page's own are `white`, `black`, `slate_mid`, `slate_dark`, `text_body`, `code_background`, `rule_light`, `link_on_dark`). `tests/testthat/test-palette.R` enforces this, so one change to `cpf_palette` restyles every tab.

### Minimum bar visibility

Values with `abs(value) < 0.03` must be displayed at `sign(value) * 0.03` (for visibility) while the true value is shown in the text label. Always implement this pattern in new plotting functions.

### Y-axis scales

- Sector-aggregate plots (one bar per group): fixed `[0, 1]`.
- Indicator plots (side-by-side bars): fixed `[−1, 1]`.

### Text wrapping

Use `stringr::str_wrap(label, width = wrap_width)` for x-axis labels when the number of indicators is variable. Calculate `wrap_width` from pixel width supplied by Shiny (`session$clientData[[paste0("output_", session$ns(id), "_width")]]` inside a module).

---

## File Responsibilities

| File | What goes here |
|------|---------------|
| `R/constants.R` | Scalar constants shared across modules |
| `R/utils.R` | API calls, pin reads, data preparation/transformation |
| `R/themes_master.R` | Theme registry and startup reference data (`load_app_masters()`) |
| `R/excel_plots.R` | Exported ggplot2 plotting functions |
| `R/viz_design.R` | Themes, palettes, colour helpers — **no data logic** |
| `R/methodology.R` | Contextual-help bundle: fetch, cache, fallback, `ctx_*()` UI helpers |
| `R/methodology_assets.R` | `CTX_CSS` / `CTX_JS` string constants only — no R logic |
| `R/mod_theme.R` | One theme's dashboard as a Shiny module — UI and reactive pipeline |
| `R/app_ui.R` | Page shell only — CSS, header, one tab per theme |
| `R/app_server.R` | Country reactive, the header's income-group and region text, and one `theme_server()` per theme — no plotting logic |
| `R/_disable_autoload.R` | Guard file only — turns off Shiny's auto-sourcing of `R/`. Never put code here. |

### Loading model — `app.R` is the source of truth

`R/_disable_autoload.R` stops Shiny's `loadSupport()` from auto-sourcing every `.R` file in
`R/`. Nothing in that directory loads implicitly.

**When suggesting a new file under `R/`, always also add a matching `source()` line to
`app.R`.** Omitting it fails silently — an undefined object at first use, not a load error.
`app.R` currently sources, in order: `constants.R`, `viz_design.R`, `utils.R`, `themes_master.R`, `methodology_assets.R`, `methodology.R`, `excel_plots.R`, `mod_theme.R`, `app_ui.R`, `app_server.R`.

`R/TMP.R` is a gitignored scratchpad that is never loaded — never suggest wiring it in.

---

## Shiny Patterns

```r
# Inside theme_server(): data for one theme at a time
api_data_r <- shiny::reactive({
  fetch_data(country_r(), theme = theme$id)
})

# Responsive plot width inside a module: clientData is not namespaced
output$plot_indicators <- ggiraph::renderGirafe({
  width_key <- paste0("output_", session$ns("plot_indicators"), "_width")
  plot_indicator_bars_three_groups(
    data = extract_data_for_plot(df_ind_unified()),
    subcategory = selected_sector_r(),
    country_code = country_r(),
    plot_width_px = session$clientData[[width_key]] %||% PLOT_MIN_WIDTH_PX
  )
})
```

Read the width reactively only when the output has a fixed height (`plot_indicators`, the Distribution 2 charts `lanes_plot_<k>`). For one with `height = NULL` (`plot_distribution`), use `shiny::isolate(session$clientData[[width_key]])`: `withSpinner()` swaps it for a placeholder while it redraws, which changes its width, so a reactive read redraws forever.

---

## Design System (`R/viz_design.R`)

When working on visualisations, use the helpers from `viz_design.R`:

```r
# Apply canonical theme
my_plot + cpf_theme(base_size = 12)

# Get a diverging palette for percentile scores
pal <- palette_diverging(n = 7)  # returns vector of n hex codes

# Get a sequential palette for a single sector
pal <- palette_sequential("Agriculture", n = 5)

# Get accessible categorical colours
pal <- palette_categorical(n = 4)

# Preview any palette
show_cpf_palette(pal)

# Add sector fill scale directly
my_plot + cpf_scale_fill_sectors()
```

---

## API & Data

- The CPF API base URL comes from `get_cpf_base_url()`, which reads `CPF_USE_DEV_API` (prod by default). Off prod, `is_dev_api()` makes `app_ui()` show the `DEV — test data` badge.
- Branch from `DEV` and open PRs into `DEV`; the DEV Connect content (`CPF_USE_DEV_API=true`) tracks `DEV`, the PROD content tracks `main`. Promotion is a PR `DEV` → `main`, after the DEV app has been checked.
- Every data call names a theme: `fetch_cpf_api_data(country_code, theme)`, `get_indicators_master(theme)`. Display order always comes from `/indicators` (`themes_master`), never from `/get_data` row order.
- The Distribution sub-tab reads `peer_values` from the same `/get_data` response (`prep_peer_distribution()` → `plot_peer_distribution()`): no second request. Its mean markers and table values are the API's `group_mean_*` values — never recompute a mean from the peer values.
- `plot_peer_distribution()` is laid out in pixels (fixed `panel.widths` / `panel.heights`): keep the layout constants at the top of the function and `height_svg` in step. Indicators are grouped by sub-topic: consecutive rows with one `sub_category` share a heading (the name in capitals over a dark rule), and the panel under a heading is `group_px` taller. The y scale is therefore free per panel, pinned to `0` and the panel's height by a `geom_blank()` layer; draw nothing outside that range. Its "Highlight peers" control works through CSS (`distribution_highlight_css()` in `R/app_ui.R`, matching each dot's `data-membership`); do not read `input$highlight` in the chart's render function, which would redraw it on every pick. The control and the chart's legend (`distribution_legend_ui()` in `R/mod_theme.R`) are in the sidebar, so the CSS is scoped to `.highlight-scope`, the class on `theme_ui()`'s `sidebarLayout()` row: keep that scope around both, one per theme. A mark added to the chart needs a row in the legend; `.peer_means()` gives both the three means' labels and fills.
- The Distribution chart can show one sub-topic or one indicator alone, with taller strips: `plot_peer_distribution(focus = "group:<indicator_short>")` or `"indicator:<indicator_short>"`. Its buttons are `ggiraph` marks that carry `data-focus`, not Shiny inputs: `distribution_focus_js()` in `R/app_ui.R` sends the value of a click, or of Enter or Space on a focused button, to the theme's `focus` input, whose id it derives from the chart's id, and `theme_server()` keeps it in `focus_r`, reset on a topic change. A sub-topic's button lists all of its indicators (`group:<id>,<id>`), so the choice holds for a country that lacks the first. Only a button's circle takes the keyboard's focus (`tabindex`, `role`, `aria-label`, the label in plain text). Keep those observers on inputs only (lazy fetching), give a button a tooltip and no `data_id`, and do not use ggiraph's `onclick` aesthetic, which turns straight quotes into typographic ones. Cut a header's text by its measured width (`text_px()`), not by a character count.
- The Distribution 2 sub-tab (`distribution2`) reads the same `prep_peer_distribution()` output: one card per indicator of the topic, each an HTML header above `plot_peer_lanes()`, a chart of labelled lanes (Selected country, Region peers, Region mean, Income-group peers, Income-group mean, World mean; four without an income group) laid out in pixels. `.peer_lanes()` gives the lanes and the chart's height (318px, or 220px), for both the chart's `height_svg` and its `girafeOutput()`: change a lane's height there only. The charts are slot outputs, `lanes_plot_1` to `lanes_plot_N` for the theme's N indicators, registered once in `theme_server()`; slot *k* draws the topic's *k*-th indicator and one past the last `req()`s silently. The legend row is `peer_lanes_legend_ui()`. Each card's header carries, after the name and the year, a ✓ or ✗ per mean followed by the mean's triangle (`peer_verdict_marks_ui()`, HTML in the header, not marks in the chart), and the sidebar explains them (`peer_verdict_legend_ui()`, `output$lanes_verdict_legend`). Whether the country does better is `.peer_verdict()`, and the marks, colours and wording are `.peer_verdicts()`, both in `R/excel_plots.R` and both read by the Distribution chart too: never write that comparison a second time. Never give the lane dots `data-membership`: the Distribution view's highlight CSS would recolour them, since `.highlight-scope` holds the whole theme. In `testServer()` the module id is `proxy1`: build expected output ids with `session$ns()`.
- Authentication uses the `CONNECT_API_KEY` environment variable.
- Percentile scores: `higher_is_better` → mapped to `[0, 1]`; `lower_is_better` → `[0, −1]`. See `transform_percentile_by_polarity()`.

---

## Do Not Suggest

- `library()` / `require()` inside `R/*.R` files.
- Bare (un-namespaced) function calls from imported packages in package source.
- Manual edits to `NAMESPACE` or `man/*.Rd` files.
- Hardcoded hex colour strings or colour names in `R/` outside `viz_design.R` — in plot functions use `cpf_palette`, in CSS `var(--cpf-<token>)`.
- `attach()`, `<<-`, or global variable mutation.
- `setwd()` anywhere in the codebase.
- A new file under `R/` without a corresponding `source()` line in `app.R` (see *Loading model*).
- Code inside `R/_disable_autoload.R` — it is a marker file, not a module.
- Bare `rsconnect::writeManifest()` — this project needs `writeManifest(dependencyResolution = "library")`, because `renv.lock` has drifted from the installed library and plain `writeManifest()` aborts.
- Hard-coded sector or theme names in app code — they come from `themes_master`.
- `devtools::test()` / `load_all()` for running tests — they source the gitignored `R/TMP.R`; use `testthat::test_dir('tests/testthat')`.
- Adding secrets-bearing files (`.Renviron`, `.env`) to the deployment bundle. `rsconnect` reads `.rscignore`, **not** `.gitignore`; both are already listed in `.rscignore` and must stay there.
