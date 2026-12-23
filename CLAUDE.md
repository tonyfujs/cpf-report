# CLAUDE.md — PlanetDiagnosticsApp

This file gives Claude Code the context it needs to work effectively in this repository.

For how this repo relates to `cpf-api`, `cpf-data360-sync` and `cpf-indicator-selection` —
the cross-repo contracts, diagrams and change-propagation rules — see
[README.md → System architecture](README.md#system-architecture), which is the source of
truth for anything spanning more than one repository.

---

## Project Overview

**PlanetDiagnosticsApp** is an R package that powers a Shiny web application for the World Bank's Systematic Country Diagnostic (SCD). It visualises each **theme**'s indicators (Planet today, Infrastructure next) for a selected country, comparing performance against income-group and regional peer benchmarks. Each theme is a tab with the same views, built from that theme's own indicator list — see [specs/2026-09-25-multi-theme-design.md](specs/2026-09-25-multi-theme-design.md).

**Naming:** the UI says *pillar* and *topic*; the code and API say *theme* and *sector*. Only user-visible text uses "topic" — ids, CSS classes, function names and the API's `sector` field keep "sector". The `cpf_*` / `CPF_*` names (code, env vars, `cpf-api`, `cpf-methodology`) also stay: only the app's title and prose say SCD.

All data comes from the internal CPF REST **API v2** — indicator values, percentile ranks, and the master lists of countries, regions, income groups, themes and indicators. Posit Connect pins are no longer used.

**Author**: Jules W-G (`jwalzergoldfeld@worldbank.org`)
**Deployed on**: Posit Connect (World Bank internal)

---

## Tech Stack

| Layer | Technology |
|-------|-----------|
| Language | R (`Depends: >= 4.1.0`; `renv.lock` targets 4.4.1) |
| Web framework | `shiny`, `shinyjs` (drawer + tab control), `shinycssloaders` (spinners) |
| HTTP / API | `httr2` (every API call), `jsonlite` |
| Data manipulation | `dplyr`, `tidyr`, `stringr`, `tibble`, `forcats` |
| Static plots | `ggplot2`, `scales` (one plot per sector panel) |
| Interactive plots | `ggiraph` (hover tooltips on the indicator chart) |
| Tables | `DT` |
| Dependency management | `renv` |
| Documentation | `roxygen2` |

---

## Repository Layout

```
cpf-report/
├── R/
│   ├── constants.R        # PLOT_MIN_WIDTH_PX, Data360 URL, ISO3 remaps, FALLBACK_THEME
│   ├── utils.R            # API clients, data prep/transform, summary helpers (largest file)
│   ├── themes_master.R    # Theme registry + load_app_masters(): startup reference data
│   ├── excel_plots.R      # Plot and table renderers
│   ├── viz_design.R       # Design system: palettes, theme, colour helpers
│   ├── methodology.R      # Contextual-help bundle: fetch, cache, fallback, UI helpers
│   ├── methodology_assets.R # CSS + JS for the tooltip/popover layer
│   ├── mod_theme.R        # One theme's dashboard as a Shiny module: sidebar, sub-tabs, drawer
│   ├── app_ui.R           # Page shell: inline CSS, header (title + country), one tab per theme
│   ├── app_server.R       # Country reactive + one theme_server() per theme
│   ├── run_app.R          # run_app() helper
│   ├── _disable_autoload.R # Stops Shiny auto-sourcing R/ — see "Loading model" below
│   └── TMP.R              # gitignored scratchpad — never loaded; source it by hand
├── inst/
│   └── methodology-context.json  # Committed fallback snapshot of the context bundle
├── tests/testthat/        # testthat suite — fixtures only, no network
├── specs/                 # Design specs and implementation plans (not bundled)
├── methodology-source/    # Seed for the separate cpf-methodology repo — see its README
├── app.R                  # Entry point: sources each R/ file explicitly, no package install
├── .rscignore             # rsconnect bundle exclusions — keeps .Renviron/.env out
├── .github/
│   └── copilot-instructions.md   # Parallel style guide for Copilot — keep in sync
├── DESCRIPTION            # Package metadata and declared imports
├── NAMESPACE              # roxygen2-generated (do not edit)
├── man/                   # roxygen2-generated .Rd files (do not edit)
├── renv.lock              # Locked dependency versions
└── manifest.json          # Posit Connect deployment manifest
```

`docs/` and `inputs/` are gitignored working directories, not part of the app.

---

## Architecture & Data Flow

Every request is an `httr2` call carrying `Authorization: Key <CONNECT_API_KEY>`.

**At startup** (`load_app_masters()`, called by `app.R` and `run_app()`):

| Call | Endpoint | Used for |
|------|----------|----------|
| `read_countries_api()` | `/countries` | The country dropdown in the header, and the income group and region shown under it |
| `get_regions_master()` | `/regions` | Telling region bars apart from income-group bars (colouring) |
| `get_income_groups()` | `/income_groups` | Income bars HIC → UMC → LMC → LIC, dropping `INX` |
| `load_themes_master()` → `get_themes()` | `/themes` | The theme tabs, in order. A 404 (the API predates themes) falls back to Planet only |
| `load_themes_master()` → `get_indicators_master(theme)` | `/indicators?theme=<id>` | Each theme's sectors, sub-categories and display order; Data360 links |
| `load_methodology_context()` | `${CPF_METHODOLOGY_URL}/index.html` | Contextual help, embedded in the page; falls back to `inst/methodology-context.json` |

**Per theme and country** — each theme's `theme_server()` makes one `/get_data?country=<ISO3>&theme=<id>` call, and only while its tab is shown. It supplies *both* income-group and region benchmarks:

```
fetch_cpf_api_data(country_code, theme)
   └─► list($values, $percentile_rank, $percentile_rank_sector_mean, $distance, $peer_values, $theme)
            │
   ┌────────┴──────────────────────────────────┐
   ▼                                           ▼
prep_bar_input_country_vs_groups()   prep_indicator_wide_merged_three_groups()
  (once per sector in the theme)               │  + apply_*_ordering() from themes_master
   │                          ┌────────────────┴────────────────┐
   ▼                          ▼                                 ▼
plot_bar_chart_comparison  extract_data_for_plot()     extract_data_for_table()
  _against_groups()           ▼                                 ▼
   │                   plot_indicator_bars_       render_indicator_table_
   ▼                     three_groups()             three_groups()
output$sector_plot_<i>        ▼                                 ▼
  (renderPlot, one per  output$plot_indicators          output$table_indicators
   sector panel)           (renderGirafe)                   (renderDT)
```

The same response also carries `$peer_values`, every country's value at the selected country's reference year. The Distribution and Distribution 2 views read it — no second request:

```
theme_data_r()$peer_values + $values (group and world means)
   └─► prep_peer_distribution()  + apply_*_ordering() from themes_master
          ├─► plot_peer_distribution() ─► output$plot_distribution (renderGirafe)
          └─► one indicator each: plot_peer_lanes() ─► output$lanes_plot_<k> (renderGirafe)
```

An API that predates `peer_values` makes `prep_peer_distribution()` return `NULL`, and both views show "Peer distributions need a newer version of the API."

The v1 `env = "dev" | "prod"` argument is gone — the endpoint is chosen by `get_cpf_base_url()` from the `CPF_USE_DEV_API` env var, and every call logs which endpoint it hit.

### UI shape

- **Header**, one row: on the left the country `selectInput("iso")`, shared by every theme, and the country's income group and region (`output$country_groups`, from `masters$countries`); on the right the title "Systematic Country Diagnostic", which is also the browser-tab title.
- **Theme tabs** (`tabsetPanel(id = "theme")`): one tab per theme in `themes_master`, each holding `theme_ui()`:
  - **Sub-tab "Topics"** (`sectors`): the grid title, then one panel per sector in a two-column CSS grid — each its own `plotOutput` with a "View indicators →" button — then the footnotes and a legend of every bar colour (`renderUI`). The narrative summary (`renderUI`) heads the sidebar. The default sub-tab, unless the theme has a single sector.
  - **Sub-tab "Indicators"** (`indicators`): the interactive `girafe` chart for the sector chosen in the sidebar. A theme with a single sector opens here: one panel would add nothing.
  - **Sub-tab "Distribution"** (`distribution`): for the same sector, one panel per indicator on the indicator's own value axis, grouped by sub-topic: each sub-topic's name stands once, in capitals over a dark rule, above its first indicator (no such heading when the topic has a single sub-topic). Every regional and income-group peer is one grey dot on a single strip and the selected country a red diamond. Triangles under the strip mark the region, income-group and world means; a table beside it gives each mean's value, how many countries it covers, and a ✓ or ✗ for whether the country does better. On this view the sidebar holds, under the topic selector, a "Highlight peers" control (`output$peer_highlight`), which colours one group through CSS alone, without redrawing, and the chart's legend (`output$distribution_legend`); the chart itself carries only one key line, under it. A round button at the end of each sub-topic's heading and of each indicator's header shows that sub-topic or that indicator alone, with taller strips; "Show all indicators" brings the others back, and so does a topic change. Added beside the other two views for comparison — see [specs/2026-12-16-peer-distribution-design.md](specs/2026-12-16-peer-distribution-design.md) and its redesign, [specs/2026-12-18-peer-distribution-redesign.md](specs/2026-12-18-peer-distribution-redesign.md). The sidebar's topic selector shows on both this and the Indicators view.
  - **Sub-tab "Distribution 2"** (`distribution2`): the same peers, one card per indicator of the sidebar's topic, and the page scrolls. A legend row on top (`output$lanes_legend`) names the country, its region and its income group. Each card (`output$lanes_cards`) is an HTML header above its own chart. The header gives the name and the year, then one pair per mean the API gives — a ✓ or ✗ for whether the country does better, followed by that mean's triangle — then the full name. The chart has six labelled lanes: Selected country, Region peers, Region mean, Income-group peers, Income-group mean, World mean (four lanes for a country without an income group). Peers form a beeswarm in their group's colour, and a country in both groups has a dot in both peer lanes; the country and each mean carry their value beside the mark. Sub-topic headings follow the Distribution view's rule. On this view the sidebar holds, under the topic selector, a legend of the header's marks (`output$lanes_verdict_legend`). Added beside the Distribution view for comparison — see [specs/2026-12-22-distribution-2-design.md](specs/2026-12-22-distribution-2-design.md).
  - **Data drawer**: a slide-out panel holding the raw-values `DT` table, toggled via `shinyjs::addClass` / `removeClass`; one per theme, inside the theme's tab.

### Contextual help

Methodology prose lives in a **separate repository** (`cpf-methodology`, seeded from
`methodology-source/`). Rendering it produces the standalone document with a bundle of
`{key, title, anchor, short, html}` entries embedded in the page itself — Connect does not serve
sidecar files beside a deployed Quarto document, so a standalone `context.json` is unreachable.
`load_methodology_context()` fetches that bundle once at startup and caches it in a process-level
environment; `methodology_context_tags()` injects it into the page as inert JSON plus a small
vanilla-JS layer.

**The app never parses prose.** Its contract is the set of `key` values listed in
`CPF_CONTEXT_KEYS` and mirrored in that repository's `scripts/validate_context.py`. Rewriting a
paragraph cannot break the app; renaming or deleting a key can, and fails that repository's CI.
A fetched bundle is accepted only when it is well formed and carries every key in
`CPF_CONTEXT_KEYS`; otherwise the app keeps the committed snapshot, so a stale or partial
methodology deployment degrades to older prose rather than removing markers.

Three tiers of disclosure:

| Tier | Trigger | Shows |
|------|---------|-------|
| 1 | Hover or keyboard focus on a `ctx-info` marker (or a `ctx-annotation` span) | The entry's one-sentence `short` |
| 2 | Click, Enter or Space on a `ctx-info` marker | The full rendered `html`, plus a deep link to the document's section anchor |
| 3 | "Read the full methodology" link | The standalone document on Posit Connect |

Place markers with `ctx_info(key, label)`, index them per view with `ctx_term_list(keys, labels)`,
and annotate a value inside a `DT` cell with `ctx_annotation(key, text)`, which returns an
HTML string. All three render only the label or text when a key is absent, so a retired key
degrades to a missing marker.

**Do not put methodology text in the `girafe` bar tooltips.** Those are reserved for the plotted
value, which is what hovering a bar is for. The contextual layer attaches only to explicit
affordances.

Popover bodies are rebuilt client-side from an allowlist (`SAFE_TAGS` in
`R/methodology_assets.R`: paragraphs, emphasis, inline code, links, lists) before they are
shown; the methodology repo's `validate_context.py` enforces the same list at build time. Keep
the two identical.

---

## Core Functions

### `R/utils.R` — API clients

All share the arguments `base_url = get_cpf_base_url()`, `api_key = Sys.getenv("CONNECT_API_KEY")`, `auth_scheme = c("Key", "Bearer")`, `timeout_sec = 20`. Each call is tried twice: the second attempt follows an HTTP 429/503 and also a timeout or failed connection (`retry_on_failure = TRUE`), so an API that hangs fails after about 42 s, not 20.

| Function | Endpoint | Returns |
|----------|----------|---------|
| `fetch_cpf_api_data(country_code, theme = "planet", ...)` | `/get_data?country=&theme=` | list with `$values`, `$percentile_rank`, `$percentile_rank_sector_mean`, `$distance`, `$peer_values` (absent from an older API), `$theme`; errors if the echoed theme differs (a missing echo is accepted only for `planet`) |
| `get_themes()` | `/themes` | `theme_id`, `theme_name`, `order`; `NULL` when the API predates themes |
| `get_indicators_master(theme = NULL)` | `/indicators?theme=` | one theme's indicator list, in list order |
| `read_countries_api()` | `/countries` | `country_code`, `country_name`, `region_code`, `region`, `income_group_code`, `income_group` |
| `get_regions_master()` | `/regions` | `region_id`, `region_name` |
| `get_income_groups()` | `/income_groups` | `income_group_id`, `income_group_name` |
| `get_cpf_base_url(use_dev)` | — | base URL; reads `CPF_USE_DEV_API`, defaults to **prod** |
| `is_dev_api()` | — | `TRUE` when `CPF_USE_DEV_API` is true/1/yes or `CPF_API_URL` is set; `app_ui()` then shows the DEV badge |

The new and changed clients go through the internal `cpf_api_get(path, query)`; httr2 raises classed conditions (`httr2_http_404`) on HTTP errors, so catch by class.

### `R/utils.R` — data prep and transform

| Function | Purpose |
|----------|---------|
| `prep_bar_input_country_vs_groups()` | One sector → one row per bar (income groups, region, country). Picks the country bar's fill from `performance_tier`. |
| `prep_indicator_wide_merged_three_groups()` | Unified wide table carrying **both** raw values and percentile ranks for country / income group / region |
| `prep_indicator_wide_from_tables()` | Older single-group variant (country vs one group). Still exported; the app no longer calls it. |
| `prep_peer_distribution()` | One sector → the Distribution view's input: `indicators`, `dots` (one row per peer country and indicator, with its `membership`: `region`, `income_group` or `both`) and `means` (the API's region, income-group and world means, each with `n`, the number of countries behind it). `NULL` when the response has no `peer_values` |
| `extract_data_for_plot()` / `extract_data_for_table()` | Split the unified table into plot input (percentiles) and table input (raw values), preserving indicator order |
| `transform_percentile_by_polarity()` | `higher_is_better` → percentile, in [0,1]; `lower_is_better` → percentile − 1, in [−1,0] |
| `iso3_to_tables_api_code()` | Applies `COUNTRY_CODE_TO_TABLES_API` (ROU→ROM, COD→ZAR, AND→ADO, IMN→IMY, TLS→TMP) |
| `available_groups_from_api()` | Group codes present as `mean_pr_*` columns in `$percentile_rank` |
| `get_income_code_from_api()` | The country's income group, read from `$percentile_rank_sector_mean` |
| `apply_indicator_ordering(data, indicator_order)` / `apply_subcategory_ordering(data, subcategory_order)` | Order one sector's rows / facets by the theme's list order (vectors from `themes_master`); unlisted items go last |
| `compute_sector_outperformance()` / `format_sector_summary_html()` | Build the sidebar's natural-language summary |

