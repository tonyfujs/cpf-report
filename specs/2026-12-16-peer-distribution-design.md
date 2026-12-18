# Peer distribution view — design

**Status:** implemented 2026-12-17, pending review on DEV. §1 is `cpf-api` PR #2 (`feat/peer-values` into `DEV`), not yet
merged; §2 is on `cpf-report` branch `new-viz`.
**Repositories:** `cpf-api` (one additive change to `/get_data`), then `cpf-report`
**Builds on:** [Multi-theme design](2026-09-25-multi-theme-design.md) §3 and §4
**Superseded in part:** the chart itself (§2 "Plot" and "Colour", and the shape of `dots` and `lines`) was redesigned
in [Peer distribution view — redesign](2026-12-18-peer-distribution-redesign.md).

## Why

Every chart in the app compares the country with a group *average*. An average hides what reviewers ask next: is the
country typical of its peers or an outlier, how spread out are the peers, and which countries sit near it?

This design adds a third sub-tab, **Distribution**, that shows every peer country's value for each indicator of a topic,
with the selected country and the world, region and income-group means marked on the same axis.

It is added **beside** the existing views, not in place of them. Reviewers compare the three views first; combining or
replacing views is a later decision and is out of scope here.

![Mockup of the Distribution sub-tab, simulated data](assets/2026-12-16-distribution-tab-mockup.png)

*Mockup with simulated values. The first panel shows the hover state.*

## What blocks it today

`/get_data` returns the selected country's value and the group means, and nothing about individual peers. The chart
cannot be built from the current API.

The missing data already exists inside the API. For each indicator, `resolve_country_window()` builds `pool_df`: one
value per country, with its region and income group, at the selected country's reference year. `preprocess_data()` uses
it for the group means and then discards it. `build_percentile_rank_table()` likewise ranks every country and keeps only
the selected one.

The pool depends on the selected country, because the reference year is chosen per country and per indicator. It cannot
be fetched once per theme and reused across countries.

## Decisions

| Topic | Decision |
|---|---|
| Placement | A third sub-tab, "Distribution" (`value = "distribution"`), after "Indicators" in each theme's `tabsetPanel`. Nothing existing moves or changes. |
| Scope of one chart | The topic chosen in the sidebar, as in the Indicators view. Both views read the same `input$sector`, so switching tabs keeps the topic. |
| Axis | Raw indicator values, one panel per indicator, each with its own scale. Units differ between indicators, so a shared value axis is not possible. |
| Peer groups | Two dot strips per panel: the country's region, and the country's income group. One dot per country with data. |
| Selected country | A larger marker in `cpf_palette$country`, drawn in both strips (it belongs to both groups), joined by a thin line and labelled once with its value. |
| Reference lines | Labelled vertical lines: the region mean on the region strip, the income-group mean on the income strip, the world mean across both. This replaces the "Aggregate" and "World" rows of the usual strip-plot layout and saves their height. |
| What the lines are | Unweighted means of country values, as the API already computes them. They are labelled "mean", never "aggregate": they are not the World Bank's weighted aggregates. |
| Numbers | Every number drawn comes from the API. The app does not recompute a mean from the peer values. |
| Direction | The axis is never flipped. Each panel header says which way is better. |
| Interaction | Hovering a dot shows the country, its value, the reference year and its score, and highlights that country in every strip and panel of the chart. |
| API shape | A new table, `peer_values`, on the existing `/get_data` response, plus one new column in `values`. No new endpoint. |
| Dependencies | None added. The chart is one `ggiraph` object; dot stacking is a small internal helper. |
| Context help | Reuses existing methodology keys. No new key. |

### Alternatives considered

- **Scores (0–100) on one shared axis.** Comparable across indicators and immune to skew, but it hides the actual
  values and the shape of the distribution, which is the point of the view. The payload carries each country's
  percentile rank, so this can be added later without another API change.
- **A separate endpoint**, fetched only when the tab opens. It keeps `/get_data` lean, but adds a seventh endpoint, a
  second fetch with its own failure mode, and a second place where the reference year is computed. The extra payload
  on `/get_data` is about 0.9 MB before compression (see Costs).
