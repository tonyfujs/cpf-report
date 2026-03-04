# app_ui.R

#' @title App ui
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
          # === NEW TAB: Flower (Region vs Income), Sub-category selector, using plot_single_group() ===
          shiny::tabPanel(
            "Flower (Region vs Income)",
            shiny::fluidRow(
              shiny::column(
                width = 12,
                shiny::div(
                  style = "margin-bottom: 6px;",
                  shiny::radioButtons(
                    inputId = "flower_subcat",
                    label = "Sub-category",
                    choices = c(
                      "Agriculture",
                      "Climate change",
                      "Environment",
                      "Water"
                    ),
                    selected = "Agriculture",
                    inline = TRUE
                  )
                )
              )
            ),
            shiny::fluidRow(
              shiny::column(
                width = 6,
                shiny::h5("Flower — Country vs Region (PLACEHOLDER)"),
                shiny::plotOutput("plot_flower_region", height = "560px") # adjust if needed
              ),
              shiny::column(
                width = 6,
                shiny::h5("Flower — Country vs Income group (PLACEHOLDER)"),
                shiny::plotOutput("plot_flower_income", height = "560px")
              )
            ),
            shiny::div(
              style = "margin-top: 8px; color: #666;",
              shiny::em(
                "Note: PLACEHOLDER visuals. Once the pipeline emits benchmarked scores ",
                "relative to (a) Region and (b) Income group, these flowers will reflect those references."
              )
            )
          ),

          # tabPanel(
          #   title = "Debug (Environment Aggregates)",
          #   sidebarLayout(
          #     sidebarPanel(
          #       checkboxGroupInput(
          #         "diag_aggregates",
          #         "Income aggregates to inspect",
          #         choices = c("LMC", "UMC", "HIC", "LIC"),
          #         selected = c("LMC", "UMC", "HIC", "LIC"),
          #         inline = TRUE
          #       ),
          #       textInput(
          #         "diag_indicator_search",
          #         "Filter indicators (regex; empty = all)",
          #         ""
          #       ),
          #       sliderInput(
          #         "diag_year_range",
          #         "Year range filter (applies to tables below)",
          #         min = 1960,
          #         max = 2030,
          #         value = c(1990, 2030),
          #         step = 1,
          #         sep = ""
          #       ),
          #       actionButton(
          #         "diag_run",
          #         "Run diagnostics",
          #         class = "btn-primary"
          #       ),
          #       br(),
          #       tags$hr(),
          #       strong("Downloads"),
          #       br(),
          #       downloadButton("diag_download_rows", "Raw rows (CSV)"),
          #       downloadButton("diag_download_cov", "Coverage by year (CSV)"),
          #       downloadButton(
          #         "diag_download_aggmiss",
          #         "Aggregate missingness (CSV)"
          #       ),
          #       downloadButton(
          #         "diag_download_indmiss",
          #         "Indicator missingness (CSV)"
          #       )
          #     ),
          #     mainPanel(
          #       h4("Summary"),
          #       verbatimTextOutput("diag_summary"),
          #       tags$hr(),
          #       h4("Aggregate missingness across Environment indicator-years"),
          #       uiOutput("diag_aggmiss_table"),
          #       tags$hr(),
          #       h4("Coverage by indicator-year"),
          #       uiOutput("diag_cov_table"),
          #       tags$hr(),
          #       h4("Indicator-level missingness across groups & years"),
          #       uiOutput("diag_indmiss_table"),
          #       tags$hr(),
          #       h4("Presence matrix (count of aggregates present)"),
          #       uiOutput("diag_presence_table"),
          #       tags$hr(),
          #       h4("Raw Environment aggregate rows (filtered)"),
          #       uiOutput("diag_rows_table")
          #     )
          #   )
          # ),
          shiny::tabPanel(
            "Indicators by Sub-category",
            # One toggle used by all subcategory panels
            shiny::fluidRow(
              shiny::column(
                width = 12,
                shiny::div(
                  style = "margin-bottom: 6px;",
                  shiny::radioButtons(
                    inputId = "ref_toggle",
                    label = NULL,
                    choices = c("Region", "Income group"),
                    selected = "Region",
                    inline = TRUE
                  )
                )
              )
            ),
            shiny::tabsetPanel(
              shiny::tabPanel(
                "Agriculture",
                shiny::plotOutput("plot_agri_ref", height = "560px")
              ),
              shiny::tabPanel(
                "Climate change",
                shiny::plotOutput("plot_clim_ref", height = "560px")
              ),
              shiny::tabPanel(
                "Environment",
                shiny::plotOutput("plot_env_ref", height = "560px")
              ),
              shiny::tabPanel(
                "Water",
                shiny::plotOutput("plot_water_ref", height = "560px")
              )
            )
          )
        )
      )
    )
  )
}
