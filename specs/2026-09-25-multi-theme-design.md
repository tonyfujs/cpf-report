# Multi-theme CPF Diagnostics — design

**Status:** approved design · 2026-09-25
**Repositories:** `cpf-indicator-selection`, `cpf-data360-sync`, `cpf-api`, `cpf-report`, `cpf-methodology`
**Current architecture:** [README → System architecture](../README.md#system-architecture)

## Why

The dashboard covers one theme, Planet. It has to grow to several: Infrastructure next, and possibly People, Prosperity
and Digital later (all five were in the indicator YAML until July 2026). Every theme uses the same views and the same
methodology. Only the indicator list differs, and each theme's team owns its list.

Today Planet is built into every layer:

- `cpf-data360-sync` accepts only Planet's four sector keys (`SECTOR_KEY_MAP`) and writes fixed pin names, so a run for
  another theme would overwrite Planet's pins.
- `cpf-api` has no theme concept, and silently ignores unknown query parameters.
- `cpf-report` hard-codes the four sectors in about ten places and positions its click targets by hand over a 2×2 image.
  Any other sector name crashes both of its plot functions.

**Goal:** users pick a theme from tabs in the page header and get a self-contained dashboard for it. Once this is built,
adding a theme is a data change — a new list plus an index entry — with no code change in any repository.

## Decisions

| Topic | Decision |
|---|---|
| Vocabulary | **theme**, end to end: YAML, pins, API and R. It replaces "pillar" and "vertical". In R the registry is `themes_master`; the ggplot helper `cpf_theme()` keeps its name. |
| Sectors per theme | Vary by theme. The Sectors view lays out N panels. |
| Indicator lists | One independent list per theme, owned by that theme's team. A series that two themes need appears in both lists. An indicator is identified by `(theme, short_name)`. |
| Navigation | Theme tabs in the page header. The country selection is global and carries over between themes. Each theme keeps its own sector, sub-tab and data-drawer state. |
| Backend | Per-theme datasets: one sync job, per-theme pins, one shared country reference, and a themes index. |
| Page title | "Country Diagnostics - World Bank". "CPF" stays out of the title, as commit `0a6655f` intended. |

## Architecture

**A theme is the unit of ownership and of isolation.** One list produces one dataset, one API snapshot and one UI module.
All themes share the methodology, the country reference (and so the peer groups), the chart encodings and the app shell.

```mermaid
flowchart LR
    subgraph selection["cpf-indicator-selection"]
        direction TB
        idx["themes.yaml<br/>index · tab order"]
        tpl["themes/planet.yaml<br/>Planet team"]
        tin["themes/infrastructure.yaml<br/>Infrastructure team"]
    end

    job["cpf-data360-sync<br/>one job · per theme:<br/>validate → fetch → publish"]

    subgraph board["Connect pins board"]
        direction TB
        obs[("cpf_observations_&lt;theme&gt;<br/>cpf_metadata_&lt;theme&gt;")]
        ref[("cpf_country_reference<br/>shared")]
        tix[("cpf_themes<br/>index · written last")]
    end

    api["cpf-api<br/>one snapshot per theme"]
    rep["cpf-report<br/>theme tabs · one module per theme"]

    idx --> job
    tpl --> job
    tin --> job
    job --> obs
    job --> ref
    job --> tix
    tix -->|"read at startup"| api
    obs --> api
    ref --> api
    api -->|"/themes · /indicators?theme= · /get_data?theme="| rep

    classDef repo fill:#5DA5DA,stroke:#2d6a9f,color:#fff
    classDef store fill:#BFBD3B,stroke:#8a881f,color:#000
    class idx,tpl,tin,job,api,rep repo
    class obs,ref,tix store
```

### 1. Indicator lists — `cpf-indicator-selection`

- **`themes.yaml`** is an ordered index of `{id, name, file}`, maintained by the platform owner.
  - Its order is the tab order in the app.
  - Listing a theme publishes it, so a team can draft its file before it goes live.
  - An `id` is lower-case letters, digits and underscores, starting with a letter. It becomes a pin-name suffix in the sync
    job and a Shiny module namespace in the app.
- **`themes/<id>.yaml`** holds one theme's list. Each team owns its file through `CODEOWNERS`.
  - Each sector has a display `name`, unique within the file. This replaces `SECTOR_KEY_MAP` in the sync job, and keeps
    acronyms such as "ICT" intact.
  - Indicators keep today's seven fields.
  - **List order is display order** — for sectors, sub-categories (`group`, in order of first appearance) and indicators.
    It replaces `INDICATOR_ORDER` / `SUB_CATEGORY_ORDER` in `cpf-report`.
  - `short_name` must be unique within a file. The same `short_name` may appear in another theme's file.
- **CI** (new; the repository has none): on each pull request, validate the index and every file — schema, `id` format,
  the `direction` enum, uniqueness, and agreement between the index and the files.
- **Migration:** `themes/planet.yaml` holds today's `planet:` block in the new shape. `indicator-selection.yaml` stays until
  the new sync job is live.

```yaml
# themes.yaml
themes:
  - id: planet
    name: Planet
    file: themes/planet.yaml
  - id: infrastructure
    name: Infrastructure
    file: themes/infrastructure.yaml
```

```yaml
# themes/infrastructure.yaml (illustrative)
sectors:
  - name: Energy
    indicators:
      - short_name: access_to_electricity
        dataset_id: WB_WDI
        indicator_id: WB_WDI_EG_ELC_ACCS_ZS
        full_name: Access to electricity (% of population)
        group: Access
        direction: higher_is_better
        label: Access to electricity
```

### 2. Data pipeline — `cpf-data360-sync`

- One Connect job loops over the themes in the index. For each theme it validates the file, fetches the observations, and
  writes two pins with **today's schemas**: `cpf_observations_<id>` and `cpf_metadata_<id>`. The metadata's `pillar` key
  becomes `theme`.
- `cpf_country_reference` is written once per run, so every theme's peer groups come from the same classification snapshot.
- The last write is the **`cpf_themes` index pin**:

  ```json
  {"schema_version": 1, "generated_at": "…", "reference_pin": "cpf_country_reference",
   "themes": [{"theme_id": "planet", "theme_name": "Planet", "order": 1,
               "observations_pin": "cpf_observations_planet", "metadata_pin": "cpf_metadata_planet",
               "generated_at": "…"}]}
  ```

- **Failure isolation:**
  - A theme is not published if its file fails validation, or if one of its sectors ends up with no indicator data. Its
    previous pins and its index entry stay as they were.
  - The job always publishes the healthy themes. If any theme failed, it then exits non-zero so Connect alerts the owner.
  - A theme removed from `themes.yaml` drops out of the index pin. Its old pins can then be deleted by hand.
- Remove `SECTOR_KEY_MAP` and `CPF_PILLAR`. An optional `CPF_THEMES` (comma-separated ids) restricts a run, for local
  testing. Themes it skips keep their previous index entries.
- **Tests:** parsing several themes, the same `short_name` in two themes, per-theme failure isolation, and the index contents.

### 3. API — `cpf-api`

- **Startup:** read `cpf_themes`, then load one `Snapshot` per theme plus the shared reference.
- **Legacy mode:** with no index pin, today's `cpf_observations` / `cpf_metadata` load as theme `planet`. This lets the API
  ship before the new sync job.

| Endpoint | Change |
|---|---|
| `GET /themes` | **New.** Returns `[{theme_id, theme_name, order, generated_at}]`. |
| `GET /get_data?country=&theme=` | `theme` is optional and **defaults to `planet`**. An unknown theme returns 404 listing the valid ids; today an unknown parameter is ignored and Planet comes back with a 200. A top-level `theme` field echoes the theme served. The four tables are unchanged. A country with no data in the theme returns 404, as today. |
| `GET /indicators?theme=` | Defaults to `planet`. Records come in list order and carry a `theme` field. |
| `GET /countries`, `/regions`, `/income_groups` | Unchanged; they don't depend on the theme. |

- The benchmarking maths is unchanged. Each request runs on one theme's snapshot, so two themes that share a sector name or
  a `short_name` can never mix. Latency per request stays close to today's (measured locally: about 0.75 s per theme,
  against 1.7–3 s for one combined snapshot).
