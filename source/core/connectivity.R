# =============================================================================
# source/core/connectivity.R
# Load structural connectivity matrices, derive secondary matrices
# (mean velocity, Joanna tau, weighted streamlines), remove excluded regions,
# and build igraph objects for graph-metric computation.
# =============================================================================

#' Build the canonical rat-name strings used throughout the study.
#'
#' The original study skips rat ID 11 (IDs 1–10 → R01–R10,
#' IDs 11–18 → R12–R19).
#'
#' @param n_rats  Integer number of rats. Defaults to \code{18L}.
#'
#' @return  Character vector of rat-name strings (e.g. \code{"R01"}, …,
#'   \code{"R19"}).
#' @export
build_rat_names <- function(n_rats = 18L) {
  n_rats <- as.integer(n_rats)
  if (is.na(n_rats) || n_rats < 1L) {
    log_stop("[connectivity] 'n_rats' must be a positive integer.")
  }

  sapply(seq_len(n_rats), function(rat) {
    if      (rat < 10L)  sprintf("R0%d", rat)
    else if (rat == 10L) sprintf("R%d",  rat)
    else                 sprintf("R%d",  rat + 1L)
  })
}

#' Load all connectivity matrices for a given modality.
#'
#' Reads the four matrix types (\code{w}, \code{v}, \code{d}, \code{tau}) for
#' every rat in \code{ratnames} and returns them as a nested named list.
#'
#' @param base_dir   Base connectivity data directory (passed through to
#'   \code{build_matrix_path()}).
#' @param ratnames   Character vector of rat names from \code{build_rat_names()}.
#' @param modality   \code{"t1"} or \code{"t2"}.
#' @param threshold  Filter threshold string. Defaults to \code{"0.0"}.
#'
#' @return  Named list with elements \code{w}, \code{v}, \code{d}, \code{tau};
#'   each element is itself a named list of numeric matrices (one per rat).
#' @export
load_modality_matrices <- function(base_dir, ratnames, modality,
                                   threshold = "0.0") {
  if (!dir.exists(base_dir)) {
    log_stop(sprintf("[connectivity] base_dir does not exist: '%s'", base_dir))
  }
  if (!modality %in% c("t1", "t2")) {
    log_stop(sprintf("[connectivity] 'modality' must be 't1' or 't2', got '%s'.",
                     modality))
  }
  if (length(ratnames) == 0L) {
    log_stop("[connectivity] 'ratnames' must be a non-empty character vector.")
  }

  matrix_types <- c(w = "w", v = "v", d = "d", tau = "tau")

  lapply(matrix_types, function(mat_type) {
    mats <- lapply(ratnames, function(rn) {
      path <- build_matrix_path(base_dir, modality, rn, mat_type, threshold)
      log_msg(sprintf("[connectivity] Reading matrix: %s", path), "DEBUG")
      read_connectivity_matrix(path)
    })
    suffix <- sprintf("th-%s_%%s_%s%s", threshold, mat_type, modality)
    names(mats) <- sprintf(suffix, ratnames)
    mats
  })
}

#' Compute the element-wise mean matrix across all subjects.
#'
#' @param modality_mats  Named list (\code{w}, \code{v}, \code{d}, \code{tau})
#'   where each element is a named list of per-rat matrices.
#'
#' @return  Named list with the same structure but each element containing a
#'   single averaged numeric matrix.
#' @export
average_modality_matrices <- function(modality_mats) {
  if (!is.list(modality_mats) || length(modality_mats) == 0L) {
    log_stop("[connectivity] 'modality_mats' must be a non-empty list.")
  }

  lapply(modality_mats, function(rat_list) {
    if (length(rat_list) == 0L) {
      log_warn("[connectivity] Empty rat list encountered during averaging.")
      return(NULL)
    }
    Reduce("+", rat_list) / length(rat_list)
  })
}

