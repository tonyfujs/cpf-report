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

### Seams and owners

Each seam has one artifact, one owner per side, and a test on each side. The per-repository plans are written against
this table.

| Seam | Artifact | Producer (owns) | Consumer | Tested by |
|---|---|---|---|---|
| selection → sync | `themes.yaml`, `themes/<id>.yaml` (7 fields + optional `sector_mean`) and their JSON Schema | `cpf-indicator-selection` (schema, CI) | `cpf-data360-sync` (validates against the same schema, plus the cross-file rules) | selection CI; sync parser tests |
| sync → api | `cpf_themes` index (pin names as written), `cpf_observations_<id>`, `cpf_metadata_<id>` (`records` in list order, `sector_mean` in `indicator_metadata`), `cpf_country_reference` | `cpf-data360-sync` | `cpf-api` (reads the index named by `CPF_PIN_THEMES`) | sync: index contents, record order; API: verbatim names, skipped theme, legacy switch |
| sync → api, on Connect | Viewer access for the API on every pin | whoever runs the rollout (manual grant per new pin) | `cpf-api` | — (runbook: Rollout steps 2 and 4, "Adding a theme") |
| api → report | `/themes`; `?theme=` on `/get_data` and `/indicators`; the `theme` echo; `/indicators` in list order; 404 = no data, 422 = unknown theme | `cpf-api` | `cpf-report` (`R/utils.R`, `R/themes_master.R`) | API endpoint tests; report API-client tests against mocked responses |
| methodology → report | Context keys (`CPF_CONTEXT_KEYS`), theme-neutral wording | `cpf-methodology` | `cpf-report` | `validate_context.py` |

The seams are the same on the DEV and PROD chains (see Environments). Only the names differ — DEV pins carry the `dev_`
prefix and the DEV API reads `dev_cpf_themes` — and each chain needs its own viewer grants.

### Environments

Goal: every breaking change is tested on a DEV chain before PROD. Four repos (cpf-indicator-selection, cpf-data360-sync,
cpf-api, cpf-report) each have a `DEV` branch (uppercase, as cpf-api already has) and `main`.

| Component | DEV | PROD |
|---|---|---|
| cpf-indicator-selection | branch `DEV` | branch `main` |
| cpf-data360-sync | Connect content tracking `DEV`; vars `CPF_SELECTION_REF=DEV`, `CPF_PIN_PREFIX=dev_` → writes `dev_cpf_themes`, `dev_cpf_observations_<id>`, `dev_cpf_metadata_<id>`, `dev_cpf_country_reference` (owner-qualified on Connect) | content tracking `main`; `CPF_SELECTION_REF` unset (= `main`), no prefix |
| cpf-api | content `dev-cpf-api` (exists) tracking `DEV`; `CPF_PIN_THEMES=<sync-owner>/dev_cpf_themes` | content `cpf-api` tracking `main`; `CPF_PIN_THEMES=<sync-owner>/cpf_themes` |
| cpf-report | DEV content tracking `DEV`; `CPF_USE_DEV_API=true` (shows the DEV banner) | content tracking `main` |
| cpf-methodology | optional: DEV app may set `CPF_METHODOLOGY_URL` to a DEV render | unchanged |

The API needs no code change for DEV (§3). The sync job gains `CPF_SELECTION_REF` and `CPF_PIN_PREFIX` (§2), and the app
a DEV banner (§4).

**Branch workflow (all repos):** feature branch from `DEV` → PR into `DEV` (CI green) → Connect redeploys the DEV content
(git-backed, tracks `DEV`) → check the DEV chain → PR `DEV` → `main` → PROD content redeploys. Hotfixes: branch from
`main`, PR into `main`, then merge `main` back into `DEV`. `manifest.json` is regenerated on the feature branch and travels
with the PRs.

**One-time setup** (the per-repository plans reference this checklist):

- [ ] 1. selection, sync, report: create `DEV` from `main`. cpf-api: fast-forward `DEV` to `data360-backend-refactor` (DEV
  is an ancestor, 13 commits behind); `main` catches up at the PROD promotion.
