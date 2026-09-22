#' @title Methodology context
#' @description
#' Loads the contextual-help bundle published by the `cpf-methodology` repository
#' and exposes it to the UI.
#'
#' The bundle is generated when the methodology document is rendered and
#' embedded in the page itself, so the standalone document and the
#' dashboard's in-app help are always the same version of the methodology. The
#' app never parses prose: it looks entries up by `key` and injects
#' already-rendered HTML.
#'
#' Resolution order at startup:
#'   1. `${CPF_METHODOLOGY_URL}/index.html` over HTTPS, reading the bundle
#'      embedded in the page (Connect does not serve sidecar files). A bundle
#'      that fetches but fails validation counts as a failed fetch.
#'   2. The snapshot bundled at `inst/methodology-context.json`.
#'
#' A methodology outage therefore degrades the help to a slightly stale version.
#' It never takes the dashboard down.
#'
#' @keywords internal
#' @name methodology-context
NULL

#' Context keys the UI requests
#'
#' Mirrors `REQUIRED_KEYS` in the methodology repository's
#' `scripts/validate_context.py`, which fails that repository's build if one of
#' these disappears. Listed here so a missing key is also reported at app
#' startup rather than showing up as a silently absent info marker.
#'
#' @keywords internal
CPF_CONTEXT_KEYS <- c(
  "overview",
  "score",
  "direction",
  "income-group-benchmark",
  "region-benchmark",
  "peer-comparison",
  "sector-average",
  "reference-year",
  "coverage-window",
  "data-availability"
)

# Process-level cache. Populated once by load_methodology_context() at startup
# and read by every session thereafter.
.cpf_methodology <- new.env(parent = emptyenv())

#' Path to the bundled fallback snapshot
#'
#' Works both when the package is installed and when `app.R` sources `R/`
#' directly, which is how Posit Connect runs this app.
#'
#' @return Character path, or `NA_character_` if the snapshot is not present.
#' @keywords internal
methodology_snapshot_path <- function() {
  installed <- system.file(
    "methodology-context.json",
    package = "PlanetDiagnosticsApp"
  )
  if (nzchar(installed) && file.exists(installed)) {
    return(installed)
  }
  local <- file.path("inst", "methodology-context.json")
  if (file.exists(local)) {
    return(local)
  }
  NA_character_
}

#' Base URL of the published methodology document
#'
#' @param url Character. Defaults to the `CPF_METHODOLOGY_URL` environment
#'   variable, falling back to the Connect vanity URL.
#' @return Character URL with any trailing slashes removed.
#' @export
get_methodology_url <- function(
  url = Sys.getenv(
    "CPF_METHODOLOGY_URL",
    "https://datanalytics-int.worldbank.org/cpf-methodology"
  )
) {
  sub("/+$", "", url)
}

#' Build the request for the published methodology document
#'
#' Posit Connect serves a deployed Quarto document but not sidecar files next to
#' it, so `context.json` is not reachable over HTTP. The bundle is instead
#' embedded in the rendered page by the methodology repository's Pandoc filter,
#' and this fetches that page.
#'
#' @param url Base URL of the published methodology.
#' @param api_key API key, sent only when non-empty, and only over https: a
#'   non-https `url` with a key is refused rather than leaking the credential.
#'   A publicly readable document needs no key at all.
#' @param auth_scheme `"Key"` or `"Bearer"`.
#' @param timeout_sec Request timeout in seconds.
#'
#' @return An [httr2::request()].
#' @keywords internal
methodology_request <- function(url, api_key, auth_scheme, timeout_sec) {
  # The URL is configurable and the key is the Connect credential: a mistyped
  # http:// address must not receive it in the clear. Without a key, plain http
  # is fine (local preview, a public document).
  if (nzchar(api_key) && !grepl("^https://", url, ignore.case = TRUE)) {
    stop(
      "refusing to send CONNECT_API_KEY over a non-https URL: ", url,
      " (set CPF_METHODOLOGY_URL to an https:// address)",
      call. = FALSE
    )
  }

  req <- httr2::request(url) |>
    httr2::req_url_path_append("index.html") |>
    httr2::req_user_agent("PlanetDiagnostics/1.0 (+R httr2)") |>
    httr2::req_timeout(timeout_sec)

  if (nzchar(api_key)) {
    req <- httr2::req_headers(req, Authorization = paste(auth_scheme, api_key))
  }
  req
}

