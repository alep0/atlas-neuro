# =============================================================================
# main.R
# Atlas-neuro pipeline entry point.
#
# Usage:
#   Rscript main.R <input_dir> <output_dir> [--config <path_to_config.json>]
#
# Arguments:
#   input_dir   : base directory containing connectivity matrices
#                 (e.g. data/structural_connectivity/)
#   output_dir  : base directory for output figures
#                 (e.g. results/figures_group_mask_fa_15/)
#   --config    : optional path to config.json
#                 (default: config/config.json relative to script location)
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
# 0. Bootstrap: locate script root and source all modules                     #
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

# Source utilities first (logger must come before everything else)
source(file.path(root, "source/utils/logger.R"))
source(file.path(root, "source/utils/config_loader.R"))
source(file.path(root, "source/utils/io_helpers.R"))

# Source core and analysis modules
source(file.path(root, "source/core/atlas_mapping.R"))
source(file.path(root, "source/core/connectivity.R"))
source(file.path(root, "source/analysis/graph_metrics.R"))
source(file.path(root, "source/analysis/visualization.R"))
source(file.path(root, "validations/validate_inputs.R"))

# --------------------------------------------------------------------------- #
# 1. Parse command-line arguments                                              #
# --------------------------------------------------------------------------- #
args <- commandArgs(trailingOnly = TRUE)

if (length(args) < 2L) {
  stop(paste(
    "Usage: Rscript main.R <input_dir> <output_dir> [--config <config.json>]",
    "  input_dir  : directory containing connectivity matrices",
    "  output_dir : directory for output figures",
    sep = "\n"
  ))
}

base_dir <- args[1]
fig_base <- args[2]

# Optional --config flag
config_flag <- grep("--config", args)
config_path <- if (length(config_flag) > 0L && length(args) > config_flag) {
  args[config_flag + 1L]
} else {
  file.path(root, "config/config.json")
}

if (!dir.exists(base_dir)) {
  stop(sprintf("Input directory does not exist: '%s'", base_dir))
}

# --------------------------------------------------------------------------- #
# 2. Configuration                                                             #
# --------------------------------------------------------------------------- #
cfg <- load_config(config_path)
cfg <- resolve_paths(cfg, root)

# Initialise logger
init_logger(cfg$logging$log_file, cfg$logging$level)
log_msg("=== atlas-neuro pipeline started ===", level = "INFO")
log_msg(sprintf("Input directory  : %s", base_dir),  level = "INFO")
log_msg(sprintf("Output directory : %s", fig_base),  level = "INFO")
log_msg(sprintf("Config file      : %s", config_path), level = "INFO")
log_msg(sprintf("R version        : %s", R.version$version.string), level = "INFO")

# --------------------------------------------------------------------------- #
# 3. Validation                                                                #
# --------------------------------------------------------------------------- #
log_msg("Running input validations ...", level = "INFO")
run_all_validations(cfg)

# --------------------------------------------------------------------------- #
# 4. Load atlas data                                                           #
# --------------------------------------------------------------------------- #
log_msg("Loading unified atlas files ...", level = "INFO")

numeric_segments <- parse_atlas_list(cfg$paths$atlas_list_file)
region_names     <- read_region_names(cfg$paths$atlas_names_file)

if (length(numeric_segments) != length(region_names)) {
  log_stop(sprintf(
    "Atlas segment count (%d) does not match region name count (%d).",
    length(numeric_segments), length(region_names)
  ))
}

names(numeric_segments) <- region_names
validate_atlas_alignment(numeric_segments, region_names)

log_msg("Loading individual rat NIfTI atlases ...", level = "INFO")
atlas_R <- load_nifti_atlases(cfg$paths$atlas_nifti_dir)

# --------------------------------------------------------------------------- #
# 5. Align individual atlases to the unified atlas                            #
# --------------------------------------------------------------------------- #
log_msg("Aligning individual atlases ...", level = "INFO")

excluded   <- cfg$analysis$excluded_regions
hemi_shift <- as.integer(cfg$analysis$hemisphere_label_shift)

atlas_aligned <- lapply(names(atlas_R), function(nm) {
  log_msg(sprintf("  Aligning: %s", nm), level = "DEBUG")
  result <- align_atlas(
    atlas_R[[nm]],
    numeric_segments,
    excluded_regions = excluded,
    hemisphere_shift = hemi_shift
  )
  validate_voxel_range(result$remapped_arr, rat_label = nm)
  result
})
names(atlas_aligned) <- names(atlas_R)

atlas_R_code_lr <- lapply(atlas_aligned, `[[`, "nifti_lr")

