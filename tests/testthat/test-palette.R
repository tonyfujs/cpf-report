# The palette is the single source of colour: one change to cpf_palette must
# restyle every chart and the page itself.

# The app's R files, without the gitignored scratchpad
app_r_files <- function() {
  files <- list.files(file.path(cpf_root, "R"), pattern = "\\.R$", full.names = TRUE)
  files[basename(files) != "TMP.R"]
}

# Every match of `pattern` in `files`, as "file:line: text"
find_in_files <- function(files, pattern) {
  as.character(unlist(lapply(files, function(f) {
    lines <- readLines(f, warn = FALSE)
    hit <- grep(pattern, lines, perl = TRUE)
    if (length(hit)) paste0(basename(f), ":", hit, ": ", trimws(lines[hit]))
  })))
}

hex_colour <- "#[0-9A-Fa-f]{6}([0-9A-Fa-f]{2})?\\b"
named_colour <- "[\"'](white|black)[\"']|:\\s*(white|black)\\s*[;!]"

test_that("no colour is written outside the palette", {
  files <- app_r_files()
  files <- files[basename(files) != "viz_design.R"]
  expect_gt(length(files), 0)
  # A hex colour, 6 or 8 digits
  expect_equal(find_in_files(files, hex_colour), character(0))
  # A named colour, in R code or in CSS
  expect_equal(find_in_files(files, named_colour), character(0))
  # A tint is a color-mix() of a palette variable; only a black shadow keeps rgba()
  expect_equal(
    find_in_files(files, "rgba\\((?!\\s*0\\s*,\\s*0\\s*,\\s*0\\s*,)"),
    character(0)
  )
})

test_that("the colour patterns find the palette's own colours", {
  # Otherwise the test above could pass by matching nothing anywhere
  palette_file <- file.path(cpf_root, "R", "viz_design.R")
  expect_gt(length(find_in_files(palette_file, hex_colour)), length(cpf_palette) - 1)
  r_code <- withr::local_tempfile(lines = '  colour = "white",')
  css <- withr::local_tempfile(lines = "  color: white;")
  expect_length(find_in_files(c(r_code, css), named_colour), 2)
})

test_that("the palette is written as one CSS custom property per token", {
  css <- cpf_palette_css_vars()
  expect_match(css, "^:root \\{")
  for (token in names(cpf_palette)) {
    expect_match(
      css,
      paste0("--cpf-", gsub("_", "-", token, fixed = TRUE), ": ", cpf_palette[[token]], ";"),
      fixed = TRUE
    )
  }
  expect_length(gregexpr("--cpf-", css, fixed = TRUE)[[1]], length(cpf_palette))
})

test_that("the page defines the palette's variables before any rule uses them", {
  html <- htmltools::renderTags(app_ui(NULL, fx_masters()))$head
  defined <- regexpr(cpf_palette_css_vars(), html, fixed = TRUE)
  expect_gt(defined, 0)
  expect_lt(defined, regexpr("var(--cpf-", html, fixed = TRUE))
})

test_that("every palette variable the CSS uses names a token", {
  html <- htmltools::renderTags(app_ui(NULL, fx_masters()))$head
  used <- unique(regmatches(html, gregexpr("var\\(--cpf-[a-z0-9-]+\\)", html))[[1]])
  expect_gt(length(used), 0)
  tokens <- paste0("var(--cpf-", gsub("_", "-", names(cpf_palette), fixed = TRUE), ")")
  expect_equal(setdiff(used, tokens), character(0))
  # The contextual-help layer's CSS is on the page too
  expect_match(CTX_CSS, "var(--cpf-", fixed = TRUE)
  expect_match(html, CTX_CSS, fixed = TRUE)
})