- `aggregation_exclusions.yaml` becomes keyed by theme. A mismatch with a theme's indicators logs a warning instead of
  aborting startup.
- **Tests:**
  - a call without `theme` returns today's response plus the echo;
  - an unknown theme returns 404;
  - two themes that share a sector name and a `short_name` stay isolated;
  - legacy mode loads.

  `test_main.py`'s "exactly four keys" assertion changes to allow for the echo.

### 4. App — `cpf-report`

**Startup data, loaded once per process.** A new `load_app_masters()` loads the countries, regions, income-group codes and
`themes_master`. Both `app.R` and `run_app()` call it. Today `/countries` is called once per session, and `/income_groups`
on every country change.

**Theme registry** — new file `R/themes_master.R`:

- `load_themes_master()` calls `/themes`, then `/indicators?theme=<id>` for each theme.
- Against an API without `/themes`, it catches httr2's `httr2_http_404` condition and falls back to a single Planet theme.
- The pure function `build_themes_master()` returns, per theme and in tab order: `id`, `name`, `sectors`,
  `sub_categories[[sector]]`, `indicators[[sector]]` and `indicator_ids`.
- Display order comes **only from `/indicators`**; the API sorts `/get_data` rows alphabetically.
- Theme ids are validated, because each one becomes a Shiny module namespace.

