# The Distribution 2 view's chart: one indicator, one lane per group.
#
# In the fixture, per indicator: Senegal (the selected country) and Kenya are
# in both of Senegal's groups, Mali in its region only, India in its income
# group only, and Mexico in neither. Mali and India are not in the countries
# master, so they are named by their codes. The means are 40 (region), 45
# (income group) and 50 (world). Electricity access is 28 for Senegal.

lanes_input <- function(api_data = fx_get_data("infrastructure"), indicator = "elec_access") {
  d <- prep_peer_distribution(api_data, "Energy", "SEN", fx_masters()$countries)
  lapply(d, function(t) t[t$indicator_short == indicator, , drop = FALSE])
}

lanes_plot <- function(d = lanes_input(), ...) {
  plot_peer_lanes(d, "Senegal", interactive = FALSE, ...)
}

# Every row of every layer that draws points, with the lane each one sits in
lanes_points <- function(p, has_income_group = TRUE) {
  layers <- ggplot2::ggplot_build(p)$data
  points <- dplyr::bind_rows(layers[vapply(
    layers,
    function(l) "shape" %in% names(l) && "y" %in% names(l),
    logical(1)
  )])
  lanes <- .peer_lanes(has_income_group)$lanes
  inside <- function(y) {
    hit <- abs(y - lanes$mid_px) <= lanes$height_px / 2
    if (any(hit)) lanes$key[hit][1] else NA_character_
  }
  points$lane <- vapply(points$y, inside, character(1))
  points
}

# Every text the chart draws inside a lane (not the axis, the cue or the lane
# labels, which sit outside the plotting area's lanes or left of it)
lanes_text <- function(p, has_income_group = TRUE) {
  layers <- ggplot2::ggplot_build(p)$data
  text <- dplyr::bind_rows(lapply(
    layers[vapply(layers, function(l) "label" %in% names(l), logical(1))],
    function(l) l[c("x", "y", "label", "hjust")]
  ))
  lanes <- .peer_lanes(has_income_group)$lanes
  inside <- function(x, y) {
    hit <- x >= 0 & abs(y - lanes$mid_px) <= lanes$height_px / 2
    if (any(hit)) lanes$key[hit][1] else NA_character_
  }
  text$lane <- mapply(inside, text$x, text$y)
  text[!is.na(text$lane), ]
}

# Every value one aesthetic takes, across the layers of a built chart
lanes_aes <- function(p, aes = "label") {
  unlist(lapply(ggplot2::ggplot_build(p)$data, `[[`, aes))
}

test_that("six lanes run from the country down to the world mean, four without an income group", {
  six <- .peer_lanes()
  expect_equal(
    six$lanes$key,
    c("country", "region", "region_mean", "income_group", "income_group_mean", "world_mean")
  )
  expect_equal(
    six$lanes$label,
    c(
      "Selected country", "Region peers", "Region mean",
      "Income-group peers", "Income-group mean", "World mean"
    )
  )
  # The peers' lanes have room for their beeswarm
  expect_equal(six$lanes$height_px, c(34, 64, 34, 64, 34, 34))
  expect_true(all(diff(six$lanes$mid_px) < 0)) # measured up from the bottom
  expect_equal(six$chart_px, 318)

  four <- .peer_lanes(has_income_group = FALSE)
  expect_equal(four$lanes$key, c("country", "region", "region_mean", "world_mean"))
  expect_equal(four$chart_px, 220)
})

test_that("each peer sits in the lane of every group it belongs to, the country in its own only", {
  points <- lanes_points(lanes_plot())
  tooltips <- function(lane) sort(sub("<b>(.*)</b>.*", "\\1", points$tooltip[points$lane %in% lane]))
  expect_equal(tooltips("region"), c("Kenya", "MLI"))
  expect_equal(tooltips("income_group"), c("IND", "Kenya"))
  expect_equal(tooltips("country"), "Senegal")
  expect_false(any(grepl("Mexico", points$tooltip)))
  # Every mark sits inside a lane
  expect_false(anyNA(points$lane))
})