- [ ] 2. Branch protection on `DEV` and `main`: PRs required, CI required where it exists; CODEOWNERS review on both.
- [ ] 3. Connect: create the DEV sync content (git-backed, branch `DEV`) and the DEV report content if missing; point
  `dev-cpf-api` at `DEV`. Set the variables above. Grant `dev-cpf-api` viewer access to the `dev_*` pins after the first
  DEV render (manual, as for PROD).

**Protect the PROD pins.** A sync build without `CPF_PIN_PREFIX` support ignores the prefix and writes the PROD pin
names, overwriting production. So:

- Do not schedule or render the DEV sync content until the `CPF_PIN_PREFIX` support is merged into the sync `DEV` branch
  (rollout step 2) **and** the content has redeployed from that commit.
- Make its first render a manual "Render now" with `CPF_PIN_PREFIX=dev_` set. Afterwards, check in Connect that only
  `dev_*` pins have a new version and no PROD pin changed. Only then add a schedule.

### 1. Indicator lists — `cpf-indicator-selection`

- **`themes.yaml`** is an ordered index of `{id, name, file}`, maintained by the platform owner.
  - Its order is the tab order in the app.
  - Listing a theme publishes it, so a team can draft its file before it goes live. Listed on `DEV` only, it publishes to
    the DEV chain only (see Environments).
  - An `id` is lower-case letters, digits and underscores, starting with a letter. It becomes a pin-name suffix in the sync
    job and a Shiny module namespace in the app.
- **`themes/<id>.yaml`** holds one theme's list. Each team owns its file through `CODEOWNERS`.
  - Each sector has a display `name`, unique within the file. This replaces `SECTOR_KEY_MAP` in the sync job, and keeps
    acronyms such as "ICT" intact.
  - Indicators keep today's seven fields, plus one optional field, `sector_mean` (default `true`). `sector_mean: false`
    keeps an indicator in the per-indicator views but out of its sector's average. It replaces `aggregation_exclusions.yaml`
    in `cpf-api`, so the theme team that owns the list also owns this choice.
  - **List order is display order** — for sectors, sub-categories (`group`, in order of first appearance) and indicators.
    It replaces `INDICATOR_ORDER` / `SUB_CATEGORY_ORDER` in `cpf-report`.
  - `short_name` must be unique within a file. The same `short_name` may appear in another theme's file.
  - Sector names must be unique within a file **after ignoring case, spaces and underscores**, because the app matches
    sectors that way (`.norm_sector()`).
- **Schema ownership:** this repository owns the list schema as a JSON Schema file (index and theme files). Its CI and the
  sync job both validate against that one file; the sync reads it together with the lists, from the branch named by
  `CPF_SELECTION_REF` (`main`, or `DEV` on the DEV chain). The rules a JSON Schema cannot express — unique ids, unique
  `short_name`s, unique sector names, and the index agreeing with the files — are the ones listed above, and both sides
  implement them.
- **CI** (new; the repository has none): on each pull request (into `DEV` or `main`), validate the index and every file against the schema and
  the rules above.
