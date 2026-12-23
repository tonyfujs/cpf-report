# CSS for the Distribution view's "Highlight peers" control. The checked button
# colours the dots of one group and fades the other peers. Each dot carries its
# groups in `data-membership` (see plot_peer_distribution()), so the browser
# does this alone: no redraw. Only the fill is set, because the hover outline
# is a stroke and must still show on a highlighted dot. The control is in the
# sidebar and the chart in the main panel, so the rules are scoped to the
# element theme_ui() marks as holding both, one per theme.
#' @keywords internal
distribution_highlight_css <- function() {
  fills <- c(
    region = cpf_palette$region,
    income_group = cpf_palette$income_group,
    both = cpf_palette$peer_both
  )
  picked <- paste0(".highlight-scope:has(input[value='", names(fills), "']:checked) ")
  paste(
    c(
      paste0(
        picked, "circle[data-membership~='", names(fills), "'] ",
        "{ fill: ", fills, "; fill-opacity: 1; }"
      ),
      paste0(
        picked, "circle[data-membership]:not([data-membership~='", names(fills), "']) ",
        "{ fill-opacity: 0.15; stroke-opacity: 0.3; }"
      )
    ),
    collapse = "\n"
  )
}

# Script for the Distribution chart's buttons. An element of the chart that
# carries `data-focus` (see plot_peer_distribution()) asks, on a click, for one
# sub-topic or one indicator alone, or for every indicator again. Its value
# goes to the theme's `focus` input, whose id follows from the chart's own id.
# `priority: 'event'` makes a second click on the same button count. If the
# chart's top is above the window, the page scrolls to it first: the new chart
# is often shorter, and would be drawn out of sight.
#
# Enter or Space on a focused button does the same. The chart is then drawn
# again, and the focused button goes with the old one: the focus moves to the
# first button of the new chart, or the keyboard would lose its place.
#' @keywords internal
distribution_focus_js <- function() {
  "
  (function () {
    // Sends what a button asks for. Returns its chart, or null if it has none.
    function send(button) {
      var chart = button.closest('.girafe');
      if (!chart || !window.Shiny) return null;
      if (chart.getBoundingClientRect().top < 0) chart.scrollIntoView();
      Shiny.setInputValue(
        chart.id.replace(/plot_distribution$/, 'focus'),
        button.getAttribute('data-focus'),
        { priority: 'event' }
      );
      return chart;
    }
    document.addEventListener('click', function (event) {
      var button = event.target.closest('[data-focus]');
      if (button) send(button);
    });
    document.addEventListener('keydown', function (event) {
      if (event.key !== 'Enter' && event.key !== ' ') return;
      var button = event.target.closest('[data-focus]');
      var chart = button ? send(button) : null;
      if (!chart) return;
      event.preventDefault(); // Space would scroll the page
      var redrawn = new MutationObserver(function () {
        var first = chart.querySelector('[data-focus][tabindex]');
        if (button.isConnected || !first) return;
        redrawn.disconnect();
        first.focus();
      });
      redrawn.observe(chart, { childList: true, subtree: true });
    });
  })();
  "
}

