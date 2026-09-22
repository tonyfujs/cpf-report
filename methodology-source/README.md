# cpf-methodology — seed

> **This directory is a seed, not a live component.** It is meant to be lifted out of
> `cpf-report` into its own repository, `WB-DECIS/cpf-methodology`, and deleted from here.
> See [Moving this out](#moving-this-out) below.

The single source of truth for how CPF benchmarking scores are calculated. One document,
two outputs:

| Output | Who reads it | Where |
|---|---|---|
| `methodology.html` | people, as a standalone document | Posit Connect |
| `context.json` | the Planet Diagnostics dashboard, as its in-app help | same deployment |

Both come out of one `quarto render`, from one file. Editing the prose and pushing to `main`
updates the published document *and* the dashboard's contextual help, with no possibility of
the two describing different versions of the methodology.

---

## The pipeline

```mermaid
flowchart LR
    src["methodology.qmd<br/>prose + .context blocks"]
    lua["context.lua<br/>Pandoc filter"]
    html["_site/*.html"]
    json["_site/context.json"]
    connect[("Posit Connect")]
    app["cpf-report<br/>Shiny dashboard"]
    reader(["Reader"])

    src -->|quarto render| html
    src --> lua
    lua --> json
    html --> connect
    json --> connect
    connect --> reader
    connect -->|"GET context.json at app startup"| app

    classDef src fill:#5DA5DA,stroke:#2d6a9f,color:#fff
    classDef out fill:#BFBD3B,stroke:#8a881f,color:#000
    class src,lua src
    class html,json out
```

The dashboard never parses prose. It reads `context.json`, whose bodies are **already-rendered
HTML**. That is what makes editing the document safe: a rewritten paragraph cannot break the
app, because the app's contract is the set of `key` values, not the words.

---

## Authoring

Write normally. Wrap any passage that should also appear in the dashboard in a `.context` div:

```markdown
## World percentile rank {#sec-percentile-rank}

::: {.context key="score" short="A country's position in the worldwide distribution, 0 to 100."}
For each indicator, the country's value is placed within the distribution of all countries
with available data...
:::
```

| Attribute | Meaning |
|---|---|
| `key` | The dashboard's lookup handle. **Renaming or removing one is a breaking change.** |
| `short` | One sentence, ≤180 characters. Shown on hover. No jargon, no markup. |
| body | One to three paragraphs. Shown in the click-through popover. |

Title and deep link are inherited from the enclosing heading — never repeat them.

### Rules

1. **No math inside a `.context` block.** Popover bodies are rendered outside the document's
   MathJax pipeline, so formulae will not display. Put them in the surrounding prose, which
   only ever appears in the standalone document. The filter warns if you forget.
2. **`short` must stand alone.** It is read in a tooltip with no surrounding context, often by
   someone who has not read anything else on the page.
3. **The body should answer "why is this element showing me this?"**, not restate the heading.
4. **Adding a key is free; removing one breaks the dashboard.** To retire a key, remove its use
   in `cpf-report` first, then remove it here.

---

## Local development

```bash
quarto preview             # live preview while writing
quarto render              # full build; writes _site/ and context.json
python3 scripts/validate_context.py _site/context.json
```

`validate_context.py` enforces the contract: every key the dashboard asks for is present, every
`short` is non-empty and within the length limit, every block has a body and a section anchor.
CI runs it on pull requests, so a breaking edit fails review rather than production.

---

## Deployment

`.github/workflows/publish.yml` renders and validates on every pull request, and additionally
deploys to Posit Connect on every push to `main`. It redeploys the **same** content item via
`--app-id`, so the published URL is stable and the dashboard's configured URL never changes.

Required repository secrets:

| Secret | Value |
|---|---|
| `CONNECT_SERVER` | `https://datanalytics-int.worldbank.org` |
| `CONNECT_API_KEY` | A Connect API key with publish rights |
| `CONNECT_APP_ID` | The GUID of the content item, from its Connect URL |

And one repository variable, `CPF_METHODOLOGY_DOC_URL`, set to the published document's URL so
that the "Read the full methodology" links in the dashboard point at the right place.

---

## Contract with `cpf-report`

The dashboard reads `${CPF_METHODOLOGY_URL}/context.json` at startup, with the
`CONNECT_API_KEY` it already holds, and falls back to a snapshot bundled in its own repo if the
fetch fails. A methodology outage therefore degrades the dashboard's help to a slightly stale
version; it never takes the dashboard down.

```json
{
  "schema_version": 1,
  "generated_at": "2026-09-22T10:00:00Z",
  "source_commit": "abc1234",
  "doc_url": "https://datanalytics-int.worldbank.org/cpf-methodology/",
  "entries": [
    {
      "key": "score",
      "title": "2. World percentile rank",
      "anchor": "sec-percentile-rank",
      "short": "One sentence shown on hover.",
      "html": "<p>Rendered body shown in the popover.</p>"
    }
  ]
}
```

Keys currently consumed by the dashboard are listed in `scripts/validate_context.py` and mirrored
in `cpf-report/R/methodology.R` (`CPF_CONTEXT_KEYS`).

---

## Moving this out

```bash
# from a clone of cpf-report, on the branch carrying this directory
git subtree split --prefix=methodology-source -b methodology-seed
cd .. && git clone --single-branch --branch methodology-seed cpf-report cpf-methodology
cd cpf-methodology && git branch -m main
git remote set-url origin git@github.com:WB-DECIS/cpf-methodology.git
git push -u origin main
```

Then, in `cpf-report`: delete `methodology-source/`, set `CPF_METHODOLOGY_URL` in the Connect
environment, and refresh the bundled fallback with
`Rscript -e 'source("R/methodology.R"); refresh_methodology_snapshot()'`.
