#' @title App UI
#' @keywords internal
app_ui <- function(request) {
  shiny::fluidPage(
    shinyjs::useShinyjs(),
    # Custom CSS for slide-out drawer
    tags$head(
      tags$style(HTML("
        .data-drawer {
          position: fixed;
          right: -400px;
          top: 0;
          width: 400px;
          height: 100vh;
          background: white;
          border-left: 1px solid #e0e0e0;
          box-shadow: -2px 0 8px rgba(0, 0, 0, 0.1);
          overflow-y: auto;
          padding: 15px;
          transition: right 0.3s ease;
          z-index: 1000;
        }
        .data-drawer.open {
          right: 0;
        }
        .drawer-header {
          display: flex;
          justify-content: space-between;
          align-items: center;
          margin-bottom: 15px;
          border-bottom: 1px solid #e0e0e0;
          padding-bottom: 10px;
        }
        .drawer-close-btn {
          background: none;
          border: none;
          font-size: 20px;
          cursor: pointer;
          color: #666;
        }
        .drawer-close-btn:hover {
          color: #000;
        }
        .main-content {
          display: flex;
          justify-content: space-between;
          align-items: flex-start;
        }
      "))
    ),
    shiny::titlePanel("Planet Diagnostics"),
    shiny::sidebarLayout(
      shiny::sidebarPanel(
        width = 3,
        # Country dropdown rendered from server with data from countries pin
        shiny::uiOutput("country_selector_ui"),
        shiny::hr(),
        # Controls for the second tab (hidden on 2x2 tab)
        shiny::conditionalPanel(
          condition = "input.tabs == 'tab_indicators'",
          shiny::selectInput(
            inputId = "sector_ind",
            label   = "Subcategory:",
            choices = c("Agriculture", "Climate change", "Environment", "Water"),
            selected = "Agriculture"
          ),
          shiny::helpText(
            "Choose a subcategory to view country vs income group and region comparisons."
          )
        )
      ),
      shiny::mainPanel(
        shiny::tabsetPanel(
          id = "tabs",
          shiny::tabPanel(
            "Subcategory Aggregates",
            value = "tab_2x2",
            shiny::div(
              style = paste0("min-width: ", PLOT_MIN_WIDTH_PX, "px; overflow-x: auto;"),
              shiny::plotOutput("plot_sector_grid", height = "450px")
            )
          ),
          shiny::tabPanel(
            "Indicators",
            value = "tab_indicators",
            # Full-width plot with "View Data" button
            shiny::div(
              style = "display: flex; gap: 10px; margin-bottom: 15px;",
              shiny::actionButton(
                inputId = "toggle_data_drawer",
                label = "View Data",
                class = "btn btn-primary"
              )
            ),
            shiny::div(
              style = paste0("min-width: ", PLOT_MIN_WIDTH_PX, "px; overflow-x: auto;"),
              ggiraph::girafeOutput("plot_indicators", height = "450px")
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
        shiny::h4("Indicator Values", style = "margin: 0;"),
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