#' Pull the context bundle out of the published page
#'
#' The methodology's Pandoc filter emits exactly one
#' `<script type="application/json" id="cpf-methodology-context">` element. That
#' element is machine-generated and validated by the methodology repository's
#' CI, so matching it is not the same as parsing prose: the surrounding document
#' can be rewritten freely without affecting this.
#'
#' @param html Character, the fetched page.
#' @return Character, the JSON payload.
#' @keywords internal
#' @examples
#' extract_context_payload(
#'   "<p>x</p><script id=\"cpf-methodology-context\">{\"a\":1}</script>"
#' )
extract_context_payload <- function(html) {
  tag <- regmatches(
    html,
    regexpr(
      '(?s)<script[^>]*id="cpf-methodology-context"[^>]*>.*?</script>',
      html,
      perl = TRUE
    )
  )
  if (!length(tag)) {
    stop(
      "no cpf-methodology-context block in the published page; ",
      "is the methodology deployed from a render that ran context.lua?",
      call. = FALSE
    )
  }
  json <- sub("(?s)^<script[^>]*>", "", tag, perl = TRUE)
  json <- sub("(?s)</script>$", "", json, perl = TRUE)
  # Undo the escaping the filter applies so that a literal </script> in the
  # prose cannot close the tag early.
  gsub("<\\\\/", "</", json, perl = TRUE)
}

#' Is a bundle entry well formed?
#'
#' @param e One element of a bundle's `entries`.
#' @return `TRUE` for a list with a non-empty character `key` and character
#'   `short` and `html` fields.
#' @keywords internal
entry_ok <- function(e) {
  is.list(e) &&
    is.character(e$key) && length(e$key) == 1 && nzchar(e$key) &&
    is.character(e$short) && length(e$short) == 1 &&
    is.character(e$html) && length(e$html) == 1
}

#' Problems with a context bundle
#'
#' Structural checks plus the key contract. The result decides whether a fetched
#' bundle may replace the committed snapshot: one that parses but carries
#' malformed entries would break normalisation, and one that lacks a key the UI
#' asks for would remove a marker the snapshot still has. Either is rejected in
#' favour of the snapshot. Under the documented ordering (a key is published in
#' the methodology before the app uses it) a missing key only ever means a
#' stale deployment.
#'
#' @param bundle A parsed bundle.
#' @return Character vector of problems; empty when the bundle is acceptable.
#' @keywords internal
#' @examples
#' bundle_problems(list(schema_version = 1, entries = list()))
bundle_problems <- function(bundle) {
  if (!is.list(bundle)) {
    return("bundle is not a list")
  }
  problems <- character()
  if (!isTRUE(bundle$schema_version == 1)) {
    problems <- c(problems, "schema_version is not 1")
  }
  entries <- bundle$entries
  if (!is.list(entries)) {
    return(c(problems, "entries is not a list"))
  }
  ok <- vapply(entries, entry_ok, logical(1))
  if (!all(ok)) {
    problems <- c(problems, paste0("malformed entries: ", sum(!ok)))
  }
  keys <- vapply(entries[ok], function(e) e$key, character(1))
  missing <- setdiff(CPF_CONTEXT_KEYS, keys)
  if (length(missing)) {
    problems <- c(problems, paste0("missing keys: ", paste(missing, collapse = ", ")))
  }
  problems
}