- **Migration:** `themes/planet.yaml` holds today's `planet:` block in the new shape, with `sector_mean: false` on
  `total_ghg_emissions` (today's only exclusion). `indicator-selection.yaml` stays until the new sync job is live.
  - **Keep Planet's four sector names** (`Agriculture`, `Climate change`, `Environment`, `Water`) until step 3 is live.
    From step 2 the new sync publishes them from this file, and the app deployed until step 3 hard-codes them: a renamed
    sector hits the `stop()` in `prep_bar_input_country_vs_groups()` and breaks the whole Sectors grid.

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
  becomes `theme`, and each `indicator_metadata` entry carries the list's `sector_mean` flag.
- `records` in each metadata pin stay in **list order** (sectors, then indicators). The app takes its display order from
  them through `/indicators`, so this is part of the contract.
- `cpf_country_reference` is written once per run and shared by every theme.
- The last write is the **`cpf_themes` index pin**:

  ```json
  {"schema_version": 1, "generated_at": "…", "reference_pin": "<owner>/cpf_country_reference",
   "themes": [{"theme_id": "planet", "theme_name": "Planet", "order": 1,
               "observations_pin": "<owner>/cpf_observations_planet", "metadata_pin": "<owner>/cpf_metadata_planet",
               "generated_at": "…"}]}
  ```

- **Pin names follow the board.** pins-python accepts only `owner/name` on Connect (unless `PINS_ALLOW_RSC_SHORT_NAME=1`)
  and only bare names on a folder board. On Connect the job writes `<its own account>/cpf_…` (from `board.user_name`); on a
  folder board it writes bare names. The index lists the names exactly as written, so the API uses them verbatim.
- **Failure isolation:**
  - A theme is not published if its file fails validation, or if one of its sectors ends up with no indicator data. Its
    previous pins and its index entry stay as they were.
  - The job always publishes the healthy themes. If any theme failed, the final cell of `cpf-data360-sync.qmd` raises,
    which fails the render so Connect alerts the owner. (The `.qmd` is the scheduled entry point, not `main()`.)
  - A theme removed from `themes.yaml` drops out of the index pin. Its old pins can then be deleted by hand.
- **Settings:**
  - Remove `SECTOR_KEY_MAP`, `CPF_PILLAR`, `CPF_PIN_OBSERVATIONS` and `CPF_PIN_METADATA`. The last two cannot name
    per-theme pins; left set on the Connect content, they would make every theme write the same pin.
  - Keep `CPF_PIN_REFERENCE`; add `CPF_PIN_THEMES` (the index pin's name, default `cpf_themes`).
  - `CPF_SELECTION_DIR` (a local checkout of `cpf-indicator-selection`) replaces `CPF_INDICATOR_YAML`, for tests and the
    local chain.
  - `CPF_SELECTION_REF` (default `main`): raw base URL = `https://raw.githubusercontent.com/WB-DECIS/cpf-indicator-selection/<ref>/`.
    Ignored when `CPF_SELECTION_DIR` is set. The DEV content sets it to `DEV`.
  - `CPF_PIN_PREFIX` (default empty): prepended to every derived and default pin name (`cpf_themes`,
    `cpf_country_reference`, `cpf_observations_<id>`, `cpf_metadata_<id>`) BEFORE owner qualification. An explicit
    `CPF_PIN_THEMES` / `CPF_PIN_REFERENCE` value is used as given (no prefix added). Prefix must match `^[a-z0-9_]*$`.
    The DEV content sets it to `dev_`; the index lists the prefixed names as written.
  - An optional `CPF_THEMES` (comma-separated ids) restricts a run. Themes it skips keep their previous index entries.
    Against the `connect` board it requires `CPF_ALLOW_PARTIAL_PUBLISH=1`, like `CPF_MAX_INDICATORS` today. The
    partial-publish guard is unchanged; DEV runs full renders.
- **Tests:** parsing several themes, the same `short_name` in two themes, per-theme failure isolation, `records` keeping
  list order through `build_snapshot_payload()` with several surviving records, `sector_mean` carried through, the
  index contents (names as written, per board), and `CPF_PIN_PREFIX` / `CPF_SELECTION_REF` (prefix on every derived and
  default name, none on an explicit name, invalid prefix rejected; the ref in the raw URL, ignored with
  `CPF_SELECTION_DIR`).

### 3. API — `cpf-api`

- **Startup:** read the index pin named by the new `CPF_PIN_THEMES` (default `tfujs/cpf_themes`, like the other
  `CPF_PIN_*` defaults), then load one `Snapshot` per theme plus the shared reference, using the pin names the index lists
  verbatim.
- **Go-live is not controlled by restarts.** Connect starts API processes on demand and stops idle ones, so a new index
  goes live at the next process start. Loading must therefore tolerate a theme that isn't ready:
  - a theme whose pins fail to load (for example, access not yet granted) is logged at ERROR and left out of `/themes`;
  - startup fails only if the index or the reference can't be read.
- **DEV is configuration only.** `dev-cpf-api` tracks `DEV` and sets `CPF_PIN_THEMES=<sync-owner>/dev_cpf_themes`. The API
  needs no code change for DEV: pin names come verbatim from the index; only `CPF_PIN_THEMES` differs.
- **Legacy mode** is an explicit switch, `CPF_LEGACY_PINS=1`: today's `cpf_observations` / `cpf_metadata` load as theme
  `planet`, and `/themes` returns that single entry. This lets the API ship before the new sync job. Without the switch a
  missing index fails startup — on Connect, "no index" and "index not readable" look the same, and inferring legacy mode
  would silently keep serving stale pins after step 2.
- **Classification:** at load, drop the `region_code` / `income_group_code` stored in each theme's observations and
  re-attach them from the shared reference (`_attach_classification_codes()`, `src/data_inputs.py`, which does not drop
  them itself). A theme kept from an earlier run — it failed, or `CPF_THEMES` skipped it — then still uses the same
  peer groups as the focal country's classification.

| Endpoint | Change |
|---|---|
| `GET /themes` | **New.** Returns `[{theme_id, theme_name, order, generated_at}]`. |
| `GET /get_data?country=&theme=` | `theme` is optional and **defaults to `planet`**. An unknown theme returns **422** listing the valid ids; today an unknown parameter is ignored and Planet comes back with a 200. A top-level `theme` field echoes the theme served. The four tables are unchanged. A country with no data in the theme returns 404, as today — 404 means only that. |
| `GET /indicators?theme=` | Defaults to `planet`; an unknown theme returns 422. Records come in their stored (list) order; the API adds a `theme` field to each when serving, so the pin schema is unchanged. |
| `GET /countries`, `/regions`, `/income_groups` | Unchanged; they don't depend on the theme. |

Unknown theme and "no data" need different status codes because API and app processes start at different times and can
hold different theme lists: the app shows its empty state for a 404 and an error for a 422.

- The benchmarking maths is unchanged. Each request runs on one theme's snapshot, so two themes that share a sector name or
  a `short_name` can never mix. Latency per request stays close to today's (measured locally: about 0.75 s per theme,
  against 1.7–3 s for one combined snapshot).
- Sector-mean exclusions come from each snapshot's `indicator_metadata` (`sector_mean: false`) instead of
  `aggregation_exclusions.yaml`, which is deleted in the cleanup step.
- **Tests:**
  - a call without `theme` returns today's response plus the echo;
  - an unknown theme returns 422;
  - two themes that share a sector name and a `short_name` stay isolated;
  - `/indicators` keeps list order (`test_main.py` compares sets today);
  - a theme whose pins can't be read is skipped;
  - index pin names are used verbatim;
  - legacy mode loads only with `CPF_LEGACY_PINS=1`.

  `test_main.py`'s "exactly four keys" assertion changes to allow for the echo. Fix first the two `test_pin_store.py`
  round-trip tests, which fail today: they write the owner-prefixed default names to a folder board, which pins rejects.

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
grid. A 404 for a theme and country shows the theme's empty state. A 422 (unknown theme — the API restarted with a
different theme list) is deliberately not caught: it shows as an error in that theme's tab until the app restarts.