**Shell** — `R/app_ui.R`, `R/app_server.R`:

- The header holds the title, the `ctx_info("overview")` marker, and a **static** country `selectInput`. The current
  `renderUI` selector triggers a second `/get_data` call at every session start.
- Below the header sit the top-level theme tabs, styled as the primary navigation level.
- `methodology_context_tags()` stays once in `<head>`.
- The server keeps the country reactive and calls `theme_server()` once per theme.

**Theme module** — new file `R/mod_theme.R`:

- `theme_ui(id, theme)` and
  `theme_server(id, theme, country_r, countries, regions_master, income_group_codes, fetch_data = fetch_cpf_api_data)`.
- It holds what `app_server()` does today, driven by the theme's sectors:
  - the sidebar: the Sector select (relabelled from "Subcategory"), the View data button, and "About this view" text that
    names the theme;
  - the `sectors` / `indicators` sub-tabs, switched with `updateTabsetPanel()` instead of injected jQuery;
  - the data drawer, namespaced and kept inside the theme's tab;
  - the performance summary and the colour legend.
- `fetch_data` is a parameter so tests can replace it.

**Lazy fetching.** Shiny suspends outputs in hidden tabs, so a theme calls `/get_data` only once its tab is shown. Two rules
keep that true: every per-theme output, the drawer included, stays inside its theme's tab, and no observer reads the data
reactive. Switching back to a theme does not fetch again; a country change fetches only for the visible theme.

**Sectors view for N sectors:**

- A CSS grid with two equal columns and ⌈N/2⌉ rows, one `plotOutput` per sector.
- The x-limits stay shared across the theme's sectors, as today (`[0, max × 1.2]`).
- Every panel shows its y-axis labels. Today the right-hand panels hide them, which widens their plot area, so the same
  value draws a longer bar there.
- Each panel has a labelled button, "View {sector} indicators", and the plot stays clickable as it is today.
- The title and footnote become HTML. `gridExtra` and the `bar_slot_pt` branch are removed.

**Data gaps.** A sector missing from the API response shows a "No data" message on its own panel; today it blanks the whole
grid. A 404 for a theme and country shows the theme's empty state.

**Ordering.** `apply_indicator_ordering(data, indicator_order)` and `apply_subcategory_ordering(data, subcategory_order)`
take their order from `themes_master`. `INDICATOR_ORDER` and `SUB_CATEGORY_ORDER` are deleted from `R/constants.R`.

