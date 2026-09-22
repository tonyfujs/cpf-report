#' @title App UI
#' @keywords internal
app_ui <- function(request) {
  shiny::fluidPage(
    shinyjs::useShinyjs(),
    # Custom CSS for enhanced visual polish
    tags$head(
      tags$style(HTML(
        "
        /* === Sidebar Styling === */
        .sidebar {
          background-color: #F5F5F5;
          border-right: 2px solid #BDBDBD;
        }
        
        .sidebar-label {
          font-weight: 600;
          color: #002244;
          font-size: 15px;
          margin-top: 6px;
          margin-bottom: 6px;
        }
        
        .sidebar select, .sidebar input {
          border: 1.5px solid #BDBDBD;
          border-radius: 4px;
          height: 40px;
          padding: 8px 10px;
          font-size: 14px;
        }
        
        .sidebar select:focus, .sidebar input:focus {
          border-color: #1E4D8C;
          box-shadow: 0 0 0 3px rgba(30, 77, 140, 0.1);
        }
        
        .sidebar .help-text {
          font-size: 13px;
          color: #616161;
          margin-top: 4px;
          margin-bottom: 12px;
          line-height: 1.4;
        }
        
        /* === Button Styling === */
        .btn-primary {
          background-color: #1E4D8C;
          border-color: #1E4D8C;
          font-weight: 600;
          font-size: 14px;
          margin-top: 8px;
          transition: all 0.2s ease;
          border-radius: 4px;
          height: 42px;
        }
        
        .btn-primary:hover {
          background-color: #002244;
          border-color: #002244;
          box-shadow: 0 2px 8px rgba(30, 77, 140, 0.3);
          transform: translateY(-1px);
        }
        
        .btn-primary:focus {
          box-shadow: 0 0 0 3px rgba(30, 77, 140, 0.2);
        }
        
        /* === Data Drawer Styling === */
        .data-drawer {
          position: fixed;
          right: -550px;
          top: 0;
          width: 550px;
          height: 100vh;
          background: white;
          border-left: 2px solid #BDBDBD;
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
          border-bottom: 2px solid #F5F5F5;
          padding-bottom: 12px;
        }
        
        .drawer-header h4 {
          color: #002244;
          font-weight: 700;
          font-size: 16px;
        }
        
        .drawer-close-btn {
          background: none;
          border: none;
          font-size: 24px;
          cursor: pointer;
          color: #BDBDBD;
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
          color: #616161;
          background-color: #F5F5F5;
        }
        
        /* === Title Panel Styling === */
        .page-header {
          background: linear-gradient(135deg, #002244 0%, #1E4D8C 100%);
          color: white;
          padding: 10px 20px;
          margin: 0 -12px 6px -12px;
          border-bottom: 4px solid #4A90D9;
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
          border-bottom: 2px solid #BDBDBD;
          margin-bottom: 0px;
        }
        
        .nav-tabs > li > a {
          color: #616161;
          background-color: transparent;
          border: none;
          border-bottom: 3px solid transparent;
          font-weight: 600;
          padding: 10px 16px;
          transition: all 0.2s ease;
          margin-right: 8px;
        }
        
        .nav-tabs > li > a:hover {
          color: #1E4D8C;
          border-bottom-color: #1E4D8C;
          background-color: #F5F5F5;
        }
        
        .nav-tabs > li.active > a,
        .nav-tabs > li.active > a:hover,
        .nav-tabs > li.active > a:focus {
          color: #1E4D8C;
          background-color: transparent;
          border-bottom: 3px solid #1E4D8C;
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
          color: #616161;
        }
        
        /* === Horizontal Rule Styling === */
        .sidebar hr {
          border: none;
          border-top: 1px solid #BDBDBD;
          margin: 12px 0;
        }
        
        /* === Sector Summary Box === */
        .sector-summary-box {
          background-color: #F5F5F5;
          border-left: 4px solid #1E4D8C;
          border-radius: 4px;
          padding: 14px 16px;
          margin-top: 8px;
          font-size: 14px;
          line-height: 1.6;
          color: #616161;
        }
        
        .sector-summary-title {
          color: #002244;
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
          background-color: #F5F5F5;
          border-left: 4px solid #95A5A6;
          border-radius: 4px;
          padding: 14px 16px;
          margin-top: 8px;
          font-size: 14px;
        }
        
        .performance-legend-list {
          list-style: none;
          padding: 0;
          margin: 0;
        }
        
        .performance-legend-list li {
          display: flex;
          align-items: center;
          gap: 8px;
          font-size: 13px;
          color: #616161;
          margin-bottom: 8px;
          line-height: 1.4;
        }
        
        .performance-legend-list li:last-child {
          margin-bottom: 0;
        }
        
        .legend-color {
          display: inline-block;
          width: 16px;
          height: 16px;
          border-radius: 3px;
          flex-shrink: 0;
          border: 1px solid rgba(0, 0, 0, 0.1);
        }
      "
      )),
      # Contextual-help layer: the methodology bundle plus its CSS/JS
      methodology_context_tags()
    ),
    # Enhanced title panel using custom header
    shiny::div(
      class = "page-header",
      shiny::h1(
        ctx_info("overview", label = "Planet Diagnostics - World Bank")
      ),
    ),
    shiny::sidebarLayout(
      shiny::sidebarPanel(
        width = 3,
        class = "sidebar",
        # Country dropdown rendered from server with data from countries pin
        shiny::uiOutput("country_selector_ui"),
        shiny::conditionalPanel(
          condition = "input.tabs == 'tab_indicators'",
          shiny::hr()
        ),
        # Controls for the second tab (hidden on 2x2 tab)
        shiny::conditionalPanel(
          condition = "input.tabs == 'tab_indicators'",
          shiny::tags$label(
            class = "sidebar-label",
            "Subcategory"
          ),
          shiny::selectInput(
            inputId = "sector_ind",
            label = NULL,
            choices = c(
              "Agriculture",
              "Climate change",
              "Environment",
              "Water"
            ),
            selected = "Agriculture"
          ),
          shiny::helpText(
            "Choose a subcategory to view its indicators."
          ),
          shiny::actionButton(
            inputId = "toggle_data_drawer",
            label = "View Data",
            class = "btn btn-primary",
            style = "width: 100%;"
          )
        ),
        # Description section for Subcategory Aggregates tab.
        # The prose orients the reader to this view; the term list below it
        # carries the methodology, sourced from the published bundle.
        shiny::conditionalPanel(
          condition = "input.tabs == 'tab_2x2'",
          shiny::hr(),
          shiny::tags$label(
            class = "sidebar-label",
            "About this view"
          ),
          shiny::div(
            class = "help-text",
            "The bars show scores for each Planet sector for the selected country, its regional group, and income groups. A higher score indicates better performance and shows how the selected country compares with these groups. The scores are calculated using a set of indicators for each sector."
          ),
          ctx_term_list(
            keys = c(
              "score",
              "sector-average",
              "income-group-benchmark",
              "region-benchmark",
              "peer-comparison"
            ),
            labels = c(
              "What a score means",
              "How a sector bar is built",
              "The income-group bar",
              "The region bar",
              "Reading against peers"
            )
          ),
          ctx_doc_link()
        ),
        # Description section for Indicators tab
        shiny::conditionalPanel(
          condition = "input.tabs == 'tab_indicators'",
          shiny::hr(),
          shiny::tags$label(
            class = "sidebar-label",
            "About this view"
          ),
          shiny::div(
            class = "help-text",
            "The bars show scores for each indicator for the selected country, its regional group, and income groups. Bar length is the score, so a longer bar is better performance. Indicators where a lower value is better are drawn downwards to set them apart — a long downward bar is still a good result."
          ),
          ctx_term_list(
            keys = c(
              "score",
              "direction",
              "reference-year",
              "coverage-window",
              "data-availability"
            ),
            labels = c(
              "What a score means",
              "Why some bars point down",
              "Which year is compared",
              "Rows marked >2010",
              "Missing indicators"
            )
          ),
          ctx_doc_link()
        )
      ),
      shiny::mainPanel(
        class = "main-panel",
        shiny::tabsetPanel(
          id = "tabs",
          shiny::tabPanel(
            "Sectors",
            value = "tab_2x2",
            shiny::div(
              style = "display: flex; align-items: flex-start; gap: 20px; margin: 0px -12px; padding: 16px 12px 24px 12px;",
              # 2x2 plot with clickable overlays — scrollable if too narrow
              shiny::div(
                style = paste0(
                  "flex: 3; min-width: ",
                  PLOT_MIN_WIDTH_PX,
                  "px; overflow-x: auto; overflow-y: clip; position: relative;"
                ),
                # Plot with loader
                shinycssloaders::withSpinner(
                  shiny::plotOutput("plot_sector_grid", height = "660px"),
                  type = 8,
                  color = "#1E4D8C"
                ),
                # Invisible clickable overlays for each sector (2x2 grid)
                # Top-left (Agriculture)
                shiny::actionButton(
                  "click_agriculture",
                  "",
                  style = "position: absolute; top: 10%; left: 0; width: 50%; height: 40%; background: transparent; border: none; cursor: pointer; z-index: 10;"
                ),
                # Top-right (Climate Change)
                shiny::actionButton(
                  "click_climate_change",
                  "",
                  style = "position: absolute; top: 10%; right: 0; width: 50%; height: 40%; background: transparent; border: none; cursor: pointer; z-index: 10;"
                ),
                # Bottom-left (Environment)
                shiny::actionButton(
                  "click_environment",
                  "",
                  style = "position: absolute; bottom: 7.5%; left: 0; width: 50%; height: 40%; background: transparent; border: none; cursor: pointer; z-index: 10;"
                ),
                # Bottom-right (Water)
                shiny::actionButton(
                  "click_water",
                  "",
                  style = "position: absolute; bottom: 7.5%; right: 0; width: 50%; height: 40%; background: transparent; border: none; cursor: pointer; z-index: 10;"
                )
              ),
              # Summary text panel
              shiny::div(
                style = "flex: 1; min-width: 200px; max-width: 260px; padding-top: 4px;",
                shiny::uiOutput("sector_summary_text"),
                shiny::uiOutput("performance_legend_box")
              )
            )
          ),
          shiny::tabPanel(
            "Indicators",
            value = "tab_indicators",
            # Full-width plot
            shiny::div(
              style = paste0(
                "min-width: ",
                PLOT_MIN_WIDTH_PX,
                "px; overflow-x: auto; overflow-y: clip; margin: 0px -12px; padding: 16px 12px;"
              ),
              shinycssloaders::withSpinner(
                ggiraph::girafeOutput("plot_indicators", height = "600px"),
                type = 8,
                color = "#1E4D8C"
              )
            )
          )
        )
      )
    ),
    # Hidden side drawer for table data
    shiny::div(
      id = "data_drawer",
      class = "data-drawer",
      shiny::div(
        class = "drawer-header",
        shiny::h4(
          style = "margin: 0;",
          ctx_info("reference-year", label = "Indicator Values")
        ),
        shiny::actionButton(
          inputId = "close_data_drawer",
          label = "×",
          class = "drawer-close-btn"
        )
      ),
      DT::DTOutput("table_indicators")
    )
  )
}
