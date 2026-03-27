# =============================================================================
# source/analysis/visualization.R
# Render brain-slice heatmaps for NIfTI-mapped connectivity metrics.
#
# Supports sequential (yellow → brown) and divergent (blue → white → red)
# colour palettes, automatic or user-supplied break sequences, and batched
# multi-rat rendering.
# =============================================================================

#' Generate a divergent or sequential colour palette.
#'
#' @param type  \code{"divergent"} or \code{"sequential"}.
#' @param n     Number of colour levels. Must be ≥ 2.
#' @param low   Low-end colour for sequential, or negative-end for divergent.
#'   Defaults to \code{"blue"}.
#' @param mid   Mid colour (divergent only). Defaults to \code{"white"}.
#' @param high  High-end colour. Defaults to \code{"red"}.
#'
#' @return  Character vector of \code{n} hex colour codes.
#' @export
make_palette <- function(type = c("divergent", "sequential"),
                         n    = 8L,
                         low  = "blue",
                         mid  = "white",
                         high = "red") {
  type <- match.arg(type)
  n    <- as.integer(n)
  if (n < 2L) {
    log_warn("[visualization] n < 2 in make_palette(); returning single-colour fallback.")
    return(if (type == "divergent") mid else high)
  }

  if (type == "divergent") {
    grDevices::colorRampPalette(c(low, mid, high))(n)
  } else {
    grDevices::colorRampPalette(c(low, high))(n)
  }
}

#' Discretize a numeric vector into equal-interval bins.
#'
#' @param vals    Numeric vector of values to bin.
#' @param breaks  Integer number of bins. Defaults to \code{8L}.
#'
#' @return  Factor with interval labels (output of \code{arules::discretize()}).
#' @export
discretize_equal <- function(vals, breaks = 8L) {
  if (!is.numeric(vals) || length(vals) == 0L) {
    log_stop("[visualization] 'vals' must be a non-empty numeric vector.")
  }
  arules::discretize(vals, method = "interval", breaks = as.integer(breaks))
}

#' Discretize a numeric vector with symmetric fixed breaks around zero.
#'
#' @param vals    Numeric vector.
#' @param n_half  Number of bins on each side of zero. Defaults to \code{8L}.
#'
#' @return  Factor with fixed-break labels.
#' @export
discretize_divergent <- function(vals, n_half = 8L) {
  if (!is.numeric(vals) || length(vals) == 0L) {
    log_stop("[visualization] 'vals' must be a non-empty numeric vector.")
  }
  n_half  <- as.integer(n_half)
  mins    <- min(vals, na.rm = TRUE)
  maxs    <- max(vals, na.rm = TRUE)
  neg_seq <- seq(mins, 0,    length.out = n_half + 1L)
  pos_seq <- seq(0,    maxs, length.out = n_half + 1L)[-1L]
  breaks  <- c(neg_seq, pos_seq)
  arules::discretize(vals, method = "fixed", breaks = breaks)
}

#' Assign hex colours to a factor of discretized values.
#'
#' @param disc_vals  Factor returned by one of the \code{discretize_*}
#'   functions.
#' @param palette    Character vector of hex colours; length must equal
#'   \code{nlevels(disc_vals)}.
#'
#' @return  Character vector of hex colour codes, same length as
#'   \code{disc_vals}.  Unmatched positions receive \code{"#00000000"}
#'   (fully transparent).
#' @export
assign_colors <- function(disc_vals, palette) {
  if (!is.factor(disc_vals)) {
    log_stop("[visualization] 'disc_vals' must be a factor.")
  }
  if (length(palette) < nlevels(disc_vals)) {
    log_warn(sprintf(
      "[visualization] palette has %d colours but disc_vals has %d levels.",
      length(palette), nlevels(disc_vals)
    ))
  }

  out  <- rep("#00000000", length(disc_vals))
  lvls <- levels(disc_vals)
  for (i in seq_along(lvls)) {
    idx      <- which(disc_vals == lvls[i])
    out[idx] <- palette[min(i, length(palette))]
  }
  out
}