**Local API.** `get_cpf_base_url()` returns `CPF_API_URL` when it is set, so the app can target a local API for the local
chain (see Verification). Prod and dev stay the only built-in endpoints.

**DEV banner.** A page served from test data must say so. `is_dev_api()` in `R/utils.R` is TRUE when `CPF_USE_DEV_API`
is true/1/yes (same parsing as `get_cpf_base_url()`) or `CPF_API_URL` is non-empty. `app_ui()` then renders a header
badge, text `DEV — test data`, class `env-badge`, with colours from existing tokens (no new hex). Tested: absent by
default, present with `CPF_USE_DEV_API=true`. The DEV report content sets `CPF_USE_DEV_API=true` (see Environments).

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
| **DEV badge** | `DEV — test data` beside the title, `cpf_palette$warning` fill with dark-blue text. Rendered only when `is_dev_api()`. | — | Plain text, so screen readers announce it with the title |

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
  - the UI: one tab per theme, and no duplicate DOM ids;
  - `is_dev_api()` and the DEV badge: absent by default, present with `CPF_USE_DEV_API=true`.

`testServer()` renders outputs eagerly, so lazy fetching is checked by hand from the request log.

### 5. Methodology — `cpf-methodology`

All themes share one methodology document. Its subtitle ("CPF Planet Diagnostics") and two Planet-flavoured passages — the
`direction` examples and the `region-benchmark` wording — become theme-neutral. No context key changes, so the contract with
`cpf-report` is unaffected.

