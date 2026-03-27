# =============================================================================
# source/analysis/graph_metrics.R
# Compute degree, weighted strength, inter-group differences, and region
# expansions.  Map scalar per-region vectors back to 3-D NIfTI space for
# downstream visualisation.
# =============================================================================

#' Compute unweighted degree for a list of igraph objects.
#'
#' @param graphs  Named list of igraph objects.
#'
#' @return  Named list of integer degree vectors (one per graph).
#' @export
compute_degree <- function(graphs) {
  if (!is.list(graphs) || length(graphs) == 0L) {
    log_stop("[graph_metrics] 'graphs' must be a non-empty list.")
  }
  lapply(graphs, igraph::degree)
}

#' Compute weighted strength for a list of igraph objects.
#'
#' Strength is the sum of edge weights incident on each vertex.
#'
#' @param graphs  Named list of weighted igraph objects.
#'
#' @return  Named list of numeric strength vectors.
#' @export
compute_strength <- function(graphs) {
  if (!is.list(graphs) || length(graphs) == 0L) {
    log_stop("[graph_metrics] 'graphs' must be a non-empty list.")
  }
  lapply(graphs, igraph::strength)
}

#' Compute pairwise differences between t1 and t2 metrics for each rat.
#'
#' For each rat in \code{ratnames}, the function looks up the corresponding
#' t1 and t2 entries in \code{metric_list} by matching
#' \code{"_<rat><suffix_t1>"} and \code{"_<rat><suffix_t2>"} at the end of
#' each list name, then returns t1 − t2.
#'
#' @param metric_list  Named list of per-rat metric vectors.
#' @param ratnames     Character vector of rat name strings.
#' @param suffix_t1    Exact suffix identifying t1 entries (e.g. \code{"_avg_wt1"}).
#' @param suffix_t2    Exact suffix identifying t2 entries (e.g. \code{"_avg_wt2"}).
#' @param out_suffix   Suffix appended to the rat name in output list names.
#' @param threshold    Filter threshold string; used in output name construction.
#'   Defaults to \code{"0.0"}.
#'
#' @return  Named list of numeric difference vectors (one per rat).
#' @export
compute_pairwise_diff <- function(metric_list, ratnames,
                                  suffix_t1, suffix_t2,
                                  out_suffix,
                                  threshold = "0.0") {
  if (!is.list(metric_list) || length(metric_list) == 0L) {
    log_stop("[graph_metrics] 'metric_list' must be a non-empty named list.")
  }
  if (length(ratnames) == 0L) {
    log_stop("[graph_metrics] 'ratnames' must be a non-empty character vector.")
  }

  diffs <- lapply(ratnames, function(rn) {
    pat_t1 <- paste0("_", rn, suffix_t1, "$")
    pat_t2 <- paste0("_", rn, suffix_t2, "$")

    idx_t1 <- grep(pat_t1, names(metric_list))
    idx_t2 <- grep(pat_t2, names(metric_list))

    if (length(idx_t1) != 1L || length(idx_t2) != 1L) {
      log_stop(sprintf(
        "[graph_metrics] Expected exactly 1 match for '%s' (got %d) and '%s' (got %d).",
        pat_t1, length(idx_t1), pat_t2, length(idx_t2)
      ))
    }

    metric_list[[idx_t1]] - metric_list[[idx_t2]]
  })

  names(diffs) <- sprintf("th-%s_%s_%s", threshold, ratnames, out_suffix)
  diffs
}

#' Compute normalised pairwise differences (divided by element-wise maximum).
#'
#' Normalisation: (t1 − t2) / max(t1, t2).  Elements where both t1 and t2
#' are zero are set to \code{NA}.
#'
#' @inheritParams compute_pairwise_diff
#'
#' @return  Named list of normalised difference vectors; \code{NA} where the
#'   maximum is zero.
#' @export
compute_pairwise_diff_norm <- function(metric_list, ratnames,
                                       suffix_t1, suffix_t2,
                                       out_suffix,
                                       threshold = "0.0") {
  if (!is.list(metric_list) || length(metric_list) == 0L) {
    log_stop("[graph_metrics] 'metric_list' must be a non-empty named list.")
  }

  diffs <- lapply(ratnames, function(rn) {
    pat_t1 <- paste0("_", rn, suffix_t1, "$")
    pat_t2 <- paste0("_", rn, suffix_t2, "$")

    idx_t1 <- grep(pat_t1, names(metric_list))
    idx_t2 <- grep(pat_t2, names(metric_list))

    if (length(idx_t1) != 1L || length(idx_t2) != 1L) {
      log_stop(sprintf(
        "[graph_metrics] (norm) Expected exactly 1 match for '%s' (got %d) and '%s' (got %d).",
        pat_t1, length(idx_t1), pat_t2, length(idx_t2)
      ))
    }

    v1  <- metric_list[[idx_t1]]
    v2  <- metric_list[[idx_t2]]
    mx  <- pmax(v1, v2)
    out <- (v1 - v2) / mx
    out[mx == 0] <- NA
    out
  })

  names(diffs) <- sprintf("th-%s_%s_%s", threshold, ratnames, out_suffix)
  diffs
}