#' @title App UI
#' @keywords internal
app_ui <- function(request, masters) {
  shiny::fluidPage(
    title = "Systematic Country Diagnostic",
    shinyjs::useShinyjs(),
    # Custom CSS for enhanced visual polish
    shiny::tags$head(
      # The palette as CSS variables, first: every rule below names its colours
      # as var(--cpf-<token>), so a change to cpf_palette restyles the page
      shiny::tags$style(shiny::HTML(cpf_palette_css_vars())),
      shiny::tags$style(shiny::HTML(
        "
        /* === Sidebar Styling === */
        .sidebar {
          background-color: var(--cpf-neutral-light);
          border-right: 2px solid var(--cpf-neutral-mid);
        }
        
        .sidebar-label {
          font-weight: 600;
          color: var(--cpf-wb-blue-dark);
          font-size: 15px;
          margin-top: 6px;
          margin-bottom: 6px;
        }
        
        .sidebar select, .sidebar input {
          border: 1.5px solid var(--cpf-neutral-mid);
          border-radius: 4px;
          height: 40px;
          padding: 8px 10px;
          font-size: 14px;
        }
        
        .sidebar select:focus, .sidebar input:focus {
          border-color: var(--cpf-wb-blue-mid);
          box-shadow: 0 0 0 3px color-mix(in srgb, var(--cpf-wb-blue-mid) 10%, transparent);
        }
        
        .sidebar .help-text {
          font-size: 13px;
          color: var(--cpf-neutral-dark);
          margin-top: 4px;
          margin-bottom: 12px;
          line-height: 1.4;
        }
        
        /* === Button Styling === */
        .btn-primary {
          background-color: var(--cpf-wb-blue-mid);
          border-color: var(--cpf-wb-blue-mid);
          font-weight: 600;
          font-size: 14px;
          margin-top: 8px;
          transition: all 0.2s ease;
          border-radius: 4px;
          height: 42px;
        }
        
        .btn-primary:hover {
          background-color: var(--cpf-wb-blue-dark);
          border-color: var(--cpf-wb-blue-dark);
          box-shadow: 0 2px 8px color-mix(in srgb, var(--cpf-wb-blue-mid) 30%, transparent);
          transform: translateY(-1px);
        }
        
        .btn-primary:focus {
          box-shadow: 0 0 0 3px color-mix(in srgb, var(--cpf-wb-blue-mid) 20%, transparent);
        }
        
        /* === Data Drawer Styling === */
        .data-drawer {
          position: fixed;
          right: -550px;
          top: 0;
          width: 550px;
          height: 100vh;
          background: var(--cpf-white);
          border-left: 2px solid var(--cpf-neutral-mid);
          box-shadow: -4px 0 12px rgba(0, 0, 0, 0.15);
          overflow-y: auto;
          padding: 20px;
          transition: right 0.3s cubic-bezier(0.4, 0, 0.2, 1);
          z-index: 1000;
        }
        
        .data-drawer.open {
          right: 0;
        }
        
        /* Indicator names in the drawer table link to their Data360 page */
        .data-drawer table a {
          text-decoration: none;
        }
        
        .data-drawer table a:hover {
          text-decoration: underline;
        }
        
        .drawer-header {
          display: flex;
          justify-content: space-between;
          align-items: center;
          margin-bottom: 20px;
          border-bottom: 2px solid var(--cpf-neutral-light);
          padding-bottom: 12px;
        }
        
        .drawer-header h4 {
          color: var(--cpf-wb-blue-dark);
          font-weight: 700;
          font-size: 16px;
        }
        
        .drawer-close-btn {
          background: none;
          border: none;
          font-size: 24px;
          cursor: pointer;
          color: var(--cpf-neutral-mid);
          padding: 0;
          width: 32px;
          height: 32px;
          display: flex;
          align-items: center;
          justify-content: center;
          border-radius: 4px;
          transition: all 0.2s ease;
        }
        
        .drawer-close-btn:hover {
          color: var(--cpf-neutral-dark);
          background-color: var(--cpf-neutral-light);
        }
        
        /* === Title Panel Styling === */
        .page-header {
          background: linear-gradient(135deg, var(--cpf-wb-blue-dark) 0%, var(--cpf-wb-blue-mid) 100%);
          color: var(--cpf-white);
          padding: 10px 20px;
          margin: 0 -12px 6px -12px;
          border-bottom: 4px solid var(--cpf-wb-blue-light);
          box-shadow: 0 2px 4px rgba(0, 0, 0, 0.1);
        }
        
        .page-header h1 {
          font-size: 28px;
          font-weight: 700;
          margin: 0;
          letter-spacing: -0.5px;
        }
        
        .page-header small {
          display: block;
          font-size: 12px;
          font-weight: 400;
          margin-top: 2px;
          opacity: 0.9;
        }
        
        /* === Tab Styling === */
        .nav-tabs {
          border-bottom: 2px solid var(--cpf-neutral-mid);
          margin-bottom: 0px;
        }
        
        .nav-tabs > li > a {
          color: var(--cpf-neutral-dark);
          background-color: transparent;
          border: none;
          border-bottom: 3px solid transparent;
          font-weight: 600;
          padding: 10px 16px;
          transition: all 0.2s ease;
          margin-right: 8px;
        }
        
        .nav-tabs > li > a:hover {
          color: var(--cpf-wb-blue-mid);
          border-bottom-color: var(--cpf-wb-blue-mid);
          background-color: var(--cpf-neutral-light);
        }
        
        .nav-tabs > li.active > a,
        .nav-tabs > li.active > a:hover,
        .nav-tabs > li.active > a:focus {
          color: var(--cpf-wb-blue-mid);
          background-color: transparent;
          border: none; /* Bootstrap 3 boxes the active tab; the underline is enough */
          border-bottom: 3px solid var(--cpf-wb-blue-mid);
        }
        
        /* === Main Panel Styling === */
        .main-panel {
          padding: 16px;
        }
        
        .tab-pane {
          padding: 0px 0;
        }
        
        /* === Table Styling === */
        .dataTables_wrapper {
          font-size: 13px;
        }
        
        .dataTables_length, .dataTables_filter, .dataTables_info {
          color: var(--cpf-neutral-dark);
        }
        
        /* === Horizontal Rule Styling === */
        .sidebar hr {
          border: none;
          border-top: 1px solid var(--cpf-neutral-mid);
          margin: 12px 0;
        }
        
        /* === Sector Summary Box === */
        .sector-summary-box {
          background-color: var(--cpf-white); /* a card on the grey sidebar */
          border-left: 4px solid var(--cpf-wb-blue-mid);
          border-radius: 4px;
          padding: 14px 16px;
          margin: 0 0 16px 0;
          font-size: 14px;
          line-height: 1.6;
          color: var(--cpf-neutral-dark);
        }
        
        .sector-summary-title {
          color: var(--cpf-wb-blue-dark);
          font-weight: 700;
          font-size: 13px;
          text-transform: uppercase;
          letter-spacing: 0.04em;
          margin-top: 0;
          margin-bottom: 10px;
        }
        
        .sector-summary-box p {
          margin: 0;
        }
        
        .performance-legend-box {
          background-color: var(--cpf-neutral-light);
          border-left: 4px solid var(--cpf-missing);
          border-radius: 4px;
          padding: 14px 16px;
          margin: 12px 0 0 0;
          font-size: 14px;
        }

        .performance-legend-list {
          list-style: none;
          padding: 0;
          margin: 0;
          display: flex;
          flex-wrap: wrap;
          gap: 6px 20px;
        }

        .performance-legend-list li {
          display: flex;
          align-items: center;
          gap: 8px;
          font-size: 13px;
          color: var(--cpf-neutral-dark);
          line-height: 1.4;
        }

        .legend-color {
          display: inline-block;
          width: 16px;
          height: 16px;
          border-radius: 3px;
          flex-shrink: 0;
          border: 1px solid rgba(0, 0, 0, 0.1);
        }

        /* === Header, one row: the shared country selection, then the title on the right === */
        .page-header {
          display: flex;
          flex-wrap: wrap;
          align-items: center;
          gap: 8px 24px;
          position: relative;
          z-index: 20; /* country dropdown above the theme tabs and plots, below the drawer */
        }

        /* Right-aligned, and still right when it wraps onto its own line */
        .page-header h1 {
          margin-left: auto;
        }

        .header-country {
          display: flex;
          flex-wrap: wrap;
          align-items: center;
          gap: 8px 16px;
        }

        .header-country .form-group {
          display: flex;
          align-items: center;
          gap: 8px;
          margin: 0;
        }

        /* Without this the select's wrapper shrinks to the selected name, and */
        /* selectize sizes its dropdown to match, so long names wrapped. */
        .header-country .form-group > div {
          flex: 1;
          min-width: 0;
        }

        .header-country label {
          color: var(--cpf-white);
          font-weight: 600;
          margin: 0;
        }

        .country-groups {
          color: color-mix(in srgb, var(--cpf-white) 85%, transparent);
        }

        /* === Sectors view: one panel per sector === */
        .sectors-view {
          display: flex;
          align-items: flex-start;
          gap: 20px;
          margin: 0px -12px;
          padding: 16px 12px 24px 12px;
        }

        .sectors-main {
          flex: 3;
          overflow-x: auto;
        }

        .sectors-main h3 {
          color: var(--cpf-wb-blue-dark);
          font-size: 16px;
          font-weight: 700;
          text-align: center;
          margin: 0 0 12px 0;
        }

        .sector-grid {
          display: grid;
          grid-template-columns: repeat(2, minmax(0, 1fr));
          gap: 12px 16px;
        }

        .sector-panel {
          border: 1px solid var(--cpf-neutral-mid);
          border-radius: 4px;
          padding: 8px 8px 0 8px;
          background: var(--cpf-white);
        }

        .sector-panel:hover,
        .sector-panel:focus-within {
          border-color: var(--cpf-wb-blue-mid);
        }

        .sector-panel-header {
          display: flex;
          align-items: center;
          justify-content: space-between;
          gap: 8px;
        }

        .sector-panel-header h4 {
          color: var(--cpf-wb-blue-dark);
          font-size: 15px;
          font-weight: 700;
          margin: 0;
        }

        .sector-link {
          background: none;
          border: none;
          color: var(--cpf-wb-blue-mid);
          font-weight: 600;
          padding: 2px 4px;
        }

        .sector-link:hover {
          text-decoration: underline;
        }

        .sector-link:focus-visible {
          outline: 2px solid var(--cpf-wb-blue-mid);
          outline-offset: 2px;
        }

        .sector-panel .shiny-plot-output {
          cursor: pointer;
        }

        .grid-footnote {
          display: flex;
          justify-content: space-between;
          font-size: 11px;
          color: var(--cpf-neutral-dark);
          margin-top: 8px;
        }

        /* === Empty state: the theme has no data for the country === */
        .empty-state {
          background-color: var(--cpf-neutral-light);
          border-left: 4px solid var(--cpf-missing);
          border-radius: 4px;
          padding: 12px 16px;
          margin: 12px 0;
          color: var(--cpf-neutral-dark);
        }

        /* === Theme tabs: the top navigation level, on a dark band === */
        /* Scoped with child selectors so the Sectors / Indicators sub-tabs */
        /* inside each theme keep the .nav-tabs styles above. */
        .theme-tabs > .tabbable > .nav-tabs {
          background-color: var(--cpf-wb-blue-dark);
          border-bottom: none;
          margin: -6px -12px 12px -12px;
          padding: 0 20px;
        }

        .theme-tabs > .tabbable > .nav-tabs > li > a {
          color: color-mix(in srgb, var(--cpf-white) 75%, transparent);
          border-bottom: 3px solid transparent;
        }

        .theme-tabs > .tabbable > .nav-tabs > li > a:hover,
        .theme-tabs > .tabbable > .nav-tabs > li > a:focus {
          color: var(--cpf-white);
          background-color: color-mix(in srgb, var(--cpf-white) 8%, transparent);
        }

        .theme-tabs > .tabbable > .nav-tabs > li.active > a,
        .theme-tabs > .tabbable > .nav-tabs > li.active > a:hover,
        .theme-tabs > .tabbable > .nav-tabs > li.active > a:focus {
          color: var(--cpf-white);
          background-color: transparent;
          border-bottom: 3px solid var(--cpf-wb-blue-light);
        }

        /* === DEV badge: the page is served from a non-production API === */
        .env-badge {
          display: inline-block;
          margin-left: 12px;
          padding: 2px 8px;
          border-radius: 4px;
          background-color: var(--cpf-warning);
          color: var(--cpf-wb-blue-dark);
          font-size: 13px;
          font-weight: 700;
          letter-spacing: 0;
          vertical-align: middle;
        }

        /* === Distribution view: the Highlight peers control and the legend, in the sidebar === */
        .sidebar .shiny-input-radiogroup {
          margin-top: 14px;
          margin-bottom: 10px;
        }

        /* Reads as the sidebar's other headings (.sidebar-label) */
        .sidebar .shiny-input-radiogroup > .control-label {
          font-weight: 600;
          color: var(--cpf-wb-blue-dark);
          font-size: 15px;
          margin-bottom: 6px;
        }

        .sidebar .radio {
          margin-top: 4px;
          margin-bottom: 4px;
          font-size: 13px;
          color: var(--cpf-wb-blue-dark);
        }

        /* The sidebar's text-input styling must not reach the radio buttons */
        .sidebar input[type='radio'] {
          height: auto;
          padding: 0;
          border: none;
        }

        .peer-swatch {
          display: inline-block;
          width: 10px;
          height: 10px;
          margin-right: 5px;
          border-radius: 50%;
        }

        .distribution-legend {
          margin-bottom: 14px;
        }

        .legend-row {
          display: flex;
          align-items: center;
          gap: 8px;
          margin: 4px 0;
          font-size: 13px;
          line-height: 1.3;
          color: var(--cpf-wb-blue-dark);
        }

        .legend-mark {
          flex: 0 0 14px;
          text-align: center;
          font-weight: 700;
        }

        /* === Distribution 2 view: a legend row, then one card per indicator === */
        .lanes-legend {
          display: flex;
          flex-wrap: wrap;
          gap: 0 20px;
          margin-bottom: 8px;
        }

        .lanes-subtopic {
          margin: 24px 0 0 0;
          padding-bottom: 4px;
          border-bottom: 2px solid var(--cpf-wb-blue-dark);
          color: var(--cpf-wb-blue-dark);
          font-size: 13px;
          font-weight: 700;
          text-transform: uppercase;
          letter-spacing: 0.04em;
        }

        .lanes-card {
          padding: 14px 0 6px 0;
          border-bottom: 1px solid var(--cpf-neutral-mid);
        }

        .lanes-card-header {
          color: var(--cpf-wb-blue-dark);
          font-size: 14px;
          line-height: 1.4;
          margin-bottom: 4px;
        }

        .lanes-card-title {
          font-weight: 700;
        }

        .lanes-card-detail {
          color: var(--cpf-neutral-dark);
          font-size: 12.5px;
        }

        /* A card's long name, after the marks (or after the year without them) */
        .lanes-card-full {
          margin-left: 12px;
        }

        /* The marks beside a card's name: better or worse than each mean, each
           followed by its mean's triangle. One box, so a narrow header never
           splits the pairs over two lines. */
        .lanes-verdicts {
          display: inline-flex;
          gap: 10px;
          margin-left: 12px;
          vertical-align: middle;
        }

        .lanes-verdict {
          display: inline-flex;
          align-items: center;
          gap: 2px;
          cursor: default;
        }

        .lanes-verdict span.legend-mark {
          font-size: 15px;
          line-height: 1;
        }

        /* The Distribution chart's buttons (distribution_focus_js()) */
        .girafe [data-focus] {
          cursor: pointer;
        }
        /* ggiraph's full-screen view moves the chart out of its output, so a
           click there could not say which theme it is for: no buttons there */
        .ggiraph-fullscreen-modal [data-focus] {
          display: none;
        }
      "
      )),
      shiny::tags$style(shiny::HTML(distribution_highlight_css())),
      shiny::tags$script(shiny::HTML(distribution_focus_js())),
      # Contextual-help layer: the methodology bundle plus its CSS/JS
      methodology_context_tags()
    ),
    # Header, one row: the country selection every theme shares, first, where
    # reading starts; the title on the right
    shiny::div(
      class = "page-header",
      shiny::div(
        class = "header-country",
        shiny::selectInput(
          inputId = "iso",
          label = "Country",
          choices = stats::setNames(
            masters$countries$country_code, # ISO3 codes as values
            masters$countries$country_name # Country names as labels
          ),
          selected = "SEN",
          width = "360px"
        ),
        # The selected country's income group and region, from app_server()
        shiny::div(
          class = "country-groups",
          `aria-live` = "polite",
          shiny::textOutput("country_groups", inline = TRUE)
        )
      ),
      shiny::h1(
        ctx_info("overview", label = "Systematic Country Diagnostic"),
        # Test data must never pass for production: see is_dev_api()
        if (is_dev_api()) shiny::span(class = "env-badge", "DEV — test data")
      )
    ),
    # One tab per theme, in the registry's order; each holds a whole dashboard
    shiny::div(
      class = "theme-tabs",
      do.call(
        shiny::tabsetPanel,
        c(
          list(id = "theme"),
          unname(lapply(masters$themes_master, function(theme) {
            shiny::tabPanel(theme$name, value = theme$id, theme_ui(theme$id, theme))
          }))
        )
      )
    )
  )
}
