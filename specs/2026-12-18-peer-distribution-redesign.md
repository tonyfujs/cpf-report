# Peer distribution view — redesign

**Status:** implemented 2026-12-18 on `cpf-report` branch `new-viz`, and revised the same day after a first look
at it on DEV (see [Revision](#revision-controls-in-the-sidebar-clearer-means)). This document describes the revised
view. The revision is not yet deployed to DEV.
**Repositories:** `cpf-report` only. The API is unchanged.
**Replaces:** the chart described in [Peer distribution view — design](2026-12-16-peer-distribution-design.md) §2
("Plot", "Colour", and the shape of `dots` and `lines`). That document's §1 (the API's `peer_values` table) and its
placement decisions still hold.

## Why

The first version of the Distribution view drew two dot strips per indicator, one for the region and one for the income
group, with three labelled mean lines across them. On real data it was hard to read and tall:

- A country in both groups appeared twice, and the eye had to compare two strips to see the peers as one population.
- The mean lines and their labels collided whenever two means were close.
- Nothing said at a glance whether the country was above or below a mean, or whether that was good.
- "Higher is better" sat in the header, away from the axis it describes.
- Each indicator took about 225px, so a topic with seven indicators ran to more than 1,600px.

![The redesigned view, peers in grey](assets/2026-12-18-distribution-redesign-default.png)

*Senegal, Agriculture, DEV API values, the sidebar and the chart. Default state: no group highlighted.*

![The same view with the region highlighted](assets/2026-12-18-distribution-redesign-region.png)

*The same view after picking the region in "Highlight peers".*

## Decisions

| Topic | Decision |
|---|---|
| Strips | One strip per indicator. Each peer country is one dot, whether it is in the region, the income group or both. |
| Peer colour | Grey and slightly transparent by default, so the selected country and the shape of the distribution stand out. Group colours appear only on request (see Highlight). |
| Selected country | A red diamond (`cpf_palette$country`), larger than a peer dot, with a thin guide line running down through the means. A different shape, so it never reads as one more peer. |
| Means | Three triangles under the strip: region, income group, world. About 13px wide, with a dark outline, in a lane that holds nothing else but the country's guide line. Each kind has its own row, 6px from the next, and the region is drawn on top, so means that nearly coincide all stay visible. No lines, no labels in the plot area. |
| Table | At the right of each strip. First row: the country and its value. Then one row per mean: a ✓ or ✗, the mean's triangle, its name, how many countries it covers (in grey, in its own column), its value. |
| ✓ and ✗ | Green ✓ when the country does better than that mean, red ✗ when it does worse, grey = when the two are equal. "Better" follows the indicator's direction. |
| Legend | In the sidebar, under "Highlight peers": one row per mark, drawn as the chart draws it, naming the country. The words "better" and "worse" appear only there and in the key line, not on every table row. |
| Key line | One small line under the chart: `● Peer country   ✓ Does better than the mean   ✗ Does worse`. The chart's download and full-screen buttons show it without the sidebar; the table already names the country and each mean, and this line says the rest. |
| Counts | Kept. Each mean row gives the number of countries with a value in that group at the reference year, the selected country included. The world row counts every country in `peer_values` for the indicator. |
| Direction | The axis is still never flipped. A bold cue sits just above the strip, at the end where "better" is: an arrow and `LOWER IS BETTER` at the left, `HIGHER IS BETTER` and an arrow at the right. The arrow is drawn, not typed. |
| Header | One line: indicator, reference year, sub-category, then the full name cut to what fits. A thin rule above it opens the panel. |
| Tooltip | On a dot: country name, value and reference year. The score is gone. On a mean's triangle: the mean's name, its value and its count. |
| Highlight | Radio buttons in the sidebar, under the Topic selector: None (default), the region, the income group, "In both". Picking a group colours its countries and fades the other peers. Nothing is hidden and no dot moves. |
| Height | 137px per indicator, down from about 225px. |
| Numbers | As before, every number drawn comes from the API. The ✓ compares two numbers the API sends. The app computes no mean. |
| Dependencies | None added. |
| Context help | Existing keys only. `score` leaves the view's term list (the tooltip no longer shows one); `direction` joins it. |

### Alternatives considered

- **Mean rows inside the plot area** (the first mockup, "A"): one labelled lane per mean under the strip, each with a
  connector to the country. It read well but took 148px per indicator and moved the numbers around with the data.
  The table keeps every number in the same place on every indicator.
- **Group colours on by default.** Region, income group and "in both" as three dot colours. With 60 to 70 dots per
  strip the colours competed with the country marker and hid the overall shape.
- **A filter that hides the other peers.** The strip's meaning would change with the filter while the axis stayed the
  same, and hidden dots would let the remaining ones jump to new positions. Highlighting keeps the picture stable.
- **A different shape for "above" and "below"** on the country marker. One marker cannot say "above the region mean,
  below the world mean". The table answers per mean.

## Changes

No new file in `R/`, so `app.R`'s `source()` list does not change.

**Data prep** — `R/utils.R`, `prep_peer_distribution()`; same arguments:

- `dots` has one row per country and indicator: `indicator_short`, `country_code`, `country_name`, `value`,
  `membership` and `is_selected`. `membership` is `"region"`, `"income_group"` or `"both"`. The columns `strip`,
  `group_code`, `group_name` and `score` are gone.
- As before, a group counts for an indicator only where the API gives its mean. A country that is only in a group
  without a mean has no row.
- `lines` is renamed `means`, because they are no longer drawn as lines. It has `indicator_short`, `kind` (`"region"`,
  `"income_group"` or `"world"`), `value` and the new `n`, the count described above. `group_code` is gone: the chart
  names the means "Region mean", "Income-group mean" and "World mean".
- `indicators` is unchanged.

**Plot** — `R/excel_plots.R`, `plot_peer_distribution()`; same signature and return types:

- The plot is laid out in pixels. Both scales run in pixels and the panels have fixed sizes (`panel.widths` and
  `panel.heights`, ggplot2 4.0), so a dot radius, a row height and a text position are all in one unit. Axis ticks and
  their labels are drawn by hand. The layout constants are at the top of the function.
- `.swarm_offsets()` and `.format_peer_value()` are reused unchanged.
- Each peer dot carries a `data-membership` attribute (`extra_interactive_params`): `"region"`, `"income_group"`, or
  `"region income_group both"` for a country in both. The selected country's diamond does not carry it.
- `data_id = country_code` is kept, so hovering a dot still marks that country under every indicator.
- A mean the API does not give has no triangle and no row. The remaining rows close up.
- Each panel's header is drawn inside the panel (`ggtext::geom_richtext()`), not as a facet strip. A strip's height is
  a font metric, which differs between the machine that draws the chart and the one that tested it; a line inside the
  panel has a fixed height.
- Each panel's axis spans the peers' values, the three means and the country's own value.
- The table is 300px wide at every chart width, and wider only when a value is long: its last column is sized from
  the longest value drawn (about 7px a digit). The strip takes the rest.
- The means are drawn with `ggiraph::geom_point_interactive()` with a `tooltip` and no `data_id`: hovering one names
  it, marks no country and fades nothing.
- The height is the sum of its parts: 57px above the first panel (title, margin), 127px per panel, 10px between
  panels, 33px under the last (key line, margin). That is 137px per indicator. `.peer_means()` holds the three means'
  labels and fills for both the chart and the sidebar legend.

**Colour** — `R/viz_design.R`, two new tokens; still no hex literal in plot code:

| Mark | Colour |
|---|---|
| Peer dot | `cpf_palette$peer` (new, `#9E9E9E`), 60% opaque, with a darker outline |
| Selected country | `cpf_palette$country` |
| Region, income-group, world mean | `cpf_palette$region`, `cpf_palette$income_group`, `cpf_palette$wb_blue_dark`, each with a `wb_blue_dark` outline |
| Highlighted "in both" peer | `cpf_palette$peer_both` (new, `#7B5EA7`) |
| ✓, ✗ | `cpf_palette$positive`, `cpf_palette$negative` |
| Text | `cpf_palette$wb_blue_dark` and `cpf_palette$neutral_dark`, never a group colour |

The purple was checked against the region yellow, the income blue and the country red for colour-blind separation
(worst pair ΔE 15.2 in OKLab ×100, above the target of 8). Green was the other candidate and was dropped: next to the
country red its worst pair was 8.9, and it would have clashed with the green ✓.

The ✓ and ✗ differ in shape as well as colour, and the legend names them, so the verdict never depends on colour
alone. The mean triangles' fills alone do not carry enough contrast with white (region 2.0:1, income group 2.7:1; 3:1
is the usual minimum for a graphic mark), which is why they have a dark outline (16:1).

