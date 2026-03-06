#' @title App UI
#' @keywords internal
app_ui <- function(request) {
  shiny::fluidPage(
    shiny::titlePanel("Planet Diagnostics"),
    shiny::sidebarLayout(
      shiny::sidebarPanel(
        # Use a text input for ISO3 so we don't depend on any local metadata
        shiny::textInput(
          inputId = "iso",
          label   = "Country (ISO3):",
          value   = "USA",
          placeholder = "e.g., USA, MEX, IND"
        ),
        shiny::hr(),
        # Controls for the second tab (hidden on 2x2 tab)
        shiny::conditionalPanel(
          condition = "input.tabs == 'tab_indicators'",
          shiny::h5("Indicators tab controls"),
          shiny::selectInput(
            inputId = "sector_ind",
            label   = "Subcategory:",
            choices = c("Agriculture", "Climate change", "Environment", "Water"),
            selected = "Environment"
          ),
          shiny::helpText(
            "Tip: Choose a sector to view country vs income group and region comparisons."
          )
        )
      ),
      shiny::mainPanel(
        shiny::tabsetPanel(
          id = "tabs",
          shiny::tabPanel(
            "Groups vs Country (2×2)",
            value = "tab_2x2",
            shiny::p("Compares country against all income groups (HIC, UMI, LMI, LIC) and selected region."),
            shiny::plotOutput("plot_sector_grid", height = "750px")
          ),
          shiny::tabPanel(
            "Indicators (Country vs Groups)",
            value = "tab_indicators",
            shiny::plotOutput("plot_indicators", height = "1000px")
          )
        )
      )
    )
  )
}