#' Plot a single axial brain slice.
#'
#' @param melt_df     data.frame from \code{reshape2::melt(nifti@@.Data)};
#'   must contain columns \code{Var1}, \code{Var2}, \code{Var3}, \code{value}.
#' @param slice_idx   Integer z-slice index (value of \code{Var3}).
#' @param colors      Character vector of per-voxel hex colours (same nrow as
#'   \code{melt_df}).
#' @param disc_vals   Factor of discretized values (used for legend).
#' @param palette     Colour palette vector (used for legend).
#' @param show_legend Logical; draw a legend on this slice? Defaults to
#'   \code{FALSE}.
#'
#' @return  Invisibly \code{NULL} (side effect: produces a plot).
#' @export
plot_slice <- function(melt_df, slice_idx, colors, disc_vals,
                       palette, show_legend = FALSE) {
  mask <- melt_df$Var3 == slice_idx
  if (!any(mask)) return(invisible(NULL))

  graphics::plot(
    melt_df$Var1[mask],
    melt_df$Var2[mask],
    col  = colors[mask],
    xlab = "",
    ylab = "",
    pch  = 18,
    type = "p",
    lwd  = 1
  )

  if (show_legend) {
    graphics::legend(
      "topleft",
      legend = levels(disc_vals),
      pch    = 19,
      col    = palette,
      cex    = 0.7,
      bty    = "n"
    )
  }
  invisible(NULL)
}

#' Render a multi-slice heatmap for one NIfTI object and save as PNG.
#'
#' The function handles three cases:
#' \enumerate{
#'   \item Constant maps (all values are the same) — a single colour is used.
#'   \item User-supplied fixed breaks (\code{fixed_breaks} argument) — the
#'     provided break vector is passed directly to \code{arules::discretize()}.
#'   \item Automatic discretization — equal-interval (sequential) or
#'     symmetric-around-zero (divergent) bins are computed from the data.
#' }
#'
#' @param nifti_obj    A \code{nifti} object carrying scalar metric values.
#' @param plot_path    Full output PNG file path.
#' @param plot_type    \code{"sequential"} or \code{"divergent"}.
#' @param fixed_breaks Optional numeric vector of break boundaries. When
#'   supplied, overrides automatic discretization.
#' @param n_slices     Number of axial slices to render. Defaults to
#'   \code{16L}.
#' @param grid_rows    Number of subplot rows. Defaults to \code{4L}.
#' @param grid_cols    Number of subplot columns. Defaults to \code{4L}.
#' @param width_cm     PNG width in centimetres. Defaults to \code{30}.
#' @param height_cm    PNG height in centimetres. Defaults to \code{30}.
#' @param dpi          PNG resolution. Defaults to \code{600L}.
#' @param n_breaks     Number of colour bins for automatic discretization.
#'   Defaults to \code{8L} (sequential) or \code{16L} (divergent).
#'
#' @return  Invisibly \code{NULL} (side effect: writes a PNG file).
#' @export
render_brain_heatmap <- function(nifti_obj, plot_path,
                                 plot_type    = c("sequential", "divergent"),
                                 fixed_breaks = NULL,
                                 n_slices     = 16L,
                                 grid_rows    = 4L,
                                 grid_cols    = 4L,
                                 width_cm     = 30,
                                 height_cm    = 30,
                                 dpi          = 600L,
                                 n_breaks     = NULL) {
  plot_type <- match.arg(plot_type)

  if (!inherits(nifti_obj, "nifti")) {
    log_stop("[visualization] 'nifti_obj' must be a nifti object.")
  }
  if (!is.character(plot_path) || nchar(trimws(plot_path)) == 0L) {
    log_stop("[visualization] 'plot_path' must be a non-empty character string.")
  }

  ensure_dir(dirname(plot_path))

  # --- Melt and filter -------------------------------------------------------
  melt_df    <- reshape2::melt(nifti_obj@.Data)
  valid_mask <- is.finite(melt_df$value) & melt_df$value != 0
  melt_df    <- melt_df[valid_mask, ]

  if (nrow(melt_df) == 0L) {
    log_msg(sprintf("[visualization] Skipping empty map: %s", basename(plot_path)),
            "WARN")
    return(invisible(NULL))
  }

  # --- Constant check --------------------------------------------------------
  val_range   <- range(melt_df$value, na.rm = TRUE)
  is_constant <- (val_range[2L] - val_range[1L]) < 1e-10

  grDevices::png(plot_path,
                 width  = width_cm,
                 height = height_cm,
                 units  = "cm",
                 res    = as.integer(dpi))
  on.exit(grDevices::dev.off(), add = TRUE)
  graphics::par(mfrow = c(as.integer(grid_rows), as.integer(grid_cols)))

  # --- Discretization --------------------------------------------------------
  if (is_constant) {
    val_label <- sprintf("%.6f", mean(melt_df$value))
    disc      <- factor(rep(val_label, nrow(melt_df)))
    palette   <- if (plot_type == "sequential") "brown" else "white"

  } else if (!is.null(fixed_breaks)) {
    disc    <- arules::discretize(melt_df$value, method = "fixed",
                                  breaks = fixed_breaks)
    n_bins  <- nlevels(disc)
    palette <- make_palette(plot_type, n = n_bins, low = "yellow", high = "brown")

  } else if (plot_type == "sequential") {
    n_b     <- if (is.null(n_breaks)) 8L else as.integer(n_breaks)
    palette <- make_palette("sequential", n = n_b, low = "yellow", high = "brown")
    disc    <- discretize_equal(melt_df$value, breaks = n_b)

  } else {
    n_b     <- if (is.null(n_breaks)) 16L else as.integer(n_breaks)
    palette <- make_palette("divergent", n = n_b)
    disc    <- discretize_divergent(melt_df$value, n_half = n_b %/% 2L)
  }

  colors <- assign_colors(disc, palette)

  # --- Render slices ---------------------------------------------------------
  for (sl in seq_len(as.integer(n_slices))) {
    plot_slice(melt_df, sl, colors, disc, palette,
               show_legend = (sl == 1L))
  }

  log_msg(sprintf("[visualization] Saved: %s", plot_path), "DEBUG")
  invisible(NULL)
}

