# Loads the app the way app.R does, so the tests exercise the code Posit
# Connect runs. app.R's source() list is the single source of truth, so it is
# parsed here rather than copied.

cpf_root <- normalizePath(testthat::test_path("..", ".."), winslash = "/")
cpf_env <- environment()

cpf_sourced_files <- function(root = cpf_root) {
  lines <- readLines(file.path(root, "app.R"), warn = FALSE)
  hits <- regmatches(lines, regexec('source\\(file\\.path\\("R", "([^"]+)"\\)', lines))
  vapply(Filter(length, hits), `[[`, character(1), 2)
}

for (cpf_file in cpf_sourced_files()) {
  source(file.path(cpf_root, "R", cpf_file), local = TRUE, chdir = TRUE)
}
rm(cpf_file)

# Replaces app functions for the rest of the calling test (e.g. an API client
# with a stand-in) and puts the originals back when the test ends.
local_app_bindings <- function(..., .frame = parent.frame()) {
  replacements <- list(...)
  originals <- mget(names(replacements), envir = cpf_env)
  list2env(replacements, envir = cpf_env)
  withr::defer(list2env(originals, envir = cpf_env), envir = .frame)
}
