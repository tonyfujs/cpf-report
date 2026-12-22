#' @title Contextual-help assets
#' @description
#' CSS and JavaScript for the contextual-help layer, injected by
#' [methodology_context_tags()]. Kept apart from `R/methodology.R` so that the
#' data-loading logic there stays readable.
#'
#' The layer is deliberately client-side only: content comes from the JSON
#' bundle already in the page, so opening a popover is instant and needs no
#' Shiny round-trip.
#'
#' Two tiers, on one affordance:
#'   - hover or keyboard focus  -> one-sentence tooltip
#'   - click or Enter/Space     -> full passage plus a deep link into the
#'                                 standalone methodology document
#'
#' @keywords internal
#' @name methodology-assets
NULL

#' @rdname methodology-assets
#' @keywords internal
CTX_CSS <- r"(
/* === Contextual help: info marker === */
.ctx-info {
  display: inline-flex;
  align-items: center;
  justify-content: center;
  width: 15px;
  height: 15px;
  margin-left: 5px;
  padding: 0;
  vertical-align: baseline;
  border: 1px solid var(--cpf-slate-mid);
  border-radius: 50%;
  background: transparent;
  color: var(--cpf-slate-dark);
  font-family: Georgia, "Times New Roman", serif;
  font-style: italic;
  font-size: 11px;
  font-weight: 700;
  line-height: 1;
  cursor: help;
  transition: background-color 0.15s ease, color 0.15s ease, border-color 0.15s ease;
}

.ctx-info:hover,
.ctx-info:focus-visible,
.ctx-info[aria-expanded="true"] {
  background-color: var(--cpf-wb-blue-mid);
  border-color: var(--cpf-wb-blue-mid);
  color: var(--cpf-white);
  outline: none;
}

.ctx-info:focus-visible {
  box-shadow: 0 0 0 3px color-mix(in srgb, var(--cpf-wb-blue-mid) 25%, transparent);
}

/* Marker sitting on a dark surface, e.g. the page header */
.page-header .ctx-info {
  border-color: color-mix(in srgb, var(--cpf-white) 60%, transparent);
  color: color-mix(in srgb, var(--cpf-white) 85%, transparent);
}

.page-header .ctx-info:hover,
.page-header .ctx-info:focus-visible,
.page-header .ctx-info[aria-expanded="true"] {
  background-color: var(--cpf-white);
  border-color: var(--cpf-white);
  color: var(--cpf-wb-blue-mid);
}

/* Inline annotation on a data value, e.g. the >2010 year badge */
.ctx-annotation {
  border-bottom: 1px dotted var(--cpf-slate-mid);
  cursor: help;
}

/* === Tier 1: hover tooltip === */
#ctx-tooltip {
  position: fixed;
  z-index: 2000;
  max-width: 280px;
  padding: 7px 10px;
  border-radius: 4px;
  background-color: var(--cpf-wb-blue-dark);
  color: var(--cpf-white);
  font-size: 12.5px;
  line-height: 1.45;
  box-shadow: 0 2px 8px rgba(0, 0, 0, 0.25);
  pointer-events: none;
  opacity: 0;
  transition: opacity 0.12s ease;
}

#ctx-tooltip.visible {
  opacity: 1;
}

#ctx-tooltip .ctx-tooltip-more {
  display: block;
  margin-top: 5px;
  color: var(--cpf-link-on-dark);
  font-size: 11px;
  letter-spacing: 0.02em;
}

/* === Tier 2: click-through popover === */
#ctx-popover {
  position: fixed;
  z-index: 2001;
  width: 360px;
  max-width: calc(100vw - 24px);
  max-height: 70vh;
  overflow-y: auto;
  padding: 16px 18px;
  border: 1px solid var(--cpf-neutral-mid);
  border-top: 3px solid var(--cpf-wb-blue-mid);
  border-radius: 4px;
  background-color: var(--cpf-white);
  box-shadow: 0 6px 24px rgba(0, 0, 0, 0.18);
}

