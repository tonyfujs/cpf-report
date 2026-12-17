# cpf-report

The user-facing **Shiny app** for the World Bank's Systematic Country Diagnostic (SCD). For a selected
country it renders each theme's indicators — Planet today, Infrastructure next, one tab per
theme — against income-group and regional peer benchmarks: a grid of sector panels, an
interactive per-indicator chart, and a slide-out drawer holding the underlying values.

This repo holds **no data of its own**. Everything it draws comes from the `cpf-api`
service, which is itself the last link in a four-repository chain. If you are here to work
out how an indicator gets from a YAML file onto a chart, jump to
[System architecture](#system-architecture).

---

## Quick start

```bash
# 1. Restore dependencies
Rscript -e "renv::restore()"

# 2. Provide an API key (read from .Renviron or .env — never commit either)
echo 'CONNECT_API_KEY=<your Posit Connect key>' >> .Renviron

# 3. Run the app
Rscript -e "shiny::runApp('app.R')"

# 4. Run the tests (no API key needed)
Rscript --vanilla -e "testthat::test_dir('tests/testthat')"
```

Set `CPF_USE_DEV_API=true` to point the app at the dev API instead of prod; the header then shows a `DEV — test data` badge.

`app.R` is the entry point Posit Connect runs and the path to test against. It `source()`s
each `R/` file explicitly — `R/_disable_autoload.R` turns off Shiny's `loadSupport()`, so
**a new file in `R/` is invisible until you add a `source()` line to `app.R`**. The failure
is silent: an undefined object at first use, not a load error.

See [`CLAUDE.md`](CLAUDE.md) for coding conventions, the colour system, and the full list of
in-repo pitfalls.

---

## System architecture

**Planned change:** the chain is being extended from the single Planet pillar to several themes, Infrastructure first.
The design, the new contracts and the rollout order are in
[`specs/2026-09-25-multi-theme-design.md`](specs/2026-09-25-multi-theme-design.md).

### The five repositories

| Repository | Role | Stack | Deployed as |
|---|---|---|---|
| [`cpf-indicator-selection`](https://github.com/WB-DECIS/cpf-indicator-selection) | Declares **which** indicators exist and their metadata | one YAML file | nothing — read straight from `main` over HTTPS |
| [`cpf-data360-sync`](https://github.com/WB-DECIS/cpf-data360-sync) | Fetches the observations and publishes them as pins | Python + Quarto | scheduled Quarto job on Posit Connect |
| [`cpf-api`](https://github.com/WB-DECIS/cpf-api) | Benchmarking maths over the pinned data | Python / FastAPI | FastAPI service on Posit Connect |
| `cpf-methodology` | Documents **what the maths means**, for readers and for the app | Quarto | static document on Posit Connect |
| **`cpf-report`** (this repo) | The app people actually look at | R / Shiny | Shiny app on Posit Connect |

They share **no code at runtime**. Each seam is a data contract, and nothing in CI checks
that the two sides of a seam still agree — which is why they are written down below. The one
exception is `cpf-methodology`, whose build validates its own side of the contract before
publishing.

`cpf-methodology` does not exist yet: it is seeded in this repository under
`methodology-source/`, to be lifted into `WB-DECIS/cpf-methodology`. Its README carries the
authoring rules and the `git subtree split` command that moves it.

### The chain at a glance

<!-- Canonical copy of this diagram: cpf-report/README.md. Mirrored in the other three
     repositories' "Where this fits" sections — update all four together. -->

```mermaid
flowchart LR
    subgraph ext["External sources"]
        direction TB
        d360[("Data360 API")]
        fmr[("WB SDMX FMR")]
    end

    sel["cpf-indicator-selection<br/>indicator-selection.yaml"]
    sync["cpf-data360-sync<br/>scheduled Quarto job"]
    pins[("Connect pins board<br/>3 pins")]
    api["cpf-api<br/>FastAPI"]
    meth["cpf-methodology<br/>index.qmd"]
    doc[("Connect static doc<br/>bundle embedded in the page")]
    rep["cpf-report<br/>R / Shiny app"]
    user(["Browser"])

    sel -->|"raw.githubusercontent, main branch"| sync
    d360 -->|"observations"| sync
    fmr -->|"country reference"| sync
    sync -->|"writes on every render"| pins
    pins -->|"read ONCE at API startup"| api
    api -->|"HTTPS + Authorization: Key"| rep
    meth -->|"quarto render, on push to main"| doc
    doc -->|"page read at app startup"| rep
    doc -->|"standalone document"| user
    rep --> user

    classDef repo fill:#5DA5DA,stroke:#2d6a9f,color:#fff
    classDef store fill:#BFBD3B,stroke:#8a881f,color:#000
    classDef extsrc fill:#eeeeee,stroke:#999999,color:#000
    class sel,sync,api,rep,meth repo
    class pins,doc store
    class d360,fmr extsrc
```

Concretely, the five external addresses in that picture are:

| What | Where | Defined in |
|---|---|---|
| Indicator selection | `https://raw.githubusercontent.com/WB-DECIS/cpf-indicator-selection/main/indicator-selection.yaml` | `cpf-data360-sync/cpf_sync/indicator_yaml.py:34-35` |
| Observations | `https://data360api.worldbank.org/data360/data` | `cpf-data360-sync/cpf_sync/data360_client.py:28` |
| Country reference | `https://fmr.worldbank.org/FMR/ws/public/sdmxapi/rest` | `cpf-data360-sync/cpf_sync/reference_client.py:17` |
| CPF API (prod / dev) | `https://datanalytics-int.worldbank.org/cpf-api` / `…/dev-cpf-api` | `R/utils.R:56-63` |
| Methodology document (carries the context bundle) | `https://datanalytics-int.worldbank.org/cpf-methodology/index.html` | `R/methodology.R` (`get_methodology_url()`) |

### Runtime request path

The important thing this diagram shows is **where the data stops moving**: the API loads the
pins once, into memory, and never looks at them again for the life of the process.

```mermaid
sequenceDiagram
    autonumber
    actor U as Analyst
    participant App as cpf-report Shiny app
    participant API as cpf-api
    participant Pins as Connect pins board

    Note over API,Pins: once, at API process start
    API->>Pins: read cpf_observations, cpf_country_reference, cpf_metadata
    Pins-->>API: snapshot held in memory for the life of the process

    Note over U,App: once, at app start
    App->>API: GET /countries, /regions, /income_groups, /themes, /indicators?theme=
    API-->>App: master lists

    U->>App: pick a country and a theme tab
    App->>API: GET /get_data?country=ISO3&theme=ID
    API-->>App: values, percentile_rank, percentile_rank_sector_mean, distance, peer_values
    App-->>U: sector panels, indicator chart, peer distributions, data drawer
```

### Contracts between the repositories

| Seam | The contract | Owned on each side by |
|---|---|---|
| selection → sync | YAML schema: 7 fields per indicator | `indicator-selection.yaml` / `cpf_sync/indicator_yaml.py` |
| sync → api | three pins and their columns | `cpf_sync/pin_store.py` / `cpf-api/src/pin_store.py` |
| api → report | six HTTP endpoints | `cpf-api/main.py` / `cpf-report/R/utils.R` |

**1. The indicator YAML.** One pillar (`planet:`), four sector keys (`agriculture`,
`climate_change`, `environment`, `water`), 26 indicators across 10 `group` values
(sub-categories). Every indicator carries:

| Field | Meaning |
|---|---|
| `short_name` | the stable public identifier — **never change it for an existing indicator** |
| `dataset_id` | Data360 `DATABASE_ID`. Resolve it from the Data360 metadata endpoint; it is *not* the code prefix (`AG_SH_OFFFR` lives in `WB_AFS`) |
| `indicator_id` | Data360 indicator code, e.g. `WB_WDI_AG_YLD_CREL_KG` |
| `full_name` | long label |
| `group` | becomes `sub_category` downstream |
| `direction` | `higher_is_better` or `lower_is_better`; flips the percentile rank |
| `label` | short label used in charts |

**2. The three pins.** Authoritative column lists live in
[`cpf-data360-sync/README.md` → "The pin contract"](https://github.com/WB-DECIS/cpf-data360-sync#the-pin-contract-keep-in-sync-with-cpf-api).
In summary: `cpf_observations` (parquet, tidy observations), `cpf_country_reference`
(parquet, country classification), `cpf_metadata` (json, `indicator_metadata` + `selection` +
`records` + `fetch_report` + provenance).

**3. The API surface.** `cpf-report` calls six endpoints, each with an
`Authorization: Key $CONNECT_API_KEY` header. `/themes` and the `theme` parameter arrive
with the multi-theme API ([design](specs/2026-09-25-multi-theme-design.md)); against an older
API, `/themes` returns 404 and the app runs with Planet only.

| Endpoint | Called from | Used for |
|---|---|---|
| `GET /get_data?country=<ISO3>&theme=<id>` | `fetch_cpf_api_data()` | everything in a theme's tab; returns `values`, `percentile_rank`, `percentile_rank_sector_mean`, `distance`, `peer_values` (every country's value at the selected country's reference year, for the Distribution view), and a `theme` echo the app checks. Against an API without `peer_values` the Distribution view shows a message and the rest works |
| `GET /themes` | `get_themes()` | the theme tabs and their order |
| `GET /indicators?theme=<id>` | `get_indicators_master()` | each theme's sectors, sub-categories and display order; Data360 links |
| `GET /countries` | `read_countries_api()` | the country dropdown, and the income group and region under it (`region_code`, `region`, `income_group_code`, `income_group`) |
| `GET /regions` | `get_regions_master()` | telling region bars from income-group bars (colouring) |
| `GET /income_groups` | `get_income_groups()` | ordering income bars HIC → UMC → LMC → LIC |

**4. The methodology context bundle.** `cpf-methodology` renders one Quarto document into two
audiences from one render: the page people read, and a JSON bundle **embedded in that same
page**, which the app fetches once at startup to build its in-app help.

Connect serves a deployed Quarto document but not sidecar files beside it, so a standalone
`context.json` is unreachable over HTTP. The bundle instead rides inside `index.html` in an
inert `<script type="application/json" id="cpf-methodology-context">` element, which the app
extracts. That element is machine-generated and CI-validated, so matching it is not parsing
prose. `context.json` is still produced, for CI and for any host that does serve sidecars.

The contract is a **set of keys**, not prose. `R/methodology.R` lists the keys the UI asks for in
`CPF_CONTEXT_KEYS`; the methodology repository mirrors that list in
`scripts/validate_context.py` and fails its own build if one goes missing. Rewriting a paragraph
is therefore always safe; renaming or deleting a key is a breaking change, and retiring one means
removing its use here first.

```json
{ "schema_version": 1, "doc_url": "…", "entries": [
  { "key": "score", "title": "2. World percentile rank", "anchor": "sec-percentile-rank",
    "short": "One sentence, shown on hover.", "html": "<p>Rendered body, shown on click.</p>" } ] }
```

This is the one seam that degrades rather than breaks: if the fetch fails, the app falls back to
the snapshot committed at `inst/methodology-context.json`, warns, and starts normally. The cost
of an outage is slightly stale help text, not a dead dashboard.

### Change propagation — what to re-run when

```mermaid
flowchart TD
    A["Edit indicator-selection.yaml on main"] --> B["Next scheduled render of cpf-data360-sync<br/>(or Render now in the Connect dashboard)"]
    B --> C["Job re-fetches Data360 + FMR<br/>and republishes the three pins"]
    C --> D["Restart the cpf-api content on Connect"]
    D --> E["API serves the new indicator"]
    E --> F{"New sector, new theme, or a change of order?"}
    F -->|no| G["App picks it up on the next page load<br/>— a new indicator renders last in its sector until the app restarts"]
    F -->|yes| H["Restart the cpf-report content on Connect<br/>(the theme registry is read at app startup)"]

    classDef manual fill:#ea4c46,stroke:#a32c1f,color:#fff
    class D,H manual
```

Red boxes are **manual** — nothing triggers them for you.

| Change | Repos touched | What must re-run | Automatic? |
|---|---|---|---|
| Add / remove an indicator | `cpf-indicator-selection` | sync render → **API restart** → app reload (app **restart** for a new sector or a new order) | only the sync render, on its cadence |
| Add a theme | `cpf-indicator-selection` (file, `themes.yaml` entry, `CODEOWNERS` line) | sync render → **grant the API viewer access to the two new pins** → **API restart** → **app restart** | only the sync render; until the grant the API skips the theme |
| Change a `direction` or `label` | `cpf-indicator-selection` | sync render → **API restart** | same |
| Change a benchmarking formula | `cpf-api` | redeploy the API | no |
| Change a colour, plot or layout | `cpf-report` | redeploy the app | no |
| Change a pin column | `cpf-data360-sync` **and** `cpf-api` together | both redeployed | no — this seam has no test across repos |
| Edit methodology prose | `cpf-methodology` | push to `main` → redeploy → app reload | yes, via GitHub Actions |
| Rename or retire a context key | `cpf-report` **then** `cpf-methodology` | app redeployed, then the doc | no — CI fails the doc build if done in the wrong order |

### Environment variables, by repository

`cpf-indicator-selection` has none. Note that **`CONNECT_API_KEY` means two different
things**: pins authentication in `cpf-api` and `cpf-data360-sync`, HTTP authentication in
`cpf-report`.

**`cpf-data360-sync`** (full reference in that repo's README):

| Var | Default | Purpose |
|---|---|---|
| `CPF_INDICATOR_YAML` | *unset → GitHub* | local YAML path instead of fetching `main` |
| `CPF_PILLAR` | `planet` | pillar to refresh |
| `CPF_TIME_FROM` | `2000` | earliest observation year |
| `CPF_MAX_INDICATORS` | *unset → all* | cap for local testing; publishes a **partial** pin set |
| `CPF_ALLOW_PARTIAL_PUBLISH` | *unset* | `1` lets a capped run publish to the `connect` board |
| `CPF_FETCH_PROGRESS_LOG` | *unset* | file to append per-indicator fetch progress to |
| `CPF_PINS_BOARD` | `folder` | `folder` (local) or `connect` |
| `CPF_PINS_FOLDER` | `data/pins` | local board directory |
| `CPF_PIN_OBSERVATIONS` / `_REFERENCE` / `_METADATA` | `cpf_observations`, `cpf_country_reference`, `cpf_metadata` | pin names to **write** |
| `CONNECT_SERVER` / `CONNECT_API_KEY` | *auto-injected on Connect* | read by `pins.board_connect()` |

**`cpf-api`**:

| Var | Default | Purpose |
|---|---|---|
| `CPF_PINS_BOARD` | `folder` | `folder` (local) or `connect` |
| `CPF_PINS_FOLDER` | `data/pins` | local board directory |
| `CPF_PIN_OBSERVATIONS` / `_REFERENCE` / `_METADATA` | `tfujs/cpf_observations`, `tfujs/cpf_country_reference`, `tfujs/cpf_metadata` | pin names to **read** — note the owner prefix |
| `CONNECT_SERVER` / `CONNECT_API_KEY` | *auto-injected on Connect* | read by `pins.board_connect()` |

**`cpf-report`** (this repo):

| Var | Default | Purpose |
|---|---|---|
| `CONNECT_API_KEY` | *required* | sent as `Authorization: Key <…>` on every API call |
| `CPF_USE_DEV_API` | `FALSE` | `true` / `1` / `yes` → dev endpoint; anything else → prod; also shows the DEV badge |
| `CPF_API_URL` | *unset* | overrides both endpoints, e.g. a local cpf-api |
| `CPF_METHODOLOGY_URL` | `…/cpf-methodology` | base URL of the published methodology; its `index.html` is fetched at startup for the context bundle |

**`cpf-methodology`** stores its credentials as GitHub Actions secrets rather than runtime
variables: `CONNECT_SERVER`, `CONNECT_API_KEY` and `CONNECT_APP_ID`, plus the repository
variable `CPF_METHODOLOGY_DOC_URL`.

### Known sharp edges

Things that have surprised people, in rough order of how much time they cost.

1. **The API reads the pins once, at process start.** `cpf-api/main.py:43` runs
   `_snapshot = read_snapshot(get_board())` at module level, and none of the five endpoints
   reloads it. **A successful sync render does not reach a running API** — the Connect
   content has to be restarted before new data appears. If the sync job is green and the app
   still shows yesterday's numbers, this is why.

2. **The pin names are deliberately asymmetric.** The writer defaults to unprefixed
   `cpf_observations` (`cpf-data360-sync/cpf_sync/pin_store.py:36-38`); the reader defaults
   to the Connect owner-qualified `tfujs/cpf_observations`
   (`cpf-api/src/pin_store.py:32-34`). Both are right for their side, because a Connect board
   qualifies a pin by its publishing account. Reading a **local folder board** written by the
   sync job therefore needs the `CPF_PIN_*` overrides — see
   [Verifying the chain locally](#verifying-the-chain-locally).

3. **The indicator YAML is pinned to `main`, not to a tag or release.** A merge in
   `cpf-indicator-selection` goes live on the next scheduled render, with no gate between the
   two repositories.

4. **`cpf_sync/` is a vendored copy.** `data360_client.py`, `reference_client.py` and
   `indicator_yaml.py` were lifted verbatim from `cpf-api/src`. Nothing keeps them in sync
   with their origin.

5. **Display order is fixed when the app starts.** The theme registry (`themes_master`),
   which holds each theme's sectors and the order of its sub-categories and indicators, is
   read from `/indicators` at startup. Until the app restarts, a new indicator renders last
   in its sector, and a new sector or theme does not appear at all.

6. **Three separate Connect deployments**, each with its own schedule and restart: the sync
   job, the API, and this app. `cpf-api` additionally has internal and external Connect
   targets, and this app runs as two contents — DEV tracks `DEV` with `CPF_USE_DEV_API=true`, PROD tracks `main`. "Deployed" is never one action.

### Verifying the chain locally

End to end, without Connect, using the contract check documented in `cpf-data360-sync`:

```bash
# 1. in cpf-data360-sync — write a small local pins board
CPF_PINS_BOARD=folder CPF_PINS_FOLDER=./data/pins CPF_MAX_INDICATORS=5 \
  python -m cpf_sync.pipeline

# 2. in cpf-api — read that board.
#    The CPF_PIN_* overrides are sharp edge #2 in action: the sync job writes
#    unprefixed names, the API defaults to owner-qualified ones.
CPF_PINS_BOARD=folder CPF_PINS_FOLDER=../cpf-data360-sync/data/pins \
  CPF_PIN_OBSERVATIONS=cpf_observations \
  CPF_PIN_REFERENCE=cpf_country_reference \
  CPF_PIN_METADATA=cpf_metadata \
  uvicorn main:app

# 3. expect 200
curl 'http://127.0.0.1:8000/get_data?country=JOR'

# 4. in cpf-report — CPF_API_URL=http://127.0.0.1:8000 (and any non-empty CONNECT_API_KEY), then run the app
```

---

## Repository layout

```
cpf-report/
├── R/
│   ├── constants.R          # plot sizing, Data360 URL, ISO3 remaps, FALLBACK_THEME
│   ├── utils.R              # API clients, data prep/transform, summary helpers
│   ├── themes_master.R      # theme registry + startup reference data (load_app_masters)
│   ├── excel_plots.R        # plot and table renderers
│   ├── viz_design.R         # design system: palettes, theme, colour helpers
│   ├── mod_theme.R          # one theme's dashboard as a Shiny module
│   ├── app_ui.R             # page shell: inline CSS, header, one tab per theme
│   ├── app_server.R         # country reactive + one theme_server() per theme
│   ├── run_app.R            # run_app() helper (package-install path)
│   └── _disable_autoload.R  # stops Shiny auto-sourcing R/
├── app.R                    # entry point — sources each R/ file explicitly
├── tests/testthat/          # testthat suite — fixtures only, no network
├── specs/                   # design specs and implementation plans
├── .rscignore               # rsconnect bundle exclusions (NOT .gitignore)
├── DESCRIPTION / NAMESPACE / man/
├── renv.lock
└── manifest.json            # Posit Connect deployment manifest
```

## Deployment

Deployed to Posit Connect as two git-backed contents: **DEV** tracks the `DEV` branch with
`CPF_USE_DEV_API=true` (so it reads `dev-cpf-api` and shows the `DEV — test data` badge), and
**PROD** tracks `main`. Branch from `DEV`, PR into `DEV`, check the DEV app once Connect has
redeployed it, then promote with a PR `DEV` → `main`. Hotfixes branch from `main`, PR into
`main`, then `main` is merged back into `DEV`.

Regenerate the manifest on the feature branch — it travels with the PRs — and note that
plain `writeManifest()` currently fails, because `renv` is not activated here and
`renv.lock` has drifted from the installed library:

```r
rsconnect::writeManifest(dependencyResolution = "library")
```

The trade-off is that `renv.lock` is decorative: Connect installs whatever is in the local
library at generation time.

`rsconnect` reads `.rscignore`, **not** `.gitignore`. `.Renviron` and `.env` are gitignored
but would otherwise be bundled and deployed with your `CONNECT_API_KEY` inside them —
`.rscignore` is what keeps them out. Only top-level entries match.