log_msg(sprintf("Aligned %d atlases.", length(atlas_aligned)), level = "INFO")

# --------------------------------------------------------------------------- #
# 6. Load connectivity matrices                                                #
# --------------------------------------------------------------------------- #
log_msg("Loading connectivity matrices ...", level = "INFO")

ratnames  <- build_rat_names(cfg$analysis$n_rats)
threshold <- cfg$analysis$filter_threshold

mats_t1 <- load_modality_matrices(base_dir, ratnames, "t1", threshold)
mats_t2 <- load_modality_matrices(base_dir, ratnames, "t2", threshold)

log_msg("Computing subject-level averages ...", level = "INFO")
mats_t1_avg <- average_modality_matrices(mats_t1)
mats_t1_avg_replicated <- replicate_average_with_names(
  avg_mats  = mats_t1_avg,
  ratnames  = ratnames,
  threshold = threshold,
  modality  = "t1"
)
mats_t2_avg <- average_modality_matrices(mats_t2)
mats_t2_avg_replicated <- replicate_average_with_names(
  avg_mats  = mats_t2_avg,
  ratnames  = ratnames,
  threshold = threshold,
  modality  = "t2"
)

process_graph_connectivity <- function(mats_t1, 
                                       mats_t2, 
                                       ratnames, 
                                       threshold, 
                                       excluded, 
                                       region_names, 
                                       cfg, 
                                       use_avg_suffix = TRUE) {
  
  # Define Suffixes based on argument
  s1    <- if (use_avg_suffix) "_avg_wt1" else "_wt1"
  s2    <- if (use_avg_suffix) "_avg_wt2" else "_wt2"
  diff  <- if (use_avg_suffix) "dwt1wt2_avg" else "dwt1wt2"
  diffn <- if (use_avg_suffix) "dwt1wt2norm_avg" else "dwt1wt2norm"
  vs1   <- if (use_avg_suffix) "_avg_vt1" else "_vt1"
  vs2   <- if (use_avg_suffix) "_avg_vt2" else "_vt2"
  vdiff <- if (use_avg_suffix) "dvt1vt2_avg" else "dvt1vt2"

  # ---------------------------------------------------------------------------
  # 7. Derive secondary connectivity matrices
  # ---------------------------------------------------------------------------
  log_msg("Computing derived matrices (mean velocity, Joanna tau) ...", level = "INFO")
  
  vjt1data <- compute_mean_velocity(mats_t1$v, ratnames, "t1", threshold)
  tjt1data <- compute_joanna_tau(vjt1data, mats_t1$d, ratnames, "t1", threshold)

  # ---------------------------------------------------------------------------
  # 8. Filter regions and build graph objects
  # ---------------------------------------------------------------------------
  log_msg("Filtering excluded regions and building igraph objects ...", level = "INFO")
  
  full_region_names <- rep(region_names, 2L)
  reg_idx           <- get_region_indices(full_region_names, excluded)
  
  all_mats <- c(
    mats_t1$w, mats_t1$v, mats_t1$d, mats_t1$tau,
    mats_t2$w, mats_t2$v, mats_t2$d, mats_t2$tau,
    vjt1data,  tjt1data
  )
  
  mats_filtered        <- lapply(all_mats, filter_matrix, remove_idx = reg_idx$remove)
  mats_graphs          <- lapply(mats_filtered, build_unweighted_graph)
  mats_graphs_weighted <- lapply(mats_filtered, build_weighted_graph)
  
  log_msg(sprintf("Built %d graph objects.", length(mats_graphs)), level = "INFO")

  # ---------------------------------------------------------------------------
  # 9. Compute graph metrics
  # ---------------------------------------------------------------------------
  log_msg("Computing graph metrics ...", level = "INFO")
  
  n_regions <- cfg$analysis$n_regions
  keep_idx  <- reg_idx$keep
  
  # Degree
  degree_igraphs   <- compute_degree(mats_graphs)
  degree_diff      <- compute_pairwise_diff(degree_igraphs, ratnames, s1, s2, diff, threshold)
  degree_diff_norm <- compute_pairwise_diff_norm(degree_igraphs, ratnames, s1, s2, diffn, threshold)
  
  ndegree_all <- c(
    expand_to_full_regions(degree_igraphs,   keep_idx, n_regions),
    expand_to_full_regions(degree_diff,      keep_idx, n_regions),
    expand_to_full_regions(degree_diff_norm, keep_idx, n_regions)
  )
  
  # Strength (weighted degree)
  strength_igraphs <- compute_strength(mats_graphs_weighted)
  strength_diff    <- compute_pairwise_diff(strength_igraphs, ratnames, s1, s2, diff, threshold)
  
  nstrength_all <- c(
    expand_to_full_regions(strength_igraphs, keep_idx, n_regions),
    expand_to_full_regions(strength_diff,    keep_idx, n_regions)
  )
  
  # Mean connection weight (strength / degree)
  nmean_weighted <- compute_mean_from_strength(
    expand_to_full_regions(strength_igraphs, keep_idx, n_regions),
    expand_to_full_regions(degree_igraphs,   keep_idx, n_regions)
  )
  mean_vdiff <- compute_pairwise_diff(nmean_weighted, ratnames, vs1, vs2, vdiff, threshold)
  
  nmean_all <- c(nmean_weighted, mean_vdiff)
  
  log_msg(sprintf("Graph metrics computed (%s): %d entries in nmean_all.", 
                  ifelse(use_avg_suffix, "AVG", "STD"), length(nmean_all)), level = "INFO")
  
  # Return the requested objects
  return(list(
    ndegree_all   = ndegree_all,
    nstrength_all = nstrength_all,
    nmean_all     = nmean_all
  ))
}

