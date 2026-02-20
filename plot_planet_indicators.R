#' Create a circular barplot for planet indicators
#'
#' Generates a circular barplot for all groups, wrapping indicator labels and using pipeline color mapping.
#'
#' @param data Data frame with columns: Group, Indicator, PercentileRank
#' @param output_file File path to save the plot (e.g., 'plots/Circular_Yemen.jpg')
#' @param exclude_social Logical, exclude Social Development from plot (default TRUE)
#' @param wrap_width Integer, width for label wrapping (default 20)
#' @return ggplot object
plot_circular_bar <- function(data, output_file = "plots/Circular_Yemen.jpg", exclude_social = TRUE, wrap_width = 20) {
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
  label_size <- 4.9
  p <- ggplot(d, aes(x = factor(id), y = PercentileRank, fill = Group)) +
    geom_bar(stat = "identity", width = 1, color = "white") +
    geom_point(aes(y = PercentileRank, fill = Group), shape = 21, size = 11, stroke = 0.5, color = "white") +
    geom_text(aes(y = label_radius - 2, angle = angle, label = Indicator_wrapped, hjust = hjust),
              size = label_size, lineheight = 0.95, show.legend = FALSE) +
    geom_text(aes(y = PercentileRank, label = round(PercentileRank, 0)),
              color = "black", fontface = "bold", size = 6) +
    geom_segment(aes(x = as.factor(id), xend = as.factor(id), y = PercentileRank + 9, yend = label_radius - 10),
                 inherit.aes = FALSE, color = "gray", linewidth = 0.4) +
    coord_polar(start = 0) +
    ylim(-100, ymax + 6) +
    scale_fill_manual(values = group_colors, limits = group_levels, drop = FALSE) +
    theme_minimal(base_size = 12) +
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

  # Create output directory if needed
  out_dir <- dirname(output_file)
  if (!dir.exists(out_dir)) dir.create(out_dir, recursive = TRUE)

  ggsave(filename = output_file, plot = p, width = 19, height = 19, dpi = 300, units = "in")
  cat(sprintf("✓ Saved circular barplot to %s\n", output_file))
  p
}
# --- Single Indicator Plot Function -------------------------------------------

#' Plot a single indicator as a polar bar
#'
#' @param indicator_row A data frame with one row (indicator)
#' @return ggplot object
plot_single_indicator <- function(indicator_row) {
  stopifnot(nrow(indicator_row) == 1)
  # Use same color mapping as group plots
  colors <- list(
    Agriculture = "#8CD17E",
    Water = "#A0CBE8",
    Environment = "#F1CE63",
    `Climate change` = "#F4B084"
  )
  group <- indicator_row$Group[1]
  cl <- colors[[group]]
  # Format indicator name as in group plots
  label <- indicator_row$Indicator[1]
  value <- as.numeric(indicator_row$BenchmarkingScore) * 100
  p <- ggplot(indicator_row, aes(x = label, y = value)) +
    geom_bar(stat = "identity", fill = cl, width = 1) +
    theme_minimal() +
    coord_polar(clip = "off") +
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
        size = 14,
        face = "bold",
        vjust = 1.2,
        hjust = 0.5,
        margin = margin(t = 10)
      ),
      plot.margin = unit(rep(2, 4), "cm")
    )
  p
}
# --- Libraries ----------------------------------------------------------------
library(ggplot2)
library(dplyr)
library(stringr)

# --- Flowerchart Function (based on Percentile_Ranking.R) --------------------