#' Load the methodology context bundle
#'
#' Called once at startup. Fetches the published document and reads the bundle
#' embedded in it, falling back to the snapshot committed in this repository
#' when that fails for any reason. A fetched bundle is accepted only if it is
#' well formed and carries every key in [CPF_CONTEXT_KEYS]; otherwise the
#' snapshot is used, so a stale or partial deployment cannot remove a marker.
#'
#' @param url Base URL of the published methodology. See [get_methodology_url()].
#' @param api_key API key (defaults to the `CONNECT_API_KEY` env var).
#' @param auth_scheme `"Key"` (default) or `"Bearer"`.
#' @param timeout_sec Request timeout in seconds. Deliberately short: this runs
#'   on the startup path and must not delay the app.
#'
#' @return Invisibly, the bundle: a list with `entries` (named by key), `doc_url`
#'   and `source` (`"remote"` or `"snapshot"`).
#'
#' @examples
#' \dontrun{
#' load_methodology_context()
#' }
#'
#' @export
load_methodology_context <- function(
  url = get_methodology_url(),
  api_key = Sys.getenv("CONNECT_API_KEY"),
  auth_scheme = c("Key", "Bearer"),
  timeout_sec = 8
) {
  auth_scheme <- match.arg(auth_scheme)

  bundle <- tryCatch(
    {
      req <- methodology_request(url, api_key, auth_scheme, timeout_sec) |>
        httr2::req_retry(max_tries = 2)

      message("[CPF methodology] Fetching context bundle -> ", req$url)
      parsed <- httr2::req_perform(req) |>
        httr2::resp_body_string() |>
        extract_context_payload() |>
        jsonlite::fromJSON(simplifyVector = FALSE)
      problems <- bundle_problems(parsed)
      if (length(problems)) {
        stop(
          "published bundle rejected: ", paste(problems, collapse = "; "),
          call. = FALSE
        )
      }
      parsed$source <- "remote"
      parsed
    },
    error = function(e) {
      warning(
        "[CPF methodology] Could not fetch context bundle (",
        conditionMessage(e),
        "). Falling back to the bundled snapshot.",
        call. = FALSE
      )
      NULL
    }
  )

  if (is.null(bundle)) {
    snapshot <- methodology_snapshot_path()
    if (is.na(snapshot)) {
      warning(
        "[CPF methodology] No bundled snapshot found. ",
        "Contextual help will be unavailable.",
        call. = FALSE
      )
      bundle <- list(entries = list(), doc_url = url, source = "none")
    } else {
      bundle <- jsonlite::fromJSON(snapshot, simplifyVector = FALSE)
      # Nothing further to fall back to, so problems here are reported rather
      # than fatal; the normalisation below keeps whatever is well formed.
      problems <- bundle_problems(bundle)
      if (length(problems)) {
        warning(
          "[CPF methodology] Bundled snapshot has problems (",
          paste(problems, collapse = "; "),
          "). Contextual help may be incomplete.",
          call. = FALSE
        )
      }
      bundle$source <- "snapshot"
      message("[CPF methodology] Loaded snapshot: ", snapshot)
    }
  }

  entries <- if (is.list(bundle$entries)) Filter(entry_ok, bundle$entries) else list()
  names(entries) <- vapply(entries, function(e) e$key, character(1))

  # doc_url feeds every "Read the full methodology" link, so only an http(s)
  # address is accepted: a bundle cannot turn those links into javascript: URLs.
  candidates <- c(bundle$doc_url, url)
  candidates <- candidates[grepl("^https?://", candidates, ignore.case = TRUE)]
  bundle$doc_url <- if (length(candidates)) candidates[[1]] else ""

  bundle$entries <- entries
  .cpf_methodology$bundle <- bundle
  message(
    "[CPF methodology] ",
    length(entries),
    " entries loaded from ",
    bundle$source
  )
  invisible(bundle)
}

#' Retrieve the loaded context bundle
#'
#' @return The bundle loaded by [load_methodology_context()], or an empty bundle
#'   if it was never called.
#' @keywords internal
methodology_bundle <- function() {
  if (is.null(.cpf_methodology$bundle)) {
    list(entries = list(), doc_url = get_methodology_url(), source = "none")
  } else {
    .cpf_methodology$bundle
  }
}