## Rollout

Every step leaves the system working. **Each numbered step runs on the DEV chain first** (lists on `DEV`, DEV sync render,
DEV API restart, DEV app), is checked there, then promoted (PR `DEV` → `main`, PROD render/restart). The ordering
constraints below hold on each chain; "after step N" means after step N on the same chain. The one-time setup in
Environments comes before step 0.

| # | Repository | Step | Why it's safe |
|---|---|---|---|
| 0 | selection | Add the schema, `themes.yaml`, `themes/planet.yaml` (Planet's four sector names unchanged), CI and `CODEOWNERS` | The current sync job still reads `indicator-selection.yaml` |
| 1 | api | Deploy the theme-aware API with `CPF_LEGACY_PINS=1`: `dev-cpf-api` from `DEV`, checked, then `cpf-api` from `main` | Calls without `theme` behave as today |
| 2 | sync | Deploy the multi-theme job (with `CPF_SELECTION_REF` and `CPF_PIN_PREFIX`) and unset `CPF_PILLAR`, `CPF_PIN_OBSERVATIONS` and `CPF_PIN_METADATA` on it; render it. Grant the API viewer access to the themes index and the Planet observations and metadata pins (`dev_*` on DEV). On the API, set `CPF_PIN_THEMES` (see Environments), remove `CPF_LEGACY_PINS`, restart. DEV content and `dev-cpf-api` first, then the PROD content and `cpf-api`. | The API moves from the legacy pins to the index, and fails loudly if it can't read it |
| 3 | report | Deploy the multi-theme app — **after step 2**, so it shows the order in `planet.yaml`. It can be built in parallel with steps 1–2. The DEV app (showing the DEV banner) is checked before the PR `DEV` → `main`, including the multi-tab checks, which need step 4 on DEV (Verification). **Prerequisite for the PROD promotion:** the Planet team confirms the order of its list, because the app now follows list order instead of the out-of-date constants. | Without `/themes` the app runs Planet-only |
| 4 | selection | The Infrastructure team adds its file, index entry and `CODEOWNERS` line **on `DEV` only** → DEV sync render → grant `dev-cpf-api` viewer access to the two new `dev_*` pins → restart the DEV API, then the DEV app → check Infrastructure in the DEV app (Verification). Then promote: PR `DEV` → `main` → PROD render → grant `cpf-api` access to the two new pins → restart the API, then the app. **Prerequisite for the PROD promotion:** step 5. | The first real second theme, seen on DEV before PROD. Until access is granted the API skips the theme (ERROR in its log) |
| 5 | methodology | Theme-neutral wording | Must land before step 4's PROD promotion: the help text shows under every theme's tab |
| 6 | all | Cleanup, in this order: remove the API's legacy mode, `CPF_LEGACY_PINS` and its `CPF_PIN_OBSERVATIONS` / `_METADATA`; remove the app's `/themes` fallback and its allowance for a missing Planet echo; then delete the legacy pins, `indicator-selection.yaml` and `aggregation_exclusions.yaml`. Update the cross-repo parts of README → System architecture that the report plan doesn't touch: the chain diagram and its mirrors in the other repositories, the selection and pin contracts, the environment-variable tables and sharp edge #2. | Cleanup |

**Sequence:** 0 → 1 → 2 → 3 on DEV → 4 on DEV → 3 on PROD → 5 → 4 on PROD → 6. The report reaches PROD only after the
multi-tab checks have passed on DEV with Infrastructure listed. That is slower, but no untested tab reaches production.

**Who documents what.** Each repository's own pull request documents its side — the sync and API READMEs (settings, the
pin contract, the DEV content) by steps 1–2, the report's `CLAUDE.md`, `.github/copilot-instructions.md` and its README
sections (API surface, runtime path, the two Connect contents and the branch workflow, change propagation including an
**"Add a theme" row**) in the report plan's Task 9, so the runbook exists by step 3. Step 6 covers only the cross-repo
remainder listed above.

