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
          "Data source: World Bank Data Analytics CPF API (income_group benchmark)."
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
        shiny::uiOutput("group_code_ui"),
        shiny::helpText(
          "Tip: Choose an income group (HIC/UMI/LMI/LIC) or a region code (e.g., LCN) if available."
        )
      ),
      shiny::mainPanel(
        shiny::tabsetPanel(
          id = "tabs",
          shiny::tabPanel(
            "Sector Comparison (2×2)",
            shiny::plotOutput("plot_sector_grid", height = "750px")
          ),
          shiny::tabPanel(
            "Indicators (Country vs Single Group)",
            shiny::plotOutput("plot_indicators", height = "650px")
          )
        )
      )
    )
  )
}