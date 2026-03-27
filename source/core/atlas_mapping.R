# =============================================================================
# source/core/atlas_mapping.R
# Core functions for aligning individual rat NIfTI atlases to the unified
# atlas, remapping voxel codes to region indices, and restoring left/right
# hemisphere labels.
#
# Processing order:
#   1. Collapse right-hemisphere codes (≥ 1000) to their left equivalents.
#   2. Mask voxels absent from the unified atlas.
#   3. Mask voxels belonging to excluded regions.
#   4. Remap each valid voxel code to the corresponding region index.
#   5. Restore the hemisphere offset for right-hemisphere voxels.
# =============================================================================

#' Collapse right-hemisphere codes to their left-hemisphere equivalents.
#'
#' Right-hemisphere regions were encoded as left-hemisphere-code + 1000.
#' This function subtracts 1000 from any voxel value ≥ 1000.
#'
#' @param x  Numeric scalar or vector of raw voxel codes.
#'
#' @return  Numeric vector of the same length with right-hemisphere codes
#'   reduced by 1000.
#' @export
collapse_right_hemisphere <- function(x) {
  if (!is.numeric(x)) {
    log_stop("[atlas_mapping] 'x' must be a numeric vector.")
  }
  ifelse(x >= 1000, x - 1000, x)
}

#' Apply hemisphere collapse across a full 3-D voxel array.
#'
#' A vectorised wrapper around \code{collapse_right_hemisphere()} that
#' operates on the entire \code{.Data} array of a nifti object.
#'
#' @param arr  3-D numeric array (.Data slot of a nifti object).
#'
#' @return  3-D numeric array with right-hemisphere codes collapsed.
#' @export
collapse_hemisphere_array <- function(arr) {
  if (!is.array(arr) || length(dim(arr)) != 3L) {
    log_stop("[atlas_mapping] 'arr' must be a 3-D array.")
  }
  array(
    collapse_right_hemisphere(as.vector(arr)),
    dim = dim(arr)
  )
}

#' Mask out voxels whose codes are absent from the unified atlas.
#'
#' Voxels with codes not present in \code{unified_codes} are set to
#' \code{NA}.
#'
#' @param arr            3-D numeric array of voxel codes.
#' @param unified_codes  Numeric vector of all valid voxel codes (from the
#'   unified atlas).
#'
#' @return  Array with unrecognised codes set to \code{NA}.
#' @export
mask_unregistered_voxels <- function(arr, unified_codes) {
  if (!is.array(arr)) {
    log_stop("[atlas_mapping] 'arr' must be an array.")
  }
  if (!is.numeric(unified_codes) || length(unified_codes) == 0L) {
    log_stop("[atlas_mapping] 'unified_codes' must be a non-empty numeric vector.")
  }
  arr[!arr %in% unified_codes] <- NA
  arr
}

#' Mask voxels that belong to a set of excluded regions.
#'
#' @param arr             3-D numeric array of voxel codes.
#' @param excluded_codes  Numeric vector of voxel codes to set to \code{NA}.
#'
#' @return  Array with excluded codes set to \code{NA}.
#' @export
mask_excluded_regions <- function(arr, excluded_codes) {
  if (!is.array(arr)) {
    log_stop("[atlas_mapping] 'arr' must be an array.")
  }
  if (length(excluded_codes) == 0L) return(arr)
  arr[arr %in% excluded_codes] <- NA
  arr
}

#' Remap individual voxel codes to unified region indices.
#'
#' For each region \emph{i} in \code{numeric_segments} (1-based), every voxel
#' whose code matches any element of \code{numeric_segments[[i]]} is replaced
#' by the integer \emph{i}.
#'
#' @param arr              3-D numeric array of (already collapsed) voxel codes.
#' @param numeric_segments Named list; element \emph{i} contains the voxel
#'   codes that belong to region \emph{i}.
#'
#' @return  Array where each voxel value is a 1-based region index (or
#'   \code{NA} for masked voxels).
#' @export
remap_to_region_indices <- function(arr, numeric_segments) {
  if (!is.array(arr)) {
    log_stop("[atlas_mapping] 'arr' must be an array.")
  }
  if (!is.list(numeric_segments) || length(numeric_segments) == 0L) {
    log_stop("[atlas_mapping] 'numeric_segments' must be a non-empty list.")
  }

  result <- arr
  for (i in seq_along(numeric_segments)) {
    for (code in numeric_segments[[i]]) {
      hits <- which(arr == code)
      if (length(hits) > 0L) result[hits] <- i
    }
  }
  result
}