#' One-sentence context text for a key
#'
#' @param key Character, one of [CPF_CONTEXT_KEYS].
#' @return Character; `""` when the key is absent, so callers never need to guard.
#' @export
#' @examples
#' ctx_short("score")
ctx_short <- function(key) {
  entry <- methodology_bundle()$entries[[key]]
  if (is.null(entry$short)) "" else as.character(entry$short)
}

#' Info marker linked to a methodology context entry
#'
#' Renders the small circled `i` affordance the contextual-help layer attaches
#' to. Hovering or focusing it shows the one-sentence definition; clicking it
#' opens the full passage with a link into the standalone methodology document.
#' Content is resolved client-side from the bundle injected by
#' [methodology_context_tags()], so opening a popover costs no server round-trip.
#'
#' Renders nothing when the key is absent from the bundle, so a methodology edit
#' that retires a key degrades to a missing marker rather than a broken UI.
#'
#' @param key Character, one of [CPF_CONTEXT_KEYS].
#' @param label Optional visible text placed before the marker.
#'
#' @return A [shiny::tagList()].
#' @export
#' @examples
#' ctx_info("score", label = "Score")
ctx_info <- function(key, label = NULL) {
  short <- ctx_short(key)
  if (!nzchar(short)) {
    return(shiny::tagList(label))
  }

  shiny::tagList(
    label,
    shiny::tags$button(
      type = "button",
      class = "ctx-info",
      `data-ctx-key` = key,
      `aria-label` = paste0("About this: ", short),
      "i"
    )
  )
}

#' Inline annotation on a data value
#'
#' The string form of [ctx_info()], for a value rendered inside a `DT` cell
#' rather than a tag tree: the `>2010` year badge in the data drawer. Shows the
#' entry's one-sentence `short` on hover or keyboard focus. There is no
#' click-through; a table cell is not the place for a popover.
#'
#' `text` is HTML-escaped, so the caller passes the raw value. Renders the
#' escaped text alone when the key is absent from the bundle, mirroring
#' [ctx_info()].
#'
#' @param key Character, one of [CPF_CONTEXT_KEYS].
#' @param text The value to annotate. `NA` stays `NA`.
#'
#' @return Character vector of HTML, the same length as `text`.
#' @export
#' @examples
#' ctx_annotation("coverage-window", ">2010")
ctx_annotation <- function(key, text) {
  text_safe <- htmltools::htmlEscape(as.character(text))
  short <- ctx_short(key)
  if (!nzchar(short)) {
    return(text_safe)
  }
  # tabindex makes the span reachable by keyboard, and the delegated focusin
  # handler then shows the tooltip exactly as hover does. The aria-label carries
  # the same sentence for screen readers, which do not see tooltips.
  key_safe <- htmltools::htmlEscape(key, attribute = TRUE)
  short_safe <- htmltools::htmlEscape(short, attribute = TRUE)
  ifelse(
    is.na(text_safe),
    NA_character_,
    paste0(
      '<span class="ctx-annotation" data-ctx-key="', key_safe, '" tabindex="0"',
      ' aria-label="', short_safe, '">',
      text_safe,
      "</span>"
    )
  )
}

#' Labelled list of context entries for a view
#'
#' The discovery affordance for the contextual-help layer: a compact list naming
#' the concepts a given view relies on, each with its own info marker. Without
#' it, help attached only to chart elements is invisible until stumbled upon.
#'
#' @param keys Character vector of keys, in the order to display.
#' @param labels Optional display labels, one per key, defaulting to each
#'   entry's section title with any leading section number stripped. A key
#'   absent from the bundle is dropped together with its label.
#' @param title Heading shown above the list.
#'
#' @return A [shiny::tagList()], or an empty one when no key resolves.
#' @export
#' @examples
#' ctx_term_list(c("score", "direction"))
ctx_term_list <- function(
  keys,
  labels = NULL,
  title = "Understanding this chart"
) {
  entries <- methodology_bundle()$entries
  # One mask for both vectors: dropping an absent key without dropping its
  # label would shift every later label onto the wrong marker.
  keep <- vapply(keys, function(k) !is.null(entries[[k]]), logical(1))
  if (!is.null(labels)) {
    if (length(labels) != length(keys)) {
      stop("`labels` must have one entry per key", call. = FALSE)
    }
    labels <- labels[keep]
  }
  keys <- keys[keep]
  if (!length(keys)) {
    return(shiny::tagList())
  }

  if (is.null(labels)) {
    labels <- vapply(
      keys,
      function(k) {
        title <- entries[[k]]$title
        sub("^\\d+\\.\\s*", "", if (is.null(title)) k else as.character(title))
      },
      character(1)
    )
  }

  shiny::tagList(
    shiny::tags$label(class = "sidebar-label", title),
    shiny::tags$ul(
      class = "ctx-term-list",
      Map(
        function(k, lab) shiny::tags$li(ctx_info(k, label = lab)),
        keys,
        labels
      )
    )
  )
}