**Module** — `R/mod_theme.R`:

- `theme_ui()`: in the sidebar, between the Topic selector and the View Data button, a panel shown on the
  Distribution view only holds `uiOutput(ns("peer_highlight"))` and `uiOutput(ns("distribution_legend"))`. The
  `sidebarLayout()` row carries the class `highlight-scope`. The "About this view" text says what the legend does not.
- `theme_server()`: `output$peer_highlight` renders the radio buttons with the country's region and income-group
  names, from `country_r()` and the `countries` master. It depends on the country alone, so a topic change does not
  render it again. The income-group and "In both" options appear only when the country's income-group code is one of
  `income_group_codes` (an unclassified country has neither).
- `output$distribution_legend` renders `distribution_legend_ui()`, a pure function: inline SVG marks in the palette's
  colours, the country's name, and no income-group mean for an unclassified country. It too depends on the country
  alone.
- `peer_distribution_r` and `output$plot_distribution` are unchanged, including the `isolate()` around the width.

**Highlight** — `R/app_ui.R`, CSS only:

- The rules are keyed on the checked radio button with `:has()` and on each dot's `data-membership`, and are built
  from `cpf_palette`. No JavaScript, no server round trip, no redraw.
- They are scoped to `.highlight-scope`, the `sidebarLayout()` row: the smallest element that holds both the
  control, in the sidebar, and the chart, in the main panel. Each theme has its own row, so one theme's choice cannot
  colour another theme's chart.