#' Restore left/right hemisphere split after region-index remapping.
#'
#' Voxels that were originally coded ≥ 1000 (right hemisphere) receive an
#' additional integer offset (\code{hemisphere_shift}) added to their region
#' index.
#'
#' @param remapped_arr      3-D integer array of region indices (output of
#'   \code{remap_to_region_indices()}).
#' @param original_arr      3-D array of the original (pre-collapse) voxel
#'   codes.
#' @param hemisphere_shift  Integer offset for right-hemisphere regions.
#'   Defaults to \code{79L}.
#'
#' @return  Array with right-hemisphere region indices increased by
#'   \code{hemisphere_shift}.
#' @export
restore_hemisphere_labels <- function(remapped_arr, original_arr,
                                     hemisphere_shift = 79L) {
  if (!is.array(remapped_arr) || !is.array(original_arr)) {
    log_stop("[atlas_mapping] Both 'remapped_arr' and 'original_arr' must be arrays.")
  }
  if (!identical(dim(remapped_arr), dim(original_arr))) {
    log_stop("[atlas_mapping] 'remapped_arr' and 'original_arr' must have the same dimensions.")
  }
  hemisphere_shift <- as.integer(hemisphere_shift)
  if (is.na(hemisphere_shift) || hemisphere_shift < 0L) {
    log_stop("[atlas_mapping] 'hemisphere_shift' must be a non-negative integer.")
  }

  right_idx <- which(original_arr >= 1000L, arr.ind = FALSE)
  result    <- remapped_arr
  result[right_idx] <- remapped_arr[right_idx] + hemisphere_shift
  result
}

#' Full atlas alignment pipeline for a single rat.
#'
#' Chains hemisphere collapse, missing-voxel masking, excluded-region masking,
#' region-index remapping, and hemisphere-label restoration into a single
#' convenience function.
#'
#' @param nifti_obj        A \code{nifti} object (oro.nifti / neurobase).
#' @param numeric_segments Named list of unified-atlas voxel-code sets per
#'   region.
#' @param excluded_regions Character vector of region names to exclude.
#'   Defaults to the five standard exclusions used in the study.
#' @param hemisphere_shift Integer offset for right-hemisphere labels.
#'   Defaults to \code{79L}.
#'
#' @return A list with four elements:
#'   \describe{
#'     \item{remapped_arr}{3-D integer array of region indices (NA = excluded).}
#'     \item{lr_arr}{3-D integer array with hemisphere labels restored.}
#'     \item{nifti_remapped}{nifti object carrying \code{remapped_arr} in
#'       \code{@@.Data}.}
#'     \item{nifti_lr}{nifti object carrying \code{lr_arr} in \code{@@.Data}.}
#'   }
#' @export
align_atlas <- function(nifti_obj,
                        numeric_segments,
                        excluded_regions = c(
                          "Clear label",
                          "White matter",
                          "Ventricles",
                          "Nucleus of the stria medullaris",
                          "Peripeduncular nucleus"
                        ),
                        hemisphere_shift = 79L) {
  # --- Input validation ------------------------------------------------------
  if (!inherits(nifti_obj, "nifti")) {
    log_stop("[atlas_mapping] 'nifti_obj' must be a nifti object.")
  }
  if (!is.list(numeric_segments) || length(numeric_segments) == 0L) {
    log_stop("[atlas_mapping] 'numeric_segments' must be a non-empty named list.")
  }
  hemisphere_shift <- as.integer(hemisphere_shift)

  original_arr <- nifti_obj@.Data

  # --- Step 1: Collapse right-hemisphere codes -------------------------------
  log_msg("[atlas_mapping] Step 1/5: Collapsing right-hemisphere codes.", "DEBUG")
  collapsed <- collapse_hemisphere_array(original_arr)

  # --- Step 2: Mask voxels absent from the unified atlas --------------------
  log_msg("[atlas_mapping] Step 2/5: Masking unregistered voxels.", "DEBUG")
  all_codes <- unlist(numeric_segments, use.names = FALSE)
  collapsed <- mask_unregistered_voxels(collapsed, all_codes)

  # --- Step 3: Mask excluded regions ----------------------------------------
  log_msg("[atlas_mapping] Step 3/5: Masking excluded regions.", "DEBUG")
  for (region_name in excluded_regions) {
    if (!region_name %in% names(numeric_segments)) next
    collapsed <- mask_excluded_regions(collapsed, numeric_segments[[region_name]])
  }

  # --- Step 4: Remap to region indices (coarse-grain) -----------------------
  log_msg("[atlas_mapping] Step 4/5: Remapping voxels to region indices.", "DEBUG")
  remapped <- remap_to_region_indices(collapsed, numeric_segments)

  # --- Step 5: Restore hemisphere labels ------------------------------------
  log_msg("[atlas_mapping] Step 5/5: Restoring hemisphere labels.", "DEBUG")
  lr <- restore_hemisphere_labels(remapped, original_arr, hemisphere_shift)

  # --- Build nifti objects with spatial metadata preserved ------------------
  build_nifti <- function(template, data_arr) {
    out       <- template
    out@.Data <- data_arr
    out
  }

  list(
    remapped_arr   = remapped,
    lr_arr         = lr,
    nifti_remapped = build_nifti(nifti_obj, remapped),
    nifti_lr       = build_nifti(nifti_obj, lr)
  )
}
