# Better, worse or about the same — a margin around each peer mean

**Status:** designed 2026-12-31; not built.
**Repositories:** `cpf-api`, `cpf-methodology`, `cpf-report`. `cpf-data360-sync` is unchanged.
**Builds on:** the ✓ and ✗ of the [Distribution redesign](2026-12-18-peer-distribution-redesign.md) and of the
[Distribution 2 addendum](2026-12-22-distribution-2-design.md#addendum-2026-12-23--better-or-worse-than-each-mean).

## Why

Both distribution views mark whether the selected country does better or worse than three means: its region's, its
income group's and the world's. The rule is one comparison, `.peer_verdict()` in `R/excel_plots.R`: the country's
value against the mean, by the indicator's direction. A country at 45.5 against a mean of 45.3 gets the same ✓ as one
at 80.

Two things are wrong with that:

- **A hair's breadth counts as a result.** The mark says nothing about how large the gap is next to the differences
  between the group's countries.
- **The mark is unstable.** A country close to a mean changes side with the next data update. In a simulation of 46
  countries whose values wobble from one year to the next by a quarter of the spread between countries, 11% of them
  flip between better and worse from one year to the next.

The fix is a third outcome, **about the same**, for a country whose gap from the mean is inside a margin.

## Decisions

| Topic | Decision |
|---|---|
| Question the mark answers | Is the gap between the country and the mean large next to the spread among that group's countries? |
| Not a significance test | Data360 gives values without standard errors, so no test of significance is possible. The rule is called a margin, and no text says "significant". |
| Margin | Half the group's spread: `0.5 × spread`. One margin per indicator and per mean, in the indicator's unit. |
| Spread | The standard deviation of the group's values, leaving out values further than 3 standard deviations from the mean. |
| Outcomes | Three: better, worse, about the same. The exact-equality `=` is retired: it is a case of "about the same". |
| Small groups | No verdict for a group with fewer than 6 countries with data. North America (3 countries) never gets a region verdict. |
| Mean | Unchanged. The marks compare with the mean the API already sends and the charts already draw. |
| Where it is computed | In `cpf-api`, which holds the peer pool and the reference-year rule. The app draws the API's verdict and computes none. |
| Older API | Against an API without the verdict, the app draws no marks. It does not fall back to the old rule under a legend that describes the new one. |
| The margin on the charts | Not drawn. It is given in words, in the tooltips and in the contextual help. |
| Topics tab | Untouched. Its country-bar tier and its summary sentence keep their strict comparison (see [Known limits](#known-limits)). |
| Branches | `cpf-api`: from `DEV`, PR into `DEV`. `cpf-methodology`: a new `DEV` branch, PR into `DEV`. `cpf-report`: from `new-viz`, PR into `new-viz`. |

### Alternatives considered

- **A confidence interval on the mean** (mean ± t × SD / √n). It makes the outcome depend on how many countries the
  group has, not on how the country does. In simulation, the share of countries found "about the same" is 100% in a
  group of 3, 59% in a group of 8, 23% in a group of 46 and 12% in a group of 180. Half the spread gives 37% to 38%
  from 8 countries up. For the world mean the interval is so narrow that it changes almost nothing from
  today's rule. It also treats the peers as a sample of a larger population, which they are not.
- **One standard deviation**, as the OECD's Health at a Glance dashboards use for "better than", "close to" and "worse
  than the OECD average". It leaves about 68% of countries "about the same", too blunt for a diagnostic. The outlier
  rule (drop values beyond 3 standard deviations) is taken from there.
- **A spread from the median absolute deviation.** More robust, but zero whenever half the group shares one value,
  which happens at a ceiling (access to electricity at 100%).
- **The country's position in the group** (top third, bottom third). It compares with the median, not with the mean
  the charts draw.
- **Precomputing in `cpf-data360-sync`.** The margin and verdict cost about 5 ms in a request that takes about
  1,050 ms (synthetic data of realistic size: 120,000 rows, 218 countries, 26 indicators, 25 years; not measured on
  Connect). Moving them saves nothing, needs a second copy of the reference-year rule in a repository that shares no
  code with the API, and adds a pin per theme to the pin contract.
- **Computing in the app** from `peer_values`. The app draws the API's numbers and computes none of them; the rule
  would also be out of reach of any other reader of the API.

## The rule

For one indicator and one group (the country's region, its income group, or the world), at the country's reference
year or `>2010` window:

| Term | Definition |
|---|---|
| Values | The group's values in the API's pool: the ones `group_mean_<group>` averages. The selected country is one of them. |
| Mean | `group_mean_<group>`, as today. |
| Spread | The sample standard deviation (denominator n − 1) of the values, after one pass that leaves out every value further than 3 standard deviations from the mean. The mean and standard deviation of that pass are those of all the values. |
| Margin | `0.5 × spread`. |
| Gap | The country's value minus the mean, with the sign reversed for a `lower_is_better` indicator. |
| Verdict | `better` when the gap is larger than the margin, `worse` when it is smaller than minus the margin, `similar` otherwise. |

Edge cases:

| Case | Result |
|---|---|
| Fewer than 6 values in the group | No margin, no verdict. |
| The country has no value, or the group no mean (an `INX` country's income group) | No margin, no verdict. |
| The gap equals the margin exactly | `similar`: the comparison is strict. |
| Every value is the same | Margin 0. A country at that value is `similar`. |
| The spread is 0 after the outlier pass, but the values are not all the same | The standard deviation of all the values is used. Without this, one country below a ceiling shared by all the others would leave a margin of 0. |
| A group of 10 countries or fewer | The outlier pass leaves nothing out: no value of so small a group can be further than 3 standard deviations from its mean. |
| `>2010` window | The values are each country's post-2010 average, as for the mean. The rule is the same. |

The verdict is computed from the numbers the response carries, after rounding, so that anyone can check it:
`abs(country_value − group_mean) > group_margin` is true exactly when the verdict is not `similar`.

Three constants hold the parameters: the margin's share of the spread (0.5), the outlier cut (3) and the smallest
group (6).

## 1. Calibration — before anything is built

The parameters above were chosen on simulated data. Before the rule is built, it is run by hand on the real data of
the dev pins, to confirm them.

**Where.** A function in `cpf-api/local_utils.py`, which holds utilities run by hand and is not imported by the API.
It takes a theme's snapshot and applies the rule to every country, indicator and group.

**What it reports**, per theme, overall and per indicator and group:

| Measure | Expected |
|---|---|
| Share of verdicts that are `similar` | Between 25% and 50% overall. An indicator and group above 80% or under 10% is looked at by hand. |
| Share with no verdict (group under 6) | Reported, with the groups concerned. |
| Flips between better and worse | A country's verdict at its two most recent years with data, each against that year's values. Under 2%, with today's rule's rate beside it. Indicators on the `>2010` window are left out. |
| Verdicts that change from today's rule | The count of ✓ and ✗ that become "about the same", and the 20 largest gaps among them, for a sanity check on countries the team knows. |

**If it fails**, the numbers come back for a decision before anything is built. The choices are the margin's width,
the outlier rule, or the noise term under [Revisit](#revisit).

## 2. API — `cpf-api`

Branch from `DEV`; PR into `DEV`.

**Code.**

- `src/benchmarking.py`: two pure functions and the three constants. One returns a group's margin from its values
  (or nothing under 6 values). The other returns the verdict from the country's value, the mean, the margin and the
  direction.
- `src/analysis.py`, step 2 of `preprocess_data()`: the three sets of values are already at hand there
  (`ig_vals`, `reg_vals`, the pool). Each row of `values` gains six fields.
- `main.py`: the `/get_data` docstring.

**Contract.** `values` gains, per indicator:

| Field | Content |
|---|---|
| `group_margin_region`, `group_margin_income_group`, `group_margin_world` | The margin, in the indicator's unit, rounded to 6 decimals like the means. `null` when there is no verdict. |
| `verdict_region`, `verdict_income_group`, `verdict_world` | `"better"`, `"worse"`, `"similar"` or `null`. |

The change is additive: the current app reads `values` by column name and ignores the new fields. The response grows
by six short fields per indicator, next to about 0.9 MB of `peer_values`.

**Tests.**

| Function | Required cases |
|---|---|
| The margin | Under 6 values: none. 6 values: half their standard deviation. A value beyond 3 standard deviations is left out (needs at least 11 values). 10 values with an extreme one: nothing left out. All values equal: 0. Spread 0 after the outlier pass: the standard deviation of all values. Missing values ignored. |
| The verdict | Both directions. A gap equal to the margin: `similar`. A gap just over it: `better` or `worse`. Margin 0 and equal values: `similar`. A missing country value, mean or margin: none. |
| `preprocess_data()` | The six fields are present. An `INX` country has no income-group margin or verdict. A region under 6 countries has none while the world has one. A `>2010` row has a verdict. The check of [The rule](#the-rule) holds on every row. |

`test_columns` in `tests/test_analysis.py` pins the exact set of columns of `values`: it gains the six.

**Documents.** `README.md` (the `/get_data` output table) and `CLAUDE.md`. The rule has no counterpart in the Excel
workbook: `CLAUDE.md` says so beside the `most_recent` exception, so that nobody looks for the formula it replicates.

## 3. Methodology — `cpf-methodology`

**Branch.** The repository had `main` only. `DEV` was created on 2026-12-31 from `main` (`5481554`). From now on:
feature branch from `DEV`, PR into `DEV`, then PR `DEV` → `main`.

**Publishing.** `.github/workflows/publish.yml` renders and validates pull requests into `main`, and deploys pushes
to `main` to one Connect document. It changes so that:

- pull requests into `DEV` are rendered and validated too;
- a push to `DEV` deploys to a second Connect document, the dev document;
- each branch renders with its own document URL, because the bundle carries that URL and every "Read the full
  methodology" link uses it.

**Settings only the owner can make:**

| Where | Setting |
|---|---|
| Posit Connect | A second content item for the dev document, readable with the key the app sends. |
| GitHub, `cpf-methodology` | The dev document's app id as a secret and its URL as a variable, beside `CONNECT_APP_ID` and `CPF_METHODOLOGY_DOC_URL`. |
| Posit Connect, the DEV app content | `CPF_METHODOLOGY_URL` set to the dev document, once `new-viz` is in `DEV`. Without it the DEV app reads the production document, finds the new key missing and keeps its snapshot. |
| A developer's `.Renviron` | The same `CPF_METHODOLOGY_URL`, for a local run. |

**Content.** A new section, "Better, worse or about the same", with one `.context` block, key `peer-verdict`. It says:

- what the three means of the distribution views are: simple averages of the countries' values at the reference
  year. The document describes only the percentile-rank benchmarks today, and these are not them;
- the rule, in words: a gap larger than half the spread among the group's countries;
- what the rule is not: a test of statistical significance. The data carry no margins of error;
- that a group of fewer than 6 countries gets no verdict;
- that the country is one of the countries behind its own group's mean.

The formula goes in the surrounding prose, not in the `.context` block, which cannot hold math. Proposed `short`
(153 characters, under the limit of 180):

> A country is marked better or worse only when its gap from the mean exceeds half the spread among that group's
> countries; otherwise it is about the same.

`scripts/validate_context.py` gains `peer-verdict` in `REQUIRED_KEYS`. Adding a key before the app uses it is safe.

## 4. App — `cpf-report`

Branch from `new-viz`; PR into `new-viz`. The distribution views exist only there: `new-viz` is 41 commits ahead of
`DEV`.

**Data.**

- `prep_peer_distribution()` (`R/utils.R`): each row of `means` gains `margin` and `verdict`, from the API's
  `group_margin_*` and `verdict_*`. Both are `NA` when the response does not carry them.
- `.peer_verdict()` (`R/excel_plots.R`) is removed: the app computes no verdict.
- `.peer_verdicts()`: the `equal` entry becomes `similar`, with the mark `≈`, the colour `cpf_palette$neutral_dark`
  and the wording "is about the same as". No new palette token.

**Distribution view** (`plot_peer_distribution()`).

- The table's mark comes from `means$verdict`. A mean without a verdict keeps its triangle, name, count and value,
  and has no mark.
- A mean's tooltip gains one line: the margin, or "Too few countries to compare".
- The key line under the chart gains a third entry: `● Peer country | ✓ Does better than the mean | ≈ About the same
  | ✗ Does worse`. It must still fit at `PLOT_MIN_WIDTH_PX` (750).

**Distribution 2 view** (`peer_verdict_marks_ui()` in `R/mod_theme.R`).

- Each pair's mark comes from `means$verdict`. A mean without a verdict has no pair in the header, as a mean the API
  does not give has none today; its lane still shows it.
- Each pair's `title` gains the margin: "Senegal is about the same as the region mean (45.5 against 46.9, margin
  4.2)". The group's `aria-label` reads as before, with the new wording.

**Legends.** `distribution_legend_ui()` and `peer_verdict_legend_ui()` gain a row between the two they have: "≈
⟨country⟩ is about the same".

**Contextual help.** `CPF_CONTEXT_KEYS` (`R/methodology.R`) gains `peer-verdict`. The "About this view" list of both
views gains it, labelled "Better, worse or about the same".

**Tests.**

- `tests/testthat/helper-fixtures.R`: the fixture response gains the six fields.
- `test-peer-distribution.R`: `means` carries the API's margin and verdict; a response without them gives `NA`.
- `test-mod-theme.R`: the marks tests set the verdict instead of deriving it. One of them gives a verdict that the
  two values contradict, and expects the API's: that is what shows the app computes none. "A value equal to a mean is
  marked as equal" becomes a `similar` verdict marked `≈`. A mean without a verdict has no pair. Both legends have
  three rows.
- `test-plots.R`: the table's marks and the key line.

**Documents.** `CLAUDE.md` (the UI shape, `R/excel_plots.R` and `R/mod_theme.R` tables, and the pitfall "The app
draws the API's means, it does not compute them", which names `.peer_verdict()`), `.github/copilot-instructions.md`,
`README.md` (the `/get_data` row of the contract table), `DESCRIPTION` to 0.6.0, and `manifest.json` regenerated on
the branch.

## Rollout

1. **Calibrate** (`cpf-api`, by hand, dev pins). Stop here if it fails.
2. **`cpf-methodology`:** PR into `DEV` with the workflow change, the section and the key. The owner creates the dev
   document and its two GitHub settings.
3. **`cpf-api`:** PR into `DEV`; check on `dev-cpf-api` that `/get_data` carries the six fields. `DEV` → `main` can
   follow at any time: the change is additive.
4. **`cpf-report`:** PR into `new-viz`. Checked on a local run with `CPF_USE_DEV_API=true` and `CPF_METHODOLOGY_URL`
   set to the dev document. The DEV app on Connect tracks `DEV` and cannot show it yet.
5. **When `new-viz` goes into `DEV`:** the owner sets `CPF_METHODOLOGY_URL` on the DEV app content; the views are
   checked on the DEV app.
6. **To production, in this order:**
   1. `cpf-api` `DEV` → `main`, if not done.
   2. `cpf-methodology` `DEV` → `main`. Not before: the production document would describe marks the production app
      does not have.
   3. `refresh_methodology_snapshot()` against the **production** document, committed to `cpf-report` through a PR
      into `DEV`. The snapshot stores the document's URL: one taken from the dev document would make the production
      app's fallback link to the dev document.
   4. `cpf-report` `DEV` → `main`.

## Verification

- **API:** `pytest`. On `dev-cpf-api`, for one country: the check of [The rule](#the-rule) holds on every row of
  `values`; a North American country has no region verdict.
- **App:** `testthat::test_dir("tests/testthat")`. By hand, on both views and for the same country and topic: the
  two views show the same marks; a mean under 6 countries has none; the tooltips give the margin; the help list opens
  the new entry.
- **Older API:** a local run against production before step 6.1 shows both views without marks and without error.

## Known limits

- **The mean is not robust.** One extreme country (a hyperinflation) drags its group's mean, and most of the group
  then does "better". The outlier rule protects the margin, not the mean. Only a median benchmark would fix this.
- **Measurement noise is not modelled.** The margin measures the spread between countries, not the uncertainty of a
  country's own figure. See [Revisit](#revisit).
- **The country is in its own group's mean and spread**, as today. With 6 countries or more this shrinks the gap by
  at most a sixth, on the cautious side.
- **A skewed indicator** has a mean above its median, so more than half the countries are below the mean whatever the
  margin.
- **Groups of 6 to 10 countries** (South Asia has 8) get a verdict from a spread estimated on few values, with no
  outlier pass.
- **The Topics tab is less cautious than the distribution views.** Its country-bar tier
  (`classify_relative_performance()` in the API) and its summary sentence (`compute_sector_outperformance()` in the
  app) use a strict comparison of sector averages. A topic can read "outperforms" there while every one of its
  indicators is "about the same" here.

## Revisit

- **A margin for the Topics tab.** Sector averages of percentile ranks need a margin of their own, on that scale.
- **A noise term.** If calibration shows volatile indicators still flipping, the margin can gain a term from each
  indicator's year-to-year changes. The pins hold the series from 2000, so this would change the API only.
- **The margin on the charts**, as a whisker around each mean in the Distribution 2 lanes.
- **Caching `/get_data` in the API.** The pins are read once at startup, so a response can be kept per theme and
  country. This is where the second per request can be saved; it is not part of this design.

## Known issue outside this design

`cpf-methodology` (section 3) and the Excel workbook (`cpf-api/docs/excel-logic.md`, columns AE to AI) say a peer
benchmark is the average of the group's percentile ranks. The API instead takes the percentile rank of the group's
mean value (`group_mean_percentile()` in `src/utils.py`), and its README says both. This concerns the Indicators and
Topics tabs, and predates this design.

## Evidence

The shares and flip rates quoted come from simulations on synthetic data: groups drawn from a normal distribution,
4,000 draws per case; for the flips, 46 countries observed in two years with independent noise. They show how the
rules behave, not what the real indicators will give: that is what [calibration](#1-calibration--before-anything-is-built)
is for.

The OECD rule is described in the indicator overview of Health at a Glance
([2023](https://www.oecd.org/en/publications/health-at-a-glance-2023_7a7afb35-en/full-report/indicator-overview-country-dashboards-and-major-trends_d4962905),
[2021](https://www.oecd.org/en/publications/health-at-a-glance-2021_ae3016b9-en/full-report/component-5)).
