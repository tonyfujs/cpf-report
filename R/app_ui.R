#' @title App UI
#' @keywords internal
app_ui <- function(request) {
  shiny::fluidPage(
    shiny::titlePanel("Planet Diagnostics — API-Driven"),
    shiny::sidebarLayout(
      shiny::sidebarPanel(
        # Use a text input for ISO3 so we don't depend on any local metadata
        shiny::textInput(
          inputId = "iso",
          label   = "Country (ISO3):",
          value   = "USA",
          placeholder = "e.g., USA, MEX, IND"
        ),
        shiny::helpText(
          "Data source: World Bank Data Analytics CPF API (income_group and region benchmarks)."
        ),
        shiny::hr(),
        # Controls for the second tab
        shiny::h5("Indicators tab controls"),
        shiny::selectInput(
          inputId = "sector_ind",
          label   = "Sector:",
          choices = c("Agriculture", "Climate change", "Environment", "Water"),
          selected = "Environment"
        ),
        shiny::helpText(
          "Tip: Choose a sector to view country vs income group and region comparisons."
        )
      ),
      shiny::mainPanel(
        shiny::tabsetPanel(
          id = "tabs",
          shiny::tabPanel(
            "Sector Comparison (2×2)",
            shiny::p("Compares country against all income groups (HIC, UMI, LMI, LIC) and selected region."),
            shiny::plotOutput("plot_sector_grid", height = "750px")
          ),
          shiny::tabPanel(
            "Indicators (Country vs Groups)",
            shiny::plotOutput("plot_indicators", height = "1000px")
          )
        )
      )
    )
  )
}