test_that("the lanes take their colours from the palette", {
  points <- lanes_points(lanes_plot())
  fill_of <- function(lane) unique(points$fill[points$lane == lane])
  expect_equal(fill_of("region"), cpf_palette$region)
  expect_equal(fill_of("income_group"), cpf_palette$income_group)
  expect_equal(fill_of("country"), cpf_palette$country)
  means <- .peer_means()$fills
  expect_equal(fill_of("region_mean"), means[["region"]])
  expect_equal(fill_of("income_group_mean"), means[["income_group"]])
  expect_equal(fill_of("world_mean"), means[["world"]])
  # The peers and the means have different shapes: a mean is a triangle
  expect_equal(unique(points$shape[points$lane %in% c("region", "income_group")]), 21)
  expect_equal(unique(points$shape[grepl("_mean$", points$lane)]), 24)
  expect_equal(unique(points$shape[points$lane == "country"]), 23)
})

test_that("each mean is one triangle in its own lane, placed by the API's value", {
  points <- lanes_points(lanes_plot())
  means <- points[grepl("_mean$", points$lane), ]
  expect_equal(nrow(means), 3)
  x <- stats::setNames(means$x, means$lane)
  # 40 < 45 < 50, and Senegal's 28 left of all three
  expect_lt(x[["region_mean"]], x[["income_group_mean"]])
  expect_lt(x[["income_group_mean"]], x[["world_mean"]])
  expect_lt(points$x[points$lane == "country"], x[["region_mean"]])
})

test_that("the country's value and each mean's are printed beside their marks", {
  text <- lanes_text(lanes_plot())
  value_of <- function(lane) text$label[text$lane == lane]
  expect_equal(value_of("country"), "28")
  expect_equal(value_of("region_mean"), "40")
  expect_equal(value_of("income_group_mean"), "45")
  expect_equal(value_of("world_mean"), "50")
  # Not on every peer: Kenya's 35 is in its tooltip only
  expect_equal(value_of("region"), character(0))
  expect_equal(value_of("income_group"), character(0))
})

test_that("a value near the right edge is printed left of its mark", {
  api_data <- fx_get_data("infrastructure")
  api_data$values$group_mean_world <- 60 # the largest value on the axis
  p <- lanes_plot(lanes_input(api_data))
  text <- lanes_text(p)
  points <- lanes_points(p)
  world <- text[text$lane == "world_mean", ]
  expect_equal(world$label, "60")
  expect_lt(world$x, points$x[points$lane == "world_mean"])
  expect_equal(world$hjust, 1)
  # The others stay on the right
  region <- text[text$lane == "region_mean", ]
  expect_gt(region$x, points$x[points$lane == "region_mean"])
  expect_equal(region$hjust, 0)
})

test_that("each lane is labelled, also when it is empty", {
  api_data <- fx_get_data("infrastructure")
  api_data$values$group_mean_income_group <- NA_real_
  p <- lanes_plot(lanes_input(api_data))
  expect_true(all(.peer_lanes()$lanes$label %in% lanes_aes(p)))
  points <- lanes_points(p)
  expect_false(any(points$lane %in% c("income_group", "income_group_mean")))
})

test_that("a country without an income group has no income-group lanes", {
  api_data <- fx_get_data("infrastructure")
  api_data$values$group_mean_income_group <- NA_real_
  p <- lanes_plot(lanes_input(api_data), has_income_group = FALSE)
  labels <- lanes_aes(p)
  expect_false(any(c("Income-group peers", "Income-group mean") %in% labels))
  expect_true(all(c("Region peers", "World mean") %in% labels))
  expect_equal(as.numeric(p$theme$panel.heights) / 0.75, .peer_lanes(FALSE)$chart_px - 12)
})

