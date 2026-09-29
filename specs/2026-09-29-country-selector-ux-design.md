# Country selector and Sectors-view UX — design

**Status:** approved design · 2026-09-29, revised the same day after the DEV review
**Repository:** `cpf-report` only (no API or data change)
**Builds on:** [Multi-theme design](2026-09-25-multi-theme-design.md) §4

## Why

The multi-theme work put the country choice in the page header as a static `selectInput("iso")`, right-aligned. On DEV
it is hard to use:

- The control is about 70px wide, and its dropdown wraps names: "São Tomé and Príncipe" takes four lines.
- The top-right corner reads as a utility slot (sign-in, help), not as the control that sets the whole page. It comes
  last in reading order, and when open it covers the Performance summary.

A review of the page for this change found five more issues:

| # | Finding |
|---|---------|
| 1 | Peer-group codes (SSF, LMC, LIC …) label every bar and appear in the summary, but only the ⓘ popovers explain them. |
| 2 | The legend explains the three reds of the country bar, not the blue income-group bars or the yellow region bar, and it sits in the right-hand column, away from the charts. |
| 3 | The right-hand column takes up to 260px from the charts, and the Performance summary — the one-sentence answer — sits at the side. |
| 4 | Bootstrap 3 draws a 1px grey box around the active tab, on top of the underline. It also makes tabs shift by 1-2px when you switch. |
| 5 | A lighter red means better performance, so the strongest colour marks the weakest result. Flagged only: the encoding is a methodology decision. |

## Root cause of the narrow selector

`.header-country .form-group { display: flex }` makes the `<div>` wrapping the `<select>` a flex item, which shrinks to
its content — the selected name. `selectInput(width = "260px")` sizes only the outer `.form-group`. Selectize then sizes
its dropdown to the control, so the options wrap.

## Decisions

| Topic | Decision |
|---|---|
| Placement | The header is one row, led by the selector and its peer groups on the left, where reading starts, with the title on the right. It stays above the theme tabs, so the page hierarchy matches the data: country, then theme, then view, then sector. |
| Width | The select's wrapper fills the input container (`flex: 1`), which is 360px wide. The longest of the 218 names, "St. Vincent and the Grenadines", fits on one line. |
| Control | Stays `shiny::selectInput()`. It sets selectize's `nonempty`, so the selection can't be cleared; a placeholder would never show. |
| Peer groups | Under the selector: "Lower middle income (LMC) · Sub-Saharan Africa (SSF)". It reads `masters$countries`, which already carries `/countries`'s `income_group`, `income_group_code`, `region` and `region_code`. No new API call. The line is `aria-live="polite"`, so a country change is announced. Countries the API does not classify read "Not classified (INX)", as the API names them. |
| Sectors view | The Performance summary heads the sidebar as a white card. The main area holds the grid title, the grid, its footnotes and the legend. The right-hand column goes, and the main panel takes 9 columns, so the grid fills the row. |
| Legend | Below the grid, after the footnotes. Titled "Bar colours". It covers all five fills: the three country tiers ("Country: …"), "Region" and "Income groups", in the bars' top-to-bottom order. It stays free of data. |
| Tabs | Active tabs lose Bootstrap's border box and keep only the underline. |

## Invariants kept

- **One global country.** `iso` stays a single input, and `app_server()` passes one `iso_r` to every `theme_server()`.
- **A static selector.** The selector is still built in `app_ui()`.
- **Lazy fetching.** The peer-group output sits outside the theme tabs, but it reads only the startup masters, never a
  theme's data, so no theme fetches for it.
- **No new colours.** The header text reuses `rgba(255, 255, 255, …)`, and the legend reuses `cpf_palette` tokens.

## Revised after the DEV review

The first version put the selector on a second header row under the title, and the summary and legend above the grid.
On DEV:

- the selector row looked cramped against the theme tabs;
- the top of the Sectors view was too busy, and the grid started about 470px down;
- the sidebar left the bottom left of the page empty.

A fourth issue predates this change. `shiny::mainPanel()` defaults to 8 columns, so beside the 3-column sidebar every
theme used 11 of 12, leaving an empty strip on the right.

The decisions above are the revised ones.

## Costs

- **Wrapping on laptops.** The title block is about 600px wide with the DEV badge. At 1366px wide the header wraps
  onto two rows whenever the peer line is long, with the title kept right-aligned. Without the badge, as in PROD, it
  stays on one row for typical peer lines.
- **Sidebar length.** The summary card lengthens the sidebar by about 150–190px.

## Tests

- **`fx_masters()$countries`** gains the four classification columns and a third country (Mexico: LCN, UMC).
- **`app_server`** names the selected country's peer groups, for Senegal and then Mexico, with the data fetch stubbed.
- **`app_ui`** renders the peer-group output once, between the header and the theme tabs, with `aria-live`, and
  puts the country selection before the title.
- **`theme_ui`** places the summary in the sidebar, the legend after the last sector panel, and the main panel in
  9 columns.
- **The legend** shows all five `cpf_palette` fills and the "Region" and "Income groups" labels.

**Manual checks, on DEV:**

- The open dropdown is as wide as the control, and long names sit on one line.
- The dropdown overlays the tab band and the plots, and the data drawer covers it.
- The page lays out correctly at 1366px wide.
- No tab is boxed.
- The `[CPF API]` log shows `/get_data` only for the visible theme.