- They set only `fill` and `fill-opacity`. ggiraph's hover outline is a `stroke`, so it still shows on a highlighted
  dot.
- Picking the region colours every country of the region, including those also in the income group. The same holds
  for the income group. "In both" colours the overlap.
- The choice survives a topic change, because the redrawn dots meet the same CSS. It returns to None on a country
  change, because the control is rendered again with the new country's group names.

**Tests** (`tests/testthat`, fixtures only):

- `prep_peer_distribution()`: one row per country and indicator; `membership` for a country in the region only, in
  the income group only and in both; no `score`; `means` carries the API's means and the counts; an unclassified
  country has no income-group rows; a response without `peer_values` gives `NULL`.
- `plot_peer_distribution()`: one panel per indicator in row order; one dot per peer in the peer colour; the country
  in the country colour; the table's names, counts and values as separate labels; a wider value column for a long
  value; ✓, ✗ and = for both directions; no "better than" text on a row; a dot's tooltip of name, value and year; a
  mean's tooltip, and no `data-id` on its marker; the means' outline and the world mean's colour; no subtitle and the
  key line in the caption; the cue's drawn arrow and its direction; `data-membership` in the SVG; a chart without an
  income-group mean.
- `theme_ui()` and `theme_server()`: the control and the legend sit in the sidebar, after the Topic selector and
  before View Data, on the Distribution view only, inside the one `highlight-scope` element that also holds the chart;
  the control names the country's groups and offers only None and the region to an unclassified country; the legend
  names the country, escapes its name and drops the income-group mean for an unclassified country.
- `distribution_highlight_css()`: palette colours, the scope, and no `stroke`.

**Docs:** `CLAUDE.md` and `.github/copilot-instructions.md` (UI shape, data flow, core functions, palette, pitfalls);
`devtools::document()`; `manifest.json` regenerated. `DESCRIPTION` stays at `0.5.0`: the view has not been released.

## Revision: controls in the sidebar, clearer means

The first version of this redesign went to DEV on 2026-12-18. Seen on a wide screen, the top-left of the chart was
crowded and the mean triangles were hard to see, while half of the sidebar was empty. The revision changed:

