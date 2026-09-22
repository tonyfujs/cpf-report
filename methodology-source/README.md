# cpf-methodology — seed

> **This directory is a seed, not a live component.** It is meant to be lifted out of
> `cpf-report` into its own repository, `WB-DECIS/cpf-methodology`, and deleted from here.
> See [Moving this out](#moving-this-out) below.

The single source of truth for how CPF benchmarking scores are calculated. One document,
two audiences:

| Audience | Reads | Where |
|---|---|---|
| People | the rendered page | Posit Connect |
| The Planet Diagnostics dashboard | a JSON bundle **embedded in that same page** | the same URL |

Editing the prose and pushing to `main` updates the published document *and* the dashboard's
contextual help, with no possibility of the two describing different versions of the
methodology — they are the same file.

> **Why embedded, and not a `context.json` endpoint?** Posit Connect serves a deployed Quarto
> document but not sidecar files beside it, so a separate `context.json` is unreachable over
> HTTP. The bundle therefore rides inside `index.html`, in an inert
> `<script type="application/json" id="cpf-methodology-context">` element that `context.lua`
> emits. `context.json` is still written, for CI to validate and for any host that does serve
> sidecars.

---

## The pipeline

```mermaid
flowchart LR
    src["index.qmd<br/>prose + .context blocks"]
    lua["context.lua<br/>Pandoc filter"]
    html["_site/index.html<br/>page + embedded bundle"]
    json["_site/context.json<br/>CI validation only"]
    connect[("Posit Connect")]
    app["cpf-report<br/>Shiny dashboard"]
    reader(["Reader"])

    src -->|quarto render| lua
    lua --> html
    lua --> json
    html --> connect
    connect -->|"the page"| reader
    connect -->|"same page, read at app startup"| app

    classDef src fill:#5DA5DA,stroke:#2d6a9f,color:#fff
    classDef out fill:#BFBD3B,stroke:#8a881f,color:#000
    class src,lua src
    class html,json out
```

The dashboard never parses prose. It pulls out one machine-generated `<script>` element and
reads the JSON inside it, whose bodies are **already-rendered HTML**. That is what makes editing
the document safe: a rewritten paragraph cannot break the app, because the app's contract is the
set of `key` values, not the words.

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
5. **Bodies are plain prose.** Paragraphs, bold and italics, inline code, links and lists — that
   is the whole allowlist. `validate_context.py` rejects anything else at build time, and the
   dashboard rebuilds each body from the same list before showing it, so raw HTML, images,
   tables and headings inside a `.context` block never reach a reader either way.

---

## Local development

```bash
quarto preview             # live preview while writing
quarto render              # full build; writes _site/ and context.json
python3 scripts/validate_context.py _site/context.json
```

`validate_context.py` enforces the contract: every key the dashboard asks for is present, every
`short` is non-empty and within the length limit, every block has a body and a section anchor.
It also checks that `index.html` carries the embedded bundle and that it matches `context.json`
— the embedded copy is the one the dashboard reads, so checking only the sidecar would leave the
consumed artifact unverified. CI runs it on pull requests, so a breaking edit fails review
rather than production.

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

The dashboard fetches `${CPF_METHODOLOGY_URL}/index.html` at startup, with the
`CONNECT_API_KEY` it already holds, extracts the embedded bundle, and falls back to a snapshot
committed in its own repo if any of that fails — or if the fetched bundle is malformed or lacks
a key the dashboard asks for, so publishing an incomplete document cannot remove a marker. A
methodology outage therefore degrades the dashboard's help to a slightly stale version; it
never takes the dashboard down.

The dashboard reads the bundle once per app process, so a methodology change reaches it when
the Shiny content next restarts on Connect — the same restart rule the pins-to-API seam has.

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
