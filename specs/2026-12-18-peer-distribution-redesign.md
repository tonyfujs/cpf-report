# Peer distribution view — redesign

**Status:** implemented 2026-12-18 on `cpf-report` branch `new-viz`, revised twice the same day, a third time on
2026-12-21 and a fourth on 2026-12-22 (branch `new-viz-zoom`), each time after a look at the version before (see
[Revision](#revision-controls-in-the-sidebar-clearer-means), [Second revision](#second-revision-sub-topic-headings),
[Third revision](#third-revision-enlarging-a-sub-topic-or-an-indicator) and
[Fourth revision](#fourth-revision-the-count-beside-the-means-name)). This document describes the view after all
four. The fourth revision is not yet deployed to DEV.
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

![One sub-topic enlarged](assets/2026-12-18-distribution-redesign-enlarged.png)

*The same topic after clicking the button that ends the Jobs heading: that sub-topic alone, with taller strips.*

## Decisions

| Topic | Decision |
|---|---|
| Strips | One strip per indicator. Each peer country is one dot, whether it is in the region, the income group or both. |
| Peer colour | Grey and slightly transparent by default, so the selected country and the shape of the distribution stand out. Group colours appear only on request (see Highlight). |
| Selected country | A red diamond (`cpf_palette$country`), larger than a peer dot, with a thin guide line running down through the means. A different shape, so it never reads as one more peer. |
| Means | Three triangles under the strip: region, income group, world. About 13px wide, with a dark outline, in a lane that holds nothing else but the country's guide line. Each kind has its own row, 6px from the next, and the region is drawn on top, so means that nearly coincide all stay visible. No lines, no labels in the plot area. |
| Table | At the right of each strip. First row: the country and its value. Then one row per mean: a ✓ or ✗, the mean's triangle, its name, then in small grey type how many countries it covers, written `(n=46)`, and at the right its value. |
| ✓ and ✗ | Green ✓ when the country does better than that mean, red ✗ when it does worse, grey = when the two are equal. "Better" follows the indicator's direction. |
| Legend | In the sidebar, under "Highlight peers": one row per mark, drawn as the chart draws it, naming the country. The words "better" and "worse" appear only there and in the key line, not on every table row. |
| Key line | One small line under the chart: `● Peer country   ✓ Does better than the mean   ✗ Does worse`. The chart's download and full-screen buttons show it without the sidebar; the table already names the country and each mean, and this line says the rest. |
| Counts | Kept, as `(n=46)` after the mean's name. It is the number of countries with a value in that group at the reference year, the selected country included. The world row counts every country in `peer_values` for the indicator. The mean's tooltip says it in words ("46 countries"). |
| Direction | The axis is still never flipped. A bold cue sits just above the strip, at the end where "better" is: an arrow and `LOWER IS BETTER` at the left, `HIGHER IS BETTER` and an arrow at the right. The arrow is drawn, not typed. |
| Header | One line: indicator, reference year, then the full name cut to what fits, measured in the chart's font. A thin rule above it opens the panel. |
| Sub-topics | Consecutive indicators of one sub-topic form a group. Where a group starts, the sub-topic's name stands in bold capitals over a dark rule, which replaces the thin one, with more space above. The sub-topic is named there once, not in every header. A topic with a single sub-topic has no headings, as the Indicators view has no bands for it. An indicator without a sub-topic is headed `OTHER` when the topic has named ones. |
| Tooltip | On a dot: country name, value and reference year. The score is gone. On a mean's triangle: the mean's name, its value and its count. |
| Highlight | Radio buttons in the sidebar, under the Topic selector: None (default), the region, the income group, "In both". Picking a group colours its countries and fades the other peers. Nothing is hidden and no dot moves. |
| Enlarging | A round button ends each sub-topic's heading line and each indicator's header line. It shows that sub-topic, or that indicator, alone, with strips 110px tall instead of 38px. Text and marks keep their size, so the view reads as before. "Show all indicators" and a close button, on the first line of the enlarged view, bring the others back. |
| Height | 137px per indicator, down from about 225px, and 26px per sub-topic heading. Enlarged, 209px per indicator. |
| Numbers | As before, every number drawn comes from the API. The ✓ compares two numbers the API sends. The app computes no mean. |
| Dependencies | `systemfonts`, to measure the header's text. It was already installed, as a dependency of `ggiraph`; the app now calls it directly. |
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
- **A grey band for each sub-topic**, as above the Indicators chart. It links the two views most clearly, but the
  chart already carries one light grey strip per indicator, and dark grey bands between them made it heavy.
- **A column of sub-topic names at the left**, each beside all its indicators. It costs no height, but every strip
  loses about 110px of width, and a long name wraps over several lines beside a group of one indicator.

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
- A panel that opens a group is 26px taller than the others, for the heading. The y scale is therefore free per
  panel (`facet_wrap(scales = "free_y")`), and a `geom_blank()` layer pins each panel's scale to `0` and the panel's
  own height. One unit stays one pixel in every panel, and every position is still measured from the panel's bottom.
- A group is a run of consecutive rows of `data$indicators` with the same `sub_category`. The module sorts the rows
  by sub-topic, so each sub-topic forms one run.
- `.swarm_offsets()` and `.format_peer_value()` are reused unchanged.
- Each peer dot carries a `data-membership` attribute (`extra_interactive_params`): `"region"`, `"income_group"`, or
  `"region income_group both"` for a country in both. The selected country's diamond does not carry it.
- `data_id = country_code` is kept, so hovering a dot still marks that country under every indicator.
- A mean the API does not give has no triangle and no row. The remaining rows close up.
- Each panel's header is drawn inside the panel (`ggtext::geom_richtext()`), not as a facet strip. A strip's height is
  a font metric, which differs between the machine that draws the chart and the one that tested it; a line inside the
  panel has a fixed height.
- Each panel's axis spans the peers' values, the three means and the country's own value.
- The table is 276px wide at every chart width, and wider only when a value is long: its last column is sized from
  the longest value drawn (about 7px a digit). The strip takes the rest.
- A mean's count is a text of its own, 4px after the mean's name. The name's width is measured in the chart's font,
  as the header's text is.
- The means are drawn with `ggiraph::geom_point_interactive()` with a `tooltip` and no `data_id`: hovering one names
  it, marks no country and fades nothing.
- The height is the sum of its parts: 57px above the first panel (title, margin), 127px per panel, 26px more for a
  panel that opens a group, 10px between panels, 33px under the last (key line, margin). That is 137px per indicator
  and 26px per heading. `.peer_means()` holds the three means' labels and fills for both the chart and the sidebar
  legend.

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
  income-group mean; one heading per sub-topic, in capitals, over the first panel of its group; no sub-topic in an
  indicator's header; `OTHER` for an indicator without a sub-topic; the taller panel and the dark rule where a group
  starts; each panel's y scale ending at the panel's own height; no heading for a single sub-topic; the chart's
  height growing by the headings' room.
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

## Second revision: sub-topic headings

The revised view dropped a cue the Indicators view has: its grey bands say which sub-topic each indicator belongs to
("Food and Nutrition", "Production", "Jobs"). The Distribution view named the sub-topic in grey in every indicator's
header, and nothing grouped the panels.

| What | Revised view | Second revision | Why |
|---|---|---|---|
| Sub-topic | In grey in each indicator's header | Once per group: bold capitals over a dark rule, above the group's first panel | Repeated on every line, it grouped nothing |
| Rule above a panel | Thin and grey on every panel | Dark and about 1.4px thick where a group starts, thin and grey elsewhere | The rules were already there; one weight more marks the level above |
| Space between panels | The same everywhere | 26px more above a group | Indicators of one group sit closer to each other than to the next group |
| Header | Indicator, year, sub-topic, full name | Indicator, year, full name | The heading names the sub-topic; the full name gets the room |
| Height | 137px per indicator | The same, and 26px per heading | Agriculture, with three sub-topics, goes from 1,039px to 1,117px |

A topic with a single sub-topic keeps the revised view unchanged: no heading, panels of one height. That is every
Prosperity topic, where the sub-topic has the topic's name, and Digital Trust.

## Third revision: enlarging a sub-topic or an indicator

The view shows every indicator of a topic at once, and that stays the default: it is the overview. But each strip is
only 38px tall, so the dots pile up. For Senegal's Agriculture, 15% of the peer dots overlapped another one in a
1900px window, and 41% in a 1000px one. The revision adds a way to see a subset alone, with room.

| What | Second revision | Third revision | Why |
|---|---|---|---|
| A subset alone | Not possible | A round button at the right end of each heading line and each header line shows that sub-topic, or that indicator, alone | The choice is made where the eye already is, and the sidebar gets no new control |
| Strip | 38px tall | 38px in the default view, 110px in an enlarged one | Room for the dots to spread. Agriculture's three sub-topics, enlarged, had no overlapping dot at 1900px and 2% at 1000px |
| Everything else in a panel | | Unchanged in an enlarged view: dots, text, table, means, header | The enlarged view reads exactly like the default one |
| Coming back | | "Show all indicators" and a close button, on the first line of the enlarged view, where the enlarge button was | |
| Header's full name | Cut by a character count | Cut by its measured width | The line now ends with a button, and the count let long headers run under it: seven did at 1000px, in the four topics looked at |
| Legend, About this view | | One row for the button, one sentence | The buttons are small |

Behaviour:

- An enlarged sub-topic keeps its heading, which says what is shown. Each of its indicators keeps its button. From
  one indicator, the way back is to the full view.
- A topic with a single sub-topic has no headings, so only its indicators have buttons, and the way back sits on the
  enlarged indicator's header line.
- A topic change returns to every indicator. A country change keeps the enlarged subset. If none of its indicators
  has data for the new country, every indicator shows.
- If the chart's top is above the window when a button is clicked, the page scrolls to it. The new chart is often
  much shorter, and the sidebar keeps the page long: without this it would be drawn out of sight.
- The highlight, the hover and the legend work as before. The highlight is still CSS, with no redraw.
- ggiraph's full-screen view has no buttons (see below).

How it is built:

- `plot_peer_distribution()` has one new argument, `focus`. `NULL` draws every indicator.
  `"group:<indicator_short>"` draws the sub-topic that indicator belongs to; `"indicator:<indicator_short>"` draws
  that one. Any other value, or an indicator not in the data, draws every indicator. `.peer_focus()` resolves it.
  Indicator ids, not names, identify the choice: an id needs no escaping in an HTML attribute.
- Whether headings are drawn is decided on the whole sector, before the rows are filtered.
- Enlarged, `strip_px` is 110 instead of 38. Every other position already derives from it. A panel is then 199px, or
  225px under a heading, and the chart 315px for one indicator under a heading, 524px for two, 942px for four and
  1,569px for People's seven.
- The buttons are in the interactive chart only: `ggiraph` point, segment and text layers that carry a `data-focus`
  attribute through `extra_interactive_params`, as the dots carry `data-membership`. Its value is the `focus` string
  the button asks for, or `"all"` for the way back. Like the means they have a tooltip and no `data_id`, so hovering
  one fades no dot. The icons are drawn with segments and arrowheads; as glyphs they would depend on the font.
- `distribution_focus_js()` in `R/app_ui.R` is one click listener on the document. A click on an element with
  `data-focus` sets the input `<theme>-focus`, whose id it derives from the chart's own id
  (`<theme>-plot_distribution`), with `priority: 'event'` so that a second click on the same button counts. No
  script is generated per button. An `onclick` attribute was ruled out: ggiraph turns the straight quotes inside it
  into typographic ones.
- `theme_server()` keeps the choice in `focus_r`, a `reactiveVal` set by `input$focus` and reset to `NULL` when
  `input$sector` changes, and passes it to the chart. Both observers read inputs only, never the data, so lazy
  fetching is unaffected.
- The header's text is measured with `systemfonts::string_width()` in `ggiraph::validated_fonts()$sans`. That is the
  Liberation Sans ggiraph ships, which the browser loads as a web font, so the measure holds on any machine. It is
  taken at 64 times the size and scaled down: at 96 dpi each letter's width is rounded to a whole pixel, which put
  one 67-character name out by 14px.
- ggiraph's full-screen view moves the chart's SVG out of its output element and into a modal, where a click can no
  longer say which theme it is for. One CSS rule hides the buttons there.

Tests added: a group focus and an indicator focus show the right panels, with the heading; the enlarged panel
heights, strip height and chart height; a focus that selects nothing gives the default view; each heading and
indicator has a button with the right `data-focus`, a tooltip and no `data-id`; the way back appears only when
enlarged; an indicator shown alone has no enlarge button; the static chart has no buttons; a long header stops short
of its button, a short one is whole. In the module: a click shows the subset and "all" restores it, a topic change
returns to every indicator, a country change keeps the subset, and enlarging fetches nothing; the legend's row and
the About sentence. On the page: the click script and the two CSS rules.

## Fourth revision: the count beside the mean's name

The table wrote "46 countries" on every mean row: three times per indicator, 21 times for Agriculture. The word says
nothing after its first reading, and the count stood in a column of its own, between a mean's name and its value.

| What | Third revision | Fourth revision | Why |
|---|---|---|---|
| Count | "46 countries", right-aligned in its own column | `(n=46)`, 4px after the mean's name, in the same small grey type | The word was repeated on every row, and the eye had to cross the count to get from a name to its value |
| Columns | Three: name, count, value | Two: the name with its count, the value | |
| Table width | 300px for ordinary values | 276px; the strip takes the 24px | 24px is what the longest country name allows (see below) |
| What "n" is | | The mean's tooltip is unchanged and says "46 countries"; "About this view" says it once | The chart itself no longer spells it out |

The rows keep their names. "World" was considered for "World mean"; the word "mean" says that the number is a simple
average of countries, not a weighted world aggregate.

How it is built:

- The count stays a text of its own, so it keeps its grey and its size (8.5pt) beside a name in the ink colour (9pt).
  It starts where the name ends, by the name's measured width (`text_px()`), plus 4px.
- In the first version the name and the count were one label. That was changed because the count had the name's
  weight and a value in the millions ran into it (see the first revision's table). Neither is the case here: the
  count is smaller and grey, and the room before the values is fixed by the layout.
- The names start 55px into the table, which leaves 176px before the value column. The widest line, "Income-group
  mean" with a three-digit count, takes 151px, so at least 25px stay free. The largest income group has 87 countries
  today, which makes it 144px. The longest of the API's 218 country names, cut to 28 characters and in bold
  ("Somalia, Federal Republic of"), takes 164px, so 12px stay free. The value column is sized at 7px a digit, a
  little more than a digit takes, so the gaps drawn are larger than these.

Given up: the counts no longer line up under each other. Each is read with its own mean; comparing them down a
column is not what the table is for.

Tests changed or added: the table's labels hold `(n=3)` and `(n=5)` and no "3 countries"; each count starts 4px
after its own name, and the three do not start in one column; a mean covering one country says "1 country" in its
tooltip and `(n=1)` in the table; the names start where a 276px table puts them, and further left when a value is
long; with counts of 58, 187 and 218 and an eight-digit value, every count ends at least 20px before its value; the
longest country name ends at least 10px before the country's value; an indicator the API gives no mean for still
draws, also alone, where there is no name to measure (`systemfonts` fails on an empty input, so `text_px()` returns
an empty result for one); the About sentence.

## Fifth revision: review of the enlarged views

Two faults found in review of the third revision, both fixed.

| What | Third revision | Fifth revision | Why |
|---|---|---|---|
| A sub-topic's button | `group:<id>`, the sub-topic's first indicator | `group:<id>,<id>`, all of its indicators | The choice outlives a country change. A country without that first indicator returned to every indicator, though it had others of the sub-topic: not what "Behaviour" above says |
| Keyboard | Mouse or touch only | Tab reaches each button, Enter or Space acts on it | An element inside an SVG can take the focus: the limit stated before was wrong |

How it is built:

- `.peer_focus()` shows the sub-topic of any listed indicator that is in the data, with all the indicators the data
  has for it, listed or not. `group:<id>` with one id is still accepted. Every indicator shows only when the data
  has none of those listed. Ids still identify the choice, so nothing needs escaping.
- The button's circle, and only it, carries `tabindex='0'`, `role='button'` and an `aria-label`, through
  `extra_interactive_params` like `data-focus`. The icon's lines and the words "Show all indicators" stay clickable
  but are not stops of their own. The `aria-label` is the tooltip's text unescaped: ggiraph writes a tooltip as
  HTML and any other attribute as text.
- `distribution_focus_js()` also listens for `keydown`. Enter or Space on a focused button sends its value as a
  click does, and `preventDefault()` keeps Space from scrolling the page. The chart is then drawn again and the
  focused button goes with the old one, so a `MutationObserver` on the chart waits for the new buttons and moves the
  focus to the first: "Show all indicators" after enlarging, the first heading's button after coming back.
- In an enlarged view the way back is now the first button drawn, as it is the first on the page: the Tab key
  follows the order in which the buttons are drawn, panel by panel.
- The focus ring is the browser's own.

Checked in headless Chrome on the test fixtures, at 1400px: the Tab key went through the five buttons of Energy from
the top down; Enter on "Enlarge Access" drew the two indicators and put the focus on "Show all indicators"; Space
there drew every indicator without scrolling the page; other keys did nothing; a click still worked. With Access
enlarged, a change to a country without one of its two indicators kept Access enlarged with the other.

Tests changed or added: a sub-topic's button lists all of its indicators; a group focus holds without the first of
them, takes in an indicator it did not list, and gives the default view without any; in the module, a new country
that lacks the sub-topic's first indicator keeps it enlarged; each button's circle has `tabindex`, `role` and
`aria-label`, and nothing else has a `tabindex`; a name with `&` is escaped once; the way back is the first button
of an enlarged view; the page's script handles Enter and Space.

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
- At the page's minimum width the table leaves the strip about 420px. Dots that no longer fit side by side stack to
  the strip's height and then overlap, as before.
- The sidebar legend scrolls out of view on a tall chart. The table's labels and the key line stay with the chart.
- A sub-topic's heading scrolls out of view in a long group, and the indicators' headers no longer repeat it. People's
  second group has seven indicators, about 980px.
- The chart's title is one line, not fitted to the width. A long topic name ("Global Infrastructure Finance") runs
  past both edges of a 726px chart. This predates the redesign's revisions.
- The table's value column is sized from a character count, not from measured text. A font much wider than Arial
  would bring a long value closer to the count before it.
- The counts do not line up under each other: each follows its own mean's name.
- "n" is explained by the triangles' tooltips and by the sidebar, not in the chart. An image of the chart alone
  relies on the convention.
- Taller strips do little for a very skewed indicator. Climate's Mitigation group, with Total GHG emissions, kept 34
  of its 151 dots overlapping when enlarged at 1900px (69 in the default view).
- With the keyboard, each button is a stop of the Tab key: fourteen for a topic of two sub-topics and twelve
  indicators. The dots and the means are still for the mouse only: their tooltips cannot be reached.
- From one enlarged indicator the way back is to the full view, not to its sub-topic.
- An enlarged group of four or more indicators is taller than a screen: 942px for four.
- ggiraph's full-screen view shows the chart as it was when opened, with no buttons: a subset cannot be chosen or
  left there. The image its download button saves includes the buttons.
- The enlarged subset is forgotten on a topic change, and on leaving the page.

## Verification

Done on 2026-12-18, locally, against the DEV API. Steps 1 and 4 were run on the view after the second revision,
steps 2 and 3 before it.

1. The test suite passes: 251 expectations, no failure, no warning.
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

4. After the second revision, in headless Chrome with scrollbars, for Senegal at viewports of 1900px and 1000px
   (Environment at 1000px only):
   - Agriculture, Climate, Environment (Planet), Global Infrastructure Finance (Infrastructure) and People showed
     one heading per sub-topic, in the theme's list order, each over a dark rule, and no sub-topic in any header;
   - Fiscal (Prosperity) and Digital Trust (Digital), with one sub-topic each, showed no heading and thin rules only;
   - the layout measured from the plot needed 1,112px for Agriculture (seven indicators, three headings) and 949px
     for Climate (six, two), against 1,117px and 954px requested: the 5px of slack the chart had before;
   - in the browser the chart was neither clipped nor followed by a gap, and no two texts overlapped, at both widths,
     including People's twelve indicators (1,828px);
   - each topic change drew the chart once, and a view left open for 30 s was not drawn again;
   - picking the region still coloured its dots with no redraw, and hovering a dot still marked the country under
     every indicator.

5. After the third revision, on 2026-12-21: the test suite passed (328 expectations, no failure, no warning). Then, in
   headless Chrome with scrollbars, for Senegal at viewports of 1900px and 1000px, with real mouse clicks:
   - the button on the Food and Nutrition heading showed its four indicators alone with 110px strips, in one draw
     (942px); an indicator's button inside it showed that indicator alone (315px); "Show all indicators" and the
     close button each restored the seven panels in one draw;
   - with the page scrolled so that the chart's top was 218px above the window (274px at 1000px), a click on the last
     indicator's button left the chart's top inside the window;
   - a topic change returned to every indicator, also on coming back to the first topic; a change of country to
     Kenya kept the enlarged Jobs group and drew once;
   - enlarged views of one, two, four and seven indicators (People's second group, 1,569px) were neither clipped nor
     followed by a gap, and no two texts overlapped;
   - Agriculture's overlapping dots went from 68 of 468 to none at 1900px, and from 191 of 468 to 10 at 1000px, its
     three sub-topics enlarged in turn;
   - picking the region coloured the enlarged view's dots with no redraw; hovering a dot still showed its tooltip and
     marked the country under each indicator shown; hovering a button showed its tooltip, faded no dot and showed a
     pointer; a view left enlarged for 30 s was not drawn again;
   - Macroeconomy (Prosperity), with one sub-topic, had buttons on its indicators only; one showed its indicator
     alone, and the close button restored the others;
   - in each of the 18 topics at 1000px, every header ended at least 5px before its button, and no text lay under a
     button; before the header was measured, seven headers ran under theirs in the four topics looked at;
   - in ggiraph's full-screen view the ten buttons were hidden, and they were back after leaving it.

6. After the fourth revision, on 2026-12-22: the test suite passed (342 expectations, no failure, no warning). Then:
   - measured in R on the four Planet topics for Senegal, at a 600px chart: every count ended at least 34px before
     its value, and at least 27px with counts of 58, 187 and 218 in place of the real ones; each of the 218 country
     names, set in Senegal's place, ended at least 15px before the value, the tightest being Environment, whose
     values run to eight digits;
   - in headless Chrome with scrollbars, for Senegal at viewports of 1900px and 1000px, in each of the 18 topics:
     every mean row had its count, between 3.2px and 3.4px after its name as the browser measures the two texts;
     every count ended at least 33px before its value; no two texts overlapped; no text gave a count in words; the
     lowest mark was 13px to 15px above the chart's bottom edge, and Agriculture and Climate had the heights they
     had before;
   - Agriculture's strip was 1,065px wide at 1900px, against 1,042px before, and 409px at 1000px, against 386px;
   - a region mean's tooltip read "Region mean", then "14.57 · 47 countries", and marked no country; picking the
     region coloured its dots with no redraw; hovering a dot showed its tooltip and marked the country under the
     other indicators; the button of a sub-topic showed it alone in one draw, with the same table;
   - at 1000px every header still ended at least 5px before its button.

   The measurements and the browser run were made before `text_px()` was made to accept an empty input; that
   changes nothing for a table that has rows.

Not checked: the view on Connect. ggiraph draws with the Liberation Sans it ships and the browser loaded that font
from the app (`document.fonts` listed it as loaded), so the text should measure the same there; that was confirmed
locally only.
