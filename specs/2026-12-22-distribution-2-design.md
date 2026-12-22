# Distribution 2 — one lane chart per indicator

**Status:** designed 2026-12-22 on `cpf-report` branch `new-viz-div`; not yet implemented.
**Repositories:** `cpf-report` only. The API is unchanged.
**Builds on:** [Peer distribution view — design](2026-12-16-peer-distribution-design.md) §1 (the API's `peer_values`)
and `prep_peer_distribution()` as the [redesign](2026-12-18-peer-distribution-redesign.md) left it.

## Why

The Distribution view packs every indicator of a topic into one compact chart: grey peer dots on a single strip,
triangles for the means, and a table beside the strip. Reviewers want to compare it with a different layout, shown
below. That layout gives each indicator a tall chart with one labelled lane per group (Selected country, Region peer,
Aggregate, Income group peer, World), each group in its own colour, and the peers spread as a beeswarm on a shared
value axis. It takes more room, so the page scrolls.

![The reference layout, for one indicator](assets/2026-12-22-distribution-2-reference.png)

*The reference layout, from outside this app.*

The new layout is added **beside** the Distribution view, as a fourth sub-tab, "Distribution 2". Nothing about the
existing view changes. Choosing between the two is a later decision.

The palette also has to be easy to change for every tab and visual. The charts and the module already take every
colour from `cpf_palette`, but the page CSS does not: `R/app_ui.R` held 51 hex literals and `R/methodology_assets.R`
28, plus `rgba()` tints of the brand blue. Part 1 below closes that gap.

## Decisions

| Topic | Decision |
|---|---|
| Placement | A fourth sub-tab, "Distribution 2" (`value = "distribution2"`), after "Distribution" in each theme. It reads the topic chosen in the sidebar, as the other two views do. |
| Lanes | Six, top to bottom: Selected country, Region peers, Region mean, Income-group peers, Income-group mean, World mean. The image's "Aggregate" lane becomes two mean lanes, each under its own peers. |
| Naming | "Mean", never "aggregate": the means are simple averages of country values, not the World Bank's weighted aggregates. Lane labels are generic, as in the image; a legend row above the cards names the actual groups. |
| Peers | A country in both the region and the income group appears in both peer lanes, as in the image. The selected country appears only in its own lane. The API's means and counts include it, and "About this view" says so. |
| Marks | Peers are 9px dots in the group's colour with a darker outline of the same hue. The country is the red diamond and the means are outlined triangles, as in the Distribution view. Each lane's dots spread as a beeswarm, capped at the lane's height. |
| Colours | The app palette: country red, region yellow, income-group blue, world dark blue. Nothing is hard-coded, so a change to `cpf_palette` restyles this view with the others. |
| Direction | No shading. The image shades the half of the axis beyond an indicator-specific threshold (50% public share); our indicators have a direction but no threshold. A cue at the "better" end of the axis, as in the Distribution view, says which way is better. |
| Values | The value of each single-mark lane (the country and the three means) is printed beside its mark, so a tooltip is not the only way to read it. A hairline in the country's red runs through all lanes at the country's value. Neither is in the image. |
| Tooltip | On a dot or the diamond: country name, value and reference year. On a triangle: the mean's name, its value and how many countries it covers. |
| Hover | Hovering a country marks it in both peer lanes of the same indicator. It does not reach other indicators: each indicator is a widget of its own. |
| Build | One card per indicator: an HTML header, which wraps naturally, above a chart of fixed height. Cards are stacked and the page scrolls. Sub-topic headings separate groups, under the same rule as the Distribution view. |
| Missing data | A country without an income group (INX) has four lanes. A mean the API does not give for one indicator leaves its lane empty but labelled, so that lanes keep their place from one card to the next. |
| Numbers | Every number drawn comes from the API. The app computes no mean. |

### Alternatives considered

- **Five lanes, exactly as the image**, with the region mean in the "Aggregate" slot and no income-group mean. It
  would drop a mean the API gives and the other views use.
- **Four lanes**, each mean drawn inside its own peers' lane. Shorter cards, further from the image.
- **The image's colours** (blue country, orange region, purple aggregate, teal income group). The country is red and
  the region yellow in every other view; a reader would have to learn a second code.
- **Shading the side of the world mean where "better" lies.** It gives the grey area a meaning our data supports,
  but it is not what the image's shading means. Shading by a threshold per indicator, as the image does, would need
  new fields in `cpf-indicator-selection` and `cpf-api`.
- **One tall chart for the whole topic**, as the Distribution view is built. Hovering a country would mark it under
  every indicator, but the chart needs the hand-made pixel layout, the measured header text and the isolated width
  read again. Separate cards are much less code, each can be downloaded alone, and their headers wrap.

## Part 1 — the palette reaches the page CSS

- `R/viz_design.R`:
  - `cpf_palette` gains the colours the page CSS used and the palette lacked, with their current values, so that the
    page looks the same: white, and the contextual-help layer's slate greys, its light code background, its light rule
    and the link colour on its dark tooltip.
  - `cpf_palette_css_vars()` writes the palette as CSS custom properties: `:root { --cpf-<token>: <hex>; … }`, with
    underscores turned into hyphens (`wb_blue_dark` → `--cpf-wb-blue-dark`).
- `app_ui()` puts that rule first in `<head>`. The page CSS (`R/app_ui.R`) and the contextual-help CSS (`CTX_CSS` in
  `R/methodology_assets.R`) name every colour as `var(--cpf-…)`. A tint of a palette colour is
  `color-mix(in srgb, var(--cpf-…) a%, transparent)`. Black box-shadows stay as they are: a shadow is not a palette
  colour.
- `color-mix()` needs Chrome 111, Firefox 113 or Safari 16.2. The app already needs `:has()` for the Distribution
  view's highlight, so the support it asks for barely moves.
- A test fails when a hex colour appears in `R/` outside `viz_design.R`, or when the CSS names a `--cpf-` variable the
  palette does not define.

## Part 2 — the view

**Layout** — `R/excel_plots.R`, internal `.peer_lanes(has_income_group = TRUE)`:

- The lanes in order, with their labels and heights: 34px for the country and each mean, 64px for each peer lane.
- The chart's height: 6px of margin, a 20px row for the direction cue, the lanes, a 22px axis band and 6px of margin.
  That is 318px with six lanes and 220px with four.
- The chart and the module both read it, so the chart's height and its output's height cannot drift apart.

**Plot** — `R/excel_plots.R`,
`plot_peer_lanes(data, country_name, plot_width_px = 750, has_income_group = TRUE, interactive = TRUE)`:

- `data` is the list `prep_peer_distribution()` returns, for one indicator. It returns a `girafe`, or a ggplot when
  `interactive = FALSE`.
- Laid out in pixels, as `plot_peer_distribution()` is: one panel of fixed size, lane labels right-aligned in a 150px
  column on the left, ticks and gridlines drawn by hand. The x range spans the peers, the means and the country.
- Reuses `.swarm_offsets()`, `.format_peer_value()` and `.peer_means()`. The tooltip and hover options of the two
  distribution charts become one helper.
- The dots carry no `data-membership` attribute: the Distribution view's highlight CSS matches it, and would colour
  this view's dots too.

**Module** — `R/mod_theme.R`:

- `theme_ui()` gains the fourth sub-tab, which holds the legend row (`uiOutput(ns("lanes_legend"))`) and then the
  cards (`uiOutput(ns("lanes_cards"))`). The Topic selector and the View Data button already show on every view but
  Topics. "Highlight peers" stays on the Distribution view. A new "About this view" block uses existing methodology
  keys only.
- `peer_lanes_legend_ui()` draws the legend row: one mark per lane, as the chart draws it, with the country's and its
  groups' names.
- `theme_server()`:
  - `output$lanes_legend` depends on the country alone.
  - `output$lanes_cards` reads the existing `peer_distribution_r()`, so it follows the theme's indicator order and
    shows the same messages when the API predates peer values or the topic has no data.
  - The charts are slot outputs, `lanes_plot_1` to `lanes_plot_N`, one per indicator of the theme, registered once
    when the module starts. Slot *k* draws the *k*-th indicator of the topic shown and stays silent when there is none.
    They are keyed by position, as the Topics view's panels are, because an output that is not on the page never runs.
  - Each chart has a fixed height, so it may read its own width reactively, as the Indicators chart does.

## Invariants kept

- **Lazy fetching.** Every new output sits inside the theme's tab; no observer reads the data.
- **One call per theme and country.** The view reads the response the theme already fetched.
- **Benchmarking maths stays in the API.** The app filters, counts and draws.
- **Tooltips carry values, not methodology.**
- **No colour keyed by sector name; no colour literal outside `R/viz_design.R`.**

## Known limits

- Hovering a country does not mark it in the other indicators' cards.
- A very skewed indicator bunches its dots at one end. A large group with many equal values (0 or 100 on a share)
  fills its lane's beeswarm, and the remaining dots overlap.
- A topic of seven indicators is about 2,700px tall.
- The per-indicator threshold shading of the image is not reproduced (see Alternatives).

## Verification

To be filled in once the view is built:

- the test suite;
- the app against the DEV API, in Chrome with scrollbars, at 1900px and 1000px: card order, lanes, values against the
  data drawer and the Distribution view, hover, tooltips, no redraw loop, an INX country, a topic with one sub-topic,
  and one `/get_data` call per theme and country;
- for Part 1, the page before and after alike, and a trial change to `cpf_palette` restyling every tab.