#' Expand a per-kept-region metric vector back to the full region count.
#'
#' Many metrics are computed only on kept regions (excluded regions removed).
#' This function inserts those values at their original positions in a
#' zero-filled vector of length \code{n_regions}.
#'
#' @param metric_list  Named list of reduced metric vectors
#'   (length == number of kept regions).
#' @param keep_idx     Integer vector of indices corresponding to kept regions.
#' @param n_regions    Total number of regions (both hemispheres). Defaults to
#'   \code{158L}.
#'
#' @return  Named list of full-length numeric vectors (\code{0} at excluded
#'   positions).
#' @export
expand_to_full_regions <- function(metric_list, keep_idx, n_regions = 158L) {
  n_regions <- as.integer(n_regions)
  if (n_regions < 1L) {
    log_stop("[graph_metrics] 'n_regions' must be a positive integer.")
  }
  if (length(keep_idx) == 0L) {
    log_stop("[graph_metrics] 'keep_idx' must be a non-empty integer vector.")
  }
  if (max(keep_idx) > n_regions) {
    log_stop(sprintf(
      "[graph_metrics] 'keep_idx' contains index %d which exceeds 'n_regions' (%d).",
      max(keep_idx), n_regions
    ))
  }

  lapply(metric_list, function(vec) {
    if (length(vec) != length(keep_idx)) {
      log_warn(sprintf(
        "[graph_metrics] Vector length (%d) does not match keep_idx length (%d).",
        length(vec), length(keep_idx)
      ))
    }
    full_vec            <- numeric(n_regions)
    full_vec[keep_idx]  <- vec
    full_vec
  })
}

#' Compute element-wise mean connectivity from strength and degree.
#'
#' Mean weight per connection = strength / degree.
#' Elements with degree == 0 are set to \code{NA}.
#'
#' @param strength_list  Named list of strength vectors.
#' @param degree_list    Named list of degree vectors (same names and order).
#'
#' @return  Named list of mean-weight vectors.
#' @export
compute_mean_from_strength <- function(strength_list, degree_list) {
  if (!is.list(strength_list) || !is.list(degree_list)) {
    log_stop("[graph_metrics] Both 'strength_list' and 'degree_list' must be lists.")
  }
  if (length(strength_list) != length(degree_list)) {
    log_stop(sprintf(
      "[graph_metrics] List length mismatch: strength (%d) vs degree (%d).",
      length(strength_list), length(degree_list)
    ))
  }

  mapply(function(str, deg) {
    out           <- str / deg
    out[deg == 0] <- NA
    out
  }, strength_list, degree_list, SIMPLIFY = FALSE)
}

#' Map a scalar per-region vector onto a 3-D NIfTI atlas.
#'
#' For each unique integer label \emph{i} present in \code{atlas_lr@.Data},
#' every voxel labelled \emph{i} is assigned \code{region_vec[i]}.
#'
#' @param atlas_lr   nifti object with integer region labels (left/right
#'   hemisphere codes restored).
#' @param region_vec Numeric vector; index \emph{i} maps to the value for
#'   region \emph{i}.
#'
#' @return  nifti object with scalar metric values in \code{@@.Data}.
#' @export
map_metric_to_nifti <- function(atlas_lr, region_vec) {
  if (!inherits(atlas_lr, "nifti")) {
    log_stop("[graph_metrics] 'atlas_lr' must be a nifti object.")
  }
  if (!is.numeric(region_vec) || length(region_vec) == 0L) {
    log_stop("[graph_metrics] 'region_vec' must be a non-empty numeric vector.")
  }

  out    <- atlas_lr
  labels <- as.integer(levels(factor(atlas_lr@.Data)))

  for (lbl in labels) {
    if (lbl < 1L || lbl > length(region_vec)) {
      log_warn(sprintf("[graph_metrics] Label %d is out of range for region_vec (len %d).",
                       lbl, length(region_vec)))
      next
    }
    out@.Data[atlas_lr@.Data == lbl] <- region_vec[lbl]
  }
  out
}

#' Apply \code{map_metric_to_nifti()} across parallel lists of atlases and metrics.
#'
#' @param atlas_lr_list  Named list of nifti objects (one per rat, or recycled).
#' @param metric_list    Named list of per-region vectors (same length as
#'   \code{atlas_lr_list}).
#'
#' @return  Named list of mapped nifti objects; names are taken from
#'   \code{metric_list}.
#' @export
map_metrics_to_atlas_list <- function(atlas_lr_list, metric_list) {
  if ( length(metric_list) %% length(atlas_lr_list) > 0 ) {
    log_stop(sprintf(
      "[graph_metrics] Length mismatch: atlas_lr_list (%d) vs metric_list (%d).",
      length(atlas_lr_list), length(metric_list)
    ))
  }

  result <- mapply(
    function(atlas, vec) map_metric_to_nifti(atlas, vec),
    atlas_lr_list, metric_list,
    SIMPLIFY = FALSE
  )
  names(result) <- names(metric_list)
  result
}