| What | First version | Revised | Why |
|---|---|---|---|
| Highlight control | A row above the chart | In the sidebar, one choice per line | It stacked with the title, a two-line key, the first header and its cue |
| Key | Two lines under the title | A legend in the sidebar, and one key line under the chart | Same reason. The key line serves an image of the chart alone |
| Mean triangles | 9px wide, hairline outline in a darker shade of the fill, world mean dark grey | 13px wide, 1.2px `wb_blue_dark` outline, world mean `wb_blue_dark` | Fills at 2.0:1 and 2.7:1 against white; a grey world mean beside grey dots (2.3:1) |
| Lane under the strip | Shared with the tick lines | Means and the country's guide line only; tick lines cross the strip only | The tick lines ran through the triangles |
| Mean tooltip | None | Name, value, count | Identifying a triangle meant matching its colour to the table |
| Table | Name and count in one label, 15px rows, 8.5pt | Count in grey in its own column, 17px rows, 9pt; value column sized to its longest value | One weight for everything; a value in the millions ran into the count |
| Between panels | 12px of space | A thin rule and 18px | A strip and its table did not read as one block |
| Direction arrow | A `←` or `→` glyph in the label | A drawn arrow | The glyph rendered as a small, low dash in the browser |
| Height | 123px per indicator | 137px per indicator | The lane and the spacing. Six indicators are about 35px taller in total, the control row above the chart having gone |

The scope of the highlight rules moved with the control: from the chart's wrapper (`.distribution-view`, now gone) to
the `sidebarLayout()` row (`.highlight-scope`).

## Invariants kept

- **Lazy fetching.** The highlight control and the legend sit inside the theme's tab and read only the countries
  master.
- **One call per theme and country.** Nothing new is fetched.
- **Benchmarking maths stays in the API.** The app filters, counts and compares; it averages nothing.
- **An output without a fixed height does not depend on its own width.** The chart still reads its width inside
  `shiny::isolate()`, and the highlight does not redraw it.
- **Tooltips carry values, not methodology.**
- **No colour keyed by sector name; no hex literal in plot code.**

## Known limits

- A very skewed indicator still bunches most dots at one end of the strip. One strip does not fix that; a log axis or
  a score axis would, and both were out of scope.
- The highlight uses the CSS `:has()` selector (Chrome and Edge 105+, Firefox 121+, Safari 15.4+). In an older
  browser the control does nothing and the chart is unaffected.
- At the page's minimum width the table leaves the strip about 400px. Dots that no longer fit side by side stack to
  the strip's height and then overlap, as before.
- The sidebar legend scrolls out of view on a tall chart. The table's labels and the key line stay with the chart.
- The table's value column is sized from a character count, not from measured text. A font much wider than Arial
  would bring a long value closer to the count beside it.

## Verification

Done on 2026-12-18, locally, against the DEV API, on the revised view.

1. The test suite passes: 234 expectations, no failure, no warning.
2. In headless Chrome with scrollbars, on Planet → Distribution, for Colombia at a 1900px viewport and for Senegal
   at 1000px:
   - the sidebar ran Topic, Highlight peers, Legend, View Data, About; the radio buttons were 13px; on the Indicators
     view neither the control nor the legend showed;
   - opening the view drew the chart once, with no further redraw (watched for 30 s at 1900px, 10 s at 1000px);
   - picking the region, the income group and "In both" gave the matching dots the group's colour (read from the
     computed style) and faded the others, with no redraw;
   - changing topic redrew once and kept the choice; changing country redrew once and returned the control to None,
     with the new country's group names in the control and its name in the legend;
   - a dot's tooltip held the name, the value and the year, and the same country was marked under every indicator;
   - a mean's triangle measured 13.6px with a 1.2px outline; its tooltip held the mean's name, value and count, and
     the peer dots kept their full opacity while it was hovered;
   - the chart was neither clipped nor followed by a gap, for 6 and for 7 indicators, with the key line under it;
   - at the minimum width (a 726px chart) the strip was 398px wide, and no column of the table touched another,
     including the row whose values run to seven digits.
3. For Senegal and all 26 Planet indicators, the mean of the counted values equalled the API's mean beside it, for the
   region, the income group and the world (largest relative gap 2e-6, the API's rounding). This was checked on the
   first version; the revision did not touch `prep_peer_distribution()`.

Not checked: the revised view on Connect, which draws the chart on Linux with other fonts.