#ctx-popover[hidden] {
  display: none;
}

.ctx-popover-header {
  display: flex;
  align-items: flex-start;
  justify-content: space-between;
  gap: 12px;
  margin-bottom: 10px;
}

.ctx-popover-title {
  margin: 0;
  color: var(--cpf-wb-blue-dark);
  font-size: 12px;
  font-weight: 700;
  text-transform: uppercase;
  letter-spacing: 0.05em;
}

.ctx-popover-close {
  flex-shrink: 0;
  width: 24px;
  height: 24px;
  padding: 0;
  border: none;
  border-radius: 4px;
  background: none;
  color: var(--cpf-slate-mid);
  font-size: 20px;
  line-height: 1;
  cursor: pointer;
  transition: background-color 0.15s ease, color 0.15s ease;
}

.ctx-popover-close:hover {
  background-color: var(--cpf-neutral-light);
  color: var(--cpf-neutral-dark);
}

.ctx-popover-body {
  color: var(--cpf-text-body);
  font-size: 13.5px;
  line-height: 1.6;
}

.ctx-popover-body p {
  margin: 0 0 10px 0;
}

.ctx-popover-body p:last-child {
  margin-bottom: 0;
}

.ctx-popover-body code {
  padding: 1px 4px;
  border-radius: 3px;
  background-color: var(--cpf-code-background);
  color: var(--cpf-wb-blue-dark);
  font-size: 12.5px;
}

.ctx-popover-link {
  display: inline-block;
  margin-top: 12px;
  padding-top: 10px;
  border-top: 1px solid var(--cpf-rule-light);
  width: 100%;
  color: var(--cpf-wb-blue-mid);
  font-size: 12.5px;
  font-weight: 600;
  text-decoration: none;
}

.ctx-popover-link:hover {
  color: var(--cpf-wb-blue-dark);
  text-decoration: underline;
}

/* === Methodology entry points in the sidebar === */
.ctx-term-list {
  list-style: none;
  margin: 0 0 12px 0;
  padding: 0;
}

.ctx-term-list li {
  margin-bottom: 6px;
  color: var(--cpf-neutral-dark);
  font-size: 13px;
  line-height: 1.4;
}

.ctx-term-list li:last-child {
  margin-bottom: 0;
}

.ctx-doc-link {
  display: block;
  margin-top: 4px;
  color: var(--cpf-wb-blue-mid);
  font-size: 13px;
  font-weight: 600;
  text-decoration: none;
}

.ctx-doc-link:hover {
  color: var(--cpf-wb-blue-dark);
  text-decoration: underline;
}
)"

