#' @title App UI
#' @keywords internal
app_ui <- function(request) {
  shiny::fluidPage(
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
            # shiny::p("Compares country against all income groups (HIC, UMI, LMI, LIC) and selected region."),
            shiny::div(
              style = paste0("min-width: ", PLOT_MIN_WIDTH_PX, "px; overflow-x: auto;"),
              shiny::plotOutput("plot_sector_grid", height = "450px")
            )
          ),
          shiny::tabPanel(
            "Indicators",
            value = "tab_indicators",
            shiny::div(
              style = paste0("min-width: ", PLOT_MIN_WIDTH_PX, "px; overflow-x: auto;"),
              ggiraph::girafeOutput("plot_indicators", height = "450px")
            )
          )
        )
      )
    )
  )
}