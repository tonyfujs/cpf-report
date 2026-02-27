# app_ui.R

#' @title App UI
#' @keywords internal
app_ui <- function(request) {
  shiny::fluidPage(
    shiny::titlePanel("Planet Diagnostics"),
    shiny::sidebarLayout(
      shiny::sidebarPanel(
        shiny::selectInput("iso", "Select country (ISO3):", choices = NULL),
        shiny::helpText("Data source: pins via env auth"),
        shiny::hr(),
        shiny::verbatimTextOutput("meta_info", placeholder = TRUE)
      ),
      shiny::mainPanel(
        shiny::tabsetPanel(
          id = "tabs",
          shiny::tabPanel(
            "Income vs Country (Faceted)",
            shiny::plotOutput("plot_faceted", height = "450px")
          ),
          shiny::tabPanel(
            "Circular (Percentiles)",
            shiny::plotOutput("plot_circular", height = "600px")
          ),
          shiny::tabPanel(
            "Polar by Sub-category",
            shiny::tabsetPanel(
              shiny::tabPanel(
                "Agriculture",
                shiny::plotOutput("plot_agri", height = "520px")
              ),
              shiny::tabPanel(
                "Climate change",
                shiny::plotOutput("plot_clim", height = "520px")
              ),
              shiny::tabPanel(
                "Environment",
                shiny::plotOutput("plot_env", height = "520px")
              ),
              shiny::tabPanel(
                "Water",
                shiny::plotOutput("plot_water", height = "520px")
              )
            )
          )
        )
      )
    )
  )
}
