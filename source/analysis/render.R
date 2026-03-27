# =============================================================================
# source/analysis/render.R
# render Map metrics in 3-D NIfTI atlases.
#
# Usage (single dataset):
#   Rscript render.R <data_path> <fig_path> <mode>
#
# Arguments:
#   data_path   : path to nmean_mean_R_code_av.rds (first dataset)
#   fig_path    : output path
#   mode        : average or standard AVG/STD
# =============================================================================

suppressPackageStartupMessages({
  library(jsonlite)
  library(oro.nifti)
  library(neurobase)
  library(igraph)
  library(arules)
  library(reshape2)
})

# --------------------------------------------------------------------------- #
# Bootstrap: locate script root and source all modules                        #
# --------------------------------------------------------------------------- #

get_script_path <- function() {
  cmd_args  <- commandArgs(trailingOnly = FALSE)
  file_arg  <- "--file="
  match_idx <- grep(file_arg, cmd_args)

  if (length(match_idx) > 0L) {
    normalizePath(sub(file_arg, "", cmd_args[match_idx]))
  } else {
    # Interactive fallback
    tryCatch(
      normalizePath(sys.frames()[[1]]$ofile),
      error = function(e) getwd()
    )
  }
}

script_path <- get_script_path()
root        <- dirname(script_path)
if (is.null(root) || root == "") root <- getwd()
root <- dirname(dirname(root))

# Source utilities first (logger must come before everything else)
source(file.path(root, "source/utils/logger.R"))
source(file.path(root, "source/utils/config_loader.R"))
source(file.path(root, "source/utils/io_helpers.R"))

# Source core and analysis modules
source(file.path(root, "source/core/connectivity.R"))
source(file.path(root, "source/analysis/visualization.R"))

# --------------------------------------------------------------------------- #
# Bootstrap logger (minimal, in case pipeline logger is not active)           #
# --------------------------------------------------------------------------- #
.script_log <- function(msg, level = "INFO") {
  cat(sprintf("[%s] [%-5s] %s\n", format(Sys.time(), "%Y-%m-%d %H:%M:%S"),
              level, msg))
}

# --------------------------------------------------------------------------- #
# Configuration                                                               #
# --------------------------------------------------------------------------- #
config_path <- file.path(root, "config/config.json")

cfg <- load_config(config_path)
cfg <- resolve_paths(cfg, root)

# --------------------------------------------------------------------------- #
# Argument parsing                                                            #
# --------------------------------------------------------------------------- #
args <- commandArgs(trailingOnly = TRUE)

if (length(args) < 2L) {
  stop(paste(
    "Usage: Rscript scatter_plot.R <data_path> <fig_path> <mode>",
    sep = "\n"
  ))
}

data_path  <- args[1]
fig_path   <- args[2]
mode       <- args[3]

.script_log(sprintf("data_path  : %s", data_path))
.script_log(sprintf("fig_path   : %s", fig_path))
.script_log(sprintf("mode       : %s", mode))

# --------------------------------------------------------------------------- #
# Helper functions                                                            #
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

# --------------------------------------------------------------------------- #
# Main execution (Render visualizations)                                      #
# --------------------------------------------------------------------------- #
datos <- load_nmean_data(data_path)
if (mode == "AVG") {
  mean_R_code <- datos$mean_R_code_avg
} else {
  mean_R_code <- datos$mean_R_code
}

log_msg("Rendering visualizations ...", level = "INFO")

ratnames  <- build_rat_names(cfg$analysis$n_rats)
vcfg <- cfg$visualization

vec <- seq(from = 1, to = 3000, length.out = 10)
my_ranges <- list(
  wt1    = vec, #c(0, 10, 100, 1000, 10000, 100000, 1000000),
  vt1    = c(0, 2, 4, 6, 8, 10, 12, 14, 16),
  dt1    = c(0, 0.002, 0.004, 0.006, 0.008, 0.01, 0.012),
  taut1  = c(0, 0.0004, 0.0008, 0.0012, 0.0016, 0.002, 0.0024, 0.0028, 0.0032),
  wt2    = vec, #c(0, 10, 100, 1000, 10000, 100000, 1000000),
  vt2    = c(0, 2, 4, 6, 8, 10, 12, 14, 16),
  dt2    = c(0, 0.002, 0.004, 0.006, 0.008, 0.01, 0.012),
  taut2  = c(0, 0.0004, 0.0008, 0.0012, 0.0016, 0.002, 0.0024, 0.0028, 0.0032),
  vjt1   = c(0, 2, 4, 6, 8, 10, 12, 14, 16),
  taujt1 = c(0, 0.0004, 0.0008, 0.0012, 0.0016, 0.002, 0.0024, 0.0028, 0.0032),
  dvt1vt2 = c(-6, -4, -2, 0, 2, 4, 6)
)

expanded_ranges <- expand_my_ranges(my_ranges, reps = length(ratnames))

#batch_render_heatmaps(
#  mean_R_code,
#  file.path(fig_path, "mean"),
#  ratnames,
#  prefix      = "mean",
#  plot_type   = "sequential",
#  breaks_list = expanded_ranges,
#  n_breaks    = vcfg$n_color_breaks,
#  width_cm    = vcfg$figure_width_cm,
#  height_cm   = vcfg$figure_height_cm,
#  dpi         = vcfg$figure_dpi
#)

names(mean_R_code)
names(expanded_ranges)

batch_render_multi_rat_comparisons(
  mean_R_code,
  file.path(fig_path, mode),
  plot_type   = "sequential",
  breaks_list = expanded_ranges
)

log_msg("=== rendering completed successfully ===", level = "INFO")