### `R/themes_master.R`

| Function | Purpose |
|----------|---------|
| `build_themes_master(themes, indicators_by_theme)` | Pure: theme list + per-theme indicator lists → registry keyed by theme id, in tab order (`id`, `name`, `sectors`, `sub_categories`, `indicators`, `indicator_ids`) |
| `load_themes_master()` | The same from the API; a single Planet theme when `/themes` is missing |
| `load_app_masters()` | Everything loaded once at startup: `countries`, `regions_master`, `income_group_codes`, `themes_master` |

### `R/mod_theme.R`

| Function | Purpose |
|----------|---------|
| `theme_ui(id, theme)` | One theme's sidebar, Topics / Indicators / Distribution / Distribution 2 sub-tabs and data drawer |
| `theme_server(id, theme, country_r, countries, regions_master, income_group_codes, fetch_data)` | Its reactive pipeline; `fetch_data` defaults to `fetch_cpf_api_data` and is replaced in tests |
| `sector_grid_ui(ns, sectors)` | The sector panels; ids use the sector's position because names are free text |
| `distribution_legend_ui(country_name, has_income_group)` | The Distribution view's legend, for the sidebar: one row per mark of the chart, as inline SVG in the palette's colours |
| `peer_lanes_legend_ui(country_name, region_name, income_group_name, has_income_group)` | The Distribution 2 view's legend row, above its cards: one entry per lane, its mark drawn as the chart draws it, named after the country's own groups; internal |
| `peer_verdict_marks_ui(indicator, means, country_name, has_income_group)` | One Distribution 2 card's marks, for its header: per mean, a ✓, ✗ or `=` and the mean's triangle, each pair with both values in its `title`; `NULL` without a country value or a mean; internal |
| `peer_verdict_legend_ui(country_name, has_income_group)` | The sidebar's legend for those marks: what ✓ and ✗ mean, and one row per triangle; internal |