- **One `/get_data` call per peer.** About a hundred calls per view. Rejected.
- **Medians instead of means.** A median sits inside the mass of dots on a skewed indicator, where a mean does not.
  But the existing group bars rank the group's *mean* value, so a median line would disagree with the other two
  views. The line therefore shows exactly the quantity the Indicators view scores.

## 1. API — `cpf-api`

Both changes are additive. An app that predates them ignores the new table and column.

**`peer_values`**, a fifth table in the `/get_data` response. One row per indicator and country in the pool:

| Column | Meaning |
|---|---|
| `indicator_short` | the indicator |
| `country_code` | ISO3, as in `/countries` |
| `value` | the country's value at the selected country's reference year, or its post-2010 average when the year is `>2010` |
| `percentile_rank` | the country's directional world percentile rank for that cross-section, 0–1, 1 = best; `null` when it cannot be ranked |
| `region_code` | the country's region |
| `income_group_code` | the country's income group, `INX` included |

- The pool is the **whole world** cross-section, not only the two peer groups. Emitting `pool_df` as it stands is the
  smallest change, and the app filters by the two codes.
- The selected country is one of the rows.
- An indicator with no reference year for the selected country has no rows.
- Rows are sorted by `indicator_short`, then `country_code`. Values are rounded to 6 decimals, like the other tables.
- `value` and the group codes come from `pool_df`; `percentile_rank` comes from the `pr_table` slice
  `preprocess_data()` already builds. Both are derived from the same year window.

**`values.group_mean_world`**, a new column: the mean of the pool's values for the indicator, computed and rounded like
`group_mean_region`. `null` when the pool is empty.

**Tests** (`tests/test_analysis.py`, `tests/test_main.py`):

- `preprocess_data()` returns five keys; `/get_data` serves `peer_values`.
- For each indicator, the mean of `peer_values.value` over the selected country's region equals
  `values.group_mean_region`; the same for the income group and for the world. This pins the two tables together.
- The selected country appears once per indicator that has a reference year, with `value` equal to
  `values.country_value`.
- A `>2010` indicator carries post-2010 averages.

**Docs:** the `/get_data` docstring and the README's response description gain the table and the column.

## 2. App — `cpf-report`

No new file in `R/`, so `app.R`'s `source()` list does not change.

**Data prep** — `R/utils.R`, new `prep_peer_distribution(api_data, sector, country_code, countries)`:

- Returns `NULL` when `api_data$peer_values` is absent (an API that predates the change).
- Otherwise returns a list of three tibbles for one topic:
  - `indicators`, one row per indicator: label, full name, direction, reference year, country value;
  - `dots`, one row per country and strip: indicator, strip (`region` or `income_group`), country code and name, value,
    score, and whether it is the selected country;
  - `lines`, one row per reference line: indicator, kind (`region`, `income_group`, `world`), group code, value.
- A country in both the region and the income group has two `dots` rows, one per strip.
- Line values are read from `api_data$values` (`group_mean_region`, `group_mean_income_group`, `group_mean_world`).
- The region and income codes are the selected country's own row in `peer_values`.
- Country names come from the `countries` master; a code missing there is shown as the code.
- When the income group is `INX`, or `group_mean_income_group` is missing, there is no income strip and no income line.
- Indicators are filtered by sector with `.norm_sector()`, like the other prep functions. The caller applies
  `apply_indicator_ordering()` and `apply_subcategory_ordering()`.

**Plot** — `R/excel_plots.R`, new `plot_peer_distribution(data, subcategory, country_name, plot_width_px, interactive = TRUE)`:

- Returns a `girafe` object, or a ggplot when `interactive = FALSE`, like `plot_indicator_bars_three_groups()`.
- One panel per indicator, stacked in one column, in the theme's list order (sub-category, then indicator). Each has a
  free x-scale.
- Panel header, two lines: the sub-category, the indicator's label, the reference year (`>2010 average` for the
  coverage window) and the direction cue ("higher is better →" or "← lower is better"); then the indicator's full name,
  which usually carries the unit, cut to the panel's width.
- Strip labels sit to the left of each strip and give the group's name and how many countries have data:
  "Region peers — Sub-Saharan Africa · n = 41". The count includes the selected country.
- Dots keep their exact x position. A small internal helper offsets them vertically so that equal or close values
  stay visible; offsets are capped at the strip's half-height, beyond which dots overlap.
