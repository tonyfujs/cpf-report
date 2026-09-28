# Serves every CPF API request in the calling test with one canned JSON
# response, and records the URLs requested. No network is involved.
mock_cpf_api <- function(body = list(), status = 200L, env = parent.frame()) {
  seen <- new.env()
  seen$urls <- character()
  httr2::local_mocked_responses(
    function(req) {
      seen$urls <- c(seen$urls, req$url)
      httr2::response_json(status_code = status, url = req$url, body = body)
    },
    env = env
  )
  seen
}

# Arguments that keep the API clients off the real endpoint and credentials.
TEST_API <- list(base_url = "https://cpf.test", api_key = "test-key")