### `R/excel_plots.R`

| Function | Returns | Shape |
|----------|---------|-------|
| `plot_bar_chart_comparison_against_groups()` | ggplot | One bar per group; values in [0,1]; limits adaptive via `y_min` / `y_max` |
| `plot_indicator_bars_three_groups()` | `girafe` when `interactive = TRUE` (default), else ggplot | Three dodged bars per indicator, faceted by `sub_category`; values in [−1,1], scaled to [−100,100] for display |
| `plot_peer_distribution()` | `girafe` when `interactive = TRUE` (default), else ggplot | One panel per indicator on its own value axis, laid out in pixels: one dot strip, mean markers under it, a table of values beside it. Each peer dot carries `data-membership` for the highlight; each mean marker a tooltip and no `data_id`. Consecutive rows of `data$indicators` with one `sub_category` form a group, headed once by the sub-topic's name. Height grows with the number of indicators (137px each) and of headings (26px each). `focus` (`"group:<indicator_short>"` or `"indicator:<indicator_short>"`) draws one sub-topic or one indicator alone, with strips of 110px instead of 38px (209px an indicator). A group may list several indicators, separated by commas; the sub-topic shows as long as the data has one of them. In the interactive chart a button on each heading and each header carries the `focus` it asks for in `data-focus` |
| `plot_peer_lanes()` | `girafe` when `interactive = TRUE` (default), else ggplot | One indicator of the Distribution 2 view, from `prep_peer_distribution()`'s list filtered to it: one labelled lane per group on the indicator's own value axis, laid out in pixels. Lanes and height come from the internal `.peer_lanes(has_income_group)`: 318px, or 220px without the income-group lanes. Gridlines about one per 120px. Peer dots carry `data_id = country_code` (hovering a country marks both of its dots) and no `data-membership`; means carry a tooltip and no `data_id` |
| `render_indicator_table_three_groups()` | `DT::datatable` | Raw indicator values for the data drawer; internal |