#' Link to the standalone methodology document
#'
#' @param text Link text.
#' @return A [shiny::tags] anchor, or `NULL` when no document URL is known.
#' @export
#' @examples
#' ctx_doc_link()
ctx_doc_link <- function(text = "Read the full methodology →") {
  url <- methodology_bundle()$doc_url
  # Only an http(s) address may become a link (see load_methodology_context()).
  if (is.null(url) || !grepl("^https?://", url, ignore.case = TRUE)) {
    return(NULL)
  }
  shiny::tags$a(
    class = "ctx-doc-link",
    href = paste0(sub("/+$", "", url), "/"),
    target = "_blank",
    rel = "noopener",
    text
  )
}

#' Head tags carrying the context bundle and its behaviour
#'
#' Injects the bundle as inert JSON plus the CSS and JavaScript that drive the
#' hover tooltip and the click-through popover. Call once, inside the UI's
#' `tags$head()`.
#'
#' @return A [shiny::tagList()].
#' @export
#' @examples
#' methodology_context_tags()
methodology_context_tags <- function() {
  bundle <- methodology_bundle()
  payload <- jsonlite::toJSON(
    list(
      docUrl = bundle$doc_url,
      entries = bundle$entries
    ),
    auto_unbox = TRUE,
    null = "null"
  )
  # Keep a literal </script> in the prose from closing the tag early.
  payload <- gsub("</", "<\\/", as.character(payload), fixed = TRUE)

  shiny::tagList(
    shiny::tags$script(
      type = "application/json",
      id = "cpf-methodology-context",
      shiny::HTML(payload)
    ),
    shiny::tags$style(shiny::HTML(CTX_CSS)),
    shiny::tags$script(shiny::HTML(CTX_JS))
  )
}

#' Refresh the bundled fallback snapshot
#'
#' Developer helper: fetches the currently published bundle and writes it to
#' `inst/methodology-context.json`. Run it from the repository root after a
#' meaningful methodology change, and commit the result.
#'
#' @param url Base URL of the published methodology.
#' @param path Destination path.
#' @return Invisibly, `path`.
#' @export
#' @examples
#' \dontrun{
#' refresh_methodology_snapshot()
#' }
refresh_methodology_snapshot <- function(
  url = get_methodology_url(),
  path = file.path("inst", "methodology-context.json")
) {
  json <- methodology_request(
    url,
    Sys.getenv("CONNECT_API_KEY"),
    "Key",
    timeout_sec = 20
  ) |>
    httr2::req_perform() |>
    httr2::resp_body_string() |>
    extract_context_payload()

  # Validate before writing: a page that fetched but carries a malformed or
  # incomplete bundle must not overwrite a good snapshot.
  problems <- bundle_problems(jsonlite::fromJSON(json, simplifyVector = FALSE))
  if (length(problems)) {
    stop(
      "published bundle rejected: ", paste(problems, collapse = "; "),
      call. = FALSE
    )
  }

  dir.create(dirname(path), showWarnings = FALSE, recursive = TRUE)
  writeLines(json, path)
  message("[CPF methodology] Snapshot written to ", path)
  invisible(path)
}