#' Batch-render heatmaps for all entries in a mapped-NIfTI list.
#'
#' Iterates over every element of \code{nifti_list} and calls
#' \code{render_brain_heatmap()}.  If \code{breaks_list} is supplied, the
#' corresponding entry (matched by position) is forwarded as
#' \code{fixed_breaks}.
#'
#' @param nifti_list  Named list of mapped nifti objects.
#' @param output_dir  Base output directory; subdirectories per rat are created
#'   automatically.
#' @param ratnames    Character vector of rat names (used for subdirectory
#'   routing).
#' @param prefix      Filename prefix. Defaults to \code{"metric"}.
#' @param plot_type   \code{"sequential"} or \code{"divergent"}.
#' @param breaks_list Optional named list of numeric break vectors, one entry
#'   per element of \code{nifti_list} (matched by position).
#' @param ...         Additional arguments forwarded to
#'   \code{render_brain_heatmap()}.
#'
#' @return  Invisibly \code{NULL} (side effect: writes PNG files).
#' @export
batch_render_heatmaps <- function(nifti_list,
                                  output_dir,
                                  ratnames,
                                  prefix      = "metric",
                                  plot_type   = "sequential",
                                  breaks_list = NULL,
                                  ...) {
  if (!is.list(nifti_list) || length(nifti_list) == 0L) {
    log_stop("[visualization] 'nifti_list' must be a non-empty list.")
  }
  if (length(ratnames) == 0L) {
    log_stop("[visualization] 'ratnames' must be a non-empty character vector.")
  }

  n_rats     <- length(ratnames)
  list_names <- names(nifti_list)

  for (r in seq_along(nifti_list)) {
    ratname <- ratnames[(r - 1L) %% n_rats + 1L]

    current_fixed_breaks <- if (!is.null(breaks_list)) {
      breaks_list[[names(breaks_list)[r]]]
    } else {
      NULL
    }

    metric_name <- list_names[r]
    plot_path   <- file.path(output_dir, ratname,
                             sprintf("%s_%s.png", prefix, metric_name))

    log_msg(sprintf("[visualization] Rendering %s (fixed breaks: %s)",
                    plot_path, !is.null(current_fixed_breaks)), "INFO")

    render_brain_heatmap(
      nifti_obj    = nifti_list[[r]],
      plot_path    = plot_path,
      plot_type    = plot_type,
      fixed_breaks = current_fixed_breaks,
      ...
    )
  }

  invisible(NULL)
}