`plot_indicator_bars_country_vs_single_group()` no longer exists.

### `R/viz_design.R`

Single source of truth for colour and theme, in the charts and in the page CSS — see the file header for the full API. Exports `cpf_palette`, `cpf_subcategory_colors`, `cpf_theme()`, `cpf_scale_fill_sectors()`, `cpf_scale_color_sectors()`, `palette_diverging()`, `palette_sequential()`, `palette_categorical()`, `palette_income_groups()`, `sector_color()`, `adjust_lightness()`, `contrast_ratio()`, `show_cpf_palette()`. The internal `cpf_palette_css_vars()` writes every token as a CSS custom property (`wb_blue_dark` → `--cpf-wb-blue-dark`), which `app_ui()` puts first in `<head>`.

---

## Colour & Design Conventions

### Country bar — performance-tiered

The country bar's red encodes how the country ranks against its peers. `prep_bar_input_country_vs_groups()` reads the tier from `$percentile_rank_sector_mean$country_relative_performance` and picks:

| Tier | Token | Hex |
|------|-------|-----|
| Beat both income group and region | `cpf_palette$country_beat_both` | `#f1959bff` (lightest) |
| Beat one of the two | `cpf_palette$country_beat_one` | `#ea4c46ff` |
| Beat neither | `cpf_palette$country_beat_none` | `#a32c1fff` (darkest) |
| Tier unknown (fallback) | `cpf_palette$country` | `#a32c1fff` |