test_that("the direction cue sits at the end where better is, with a drawn arrow", {
  cue <- function(direction) {
    api_data <- fx_get_data("infrastructure")
    api_data$values$direction <- direction
    p <- lanes_plot(lanes_input(api_data))
    layers <- ggplot2::ggplot_build(p)$data
    text <- dplyr::bind_rows(layers[vapply(layers, function(l) any(grepl("IS BETTER", l$label)), logical(1))])
    is_arrow <- vapply(p$layers, function(l) !is.null(l$geom_params$arrow), logical(1))
    list(text = text, arrow = ggplot2::layer_data(p, which(is_arrow)))
  }
  higher <- cue("higher_is_better")
  lower <- cue("lower_is_better")
  expect_equal(higher$text$label, "HIGHER IS BETTER")
  expect_equal(lower$text$label, "LOWER IS BETTER")
  expect_gt(higher$text$x, lower$text$x)
  expect_gt(higher$arrow$xend, higher$arrow$x)
  expect_lt(lower$arrow$xend, lower$arrow$x)
  expect_false(any(grepl("[\u2190\u2192]", c(higher$text$label, lower$text$label))))
})

test_that("a dot names its country, value and year; a mean its value and count", {
  tooltips <- lanes_aes(lanes_plot(), "tooltip")
  expect_true("<b>Kenya</b><br>35 \u00b7 2022" %in% tooltips)
  expect_true("<b>Senegal</b><br>28 \u00b7 2022" %in% tooltips)
  expect_true(all(
    c(
      "<b>Region mean</b><br>40 \u00b7 3 countries",
      "<b>Income-group mean</b><br>45 \u00b7 3 countries",
      "<b>World mean</b><br>50 \u00b7 5 countries"
    ) %in% tooltips
  ))
})

test_that("the chart is interactive by default: a country is marked in both lanes, a mean marks none", {
  g <- plot_peer_lanes(lanes_input(), "Senegal")
  expect_s3_class(g, "girafe")
  html <- g$x$html
  # Kenya is in both peer lanes, under one id: hovering one marks the other
  expect_length(gregexpr("data-id=['\"]KEN['\"]", html)[[1]], 2)
  polygons <- regmatches(html, gregexpr("<polygon[^>]*>", html))[[1]]
  means <- polygons[grepl("(Region|Income-group|World) mean", polygons)]
  expect_length(means, 3)
  expect_false(any(grepl("data-id", means, fixed = TRUE)))
  # The Distribution view's highlight rules key on this attribute: not here
  expect_no_match(html, "data-membership", fixed = TRUE)
})

test_that("the chart is as tall as its lanes, and as wide as asked", {
  g <- plot_peer_lanes(lanes_input(), "Senegal", plot_width_px = 900)
  expect_equal(900 / g$x$ratio, .peer_lanes()$chart_px)
  g4 <- plot_peer_lanes(lanes_input(), "Senegal", plot_width_px = 900, has_income_group = FALSE)
  expect_equal(900 / g4$x$ratio, .peer_lanes(FALSE)$chart_px)
})

test_that("the chart's own layout adds up to its height and width: nothing clipped, no gap", {
  # A grob needs a graphics device; this one writes no Rplots.pdf
  withr::local_pdf(NULL)
  for (has_income_group in c(TRUE, FALSE)) {
    p <- lanes_plot(has_income_group = has_income_group, plot_width_px = 900)
    grob <- ggplot2::ggplotGrob(p)
    in_px <- function(u, convert) sum(convert(u, "pt", valueOnly = TRUE)) / 0.75
    expect_equal(in_px(grob$heights, grid::convertHeight), .peer_lanes(has_income_group)$chart_px)
    expect_equal(in_px(grob$widths, grid::convertWidth), 900)
  }
})

test_that("a wider chart has more gridlines, about one every 120px", {
  gridlines <- function(width) {
    p <- lanes_plot(plot_width_px = width)
    text <- dplyr::bind_rows(lapply(
      ggplot2::ggplot_build(p)$data,
      function(l) if ("label" %in% names(l)) l[c("y", "label")]
    ))
    sum(text$y == .peer_lanes()$axis_px / 2)
  }
  expect_gte(gridlines(750), 4)
  expect_gt(gridlines(1900), gridlines(750))
})

test_that("an indicator with a single value still draws", {
  d <- lanes_input()
  d$dots <- d$dots[d$dots$is_selected, ]
  d$means <- d$means[0, ]
  expect_s3_class(lanes_plot(d), "ggplot")
})