#' Replicate averaged matrices under the original per-rat naming convention.
#'
#' After averaging, this function creates a list that mirrors the structure
#' returned by \code{load_modality_matrices()}, with each rat's entry
#' replaced by the group average.  Rat names are suffixed with \code{"_avg"}.
#'
#' @param avg_mats   Named list of averaged matrices (\code{w}, \code{v},
#'   \code{d}, \code{tau}).
#' @param ratnames   Character vector of original rat names.
#' @param threshold  Threshold string used for name construction.
#' @param modality   Modality string (\code{"t1"} or \code{"t2"}).
#'
#' @return  Named list (\code{w}, \code{v}, \code{d}, \code{tau}), each a
#'   named list of replicated average matrices (one entry per rat).
#' @export
replicate_average_with_names <- function(avg_mats, ratnames,
                                         threshold, modality) {
  if (!is.list(avg_mats) || length(avg_mats) == 0L) {
    log_stop("[connectivity] 'avg_mats' must be a non-empty list.")
  }
  if (length(ratnames) == 0L) {
    log_stop("[connectivity] 'ratnames' must be a non-empty character vector.")
  }

  keys <- c("w", "v", "d", "tau")

  setNames(lapply(keys, function(mat_type) {
    idx <- grep(paste0("\\b", mat_type, "\\b"), names(avg_mats))
    if (length(idx) == 0L) {
      log_stop(sprintf("[connectivity] Key '%s' not found in avg_mats.", mat_type))
    }
    mat <- avg_mats[[idx]]

    ratnames_avg <- paste0(ratnames, "_avg")
    suffix       <- sprintf("th-%s_%%s_%s%s", threshold, mat_type, modality)
    rep_list     <- replicate(length(ratnames), mat, simplify = FALSE)
    names(rep_list) <- sprintf(suffix, ratnames_avg)
    rep_list
  }), keys)
}

#' Compute mean-velocity matrices à la Joanna.
#'
#' For each velocity matrix, all non-zero entries are replaced by the scalar
#' mean of those non-zero entries.
#'
#' @param v_mats    Named list of velocity matrices.
#' @param ratnames  Character vector; used to construct output names.
#' @param modality  \code{"t1"} or \code{"t2"}.
#' @param threshold Filter threshold string. Defaults to \code{"0.0"}.
#'
#' @return  Named list of modified velocity matrices.
#' @export
compute_mean_velocity <- function(v_mats, ratnames, modality,
                                  threshold = "0.0") {
  if (!is.list(v_mats) || length(v_mats) == 0L) {
    log_stop("[connectivity] 'v_mats' must be a non-empty list.")
  }
  if (length(v_mats) != length(ratnames)) {
    log_stop(sprintf(
      "[connectivity] Length mismatch: v_mats (%d) vs ratnames (%d).",
      length(v_mats), length(ratnames)
    ))
  }

  result <- lapply(v_mats, function(mat) {
    out          <- mat
    nonzero      <- mat != 0 & !is.na(mat)
    nonzero_vals <- mat[nonzero]
    if (length(nonzero_vals) == 0L) return(out)
    out[nonzero] <- mean(nonzero_vals, na.rm = TRUE)
    out
  })
  names(result) <- sprintf("th-%s_%s_vj%s", threshold, ratnames, modality)
  result
}

#' Compute tau matrices à la Joanna: distance / velocity (Joana) element-wise.
#'
#' Only non-NA, non-zero velocity entries are used; all other entries remain
#' unchanged (typically 0 or NA).
#'
#' @param v_mats    Named list of velocity matrices (output of
#'   \code{compute_mean_velocity()}).
#' @param d_mats    Named list of distance matrices in the same order.
#' @param ratnames  Character vector.
#' @param modality  Modality string.
#' @param threshold Filter threshold string. Defaults to \code{"0.0"}.
#'
#' @return  Named list of tau matrices.
#' @export
compute_joanna_tau <- function(v_mats, d_mats, ratnames, modality,
                               threshold = "0.0") {
  if (length(v_mats) != length(d_mats)) {
    log_stop(sprintf(
      "[connectivity] Length mismatch: v_mats (%d) vs d_mats (%d).",
      length(v_mats), length(d_mats)
    ))
  }
  if (length(v_mats) != length(ratnames)) {
    log_stop(sprintf(
      "[connectivity] Length mismatch: v_mats (%d) vs ratnames (%d).",
      length(v_mats), length(ratnames)
    ))
  }

  result <- mapply(function(v_mat, d_mat) {
    out  <- v_mat
    mask <- !is.na(v_mat) & v_mat != 0
    out[mask] <- d_mat[mask] / v_mat[mask]
    out
  }, v_mats, d_mats, SIMPLIFY = FALSE)

  names(result) <- sprintf("th-%s_%s_tauj%s", threshold, ratnames, modality)
  result
}