### Other role colours

| Role | Token | Hex |
|------|-------|-----|
| Income-group benchmark | `cpf_palette$income_group` | `#5DA5DA` |
| Region benchmark | `cpf_palette$region` | `#BFBD3Bff` (yellow) |
| Peer country, Distribution view | `cpf_palette$peer` | `#9E9E9E` (grey) |
| Highlighted peer in both the region and the income group | `cpf_palette$peer_both` | `#7B5EA7` (purple) |
| Unknown subcategory | `cpf_palette$fallback` | `#A0CBE8` |

Income-group bars use `cpf_palette$income_group` in every theme and sector. The per-sector tokens (`cpf_palette$agriculture` …) and `cpf_subcategory_colors` only feed the exported scale helpers. Never key a colour by sector name: sector names differ per theme.

The palette also holds the page's own colours: `white` and `black`, and the contextual-help layer's `slate_mid`, `slate_dark`, `text_body`, `code_background`, `rule_light` and `link_on_dark`. Changing a value in `cpf_palette` restyles every tab: the charts, the page CSS and the popovers.

### Rules

- Source every colour from `cpf_palette` / `cpf_subcategory_colors` — never hardcode a hex literal or a colour name in `R/`, outside `R/viz_design.R`. In CSS (`app_ui()`, `CTX_CSS`), write `var(--cpf-<token>)`, and a tint as `color-mix(in srgb, var(--cpf-<token>) 20%, transparent)`; only black shadows stay `rgba(0, 0, 0, a)`. A colour the palette lacks gets a token first. `tests/testthat/test-palette.R` enforces all of this, and that every `var(--cpf-…)` names a token.
- Prefer `cpf_theme()` over ad-hoc `theme()` calls.
- Bars with `abs(value) < 0.03` are drawn at 0.03 **in the bar's own direction** (sign preserved) but labelled with the true value.
- Neither plot family has a fixed y-axis any more. The indicator plot scales values ×100 and picks adaptive limits inside `[−100, 100]`, always spanning zero and never narrower than 40 units. Each theme's sector panels share x-limits `[0, max × 1.2]` (at least 0.3, capped at 1), computed in `theme_server()` across all of that theme's panels, and every panel shows its y-axis labels, so bar lengths compare across panels. Left unset, `plot_bar_chart_comparison_against_groups()` falls back to its own adaptive range.
- `show_cpf_palette()` previews a palette before you commit it.

---

## Development Workflow

```bash
# 1. Restore dependencies
Rscript -e "renv::restore()"

# 2. Regenerate docs after changing roxygen comments
Rscript -e "devtools::document()"

# 3. Run the app — sources R/ directly, no package install
Rscript -e "shiny::runApp('app.R')"

# 4. Run the tests — fixtures only, no network, no API key
Rscript --vanilla -e "testthat::test_dir('tests/testthat')"
```

`app.R` is what Posit Connect runs and the path to test against. `run_app()` is the package-install path; like `app.R`, it loads everything through `load_app_masters()`. Run the tests with `testthat::test_dir()`, not `devtools::test()`, which sources the gitignored `R/TMP.R`.

### Loading model

`R/_disable_autoload.R` turns off Shiny's `loadSupport()`, which otherwise sources **every**
`.R` file in `R/` before `app.R` runs — including the gitignored `R/TMP.R` scratchpad, whose
stale calls crashed startup.

**`app.R`'s `source()` list is therefore the single source of truth. Add a `source()` line for
every new `R/` file, or it will be silently missing at runtime.** It currently loads, in order: `constants.R`, `viz_design.R`, `utils.R`, `themes_master.R`, `methodology_assets.R`, `methodology.R`, `excel_plots.R`, `mod_theme.R`, `app_ui.R`, `app_server.R`.
`run_app.R` is deliberately excluded (`app.R` calls `shiny::shinyApp()` directly), as is
`TMP.R`.

