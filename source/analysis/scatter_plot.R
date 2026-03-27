# =============================================================================
# source/analysis/scatter_plot.R
# Produce scatter plots from saved nmean_all RDS files.
#
# Usage (single dataset):
#   Rscript scatter_plot.R <data_path> <fig_path> <suffix>
#
# Usage (comparative, two datasets):
#   Rscript scatter_plot.R <data_path> <fig_path> <suffix> \
#                          <data_path_1> <suffix_1>
#
# Arguments:
#   data_path   : path to nmean_all_avg.rds (first dataset)
#   fig_path    : output PNG path
#   suffix      : regex suffix used to filter list names (e.g. "_avg_vt1")
#   data_path_1 : path to a second nmean_all.rds (optional, enables comparative mode)
#   suffix_1    : filter suffix for the second dataset (e.g. "_vt1")
#
# Each scatter plot shows left-hemisphere values (indices 1–79) on the x-axis
# and right-hemisphere values (indices 80–158) on the y-axis, coloured by
# dataset origin.
# =============================================================================

suppressPackageStartupMessages(library(jsonlite))

# --------------------------------------------------------------------------- #
# Bootstrap logger (minimal, in case pipeline logger is not active)           #
# --------------------------------------------------------------------------- #
.script_log <- function(msg, level = "INFO") {
  cat(sprintf("[%s] [%-5s] %s\n", format(Sys.time(), "%Y-%m-%d %H:%M:%S"),
              level, msg))
}

# --------------------------------------------------------------------------- #
# Argument parsing                                                             #
# --------------------------------------------------------------------------- #
args <- commandArgs(trailingOnly = TRUE)

if (length(args) < 3L) {
  stop(paste(
    "Usage: Rscript scatter_plot.R <data_path> <fig_path> <suffix>",
    "       [<data_path_1> <suffix_1>]",
    sep = "\n"
  ))
}

data_path  <- args[1]
fig_path   <- args[2]
sufijo     <- args[3]
data_path1 <- if (length(args) >= 5L) args[4] else NULL
sufijo1    <- if (length(args) >= 5L) args[5] else NULL

.script_log(sprintf("data_path  : %s", data_path))
.script_log(sprintf("fig_path   : %s", fig_path))
.script_log(sprintf("suffix     : %s", sufijo))
if (!is.null(data_path1)) {
  .script_log(sprintf("data_path1 : %s", data_path1))
  .script_log(sprintf("suffix1    : %s", sufijo1))
}

# --------------------------------------------------------------------------- #
# Helper functions                                                             #
# --------------------------------------------------------------------------- #

#' Load an nmean_all RDS file with basic validation.
#'
#' @param file_path  Path to an \code{.rds} file containing a named list.
#'
#' @return  Named list loaded from the RDS file.
load_nmean_data <- function(file_path) {
  if (!is.character(file_path) || nchar(trimws(file_path)) == 0L) {
    stop("[scatter_plot] 'file_path' must be a non-empty character string.")
  }
  if (!file.exists(file_path)) {
    stop(sprintf("[scatter_plot] File not found: '%s'", file_path))
  }
  obj <- readRDS(file_path)
  if (!is.list(obj)) {
    stop(sprintf("[scatter_plot] '%s' does not contain a list.", file_path))
  }
  .script_log(sprintf("Loaded %d elements from '%s'.", length(obj), file_path))
  obj
}

#' Filter list elements whose names match a given suffix pattern.
#'
#' @param data_list  Named list.
#' @param suffix     Suffix pattern (anchored to end of name with \code{$}).
#'
#' @return  Character vector of matching names.
filter_names_by_suffix <- function(data_list, suffix) {
  if (!is.list(data_list)) stop("[scatter_plot] 'data_list' must be a list.")
  if (!is.character(suffix) || nchar(suffix) == 0L) {
    stop("[scatter_plot] 'suffix' must be a non-empty character string.")
  }
  pattern <- paste0(suffix, "$")
  matched <- grep(pattern, names(data_list), value = TRUE)
  if (length(matched) == 0L) {
    stop(sprintf("[scatter_plot] No names match suffix '%s'.", suffix))
  }
  matched
}

#' Extract left (1–79) and right (80–158) hemisphere values from matched vectors.
#'
#' @param data_list    Named list of numeric vectors (length ≥ 158).
#' @param target_names Character vector of names to extract.
#'
#' @return  List with elements \code{x} (indices 1–79) and \code{y} (80–158)
#'   as flat numeric vectors (all matched rats pooled).
extract_hemisphere_values <- function(data_list, target_names) {
  x_all <- numeric(0)
  y_all <- numeric(0)
  for (nm in target_names) {
    vec <- data_list[[nm]]
    if (length(vec) >= 158L) {
      x_all <- c(x_all, vec[1:79])
      y_all <- c(y_all, vec[80:158])
    } else {
      .script_log(sprintf(
        "Vector '%s' has length %d < 158; skipping.", nm, length(vec)), "WARN")
    }
  }
  list(x = x_all, y = y_all)
}