**Colours and labels:**

- A new `cpf_palette$income_group` (`#5DA5DA`) fills the income-group bars in every theme.
- The per-sector colour lookup and the `subcategory_colors` parameter are removed.
- Sector labels render exactly as written. `str_to_title()` is no longer applied (it would turn "ICT" into "Ict"), so
  Planet's "Climate Change" title becomes "Climate change".

**API client:**

- A new internal `cpf_api_get()` serves the calls this change adds or touches: `get_themes()`,
  `get_indicators_master(theme)` and `fetch_cpf_api_data(country_code, theme)`.
- `assert_theme_echo()` checks that the response's `theme` matches the request. A missing echo is accepted only for
  `planet`, which is what the current API returns.
- The three untouched clients — `get_income_groups()`, `get_regions_master()` and `read_countries_api()` — keep their
  `>= 400` branches, which never run because httr2 throws first. They are left as they are.

#### Design system

Hard-coded values that block themes, and what replaces them:

| Where (`cpf-report`) | Hard-coded today | Becomes |
|---|---|---|
| `R/app_ui.R` sector select; three `sectors <- c(…)` vectors in `R/app_server.R` | The four Planet sector names | `themes_master[[id]]$sectors` |
| `R/app_ui.R` sector overlays; the `click_*` observers in `R/app_server.R` | Four invisible buttons positioned in %, and four observers | One labelled control per sector panel |
| `R/app_ui.R` header and "About this view" | "Planet" in the title and the help text | "Country Diagnostics - World Bank"; the help text names the theme |
| `R/constants.R` `INDICATOR_ORDER`, `SUB_CATEGORY_ORDER` | Ordering keyed by sector name, already out of date | List order from `themes_master` |
| `R/viz_design.R` `cpf_subcategory_colors`; both plot functions in `R/excel_plots.R` | A per-sector colour lookup that **crashes** for any other sector name | One income-group role token |
| `R/app_ui.R` sector select label | "Subcategory" | "Sector" |

New patterns. They reuse the header gradient, the `.nav-tabs` styles and existing `cpf_palette` values; no new colours.

| Pattern | Design | States | Accessibility |
|---|---|---|---|
| **Theme tab bar** | Top-level tabs on the dark header: white text, `#4A90D9` underline on the selected tab. The CSS is scoped so the grey Sectors / Indicators sub-tabs keep their current style. | default, hover, selected, focus-visible | Bootstrap tablist; the theme name is the tab text |
| **Sector panel** | A card per sector: a header with the sector name and "View indicators →", then its bar chart. Two-column grid; an odd last panel stays half width. | default, hover, focus-visible, loading, no data | A real button named "View {sector} indicators". The current overlays have no accessible name. |
| **Empty state** | "No {Theme} data is available for {Country}." | — | Plain text in the view, not an error |

#### Tests

`cpf-report` has no tests today. Add `testthat`:

- A helper sources `R/` in `app.R`'s order. Run the suite with `testthat::test_dir("tests/testthat")`, not
  `devtools::test()`, which also sources the gitignored `R/TMP.R`.
- `testthat` and `withr` go in DESCRIPTION `Suggests`; `tests` goes in `.rscignore`.
- Fixtures, with no network access:
  - an Infrastructure theme with three sectors, one of them "ICT and digital";
  - interleaved sub-categories;
  - a Planet theme that also has a "Water" sector;
  - `/get_data` tables sorted alphabetically, as the API returns them.
- Coverage:
  - the API client, against mocked responses;
  - `build_themes_master()`;
  - plot labels and fills;
  - `theme_server()` through `shiny::testServer()` with a fake fetch function;
  - the UI: one tab per theme, and no duplicate DOM ids.

`testServer()` renders outputs eagerly, so lazy fetching is checked by hand from the request log.

### 5. Methodology — `cpf-methodology`