#' Expand a named break-range list to per-rat entries.
#'
#' Each variable's break vector is replicated \code{reps} times, with the
#' replicas named \code{"<var>_01"}, \code{"<var>_02"}, …,
#' \code{"<var>_<reps>"}.
#'
#' @param input_list  Named list of numeric break vectors.
#' @param reps        Number of replicates (typically the number of rats).
#'   Defaults to \code{18L}.
#'
#' @return  Flat named list of length \code{length(input_list) * reps}.
#' @export
expand_my_ranges <- function(input_list, reps = 18L) {
  if (!is.list(input_list) || length(input_list) == 0L) {
    log_stop("[visualization] 'input_list' must be a non-empty named list.")
  }
  reps     <- as.integer(reps)
  suffixes <- sprintf("%02d", seq_len(reps))

  expanded_list <- lapply(names(input_list), function(var_name) {
    new_names <- paste0(var_name, "_", suffixes)
    setNames(rep(list(input_list[[var_name]]), reps), new_names)
  })

  do.call(c, expanded_list)
}

#' Render a comparison heatmap for 8 rats and 4 specific slices.
#'
#' Creates a 4x8 grid where rows represent specific slice indices (1, 6, 11, 16)
#' and columns represent different rats.
#'
#' @param nifti_list    A list of exactly 8 \code{nifti} objects.
#' @param rat_labels    Character vector of 8 labels.
#' @param plot_path     Full output PNG file path.
#' @param fixed_breaks  numeric vectors of break boundaries.
#' @param plot_type     \code{"sequential"} or \code{"divergent"}.
#' @param slice_indices Numeric vector of 4 z-slices. Defaults to \code{c(1, 6, 11, 16)}.
#' @param width_cm      PNG width in centimetres. Defaults to \code{60} (increased for 8 cols).
#' @param height_cm     PNG height in centimetres. Defaults to \code{30}.
#' @param dpi           PNG resolution. Defaults to \code{600L}.
#' @param n_breaks      Number of colour bins. Defaults to \code{8L}.
#'
#' @return              Invisibly \code{NULL} (side effect: writes a PNG file).
#' @export
render_multi_rat_heatmap <- function(nifti_list,
                                     rat_labels,
                                     plot_path,
                                     fixed_breaks,
                                     plot_type     = c("sequential", "divergent"),
                                     slice_indices = c(1, 6, 11, 16),
                                     width_cm      = 60, 
                                     height_cm     = 30,
                                     dpi           = 600L,
                                     n_breaks      = 8L) {
  
  plot_type <- match.arg(plot_type)
  
  # Validación actualizada a 8
  if (length(nifti_list) != 8L || length(rat_labels) != 8L) {
    log_stop("[visualization] This function requires exactly 8 NIfTI objects and 8 labels.")
  }
  
  ensure_dir(dirname(plot_path))
  
  grDevices::png(plot_path,
                 width  = width_cm,
                 height = height_cm,
                 units  = "cm",
                 res    = as.integer(dpi))
  on.exit(grDevices::dev.off(), add = TRUE)
  
  # Ajuste de cuadrícula: 4 filas (slices) x 8 columnas (ratas)
  graphics::par(mfrow = c(4, 8), mar = c(2, 2, 3, 1))
  
  for (sl in slice_indices) {
    for (i in seq_along(nifti_list)) {
      
      # 1. Prepare Data
      nifti_obj  <- nifti_list[[i]]
      melt_df    <- reshape2::melt(nifti_obj@.Data)
      valid_mask <- is.finite(melt_df$value) & melt_df$value != 0
      melt_df    <- melt_df[valid_mask, ]
      
      # 2. Discretization
      if (plot_type == "sequential") {
        disc    <- arules::discretize(melt_df$value, method = "fixed", breaks = fixed_breaks[[i]])
        n_bins  <- nlevels(disc)
        palette <- make_palette("sequential", n = n_bins, low = "yellow", high = "brown")
      } else {
        palette <- make_palette("divergent", n = n_breaks)
        disc    <- discretize_divergent(melt_df$value, n_half = n_breaks %/% 2L)
      }
      
      colors <- assign_colors(disc, palette)
      
      # 3. Plot slice
      plot_slice(melt_df, sl, colors, disc, palette, 
                 show_legend = (sl == slice_indices[1] && i == 1))
      
      # Headers
      if (sl == slice_indices[1]) {
        graphics::title(main = rat_labels[i])
      }
      
      if (i == 1) {
        graphics::mtext(paste("Slice", sl), side = 2, line = 0.5, cex = 0.8, font = 2)
      }
    }
  }
  
  log_msg(sprintf("[visualization] Multi-rat comparison saved: %s", plot_path), "DEBUG")
  invisible(NULL)
}