Shiny still attaches itself when the app runs — `loadSupport()` runs `require(shiny)` *before* it checks for the guard file — but the tests do not attach it, so a bare `tags` / `HTML` call fails there. Namespace everything as `shiny::`.

### Environment variables

| Variable | Required | Purpose |
|----------|----------|---------|
| `CONNECT_API_KEY` | yes | Sent as `Authorization: Key <…>` on every API call |
| `CPF_USE_DEV_API` | no | `"true"` / `"1"` / `"yes"` → dev endpoint; anything else (the default) → prod; dev also shows the `DEV — test data` badge in the header |
| `CPF_API_URL` | no | Overrides both endpoints, e.g. `http://127.0.0.1:8000` for a local cpf-api; also shows the DEV badge |
| `CPF_METHODOLOGY_URL` | no | Base URL of the published methodology; defaults to the Connect vanity URL |

Read locally from `.Renviron` / `.env`.

### Environments and branches

Two git-backed Posit Connect contents run this app (see the spec's "Environments" section):

| Content | Tracks | Set on the content | Reads |
|---------|--------|--------------------|-------|
| DEV | `DEV` | `CPF_USE_DEV_API=true` | `dev-cpf-api` (the `dev_*` pins); the header shows the `DEV — test data` badge |
| PROD | `main` | `CPF_USE_DEV_API` unset | `cpf-api`; no badge |

`is_dev_api()` in `R/utils.R` decides the badge: `TRUE` when `CPF_USE_DEV_API` is true/1/yes or `CPF_API_URL` is set.

Branch from `DEV` and open the PR into `DEV` (CI green); Connect redeploys the DEV content, and the change is checked there. Promote with a PR `DEV` → `main`, which redeploys PROD. Never deploy PROD before the DEV app has been checked. Hotfixes branch from `main`, PR into `main`, then `main` is merged back into `DEV`. `manifest.json` is regenerated on the feature branch and travels with the PRs.

---

## Coding Conventions

- **Tidyverse style**: pipe-based (`|>` or `%>%`), no loops where vectorised alternatives exist.
- **Explicit namespacing**: prefer `dplyr::mutate()` over bare `mutate()` in package code.
- **Roxygen2 docs** on every exported function: `@param`, `@return`, `@examples`, `@export`.
- **`@examples` must be runnable** without a live API — use `tibble::tibble(...)` mock data, or wrap API calls in `\dontrun{}`.
- After adding or changing a function signature, run `devtools::document()`.
- Increment `DESCRIPTION` `Version:` following semver for any meaningful change (currently `0.5.0`).

---

## Adding New Visualisations

1. Plot logic goes in `R/excel_plots.R`; theme and palette helpers in `R/viz_design.R`.
2. Build on `cpf_theme()` and source colours from `cpf_palette` / `cpf_subcategory_colors`.
3. Wire it into `theme_server()` in `R/mod_theme.R` with the renderer matching the return type: `shiny::renderPlot()` for ggplot, `ggiraph::renderGirafe()` for `girafe`, `DT::renderDT()` for datatables.
4. Add the matching output to `theme_ui()`, namespaced with `ns()`, inside the theme's tab (`plotOutput()` / `ggiraph::girafeOutput()` / `DT::DTOutput()`), wrapped in `shinycssloaders::withSpinner()` if it waits on the API.
5. Regenerate docs: `devtools::document()`.

---

## Common Pitfalls

- **Lazy fetching depends on layout.** A theme calls `/get_data` only once its tab is shown, because Shiny suspends hidden outputs. An output placed outside the theme's tab that reads the theme's data, an `observe()` that reads the data reactive, or `outputOptions(suspendWhenHidden = FALSE)` makes every theme fetch at page load.
- **`session$clientData` is not namespaced.** Inside a module, read an output's width as `session$clientData[[paste0("output_", session$ns(id), "_width")]]`. `shinyjs` does the opposite: it namespaces ids itself, so pass the bare id.
- **`testServer()` renders every output**, hidden or not, and `update*()` calls do nothing there. It cannot show that fetching is lazy — check the request log by hand — and a test of an `update*()` call must replace it with `testthat::local_mocked_bindings(..., .package = "shiny")`. Its module id is `proxy1`, not the theme id: build an expected output id with `session$ns()`.
- **The Distribution chart is laid out in pixels.** In `plot_peer_distribution()` both scales run in pixels and the panels have fixed sizes (`panel.widths`, `panel.heights`), so every position is a screen distance for the given `plot_width_px`. The layout constants at the top of the function must agree with each other and with `height_svg` (`top_px`, the panels, the gaps between them, `bottom_px`). Nothing in the plot stretches to absorb a mismatch: changing one of them alone clips the chart or leaves a gap. The panels differ in height — one that opens a sub-topic's group is `group_px` taller, for the heading — so the y scale is free per panel and a `geom_blank()` layer pins each one to `0` and the panel's own height (`y_ends`). Draw nothing above a panel's height or below 0: with free scales it would stretch that panel's scale, and a unit would no longer be a pixel there. The panel headers are drawn inside the panels for the same reason — a facet strip's height is a font metric, not a constant. The table's last column is sized from its longest value, so the table is wider than 276px when a value is long. A mean's count, `(n=46)`, is a text of its own that starts 4px after the mean's name, by the name's measured width. An enlarged view (`focus`) changes one constant, `strip_px`; the other positions derive from it. A header's full name is cut to its measured width (`text_px()`, which asks `systemfonts` for the width in ggiraph's font), so the line stops short of the button that ends it: a character count was out by tens of pixels, and so is a width measured at 96 dpi, where each letter is rounded to a pixel.
- **The Distribution chart's buttons are marks in the SVG, not Shiny inputs.** `plot_peer_distribution()` draws them with `ggiraph` layers that carry `data-focus` (`extra_interactive_params`): the `focus` the button asks for, or `all`. The page's script (`distribution_focus_js()` in `R/app_ui.R`) listens for a click, and for Enter or Space on a focused button, and sends that value to the theme's `focus` input, whose id it derives from the chart's id, `<theme>-plot_distribution`: rename the output and the script must follow. `theme_server()` keeps the choice in `focus_r`, set by `input$focus` and reset to `NULL` by `input$sector`. Both observers read inputs only: one that read the theme's data would make every theme fetch at page load. A sub-topic's button lists all of the sub-topic's indicators (`group:<id>,<id>`), not the first alone: the choice outlives a country change, and the next country may lack that one. Give a button a `tooltip` and no `data_id`, or hovering it fades every dot. Only the button's circle takes the keyboard's focus: it carries `tabindex`, `role` and `aria-label`, also through `extra_interactive_params`, and the `aria-label` is plain text where the tooltip is HTML. The buttons are drawn from the top line down in each panel, which is the order the Tab key follows. After Enter or Space the script moves the focus to the first button of the redrawn chart: the focused one went with the old chart. Do not use ggiraph's `onclick` aesthetic: it turns the straight quotes of the script into typographic ones. ggiraph's full-screen view moves the SVG out of the output element, where the listener cannot tell which theme a click is for, so a CSS rule hides the buttons there.
- **The Distribution view's highlight is CSS, not a reactive.** `distribution_highlight_css()` in `R/app_ui.R` keys on the checked "Highlight peers" button with `:has()` and on each dot's `data-membership`. Reading `input$highlight` in `output$plot_distribution` would redraw the chart on every pick. The control is in the sidebar and the chart in the main panel, so the rules are scoped to `.highlight-scope`, the class `theme_ui()` puts on its `sidebarLayout()` row: the scope must hold both, and must stay one per theme, or one theme's choice colours another theme's chart. The rules set only `fill` and `fill-opacity`: a `stroke` there would hide ggiraph's hover outline. `output$peer_highlight` and `output$distribution_legend` depend on the country alone, so a topic change does not render them again and reset the choice.
- **The Distribution view's legend is in the sidebar, not in the chart.** `distribution_legend_ui()` in `R/mod_theme.R` draws it; `.peer_means()` in `R/excel_plots.R` gives both it and the chart the three means' labels and fills. A mark added to `plot_peer_distribution()` needs a row there. The chart's download and full-screen buttons show the chart without the sidebar, which is what the one key line under it is for.
- **The Distribution 2 cards' charts are slot outputs.** `theme_server()` registers `lanes_plot_1` to `lanes_plot_N` once, N being the number of the theme's indicators; slot *k* draws the *k*-th indicator of the topic shown, and a slot past the topic's last indicator `req()`s silently. `output$lanes_cards` puts only the slots it needs on the page, and an output not on the page never runs. Each card's `girafeOutput()` height and the chart's `height_svg` both come from `.peer_lanes()`: change a lane's height there, never in one of the two.
- **The Distribution 2 cards' ✓ and ✗ are HTML, not marks in the chart.** `peer_verdict_marks_ui()` builds them in the card's header, which `output$lanes_cards` renders; the charts (`lanes_plot_<k>`) do not draw them. The pairs sit in one inline-flex box (`.lanes-verdicts`), so a narrow header wraps around them and never splits them. A helper the legends and the marks share (`.legend_shape()`, `.legend_triangle()`, `.legend_glyph()`, `.legend_entry()`) is at file level in `R/mod_theme.R`.
- **The Distribution 2 chart's dots carry no `data-membership`.** The Distribution view's highlight CSS matches that attribute anywhere in `.highlight-scope`, which holds the whole theme, this view included: the attribute would let the "Highlight peers" choice recolour these dots.
- **An output without a fixed height must not depend on its own width.** `output$plot_distribution` reads its width inside `shiny::isolate()`. Its `girafeOutput()` has `height = NULL`, so `withSpinner()` swaps it for a 400px placeholder while it redraws; a scrollbar then appears or disappears, the width changes by a few pixels, and a reactive width read starts the next redraw — an endless loop. `rescale = TRUE` fits the chart to later widths. The Indicators output and the Distribution 2 charts can read their width reactively only because their height is fixed (600px; `.peer_lanes()`).
- **The app draws the API's means, it does not compute them.** The mean markers and the table values in the Distribution view come from `$values` (`group_mean_region`, `group_mean_income_group`, `group_mean_world`), not from averaging `$peer_values`. The app only counts the countries behind each mean and compares the country's value with it. That comparison is `.peer_verdict()` in `R/excel_plots.R`, and `.peer_verdicts()` gives each verdict's mark, colour and wording. The Distribution chart, its legends and the Distribution 2 cards all read the two: a second copy of the rule would let the tabs disagree.
- **`income_group_code` / `region_code` columns** must be present before calling `plot_indicator_bars_three_groups()` — it builds legend labels from them. `prep_indicator_wide_merged_three_groups()` → `extract_data_for_plot()` supplies them.
- **`regions_master` is matched on `region_id`**, not `region_code`. A data frame lacking `region_id` silently disables region colouring instead of erroring.
- **`DESCRIPTION` Imports drift**: `grDevices` is used in `R/` but absent from `Imports:` (`gridExtra` and `grid` are no longer used); `pins` and `purrr` are declared but unused. (`httr2`, `jsonlite` and `htmltools` were declared in 0.1.0. `arrow` was removed — it was a leftover from a deleted `.arrow` data file and broke `rsconnect::writeManifest()`.) Reconcile before treating `DESCRIPTION` as the dependency truth.
- **`library()` calls survive in `R/utils.R` and `R/excel_plots.R`**, against the package convention. This works only because `app.R` sources the files rather than installing the package. Don't add more — use `pkg::fn()`.
- **A new file in `R/` is invisible until `app.R` sources it.** `R/_disable_autoload.R` stops Shiny auto-sourcing `R/`, so nothing in that directory loads implicitly any more. The failure is silent: an undefined object at first use, not a load error.
- **`.Renviron` holds `CONNECT_API_KEY` and is not gitignored** — never `git add` it.
- **`inst/methodology-context.json` is a fallback, not the source.** It is a snapshot of the
  published bundle, refreshed with `refresh_methodology_snapshot()` and committed. Editing it by
  hand puts it out of step with the published document. Edit the methodology repo instead.
- **`renv.lock` drift**: after installing new packages, run `renv::snapshot()` and commit the updated lock file.
- **`NAMESPACE` and `man/` are auto-generated** — never edit by hand; always use `devtools::document()`.
- **`manifest.json`** must be regenerated on the feature branch whenever the bundle changes, and travels with the PRs (into `DEV`, then `DEV` → `main`), and **plain `rsconnect::writeManifest()` currently fails**:

  ```r
  rsconnect::writeManifest(dependencyResolution = "library")
  ```

  `renv` is not activated in this project (no `renv/`, no `.Rprofile`), so `renv.lock` has drifted from the installed library — 38 packages at different versions. Plain `writeManifest()` reads the lock, tries to describe packages that are not installed, and dies with `subscript out of bounds`, masking rsconnect's real message, *"Library and lockfile are out of sync"*. `dependencyResolution = "library"` ignores the lock and resolves from the local library instead. The trade-off: **`renv.lock` is decorative** — what Connect installs is whatever is in the local library at generation time.
- **`rsconnect` does not read `.gitignore`** — it reads `.rscignore`. `.Renviron` and `.env` are gitignored but would otherwise be **bundled and deployed with your `CONNECT_API_KEY` in them**. `.rscignore` lists them, plus `docs/`, `inputs/`, `plots/` and `.venv/`. Only top-level entries match: nested paths such as `R/TMP.R` cannot be excluded this way (harmless — it is never sourced).
- **The manifest pins an R version** (`platform`). It is whatever R generated it; Connect must offer a matching one.
- **`.github/copilot-instructions.md`** restates many of these conventions — update both when one changes.

# Behavioral rules
1. Think Before Coding
Don't assume. Don't hide confusion. Surface tradeoffs.

Before implementing:

State your assumptions explicitly. If uncertain, ask.
If multiple interpretations exist, present them - don't pick silently.
If a simpler approach exists, say so. Push back when warranted.
If something is unclear, stop. Name what's confusing. Ask.
2. Simplicity First
Minimum code that solves the problem. Nothing speculative.

No features beyond what was asked.
No abstractions for single-use code.
No "flexibility" or "configurability" that wasn't requested.
No error handling for impossible scenarios.
If you write 200 lines and it could be 50, rewrite it.
Ask yourself: "Would a senior engineer say this is overcomplicated?" If yes, simplify.

3. Surgical Changes
Touch only what you must. Clean up only your own mess.

When editing existing code:

Don't "improve" adjacent code, comments, or formatting.
Don't refactor things that aren't broken.
Match existing style, even if you'd do it differently.
If you notice unrelated dead code, mention it - don't delete it.
When your changes create orphans:

Remove imports/variables/functions that YOUR changes made unused.
Don't remove pre-existing dead code unless asked.
The test: Every changed line should trace directly to the user's request.

4. Goal-Driven Execution
Define success criteria. Loop until verified.

Transform tasks into verifiable goals:

"Add validation" → "Write tests for invalid inputs, then make them pass"
"Fix the bug" → "Write a test that reproduces it, then make it pass"
"Refactor X" → "Ensure tests pass before and after"
For multi-step tasks, state a brief plan:

1. [Step] → verify: [check]
2. [Step] → verify: [check]
3. [Step] → verify: [check]
Strong success criteria let you loop independently. Weak criteria ("make it work") require constant clarification.