All themes share one methodology document. Its subtitle ("CPF Planet Diagnostics") and two Planet-flavoured passages — the
`direction` examples and the `region-benchmark` wording — become theme-neutral. No context key changes, so the contract with
`cpf-report` is unaffected.

## Rollout

Every step leaves the system working.

| # | Repository | Step | Why it's safe |
|---|---|---|---|
| 0 | selection | Add `themes.yaml`, `themes/planet.yaml`, CI and `CODEOWNERS` | The current sync job still reads `indicator-selection.yaml` |
| 1 | api | Deploy the theme-aware API with its legacy mode | Calls without `theme` behave as today |
| 2 | sync | Deploy the multi-theme job, render it, restart the API | The API moves from the legacy pins to the index |
| 3 | report | Deploy the multi-theme app. It can be built in parallel with steps 1–2. **Prerequisite:** the Planet team confirms the order of its list, because the app now follows list order instead of the out-of-date constants. | Without `/themes` the app runs Planet-only |
| 4 | selection | The Infrastructure team adds its file and index entry → render → restart the API, then the app | The first real second theme |
| 5 | methodology | Theme-neutral wording | Independent of the other steps |
| 6 | all | Delete the legacy pins and `indicator-selection.yaml`. Update README → System architecture (diagrams, contracts, an "Add a theme" row in the change-propagation table), `CLAUDE.md` and `.github/copilot-instructions.md`. | Cleanup |

**Adding a theme afterwards:** add its file and an index entry, render the sync job, restart the API, then restart the app
(`themes_master` is built at app startup). No code changes.

**Before step 1, confirm which cpf-api build is deployed.** The API work builds on the pins-based cpf-api (branch
`data360-backend-refactor`, 79 commits ahead of `main`), but the deployment records committed in that repository still show
an April 2026 Excel-based build. If that build is what runs in production, deploying the pins-based API comes first.

## Verification

- Per repository: the selection CI; the sync and API pytest suites, extended as above; `testthat` in `cpf-report`.
- The app against **today's production API**: the log shows `/themes` returning 404 and the fallback; one Planet tab; one
  `/get_data` call per page load.
- The app against **the new API on dev** (`CPF_USE_DEV_API=true`):
  - one tab per theme;
  - switching to a theme fetches once, and switching back doesn't fetch again;
  - the country carries over between themes;
  - each theme keeps its own sector, sub-tab and drawer;
  - panels have equal widths and identical x ticks;
  - Tab, then Enter, on "View {sector} indicators" opens that sector;
  - indicator order matches `get_indicators_master(theme = …)`;
  - income-group bars are `#5DA5DA` in every theme;
  - a sparse country shows a per-panel "No data" message, and a country with no data in the theme shows the empty state.
- End to end, locally: a folder board with Planet and a three-indicator Infrastructure fixture → API → app.

## Revisit as the system grows

- Sync runtime grows with the total number of indicators, because fetches run one after another. Parallelise them, or split
  into per-theme jobs.
- API memory grows with each theme's snapshot (Planet alone has about 141,000 observation rows). Use categorical dtypes, and
  cache `(theme, country)` results.
- Theme-specific methodology notes, deep links (`?theme=&country=`) and a cross-theme overview, if they are asked for.
- No automated contract test spans the repositories. A shared fixture could be checked by both the API and the app test
  suites.

## Known issues outside this design

- `cpf-api`'s docs and code disagree on `mean_pr_*`. The code takes the percentile of the group's mean raw value; the docs
  describe the mean of the group's percentile ranks. The methodology text should match the code.
- In `cpf-report`, `sector_color()` and `palette_sequential()` have the same colour-lookup crash as the plot functions; the
  app doesn't call them.
- In `cpf-report`, the performance summary inserts sector and country names into HTML without escaping.
- `cpf-api` local runs fail on the owner-prefixed pin-name defaults, which a folder board rejects.
- `cpf-data` is an obsolete predecessor pipeline and can be archived.
- `cpf-report`'s README and `CLAUDE.md` still describe `cpf-methodology` as not yet created.