#' Batch-render multi-rat comparison heatmaps for all metrics.
#'
#' @param nifti_list    Named list of mapped nifti objects.
#' @param output_dir    Base directory for saving comparison plots.
#' @param rat_indices   Integer vector of 8 indices to compare. Defaults to \code{1:8}.
#' @param prefix        Filename prefix for the comparison.
#' @param breaks_list   Named list of numeric break vectors.
#' @param ...           Additional arguments forwarded to \code{render_multi_rat_heatmap()}.
#'
#' @export
batch_render_multi_rat_comparisons <- function(nifti_list,
                                               output_dir,
                                               rat_indices = 1:8, 
                                               prefix      = "comparison",
                                               breaks_list,
                                               ...) {
  if (!is.list(nifti_list) || length(nifti_list) == 0L) {
    log_stop("[visualization] 'nifti_list' must be a non-empty list.")
  }

  ensure_dir(output_dir)

  all_names    <- names(nifti_list)
  metric_names <- unique(gsub(".*_", "", all_names))
  all_names_breaks <- names(breaks_list)

  for (m in metric_names) {
    metric_subset_indices <- grep(paste0("_", m, "$"), all_names)
    metric_subset         <- nifti_list[metric_subset_indices]

    breaks_subset_indices <- grep(paste0("^", m, "_"), all_names_breaks)
    breaks_subset         <- breaks_list[breaks_subset_indices]
    
    # Validación de cantidad de ratas disponibles
    if (max(rat_indices) > length(metric_subset)) {
      log_warn(sprintf("[visualization] Metric '%s' has only %d rats; skipping 8-rat comparison.", 
                       m, length(metric_subset)))
      next
    }
    
    # Seleccionar exactamente 8
    target_niftis <- metric_subset[rat_indices]
    target_labels <- names(target_niftis)
    target_breaks <- breaks_subset[rat_indices]
    
    plot_path <- file.path(output_dir, sprintf("%s_%s_multi_rat_8.png", prefix, m))
    
    log_msg(sprintf("[visualization] Rendering 8-rat comparison for metric: %s", m), "INFO")
    
    render_multi_rat_heatmap(
      nifti_list   = target_niftis,
      rat_labels   = target_labels,
      plot_path    = plot_path,
      fixed_breaks = target_breaks,
      ...
    )
  }

  invisible(NULL)
}
