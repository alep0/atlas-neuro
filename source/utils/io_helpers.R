# =============================================================================
# source/utils/io_helpers.R
# File I/O helpers: atlas text files, NIfTI images, connectivity matrices.
#
# All functions perform existence checks, validate parsed content, and emit
# structured log messages so that failures can be diagnosed from the log file.
# =============================================================================

#' Parse the unified atlas code-list file.
#'
#' Each region block in the file is separated by \code{"\\tx\\t"} (tab-x-tab).
#' The function splits on this delimiter, converts each segment to a numeric
#' vector, and discards empty segments.
#'
#' @param file_path  Path to the atlas list text file.
#'
#' @return A named numeric list; one element per brain region.  Names are
#'   \code{NULL} at this stage — call \code{read_region_names()} and assign
#'   them manually.
#'
#' @export
parse_atlas_list <- function(file_path) {
  if (!is.character(file_path) || nchar(trimws(file_path)) == 0L) {
    log_stop("[io_helpers] 'file_path' must be a non-empty character string.")
  }
  if (!file.exists(file_path)) {
    log_stop(sprintf("[io_helpers] Atlas list file not found: '%s'", file_path))
  }

  log_msg(sprintf("[io_helpers] Parsing atlas list: %s", file_path), "DEBUG")

  raw      <- tryCatch(
    readLines(file_path, warn = FALSE),
    error = function(e) {
      log_stop(sprintf("[io_helpers] Failed to read '%s': %s",
                       file_path, conditionMessage(e)))
    }
  )

  combined <- paste(raw, collapse = " ")
  segments <- unlist(strsplit(combined, "\\tx\\t"))
  segments <- trimws(segments)

  numeric_segments <- lapply(segments, function(seg) {
    vals <- suppressWarnings(as.numeric(unlist(strsplit(seg, "\\t"))))
    stats::na.omit(vals)
  })

  result <- Filter(function(x) length(x) > 0L, numeric_segments)

  if (length(result) == 0L) {
    log_stop(sprintf("[io_helpers] No valid segments found in atlas list: '%s'",
                     file_path))
  }

  log_msg(sprintf("[io_helpers] Parsed %d atlas regions.", length(result)), "INFO")
  result
}

#' Read brain region names from a plain-text file (one name per line).
#'
#' @param file_path  Path to the names file.
#'
#' @return Character vector of region names; one element per line.
#' @export
read_region_names <- function(file_path) {
  if (!is.character(file_path) || nchar(trimws(file_path)) == 0L) {
    log_stop("[io_helpers] 'file_path' must be a non-empty character string.")
  }
  if (!file.exists(file_path)) {
    log_stop(sprintf("[io_helpers] Region names file not found: '%s'", file_path))
  }

  names_vec <- tryCatch(
    readLines(file_path, warn = FALSE),
    error = function(e) {
      log_stop(sprintf("[io_helpers] Failed to read region names from '%s': %s",
                       file_path, conditionMessage(e)))
    }
  )

  names_vec <- names_vec[nchar(trimws(names_vec)) > 0L]

  if (length(names_vec) == 0L) {
    log_stop(sprintf("[io_helpers] Region names file is empty: '%s'", file_path))
  }

  log_msg(sprintf("[io_helpers] Loaded %d region names.", length(names_vec)), "DEBUG")
  names_vec
}

#' Load all NIfTI atlases from a directory.
#'
#' Reads every \code{.nii.gz} file in \code{dir_path} using
#' \code{neurobase::readnii()} and returns a named list of nifti objects.
#'
#' @param dir_path   Directory containing \code{.nii.gz} files.
#' @param strip_ext  Extension to strip from filenames when naming list elements.
#'   Defaults to \code{".nii.gz"}.
#'
#' @return Named list of \code{nifti} objects; names are bare filenames
#'   (extension removed).
#' @export
load_nifti_atlases <- function(dir_path, strip_ext = ".nii.gz") {
  if (!is.character(dir_path) || nchar(trimws(dir_path)) == 0L) {
    log_stop("[io_helpers] 'dir_path' must be a non-empty character string.")
  }
  if (!dir.exists(dir_path)) {
    log_stop(sprintf("[io_helpers] Atlas NIfTI directory not found: '%s'", dir_path))
  }

  files <- list.files(dir_path, full.names = TRUE, pattern = "\\.nii\\.gz$")
  if (length(files) == 0L) {
    log_stop(sprintf("[io_helpers] No .nii.gz files found in: '%s'", dir_path))
  }

  log_msg(sprintf("[io_helpers] Loading %d NIfTI atlases from '%s' ...",
                  length(files), dir_path), "INFO")

  nms   <- gsub(strip_ext, "", basename(files), fixed = TRUE)
  atlas <- lapply(seq_along(files), function(i) {
    tryCatch(
      neurobase::readnii(files[[i]]),
      error = function(e) {
        log_stop(sprintf("[io_helpers] Failed to read NIfTI '%s': %s",
                         files[[i]], conditionMessage(e)))
      }
    )
  })
  names(atlas) <- nms

  log_msg(sprintf("[io_helpers] Loaded atlases: %s",
                  paste(nms, collapse = ", ")), "DEBUG")
  atlas
}