- Reference lines are segments spanning their own strip (the world line spans both), each with a direct label:
  "SSF mean 1,480", "LMC mean 2,890", "World mean 4,120". The world label sits in its own lane above the strips, the
  group labels directly above their strips, and the country label below the strips, so labels for different lines
  never share a lane.
- Values are rounded like the data drawer (no decimals from 1,000 up, two below), without trailing zeros.
- Tooltip: country name, value, reference year and score (`percentile_rank × 100`, no decimals). This is the plotted
  value plus identification — no methodology text, per the tooltip rule. The strip already names the group, and the
  hover highlight shows whether the country is in the other one.
- No legend: every strip, line and the country marker is labelled directly. Clicking a dot does nothing.
- `data_id = country_code`, so one hover highlights the same country in every strip and panel.
- Height grows with the number of indicators, about 225px per panel. The page scrolls; the chart is not squeezed into
  the Indicators view's fixed 600px.

**Colour** — no new token, no hex literal in plot code:

| Mark | Colour |
|---|---|
| Region dots | `cpf_palette$region` |
| Income-group dots | `cpf_palette$income_group` |
| Selected country | `cpf_palette$country` |
| Region and income mean lines, dot outlines | the dot colour, darkened with `adjust_lightness()` |
| World mean line | `cpf_palette$neutral_dark`, dashed |
| Labels | `cpf_palette$wb_blue_dark` and `cpf_palette$neutral_dark`, never a series colour |

The region and income colours stay separable for colour-blind readers, but both are faint against the strip background
(contrast 1.8:1 and 2.5:1). The darker outline and the strip labels make up for it: a strip is never identified by
colour alone.

The country marker is not tiered. The three reds encode a topic-level comparison, which has no meaning for a single
indicator.

**Module** — `R/mod_theme.R`:

- `theme_ui()` gains the third `tabPanel` holding `ggiraph::girafeOutput(ns("plot_distribution"))` in a spinner, with the
  same `PLOT_MIN_WIDTH_PX` wrapper as the Indicators chart.
- The sidebar block with the Topic selector and "View Data" shows when `input.view != 'sectors'`, instead of only on
  the Indicators view. The drawer's table is unchanged.
- A new "About this view" block shows on the Distribution view: two sentences of orientation, then
  `ctx_term_list()` over existing keys — `reference-year`, `coverage-window`, `data-availability`, `score` — and
  `ctx_doc_link()`. The prose states that the lines are means of country values.
- `theme_server()` gains `output$plot_distribution`. It reads `theme_data_r()` and `selected_sector_r()`, and shows
  "Peer distributions need a newer version of the API." when `prep_peer_distribution()` returns `NULL`, and the usual
  "No <topic> data for this country." when the topic has no rows.
- A theme with a single topic still opens on Indicators.

**No new methodology key.** A fetched bundle is accepted only if it carries every key in `CPF_CONTEXT_KEYS`. Adding a
key here before `cpf-methodology` publishes it would make the app reject the live bundle and fall back to the committed
snapshot. The view does not link `income-group-benchmark` or `region-benchmark`: those entries describe score averages,
not the value means drawn here. A dedicated entry can follow once the view survives the review.

**Tests** (`tests/testthat`, fixtures only):

- `fx_get_data()` gains `peer_values` (a few countries per indicator, including one in both peer groups, one in the
  region only and one outside both) and `values$group_mean_world`.
- `prep_peer_distribution()`: the selected country is in both strips; a country in both groups has two rows; a
  country in neither has none; lines carry the API's means; an `INX` country has no income strip; a response without
  `peer_values` gives `NULL`.
- `plot_peer_distribution()` builds with `interactive = TRUE` and `FALSE`, with one panel per indicator in list order.
- `theme_ui()` has the three sub-tabs in order, and the Topic selector's condition covers both non-Topics views.
- `theme_server()`: the distribution output renders for a fixture country, follows the theme's indicator order, and
  shows the newer-API message when `peer_values` is absent.

**Docs and release:** the README's API-surface table (what `/get_data` returns), `CLAUDE.md` and
`.github/copilot-instructions.md` (UI shape, data flow, core functions); `devtools::document()`; `DESCRIPTION` to
`0.5.0`; `manifest.json` regenerated on the feature branch.

