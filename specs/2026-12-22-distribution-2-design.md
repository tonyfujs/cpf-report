# Distribution 2 — one lane chart per indicator

**Status:** designed and built 2026-12-22 on `cpf-report` branch `new-viz-div`; the cards' better/worse marks added
2026-12-23 on `new-viz` (see the addendum).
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
    page looks the same: white, and the contextual-help layer's slate greys, its body text, its light code background,
    its light rule and the link colour on its dark tooltip (`slate_mid`, `slate_dark`, `text_body`, `code_background`,
    `rule_light`, `link_on_dark`). `white` and `black` also replace the last colour names in the plot code: the
    tooltips' and panels' white, the diamonds' outline, and the black of the bar labels and facet strips.
  - `cpf_palette_css_vars()` writes the palette as CSS custom properties: `:root { --cpf-<token>: <hex>; … }`, with
    underscores turned into hyphens (`wb_blue_dark` → `--cpf-wb-blue-dark`).
  - The stale `@examples` of `cpf_palette` (a purple region) and the sector tokens' colour comments are corrected.
- `app_ui()` puts that rule first in `<head>`. The page CSS (`R/app_ui.R`) and the contextual-help CSS (`CTX_CSS` in
  `R/methodology_assets.R`) name every colour as `var(--cpf-…)`. A tint of a palette colour is
  `color-mix(in srgb, var(--cpf-…) a%, transparent)`. Black box-shadows stay as they are: a shadow is not a palette
  colour.
- `color-mix()` needs Chrome 111, Firefox 113 or Safari 16.2. The app already needs `:has()` for the Distribution
  view's highlight, so the support it asks for barely moves.
- A test (`tests/testthat/test-palette.R`) fails when a hex colour, a CSS colour name or a non-black `rgba()` appears
  in `R/` outside `viz_design.R`, when the CSS names a `--cpf-` variable the palette does not define, or when the
  variables are defined after their first use in `<head>`.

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
  The chart is at least 500px wide.
- Gridlines: about one per 120px of panel width, and at least four (`scales::breaks_extended()`), so a wide card does
  not show the same five ticks spread over 1,400px.
- A value label goes to the right of its mark, or to its left when it would pass the panel's right edge.
- Reuses `.swarm_offsets()`, `.format_peer_value()` and `.peer_means()`. The tooltip and hover options of the two
  distribution charts become one helper, `.peer_girafe_options()`.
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

**Tests** (fixtures only): `test-palette.R` for Part 1; `test-peer-lanes.R` for the chart (lanes, peers per lane,
fills, means, value labels and their flip at the right edge, empty and missing lanes, the cue, tooltips, `data-id`
without `data-membership`, the SVG and grob sizes against `.peer_lanes()`, gridlines that follow the width);
`test-mod-theme.R` for the sub-tab, the legend, the cards, the slot outputs and the INX case. The full suite passes:
513 expectations, with no failure, error, warning or skip.

**Part 1**, two copies of the app side by side (the commit before and the commit after), Chrome at 1400px: the Topics
view, a hovered button, the Indicators and Distribution views, the data drawer, a popover and the header's tooltip
are identical to the pixel. In a scratch copy with `wb_blue_dark` set to purple and `region` to green, the header, the
tab bar, every heading, the popover, the Indicators chart, both distribution views and both legends follow. What stays
blue (the View Data button, links, the active sub-tab) is `wb_blue_mid`, a token of its own.

**Part 2**, the app against the DEV API in Chrome with scrollbars, at 1900px and 1000px:

- Senegal, Planet, Agriculture: the legend names Senegal, Sub-Saharan Africa and Lower middle income; seven cards in
  the Indicators view's order under the headings Food and nutrition, Production and Jobs; six lanes each; each output
  and its SVG are both 318px high.
- The labels of the first card (1.69, 4.81, 5.42) and the second (522,161; 3,019,010; 2,581,291) equal the data
  drawer's values. The world mean is the Distribution view's (4.47, 190 countries).
- 18 countries have a dot in both peer lanes. Hovering Angola outlines both of its dots and fades the others; the
  tooltip reads "Angola 12.72 · 2026". The region mean's reads "Region mean 4.81 · 46 countries".
- Left open for 30 seconds, no card is drawn again.
- With "Sub-Saharan Africa" highlighted on the Distribution view, this view's dots keep their own colours.
- Climate draws six cards under Adaptation and Mitigation. Prosperity's single-sub-topic topic has no headings.
- Ethiopia (no income group) has four lanes, cards of 220px and no income-group entries in the legend.
- The request log shows one `/get_data` per theme and country, and none for a theme whose tab was never opened.
- At 1900px the page does not scroll sideways. At 1000px it scrolls 15px, as the Distribution view does (and Topics
  27px): the 750px minimum width predates this view.

## Addendum, 2026-12-23 — better or worse than each mean

The lanes show where the country sits, but telling whether it does better or worse than a mean took comparing the
diamond with each triangle. The Distribution view answers that with a ✓ or a ✗ beside each mean. The cards now do
the same in their header.

| Topic | Decision |
|---|---|
| Form | One pair per mean: the mark (✓ better, ✗ worse, `=` equal), then the mean's triangle in the colour it has in the lanes. The first idea was a bare row of marks in a fixed order. Only the position would then say which mean a mark is for, and the legend that explains it scrolls out of view on a long page. |
| Order | Region, income group, world: the lanes' order from top to bottom. |
| Placement | After the name and the year, before the long name, so the marks stay close to the name whatever the long name's length. The em dash that joined the year to the long name goes. |
| Rule | The Distribution view's: the country's value against the API's mean, by the indicator's direction. Both views call `.peer_verdict()` and take the marks, their colours and their wording from `.peer_verdicts()` (`R/excel_plots.R`), so the two tabs cannot disagree. |
| Missing data | A mean the API does not give has no pair. A country without an income group has two pairs. A country without a value has none. |
| Words | Each pair has a browser tooltip with both values ("Senegal does better than the region mean (45.5 against 65.11)"). The group has an `aria-label` that says the same in one sentence. |
| Legend | A block in the sidebar, on this view only (`output$lanes_verdict_legend`, `peer_verdict_legend_ui()`): what ✓ and ✗ mean, then one row per triangle. It depends on the country alone. The legend row above the cards is unchanged. |
| Colour | `cpf_palette$positive` and `$negative`, as in the Distribution view. The two marks differ in shape, so the verdict does not rest on colour. The green is 2.87:1 against white, under the 3:1 usually asked of a graphic mark (the red is 5.44:1); the marks are bold, at 15px. A darker green would be a change to one palette token, for both views. |

**Code.** `peer_verdict_marks_ui()` in `R/mod_theme.R` builds one card's marks as HTML in the header; the charts are
unchanged. The two legends' helpers (`.legend_shape()`, `.legend_triangle()`, `.legend_glyph()`, `.legend_entry()`) moved
to file level, so the marks and the new legend reuse them.

**Verification.** The full suite passes: 567 expectations, with no failure, error, warning or skip. In the app against
the DEV API, in Chrome with scrollbars, at 1900px and 1000px:

- Senegal, Planet, Agriculture: the 21 marks of the seven cards equal the Distribution view's table. A script read both
  pages and compared them mean by mean.
- The marks follow the year and precede the long name. The pairs of a card stay on one line.
- The sidebar legend shows on this view only, and a topic change does not render it again.
- Ethiopia (no income group): two pairs a card, and no income-group row in the legend.
- Still one `/get_data` per theme and country.