#' Create polar radar plots for planet indicators
#'
#' Generates polar coordinate plots for each indicator group,
#' replicating the flowerchart function from Percentile_Ranking.R
#'
#' @param data Data frame with columns: Group, Indicator, column_name, 
#'             BenchmarkingScore, PercentileRank
#' @param output_dir Directory to save the plots
#' @param exclude_social Logical, exclude Social Development from plots (default TRUE)
#'
#' @examples
#' \dontrun{
#'   source('process_planet_indicators.R')
#'   yemen_df <- process_planet_indicators("YEM")
#'   plot_planet_indicators(yemen_df, output_dir = "plots")
#' }
#'
plot_planet_indicators <- function(data, output_dir = NULL, exclude_social = TRUE) {
  # Filter out NAs
  d <- data %>%
    filter(!is.na(BenchmarkingScore))

  # Exclude Social Development if requested
  if (exclude_social) {
    d <- d %>%
      filter(Group != "Social Development")
  }

  # Define groups and colors (from Percentile_Ranking.R)
  ty <- c('Agriculture', 'Water', 'Environment', 'Climate change')

  # Color mapping
  colors <- list(
    Agriculture = "#8CD17E",
    Water = "#A0CBE8",
    Environment = "#F1CE63",
    `Climate change` = "#F4B084"
  )

  # Indicator name formatting (from Percentile_Ranking.R)
  # Split long indicator names across lines for better display
  d <- d %>%
    mutate(
      Indicator = case_when(
        Indicator == 'Food price inflation' ~ 'Food price inflation',
        Indicator == 'Population in Phase 3 food insecurity or above' ~ 
          'Population in Phase 3 food\ninsecurity or above',
        Indicator == 'SDG 6.4.1. Irrigated Agriculture Water Use Efficiency (US$/m3)' ~
          'SDG 6.4.1. Irrigated Agriculture\nWater Use Efficiency (US$/m3)',
        Indicator == 'Greenhouse gas (GHG) emissions (CO2eq) (AR5) generated from agrifood systems' ~
          'GHG emissions\n(CO2eq) (AR5) generated\nfrom agrifood systems',
        Indicator == 'Number of Days with Heat Index >35C' ~
          'Number of Days with\nHeat Index >35C',
        Indicator == 'Total greenhouse gas emissions excluding LULUCF per capita (t CO2e/capita)' ~
          'Total GHG emissions\nexcluding LULUCF\nper capita (t CO2e/capita)',
        Indicator == 'Percentage of people exposed to hazardous air quality' ~
          '% of People exposed to\nhazardous air quality',
        Indicator == 'Civic Space Index' ~ 'Civic Space Index',
        Indicator == 'Percentage of population who feels insecure living in their neighborhood' ~
          '% of Population who feels insecure\nliving in their neighborhood',
        Indicator == 'Percentage of population who think most people can be trusted' ~
          '% of Population who think\nmost people can be trusted',
        Indicator == 'Percentage of population with confidence in elections' ~
          '% of Population with\nconfidence in elections',
        Indicator == 'Percentage of women in the parliament' ~
          '% of Women in the parliament',
        Indicator == 'Level of water stress: freshwater withdrawal as a proportion of available freshwater resources' ~
          'Level of water stress:\nfreshwater withdrawal as a proportion of\navailable freshwater resources',
        Indicator == 'People using safely managed drinking water services (% of population)' ~
          '% of Population using\nsafely managed\ndrinking water services',
        Indicator == 'People using safely managed sanitation services (% of population)' ~
          '% of Population using\nsafely managed\nsanitation services',
        Indicator == 'SDG 6.4.1. Water Use Efficiency (US$/m3)' ~
          'SDG 6.4.1. Water Use\nEfficiency (US$/m3)',
        Indicator == 'Percentage of terrestrial and aquatic areas that are protected' ~
          'Percentage of terrestrial\nand aquatic areas that are protected',
        Indicator == 'Percentage of freshwater resources' ~
          'Percentage of\nfreshwater resources',
        Indicator == 'Availability of water resources per capita (m3 per capita per year)' ~
          'Availability of water\nresources per capita\n(m3 per capita per year)',
        Indicator == 'Ocean Health Global Index Scores' ~
          'Ocean Health Global\nIndex Scores',
        Indicator == 'Hectares of key ecosystems (globally)' ~
          'Hectares of key\necosystems (globally)',
        Indicator == 'Height-for-age <-2 SD (stunting)' ~
          'Height-for-age <-2 SD\n(stunting)',
        TRUE ~ Indicator
      )
    )

  plots <- list()
  for (group_name in ty) {
    # Filter data for this group
    df_group <- d %>%
      filter(Group == group_name, BenchmarkingScore != "N/A")

    # Skip if no data
    if (nrow(df_group) == 0) {
      cat(sprintf("Warning: No data for %s\n", group_name))
      next
    }

    # Scale BenchmarkingScore to 0-100
    df_group <- df_group %>%
      mutate(BenchmarkingScore = as.numeric(BenchmarkingScore) * 100)

    # Ensure minimum visibility - if all values are very small, add a small offset
    max_score <- max(df_group$BenchmarkingScore, na.rm = TRUE)
    if (max_score < 5) {
      df_group <- df_group %>%
        mutate(BenchmarkingScore = BenchmarkingScore * 5)
      y_label_note <- " (scaled for visibility)"
    } else {
      y_label_note <- ""
    }

    cl <- colors[[group_name]]

    p <- ggplot(df_group, aes(x = Indicator, y = BenchmarkingScore)) +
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
          size = 14,
          face = "bold",
          vjust = 1.2,
          hjust = 0.5,
          margin = margin(t = 10)
        ),
        plot.margin = unit(rep(2, 4), "cm")
      )

    # Save or return plot
    if (!is.null(output_dir)) {
      if (!dir.exists(output_dir)) dir.create(output_dir, recursive = TRUE)
      output_file <- file.path(output_dir, paste0(group_name, "_yemen.jpg"))
      ggsave(output_file, plot = p, width = 10, height = 10, dpi = 300, units = "in")
      cat(sprintf("✓ Saved %s to %s\n", group_name, output_file))
    }
    plots[[group_name]] <- p
  }

  if (is.null(output_dir)) {
    plots
  } else {
    cat("\nPlot generation complete!\n")
    plots
  }
}

# --- Main execution (example) -------------------------------------------------

# Uncomment to use:
# source('process_planet_indicators.R')
# yemen_df <- process_planet_indicators(country_code = "YEM", exclude_social = TRUE)
# plot_planet_indicators(yemen_df, output_dir = "plots")