## Invariants kept

- **Lazy fetching.** The new output sits inside the theme's tab and reads the existing data reactive. No new fetch, no
  observer on the data.
- **One call per theme and country.** The peer values ride on the `/get_data` response the theme already makes.
- **Benchmarking maths stays in the API.** The app filters and draws.
- **Display order comes from `/indicators`.**
- **No colour keyed by sector name; no hex literal in plot code.**
- **Tooltips carry values, not methodology.**

## Costs

- **Payload.** `peer_values` adds one row per indicator and country with data. For Planet (26 indicators, up to 218
  countries) that is at most about 5,600 rows, on every `/get_data` call — including calls from users who never open
  the tab. Measured on a synthetic Planet-sized dataset (26 indicators, 200 countries): 0.89 MB of JSON, against about
  30 KB for the other four tables together, and 79 KB when gzipped. The API does not compress its responses today;
  whether Connect does is to be checked on dev (see Verification). If it does not, FastAPI's `GZipMiddleware` is a
  one-line mitigation.
- **Skewed indicators.** On a linear axis, an indicator with a few very large values pushes most dots into a corner,
  as the Cereal yield panel of the mockup shows. Version 1 accepts this and the review will show which indicators
  suffer. A log scale needs a per-indicator flag in `cpf-indicator-selection`.
- **Large groups.** High income and Europe & Central Asia each hold 50 or more countries. Where many share a value
  (0 or 100 on a share), dots reach the offset cap and overlap.
- **Mean lines off-centre.** On a skewed indicator the mean sits away from most dots. That is accurate, and it is the
  quantity the other views score, but readers used to medians may question it.
- **Page length.** A topic with eight indicators is about 1,850px tall.

## Rollout

1. `cpf-api`: implement and test; PR into `DEV`; deploy to `dev-cpf-api` and restart it.
2. `cpf-report`: implement on a branch from `DEV`; PR into `DEV` with CI green; Connect redeploys the DEV content.
3. Check on the DEV app (see Verification) and collect the reviewers' comparison of the three views.
4. Promote the API to prod, then the app `DEV` → `main`.

The order in step 4 is not brittle: against an API without `peer_values` the app works as today and the new tab shows
its newer-API message.

## Verification

On the DEV app, against `dev-cpf-api`:

- Senegal → Planet → Agriculture → Distribution: one panel per indicator, in the same order as the Indicators view.
- For three indicators, the country label and the three line labels equal the data drawer's country value, the
  drawer's two group means, and `group_mean_world` from a direct `/get_data` call.
- The strip counts equal the number of `peer_values` rows for that group and indicator.
- Hovering a country in both groups highlights it in both strips and in the other panels.
- A `>2010` row reads "`>2010 average`" in its header.
- A high-income European country (large groups), an `INX` country (no income strip), and a theme with a single topic.
- Switching Indicators ↔ Distribution keeps the topic; "View indicators →" on the Topics view still opens Indicators.
- The request log shows one `/get_data` call per theme and country, and none for a theme whose tab was never opened.
- Response size and time of `/get_data` before and after the API change, for Planet and for the largest theme, and
  whether the response arrives compressed.

## Out of scope

- A values / scores toggle, log scales, and a faint world backdrop behind the strips.
- A peer-values table or download, and click-to-pin a comparator country.
- Replacing or merging the Topics and Indicators views.
- Upgrading to Shiny 1.15 (a separate small PR: the app is on 1.14.0 and uses none of what 1.15 fixes) and moving the
  page shell to `bslib` (worth doing when the views are consolidated, since a third sub-tab adds a fourth
  `conditionalPanel` to the sidebar).
- `shinywidgets` 1.0: it is a Shiny for Python package and does not apply to this app.

## Known issues outside this design

- The methodology still describes a group bar as the mean of the group's percentile ranks; the code ranks the group's
  mean raw value. Already listed in the multi-theme design. This view makes the gap easier to notice, because the mean
  line is the value the code ranks.
- This design was written against `tonyfujs/cpf-api@DEV` (last commit 2026-10-07). If `WB-DECIS/cpf-api` has moved on,
  re-check §1 against it before implementing.