#' Produce and save a scatter plot for one dataset.
#'
#' @param nmean_all  Named list of per-region metric vectors.
#' @param file_out   Output PNG file path.
#' @param sufijo     Filter suffix for list names.
#'
#' @return  Invisibly \code{NULL}.
plot_and_save_nmean_scatter <- function(nmean_all, file_out, sufijo) {
  target_names <- filter_names_by_suffix(nmean_all, sufijo)
  vals         <- extract_hemisphere_values(nmean_all, target_names)

  if (length(vals$x) == 0L) {
    stop("[scatter_plot] No valid data to plot (all vectors shorter than 158).")
  }

  rango <- range(c(vals$x, vals$y), na.rm = TRUE)

  ensure_output_dir(dirname(file_out))

  grDevices::png(filename = file_out, width = 900, height = 900, res = 120)
  on.exit(grDevices::dev.off(), add = TRUE)

  dot_color <- grDevices::rgb(0.6, 0.0, 0.0, 0.3)

  graphics::plot(NULL,
    xlim = rango, ylim = rango,
    xlab = "Left hemisphere (regions 1–79)",
    ylab = "Right hemisphere (regions 80–158)",
    main = sprintf("Scatter Plot — filter: %s", sufijo)
  )
  graphics::points(vals$x, vals$y, col = dot_color, pch = 16, cex = 0.8)

  .script_log(sprintf("Saved: '%s'", file_out))
  invisible(NULL)
}

#' Produce and save a comparative scatter plot for two datasets.
#'
#' An identity line (y = x) is overlaid for reference.
#'
#' @param nmean_all   First named list of metric vectors.
#' @param file_out    Output PNG file path.
#' @param sufijo      Filter suffix for the first dataset.
#' @param nmean_all1  Second named list of metric vectors.
#' @param sufijo1     Filter suffix for the second dataset.
#'
#' @return  Invisibly \code{NULL}.
plot_and_save_nmean_scatter_ext <- function(nmean_all, file_out, sufijo,
                                             nmean_all1, sufijo1) {
  target_names  <- filter_names_by_suffix(nmean_all,  sufijo)
  target_names1 <- filter_names_by_suffix(nmean_all1, sufijo1)

  vals  <- extract_hemisphere_values(nmean_all,  target_names)
  vals1 <- extract_hemisphere_values(nmean_all1, target_names1)

  if (length(vals$x) == 0L && length(vals1$x) == 0L) {
    stop("[scatter_plot] No valid data found for either dataset.")
  }

  rango <- range(c(vals$x, vals$y, vals1$x, vals1$y), na.rm = TRUE)

  ensure_output_dir(dirname(file_out))

  grDevices::png(filename = file_out, width = 900, height = 900, res = 120)
  on.exit(grDevices::dev.off(), add = TRUE)

  color0 <- grDevices::rgb(0.5, 0.5, 0.5, 0.3)   # grey   = dataset 0
  color1 <- grDevices::rgb(0.8, 0.0, 0.0, 0.4)   # red    = dataset 1

  graphics::plot(NULL,
    xlim = rango, ylim = rango,
    xlab = "Left hemisphere (regions 1–79)",
    ylab = "Right hemisphere (regions 80–158)",
    main = "Comparative Scatter Plot with Identity Line"
  )
  graphics::abline(0, 1, col = "gray40", lty = 2, lwd = 1.5)

  if (length(vals$x) > 0L) {
    graphics::points(vals$x,  vals$y,  col = color0, pch = 16, cex = 0.8)
  }
  if (length(vals1$x) > 0L) {
    graphics::points(vals1$x, vals1$y, col = color1, pch = 16, cex = 0.8)
  }

  graphics::legend("topleft",
    legend = c(sufijo, sufijo1, "Identity (y = x)"),
    col    = c(color0, color1, "gray40"),
    pch    = c(16, 16, NA),
    lty    = c(NA, NA, 2),
    bty    = "n"
  )

  .script_log(sprintf("Saved comparative plot: '%s'", file_out))
  invisible(NULL)
}

#' Ensure an output directory exists, creating it if needed.
#'
#' @param path  Directory path.
ensure_output_dir <- function(path) {
  if (!is.na(path) && nchar(path) > 0L && !dir.exists(path)) {
    dir.create(path, recursive = TRUE, showWarnings = FALSE)
    .script_log(sprintf("Created output directory: %s", path))
  }
}

# --------------------------------------------------------------------------- #
# Main execution                                                               #
# --------------------------------------------------------------------------- #
datos <- load_nmean_data(data_path)

if (!is.null(data_path1)) {
  datos1 <- load_nmean_data(data_path1)
  plot_and_save_nmean_scatter_ext(datos, fig_path, sufijo, datos1, sufijo1)
} else {
  plot_and_save_nmean_scatter(datos, fig_path, sufijo)
}
