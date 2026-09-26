# Loads the app the way app.R does, so the tests exercise the code Posit
# Connect runs. app.R's source() list is the single source of truth, so it is
# parsed here rather than copied.

cpf_root <- normalizePath(testthat::test_path("..", ".."), winslash = "/")

cpf_sourced_files <- function(root = cpf_root) {
  lines <- readLines(file.path(root, "app.R"), warn = FALSE)
  hits <- regmatches(lines, regexec('source\\(file\\.path\\("R", "([^"]+)"\\)', lines))
  vapply(Filter(length, hits), `[[`, character(1), 2)
}

for (cpf_file in cpf_sourced_files()) {
  source(file.path(cpf_root, "R", cpf_file), local = TRUE, chdir = TRUE)
}
rm(cpf_file)
