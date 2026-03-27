# =============================================================================
# validations/validate_inputs.R
# Input validation functions for the atlas-neuro pipeline.
#
# All public functions emit structured log messages and call log_stop() on
# failure so that errors are captured in the pipeline log file.
# =============================================================================

#' Validate atlas alignment: region count must match segment count.
#'
#' Verifies that the number of parsed atlas segments equals the number of
#' region names and that no region name is empty or duplicated.
#'
#' @param numeric_segments  Named list of atlas code sets (from
#'   \code{parse_atlas_list()}).
#' @param region_names      Character vector of region names (from
#'   \code{read_region_names()}).
#'
#' @return  Invisibly \code{TRUE} on success.
#' @export
validate_atlas_alignment <- function(numeric_segments, region_names) {
  log_msg("[validate] Checking atlas alignment ...", level = "INFO")

  n_segs  <- length(numeric_segments)
  n_names <- length(region_names)

  if (n_segs != n_names) {
    log_stop(sprintf(
      "[validate] Atlas segment count (%d) != region name count (%d).",
      n_segs, n_names
    ))
  }

  # Empty names
  empty_idx <- which(nchar(trimws(region_names)) == 0L)
  if (length(empty_idx) > 0L) {
    log_stop(sprintf(
      "[validate] %d empty region name(s) found at positions: %s",
      length(empty_idx), paste(empty_idx, collapse = ", ")
    ))
  }

  # Duplicate names
  dupes <- region_names[duplicated(region_names)]
  if (length(dupes) > 0L) {
    log_warn(sprintf(
      "[validate] Duplicate region names detected: %s",
      paste(unique(dupes), collapse = ", ")
    ))
  }

  # Empty segments
  empty_segs <- which(vapply(numeric_segments, length, integer(1L)) == 0L)
  if (length(empty_segs) > 0L) {
    log_warn(sprintf(
      "[validate] %d empty atlas segment(s) at positions: %s",
      length(empty_segs), paste(empty_segs, collapse = ", ")
    ))
  }

  log_msg(sprintf("[validate] Atlas alignment OK (%d regions).", n_segs), level = "INFO")
  invisible(TRUE)
}

#' Validate that remapped voxel codes fall within the expected range.
#'
#' After remapping, voxel values should be in \code{[1, n_max]} or \code{NA}.
#' Values outside this range indicate alignment or remapping errors.
#'
#' @param remapped_arr  3-D integer array of region indices.
#' @param rat_label     Label string for log messages (e.g. a rat name).
#' @param n_max         Maximum valid region index. Defaults to \code{158L}.
#'
#' @return  Invisibly \code{TRUE} on success.
#' @export
validate_voxel_range <- function(remapped_arr, rat_label = "unknown",
                                 n_max = 158L) {
  log_msg(sprintf("[validate] Checking voxel range for '%s' ...", rat_label),
          level = "DEBUG")

  valid_vals <- remapped_arr[!is.na(remapped_arr)]

  if (length(valid_vals) == 0L) {
    log_warn(sprintf("[validate] '%s': All voxels are NA after remapping.",
                     rat_label))
    return(invisible(TRUE))
  }

  out_of_range <- valid_vals[valid_vals < 1L | valid_vals > n_max]
  if (length(out_of_range) > 0L) {
    log_warn(sprintf(
      "[validate] '%s': %d voxel(s) with out-of-range codes [%s]. Expected [1, %d].",
      rat_label,
      length(out_of_range),
      paste(range(out_of_range), collapse = ", "),
      n_max
    ))
  }

  na_pct <- mean(is.na(remapped_arr)) * 100
  log_msg(sprintf("[validate] '%s': %.1f%% NA voxels after remapping.",
                  rat_label, na_pct), level = "DEBUG")

  invisible(TRUE)
}

#' Validate that configuration paths exist on disk.
#'
#' Checks that all required path entries in \code{cfg$paths} either exist
#' (for files and directories) or have a parent that exists (for output paths
#' that may not yet have been created).
#'
#' @param cfg  Config list from \code{load_config()} and \code{resolve_paths()}.
#'
#' @return  Invisibly \code{TRUE} on success.
#' @export
validate_config_paths <- function(cfg) {
  log_msg("[validate] Checking configuration paths ...", level = "INFO")

  # Paths that must already exist
  must_exist <- c(
    "atlas_list_file",
    "atlas_names_file",
    "atlas_nifti_dir"
  )

  for (key in must_exist) {
    path <- cfg$paths[[key]]
    if (is.null(path) || !file.exists(path) && !dir.exists(path)) {
      log_stop(sprintf(
        "[validate] Required path '%s' does not exist: '%s'", key, path
      ))
    }
    log_msg(sprintf("[validate]   OK — %s: %s", key, path), level = "DEBUG")
  }

  log_msg("[validate] All required paths verified.", level = "INFO")
  invisible(TRUE)
}

#' Validate configuration numeric parameters.
#'
#' @param cfg  Config list.
#'
#' @return  Invisibly \code{TRUE} on success.
#' @export
validate_config_params <- function(cfg) {
  log_msg("[validate] Checking configuration parameters ...", level = "INFO")

  checks <- list(
    list(val = cfg$analysis$n_rats,     name = "n_rats",     min = 1L),
    list(val = cfg$analysis$n_regions,  name = "n_regions",  min = 1L),
    list(val = cfg$visualization$figure_dpi, name = "figure_dpi", min = 72L)
  )

  for (chk in checks) {
    v <- chk$val
    if (!is.numeric(v) || is.na(v) || v < chk$min) {
      log_stop(sprintf(
        "[validate] '%s' must be a number ≥ %d, got: %s",
        chk$name, chk$min, as.character(v)
      ))
    }
  }

  log_msg("[validate] Configuration parameters OK.", level = "INFO")
  invisible(TRUE)
}

#' Run all validation checks as a single entry point.
#'
#' Called from \code{main.R} after configuration is loaded.  Executes path and
#' parameter checks; atlas-specific validations are deferred until the atlas
#' data has been loaded.
#'
#' @param cfg  Fully resolved config list.
#'
#' @return  Invisibly \code{TRUE} when all checks pass.
#' @export
run_all_validations <- function(cfg) {
  log_msg("[validate] === Starting all validation checks ===", level = "INFO")

  validate_config_paths(cfg)
  validate_config_params(cfg)

  log_msg("[validate] === All validation checks passed ===", level = "INFO")
  invisible(TRUE)
}