results_avg <- process_graph_connectivity(
  mats_t1      = mats_t1_avg_replicated,
  mats_t2      = mats_t2_avg_replicated,
  ratnames     = ratnames,
  threshold    = threshold,
  excluded     = excluded,
  region_names = region_names,
  cfg          = cfg,
  use_avg_suffix = TRUE
)

ndegree_all_avg   <- results_avg$ndegree_all
nstrength_all_avg <- results_avg$nstrength_all
nmean_all_avg     <- results_avg$nmean_all

log_msg("Computing subject-level per rat ...", level = "INFO")
results <- process_graph_connectivity(
  mats_t1      = mats_t1,
  mats_t2      = mats_t2,
  ratnames     = ratnames,
  threshold    = threshold,
  excluded     = excluded,
  region_names = region_names,
  cfg          = cfg,
  use_avg_suffix = FALSE
)

ndegree_all   <- results$ndegree_all
nstrength_all <- results$nstrength_all
nmean_all     <- results$nmean_all

# --------------------------------------------------------------------------- #
# 10. Map metrics to 3-D NIfTI atlases                                        #
# --------------------------------------------------------------------------- #
log_msg("Mapping metrics to NIfTI space ...", level = "INFO")

degree_R_code   <- map_metrics_to_atlas_list(atlas_R_code_lr, ndegree_all)
strength_R_code <- map_metrics_to_atlas_list(atlas_R_code_lr, nstrength_all)
mean_R_code     <- map_metrics_to_atlas_list(atlas_R_code_lr, nmean_all)

degree_R_code_avg   <- map_metrics_to_atlas_list(atlas_R_code_lr, ndegree_all_avg)
strength_R_code_avg <- map_metrics_to_atlas_list(atlas_R_code_lr, nstrength_all_avg)
mean_R_code_avg     <- map_metrics_to_atlas_list(atlas_R_code_lr, nmean_all_avg)

# --------------------------------------------------------------------------- #
# 11. Persist metrics                                                          #
# --------------------------------------------------------------------------- #
log_msg("Saving nmean_all/_avg.rds and mean_R_code/_avg.rds ...", level = "INFO")

save_metrics <- function(obj, dir_path, filename) {
  if (!is.list(obj)) {
    log_stop(sprintf("[main] Object to save ('%s') is not a list.", filename))
  }
  ensure_dir(dir_path)
  out_path <- file.path(dir_path, filename)
  tryCatch(
    saveRDS(obj, file = out_path),
    error = function(e) {
      log_stop(sprintf("[main] Failed to save '%s': %s", out_path,
                       conditionMessage(e)))
    }
  )
  log_msg(sprintf("[main] Saved: %s", out_path), level = "INFO")
  invisible(out_path)
}

save_metrics(nmean_all, fig_base, "nmean_all.rds")
save_metrics(nmean_all_avg, fig_base, "nmean_all_avg.rds")

save_metrics(list(
    degree_R_code   = degree_R_code,
    strength_R_code = strength_R_code,
    mean_R_code     = mean_R_code
  ), fig_base, "mean_R_code.rds")
save_metrics(list(
    degree_R_code_avg   = degree_R_code_avg,
    strength_R_code_avg = strength_R_code_avg,
    mean_R_code_avg     = mean_R_code_avg
  ), fig_base, "mean_R_code_avg.rds")

log_msg("=== atlas-neuro pipeline completed successfully ===", level = "INFO")