#' Build the canonical path to a connectivity matrix text file.
#'
#' Constructs the path following the convention:
#' \code{base_dir/modality/filter_kick_out/ratname/th-<threshold>_<ratname>_<matrix>.txt}
#'
#' @param base_dir   Base connectivity data directory.
#' @param modality   \code{"t1"} or \code{"t2"}.
#' @param ratname    E.g. \code{"R01"}.
#' @param matrix     One of \code{"w"}, \code{"v"}, \code{"d"}, \code{"tau"}.
#' @param threshold  Filter threshold string, e.g. \code{"0.0"}.
#'
#' @return Character file path.
#' @export
build_matrix_path <- function(base_dir, modality, ratname, matrix,
                              threshold = "0.0") {
  file.path(
    base_dir, modality, "filter_kick_out", ratname,
    sprintf("th-%s_%s_%s.txt", threshold, ratname, matrix)
  )
}

#' Read a square connectivity matrix from a space-delimited text file.
#'
#' Reads all lines, splits on whitespace, converts to numeric, and reshapes
#' into a square matrix.  The function validates that the parsed dimensions are
#' consistent (number of values == n²).
#'
#' @param file_path  Path to the matrix file.
#'
#' @return Numeric matrix (\code{n × n}).
#' @export
read_connectivity_matrix <- function(file_path) {
  if (!is.character(file_path) || nchar(trimws(file_path)) == 0L) {
    log_stop("[io_helpers] 'file_path' must be a non-empty character string.")
  }
  if (!file.exists(file_path)) {
    log_stop(sprintf("[io_helpers] Connectivity matrix not found: '%s'",
                     file_path))
  }

  raw <- tryCatch(
    readLines(file_path, warn = FALSE),
    error = function(e) {
      log_stop(sprintf("[io_helpers] Failed to read matrix '%s': %s",
                       file_path, conditionMessage(e)))
    }
  )

  raw <- raw[nchar(trimws(raw)) > 0L]
  n   <- length(raw)

  if (n == 0L) {
    log_stop(sprintf("[io_helpers] Matrix file is empty: '%s'", file_path))
  }

  vals <- lapply(raw, function(line) {
    as.numeric(unlist(strsplit(trimws(line), "\\s+")))
  })

  # Validate each row has exactly n columns
  row_lengths <- vapply(vals, length, integer(1L))
  if (any(row_lengths != n)) {
    log_stop(sprintf(
      "[io_helpers] Non-square matrix in '%s': expected %d cols, got lengths: %s",
      file_path, n, paste(unique(row_lengths), collapse = ", ")
    ))
  }

  mat      <- do.call(rbind, vals)
  dim(mat) <- c(n, n)
  mat
}

#' Safely create output directories if they do not already exist.
#'
#' Wraps \code{dir.create()} with \code{recursive = TRUE} and suppresses the
#' warning that would normally occur if the directory already exists.
#'
#' @param path  Directory path to create.
#'
#' @return Invisibly \code{TRUE} if the directory now exists.
#' @export
ensure_dir <- function(path) {
  if (!is.character(path) || nchar(trimws(path)) == 0L) {
    log_stop("[io_helpers] 'path' must be a non-empty character string.")
  }
  if (!dir.exists(path)) {
    dir.create(path, recursive = TRUE, showWarnings = FALSE)
    log_msg(sprintf("[io_helpers] Created directory: %s", path), "DEBUG")
  }
  invisible(TRUE)
}