**Adding a theme afterwards:** DEV first. On `DEV`, add its file, an index entry and a `CODEOWNERS` line. The merge goes
live on the DEV chain at the next render of the DEV sync job. Grant `dev-cpf-api` viewer access to the theme's two new
`dev_*` pins (Connect creates them owner-only), then restart the DEV API, then the DEV app (`themes_master` is built at app
startup), and check the theme there. Then promote: PR `DEV` → `main`, PROD sync render, grant `cpf-api` access to the two
new pins, restart the API, then the app. Until each grant, that chain's API skips the theme. No code changes.

**Before step 1, confirm which cpf-api build is deployed.** The API work builds on the pins-based cpf-api (branch
`data360-backend-refactor`, 79 commits ahead of `main`; one-time setup fast-forwards `DEV` to it, and `main` catches up at
the PROD promotion), but the deployment records committed in that repository still show an April 2026 Excel-based build.
If that build is what runs in production, promoting the pins-based API to PROD comes first.

## Verification

- Per repository: the selection CI; the sync and API pytest suites, extended as above; `testthat` in `cpf-report`.
- The app against **today's production API** (first confirm which build prod runs — on the April 2026 Excel build,
  `/indicators` comes in catalogue order without `indicator_id`): the log shows `/themes` returning 404 and the fallback; one Planet tab; one
  `/get_data` call per page load.
- **The DEV chain is the main pre-production check.** Every step is checked there before its PROD promotion. The DEV app
  shows the `DEV — test data` badge; after step 2 on DEV, one Planet tab served through `/themes`; after step 4 on DEV
  (Infrastructure listed on `DEV` only), the multi-tab checks:
  - one tab per theme;
  - switching to a theme fetches once, and switching back doesn't fetch again;
  - the country carries over between themes;
  - each theme keeps its own sector, sub-tab and drawer;
  - panels have equal widths and identical x ticks;
  - Tab, then Enter, on "View {sector} indicators" opens that sector;
  - indicator order matches `get_indicators_master(theme = …)`;
  - income-group bars are `#5DA5DA` in every theme;
  - a sparse country shows a per-panel "No data" message, and a country with no data in the theme shows the empty state.
- **Optional, the local chain** (offline work, or a draft theme before it is listed on `DEV`): a local
  `cpf-indicator-selection` checkout whose `themes.yaml` lists a three-indicator Infrastructure draft → sync render to a
  folder board (`CPF_SELECTION_DIR`, `CPF_PINS_BOARD=folder`) → local API on that board (`CPF_PIN_THEMES=cpf_themes`) → the
  app with `CPF_API_URL` pointing at it (which also shows the DEV badge). The same checks apply.
- After each PROD promotion, the PROD app shows no badge and matches what was checked on DEV.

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
- `cpf-api` local runs fail on the owner-prefixed pin-name defaults, which a folder board rejects (the test failures this
  causes are fixed under §3 → Tests).
- How today's sync job publishes on Connect is undocumented: its default pin names are bare, which pins-python rejects on
  Connect unless `PINS_ALLOW_RSC_SHORT_NAME=1` or qualified `CPF_PIN_*` names are set on the content.
- `cpf-data` is an obsolete predecessor pipeline and can be archived.
- `cpf-report`'s README and `CLAUDE.md` still describe `cpf-methodology` as not yet created.
