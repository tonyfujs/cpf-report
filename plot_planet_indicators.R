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
plot_planet_indicators <- function(data, output_dir = "plots", exclude_social = TRUE) {
  
  # Create output directory if it doesn't exist
  if (!dir.exists(output_dir)) {
    dir.create(output_dir, recursive = TRUE)
  }
  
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
  
  # Create a plot for each group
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
    # to make them visible while preserving relative differences
    max_score <- max(df_group$BenchmarkingScore, na.rm = TRUE)
    if (max_score < 5) {
      # For very small values, scale them up for visibility but note they're at bottom of scale
      df_group <- df_group %>%
        mutate(BenchmarkingScore = BenchmarkingScore * 5)  # Scale up for visibility
      y_label_note <- " (scaled for visibility)"
    } else {
      y_label_note <- ""
    }
    
    # Get color for this group
    cl <- colors[[group_name]]
    
    # Create polar plot (replicating Percentile_Ranking.R)
    p <- ggplot(df_group, aes(x = Indicator, y = BenchmarkingScore)) +
      geom_bar(stat = "identity", position = "stack", fill = cl) +
      theme_minimal() +
      coord_polar(clip = "off") +
      scale_fill_identity() +
      # Define 5 circles at 20%, 40%, 60%, 80%, 100%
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
    
    # Save plot
    output_file <- file.path(output_dir, paste0(group_name, "_yemen.jpg"))
    ggsave(output_file, plot = p, width = 10, height = 10, dpi = 300, units = "in")
    cat(sprintf("✓ Saved %s to %s\n", group_name, output_file))
  }
  
  cat("\nPlot generation complete!\n")
}

# --- Main execution (example) -------------------------------------------------

# Uncomment to use:
# source('process_planet_indicators.R')
# yemen_df <- process_planet_indicators(country_code = "YEM", exclude_social = TRUE)
# plot_planet_indicators(yemen_df, output_dir = "plots")