#' Weight streamline matrices by the inverse of tau (w / tau).
#'
#' @param w_mats    Named list of streamline (weight) matrices.
#' @param tau_mats  Named list of tau matrices (same order as \code{w_mats}).
#' @param ratnames  Character vector.
#' @param label     Short label appended to output names
#'   (e.g. \code{"wt1pesotaut1"}).
#' @param threshold Filter threshold string. Defaults to \code{"0.0"}.
#'
#' @return  Named list of weighted matrices.
#' @export
weight_by_inverse_tau <- function(w_mats, tau_mats, ratnames, label,
                                  threshold = "0.0") {
  if (length(w_mats) != length(tau_mats)) {
    log_stop(sprintf(
      "[connectivity] Length mismatch: w_mats (%d) vs tau_mats (%d).",
      length(w_mats), length(tau_mats)
    ))
  }

  result <- mapply(function(w_mat, tau_mat) {
    out  <- w_mat
    mask <- !is.na(w_mat) & w_mat != 0
    out[mask] <- w_mat[mask] / tau_mat[mask]
    out
  }, w_mats, tau_mats, SIMPLIFY = FALSE)

  names(result) <- sprintf("th-%s_%s_%s", threshold, ratnames, label)
  result
}

#' Identify indices of excluded and kept regions.
#'
#' @param region_names   Character vector of all region names (both
#'   hemispheres concatenated).
#' @param excluded_names Character vector of region names to remove.
#'
#' @return  A list with two integer vectors:
#'   \describe{
#'     \item{remove}{Indices of regions to exclude.}
#'     \item{keep}{Indices of regions to retain.}
#'   }
#' @export
get_region_indices <- function(region_names,
                               excluded_names = c(
                                 "Clear label",
                                 "White matter",
                                 "Ventricles",
                                 "Nucleus of the stria medullaris",
                                 "Peripeduncular nucleus"
                               )) {
  if (length(region_names) == 0L) {
    log_stop("[connectivity] 'region_names' must be a non-empty character vector.")
  }

  remove_idx <- which(region_names %in% excluded_names)
  keep_idx   <- which(!region_names %in% excluded_names)

  log_msg(sprintf("[connectivity] Excluding %d regions; keeping %d.",
                  length(remove_idx), length(keep_idx)), "DEBUG")

  list(remove = remove_idx, keep = keep_idx)
}

#' Remove excluded regions from a connectivity matrix and replace NA with 0.
#'
#' @param mat        Square numeric matrix.
#' @param remove_idx Integer vector of row/column indices to remove.
#'
#' @return  Filtered numeric matrix with \code{NA} replaced by \code{0}.
#' @export
filter_matrix <- function(mat, remove_idx) {
  if (!is.matrix(mat)) {
    log_stop("[connectivity] 'mat' must be a matrix.")
  }
  if (nrow(mat) != ncol(mat)) {
    log_stop(sprintf("[connectivity] 'mat' must be square (%dx%d given).",
                     nrow(mat), ncol(mat)))
  }
  if (any(remove_idx > nrow(mat))) {
    log_stop("[connectivity] Some indices in 'remove_idx' exceed matrix dimensions.")
  }

  filtered <- mat[-remove_idx, -remove_idx]
  filtered[is.na(filtered)] <- 0
  filtered
}

#' Build an unweighted igraph from an adjacency matrix.
#'
#' Non-zero entries are converted to 1 (edge present); zeros and NA are
#' treated as no edge.
#'
#' @param mat  Numeric adjacency matrix.
#'
#' @return  igraph object (unweighted, directed by default of
#'   \code{graph_from_adjacency_matrix()}).
#' @export
build_unweighted_graph <- function(mat) {
  if (!is.matrix(mat)) {
    log_stop("[connectivity] 'mat' must be a matrix.")
  }
  adj          <- mat
  adj[abs(mat) > 0] <- 1
  adj[is.na(mat)]   <- 0
  igraph::graph_from_adjacency_matrix(adj, weighted = NULL)
}

#' Build a weighted igraph from a numeric matrix.
#'
#' @param mat  Numeric matrix of edge weights.
#'
#' @return  igraph object with edge-weight attribute.
#' @export
build_weighted_graph <- function(mat) {
  if (!is.matrix(mat)) {
    log_stop("[connectivity] 'mat' must be a matrix.")
  }
  igraph::graph_from_adjacency_matrix(mat, weighted = TRUE)
}
