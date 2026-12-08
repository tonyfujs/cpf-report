test_that("app.R sources every file in R/ except the deliberate exclusions", {
  on_disk <- list.files(file.path(cpf_root, "R"), pattern = "\\.R$")
  excluded <- c("_disable_autoload.R", "run_app.R", "TMP.R")
  expect_setequal(cpf_sourced_files(), setdiff(on_disk, excluded))
})