#' @rdname methodology-assets
#' @keywords internal
CTX_JS <- r"(
(function () {
  "use strict";

  var DATA = { docUrl: "", entries: {} };
  var tooltipEl = null;
  var popoverEl = null;
  var openKey = null;
  var openAnchor = null;
  var hoverTimer = null;

  function init() {
    var node = document.getElementById("cpf-methodology-context");
    if (node) {
      try {
        DATA = JSON.parse(node.textContent) || DATA;
      } catch (e) {
        // A malformed bundle must not take the dashboard's other behaviour
        // down with it; markers simply stop responding.
        console.error("[CPF methodology] could not parse context bundle", e);
        return;
      }
    }
    buildLayers();
    bindEvents();
  }

  function buildLayers() {
    tooltipEl = document.createElement("div");
    tooltipEl.id = "ctx-tooltip";
    tooltipEl.setAttribute("role", "tooltip");
    document.body.appendChild(tooltipEl);

    popoverEl = document.createElement("div");
    popoverEl.id = "ctx-popover";
    popoverEl.setAttribute("role", "dialog");
    popoverEl.setAttribute("aria-modal", "false");
    popoverEl.hidden = true;
    document.body.appendChild(popoverEl);
  }

  function entryFor(el) {
    var key = el.getAttribute("data-ctx-key");
    return key ? DATA.entries[key] : null;
  }

  // Place a floating layer under its anchor, flipping above when there is not
  // enough room below, and clamping to the viewport on the horizontal axis.
  function position(layer, anchor) {
    var a = anchor.getBoundingClientRect();
    var l = layer.getBoundingClientRect();
    var gap = 8;

    var top = a.bottom + gap;
    if (top + l.height > window.innerHeight - 8 && a.top - gap - l.height > 8) {
      top = a.top - gap - l.height;
    }
    top = Math.max(8, Math.min(top, window.innerHeight - l.height - 8));

    var left = a.left + a.width / 2 - l.width / 2;
    left = Math.max(8, Math.min(left, window.innerWidth - l.width - 8));

    layer.style.top = Math.round(top) + "px";
    layer.style.left = Math.round(left) + "px";
  }

  function showTooltip(anchor) {
    var entry = entryFor(anchor);
    if (!entry || !entry.short || openKey) {
      return;
    }
    var more = anchor.classList.contains("ctx-info")
      ? '<span class="ctx-tooltip-more">Click for detail</span>'
      : "";
    tooltipEl.innerHTML = escapeHtml(entry.short) + more;
    tooltipEl.style.visibility = "hidden";
    tooltipEl.classList.add("visible");
    position(tooltipEl, anchor);
    tooltipEl.style.visibility = "visible";
  }

  function hideTooltip() {
    window.clearTimeout(hoverTimer);
    tooltipEl.classList.remove("visible");
  }

  // Popover bodies come from the methodology repository, which is internal and
  // CI-validated, but Pandoc passes raw HTML through, so the page must not trust
  // them blindly. Each body is rebuilt from this allowlist: the elements prose
  // legitimately uses survive, any other element is unwrapped to its text, and
  // script-bearing elements are dropped outright. No attribute survives except
  // an http(s) href on a link. validate_context.py in the methodology repository
  // enforces the same list at build time; keep the two identical.
  var SAFE_TAGS = { P: 1, STRONG: 1, EM: 1, B: 1, I: 1, CODE: 1, A: 1, UL: 1, OL: 1, LI: 1, BR: 1 };
  var DROP_TAGS = { SCRIPT: 1, STYLE: 1, IFRAME: 1, OBJECT: 1, EMBED: 1, TEMPLATE: 1, SVG: 1, MATH: 1 };

  function sanitize(html) {
    // DOMParser builds an inert document: nothing in it runs or loads.
    var src = new DOMParser().parseFromString(String(html || ""), "text/html").body;
    var out = document.createDocumentFragment();
    copyChildren(src, out);
    return out;
  }

  function copyChildren(src, dst) {
    for (var node = src.firstChild; node; node = node.nextSibling) {
      if (node.nodeType === 3) {
        dst.appendChild(document.createTextNode(node.nodeValue));
        continue;
      }
      if (node.nodeType !== 1) {
        continue;
      }
      var tag = node.tagName.toUpperCase();
      if (DROP_TAGS[tag]) {
        continue;
      }
      if (!SAFE_TAGS[tag]) {
        copyChildren(node, dst);
        continue;
      }
      var el = document.createElement(tag.toLowerCase());
      if (tag === "A") {
        var target = node.getAttribute("href") || "";
        if (/^https?:\/\//i.test(target)) {
          el.setAttribute("href", target);
          el.setAttribute("target", "_blank");
          el.setAttribute("rel", "noopener");
        }
      }
      copyChildren(node, el);
      dst.appendChild(el);
    }
  }

  function openPopover(anchor) {
    var entry = entryFor(anchor);
    if (!entry) {
      return;
    }
    hideTooltip();

    var href = DATA.docUrl
      ? DATA.docUrl.replace(/\/+$/, "") + "/" +
        (entry.anchor ? "#" + entry.anchor : "")
      : null;

    // Header and link are built from escaped strings; the body goes through
    // sanitize() and is appended as DOM, never as markup.
    popoverEl.innerHTML =
      '<div class="ctx-popover-header">' +
      '<h3 class="ctx-popover-title">' + escapeHtml(entry.title || "") + "</h3>" +
      '<button type="button" class="ctx-popover-close" aria-label="Close">&times;</button>' +
      "</div>";

    var body = document.createElement("div");
    body.className = "ctx-popover-body";
    body.appendChild(sanitize(entry.html));
    popoverEl.appendChild(body);

    if (href && /^https?:\/\//i.test(href)) {
      var link = document.createElement("a");
      link.className = "ctx-popover-link";
      link.href = href;
      link.target = "_blank";
      link.rel = "noopener";
      link.textContent = "Read the full methodology \u2192";
      popoverEl.appendChild(link);
    }

    popoverEl.setAttribute("aria-label", entry.title || "Methodology note");
    popoverEl.hidden = false;
    position(popoverEl, anchor);

    openKey = anchor.getAttribute("data-ctx-key");
    openAnchor = anchor;
    anchor.setAttribute("aria-expanded", "true");
    popoverEl.querySelector(".ctx-popover-close").focus();
  }

  function closePopover(restoreFocus) {
    if (!openKey) {
      return;
    }
    popoverEl.hidden = true;
    if (openAnchor) {
      openAnchor.setAttribute("aria-expanded", "false");
      if (restoreFocus) {
        openAnchor.focus();
      }
    }
    openKey = null;
    openAnchor = null;
  }

  // Events can originate inside the girafe SVG or, rarely, on a non-Element
  // node, where closest() is absent. Guarding here keeps one stray event from
  // killing the delegated listener for the whole page.
  function closest(target, selector) {
    return target && target.closest ? target.closest(selector) : null;
  }

  function bindEvents() {
    // Delegated throughout: markers are rendered by renderUI and by DT, so they
    // appear and disappear long after this runs.
    document.addEventListener("mouseover", function (e) {
      var anchor = closest(e.target, "[data-ctx-key]");
      if (!anchor) {
        return;
      }
      window.clearTimeout(hoverTimer);
      hoverTimer = window.setTimeout(function () {
        showTooltip(anchor);
      }, 120);
    });

    document.addEventListener("mouseout", function (e) {
      if (closest(e.target, "[data-ctx-key]")) {
        hideTooltip();
      }
    });

    document.addEventListener("focusin", function (e) {
      var anchor = closest(e.target, "[data-ctx-key]");
      if (anchor) {
        showTooltip(anchor);
      }
    });

    document.addEventListener("focusout", function (e) {
      if (closest(e.target, "[data-ctx-key]")) {
        hideTooltip();
      }
    });

    document.addEventListener("click", function (e) {
      if (closest(e.target, ".ctx-popover-close")) {
        closePopover(true);
        return;
      }
      if (popoverEl.contains(e.target)) {
        return;
      }

      var anchor = closest(e.target, ".ctx-info");
      if (!anchor) {
        closePopover(false);
        return;
      }

      e.preventDefault();
      var wasOpen = openKey === anchor.getAttribute("data-ctx-key");
      closePopover(false);
      if (!wasOpen) {
        openPopover(anchor);
      }
    });

    document.addEventListener("keydown", function (e) {
      if (e.key === "Escape") {
        hideTooltip();
        closePopover(true);
      }
    });

    // The popover is anchored in viewport coordinates, so any scroll or resize
    // invalidates it. Closing is less jarring than letting it drift.
    window.addEventListener("scroll", function () {
      hideTooltip();
      closePopover(false);
    }, true);

    window.addEventListener("resize", function () {
      hideTooltip();
      closePopover(false);
    });
  }

  function escapeHtml(value) {
    var div = document.createElement("div");
    div.textContent = String(value == null ? "" : value);
    return div.innerHTML;
  }

  if (document.readyState === "loading") {
    document.addEventListener("DOMContentLoaded", init);
  } else {
    init();
  }
})();
)"
