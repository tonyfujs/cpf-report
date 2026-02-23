#' Create a circular barplot for planet indicators
#'
#' Generates a circular barplot for all groups, wrapping indicator labels and using pipeline color mapping.
#'
#' @param data Data frame with columns: Group, Indicator, PercentileRank
#' @param output_file File path to save the plot (e.g., 'plots/Circular_Yemen.jpg')
#' @param exclude_social Logical, exclude Social Development from plot (default TRUE)
#' @param wrap_width Integer, width for label wrapping (default 20)
#' @return ggplot object
plot_circular_bar <- function(data, exclude_social = TRUE, wrap_width = 20) {
  # Filter out NAs and optionally exclude Social Development
  d <- data %>%
    filter(!is.na(PercentileRank))
  if (exclude_social) {
    d <- d %>% filter(Group != "Social Development")
  }

  # Color mapping and group order
  group_levels <- c("Agriculture", "Water", "Environment", "Climate change")
  group_colors <- c(
    "Agriculture" = "#8CD17E",
    "Water" = "#A0CBE8",
    "Environment" = "#F1CE63",
    "Climate change" = "#F4B084"
  )

  # Factor for group order
  d <- d %>% mutate(Group = factor(Group, levels = group_levels))

  # Arrange for grouping around the circle
  d <- d %>% arrange(Group, desc(PercentileRank), Indicator)

  # Wrap indicator labels
  d <- d %>% mutate(Indicator_wrapped = stringr::str_wrap(Indicator, width = wrap_width))

  # Geometry helpers for labels
  d$id    <- seq_along(d$Indicator)
  n       <- nrow(d)
  d$angle <- 90 - 360 * (d$id - 0.5) / n
  d$angle <- as.numeric(d$angle)
  d$hjust <- ifelse(d$angle < -90, 1, 0)
  d$angle <- ifelse(d$angle < -90, d$angle + 180, d$angle)

  # Radial limits / label radius
  ymax         <- max(d$PercentileRank, na.rm = TRUE) + 15
  label_radius <- ymax + 4

  # Plot
  label_size <- max(2, min(4, 60 / n))
  p <- ggplot(d, aes(x = factor(id), y = PercentileRank, fill = Group)) +
    geom_bar(stat = "identity", width = 1, color = "white") +
    geom_point(
      aes(y = PercentileRank, fill = Group),
      shape  = 21,
      size   = 11,
      stroke = 0.5,
      color  = "white"
    ) +
    geom_text(
      aes(
        y     = label_radius - 2,
        angle = angle,
        label = Indicator_wrapped,
        hjust = hjust
      ),
      size = label_size,
      lineheight = 0.95,
      show.legend = FALSE
    ) +
    geom_text(
      aes(y = PercentileRank, label = round(PercentileRank, 0)),
      color    = "black",
      fontface = "bold",
      size     = 6
    ) +
    geom_segment(
      aes(
        x    = as.factor(id),
        xend = as.factor(id),
        y    = PercentileRank + 9,
        yend = label_radius - 10
      ),
      inherit.aes = FALSE,
      color       = "gray",
      linewidth   = 0.4
    ) +
    coord_polar(start = 0) +
    ylim(-100, ymax + 6) +
    scale_fill_manual(
      values = group_colors,
      limits = group_levels,
      drop   = FALSE
    ) +
    theme_minimal(base_size = 14) +
    theme(
      legend.position = "right",
      legend.title    = element_blank(),
      axis.text.y     = element_blank(),
      axis.ticks      = element_blank(),
      axis.title      = element_blank(),
      panel.grid      = element_blank(),
      plot.title      = element_text(size = 20, hjust = 0.5, face = "bold"),
      axis.text.x     = element_blank()
    ) +
    labs(title = "Percentile Rank by Indicator (Circular Barplot)")

  return(p)
}
# --- Single Indicator Plot Function -------------------------------------------

#' Plot a single indicator as a polar bar
#'
#' @param indicator_row A data frame with one row (indicator)
#' @return ggplot object
plot_single_group <- function(df_group) {
  colors <- list(
    Agriculture = "#8CD17E",
    Water = "#A0CBE8",
    Environment = "#F1CE63",
    `Climate change` = "#F4B084"
  )
  group <- unique(df_group$Group)
  cl <- colors[[group]]
  df_group <- df_group %>% filter(BenchmarkingScore != "N/A")
  df_group$BenchmarkingScore <- as.numeric(df_group$BenchmarkingScore) * 100

  # Wrap indicator names for better display
  df_group$Indicator_wrapped <- stringr::str_wrap(df_group$Indicator, width = 18)

  p <- ggplot(df_group, aes(x = Indicator_wrapped, y = BenchmarkingScore)) +
    geom_bar(stat = "identity", position = "stack", fill = cl) +
    theme_minimal() +
    coord_polar(clip = "off") +
    scale_fill_identity() +
    scale_y_continuous(
      limits = c(0, 100),
      breaks = seq(20, 100, 20),
      labels = paste0(seq(20, 100, 20), "%"),
      expand = c(0, 0)
    ) +
    geom_hline(yintercept = seq(0, 100, 20), color = "#E4E2E2", size = 0.3) +
    theme(
      legend.position = "none",
      axis.text.y = element_blank(),
      axis.ticks = element_blank(),
      axis.title = element_blank(),
      panel.grid.minor = element_blank(),
      axis.text.x = element_text(
        size = 10,         # smaller font
        face = "bold",
        vjust = 1.2,
        hjust = 1,         # right-justify for polar
        angle = 0,         # let ggplot handle angle
        margin = margin(t = 6)
      ),
      plot.margin = unit(rep(2, 4), "cm")
    )
  return(p)
}
# --- Libraries ----------------------------------------------------------------
library(ggplot2)
library(dplyr)
library(stringr)


## TODO: generate plot once sufficient data is loaded in
plot_grouped_histogram <- function(data, output_file = NULL) {
  # Color mapping (consistent with your other plots)
}