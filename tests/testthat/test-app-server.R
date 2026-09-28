test_that("the server starts one dashboard per theme", {
  fetched <- new.env()
  fetched$themes <- character()
  local_app_bindings(fetch_cpf_api_data = function(country_code, theme) {
    fetched$themes <- c(fetched$themes, theme)
    fx_get_data(theme)
  })

  masters <- fx_masters()
  server <- function(input, output, session) {
    app_server(input, output, session, masters = masters)
  }
  shiny::testServer(server, {
    session$setInputs(iso = "SEN")
  })

  # testServer renders every output, hidden or not, so both themes fetch here.
  # In a browser only the visible theme does; check that by hand.
  expect_setequal(unique(fetched$themes), c("planet", "infrastructure"))
})
