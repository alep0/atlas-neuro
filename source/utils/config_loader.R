# =============================================================================
# source/utils/config_loader.R
# Load, validate, and resolve paths for the atlas-neuro pipeline configuration.
#
# All configuration is read from a single JSON file (config/config.json).
# Required sections and fields are validated at load time so that downstream
# code can assume a fully populated, well-typed configuration object.
# =============================================================================

# Required top-level sections
.REQUIRED_SECTIONS <- c("project", "paths", "analysis", "visualization", "logging")

# Required keys within each section
.REQUIRED_KEYS <- list(
  project       = c("name", "version"),
  paths         = c("atlas_list_file", "atlas_names_file", "atlas_nifti_dir",
                    "connectivity_base_dir", "output_figures_dir"),
  analysis      = c("n_rats", "n_regions", "filter_threshold",
                    "excluded_regions", "hemisphere_label_shift"),
  visualization = c("n_color_breaks", "figure_width_cm",
                    "figure_height_cm", "figure_dpi"),
  logging       = c("log_file", "level")
)

#' Load and validate the pipeline configuration from a JSON file.
#'
#' Reads \code{config_path}, checks that all required sections and keys are
#' present, and applies type coercions where necessary.
#'
#' @param config_path  Path to \code{config.json}.  Defaults to
#'   \code{"config/config.json"}.
#'
#' @return A named list with all configuration sections populated and
#'   validated.
#'
#' @seealso \code{\link{resolve_paths}}
#' @export
load_config <- function(config_path = "config/config.json") {
  # --- Input validation ------------------------------------------------------
  if (!is.character(config_path) || nchar(trimws(config_path)) == 0L) {
    stop("[config_loader] 'config_path' must be a non-empty character string.")
  }
  if (!file.exists(config_path)) {
    stop(sprintf("[config_loader] Configuration file not found: '%s'", config_path))
  }

  # --- Parse JSON ------------------------------------------------------------
  cfg <- tryCatch(
    jsonlite::fromJSON(config_path, simplifyVector = TRUE),
    error = function(e) {
      stop(sprintf(
        "[config_loader] Failed to parse JSON from '%s': %s",
        config_path, conditionMessage(e)
      ))
    }
  )

  # --- Validate required sections --------------------------------------------
  missing_sections <- setdiff(.REQUIRED_SECTIONS, names(cfg))
  if (length(missing_sections) > 0L) {
    stop(sprintf(
      "[config_loader] config.json is missing required sections: %s",
      paste(missing_sections, collapse = ", ")
    ))
  }

  # --- Validate required keys within each section ----------------------------
  for (section in names(.REQUIRED_KEYS)) {
    required <- .REQUIRED_KEYS[[section]]
    present  <- names(cfg[[section]])
    missing  <- setdiff(required, present)
    if (length(missing) > 0L) {
      stop(sprintf(
        "[config_loader] Section '%s' is missing required keys: %s",
        section, paste(missing, collapse = ", ")
      ))
    }
  }

  # --- Type coercions --------------------------------------------------------
  cfg$analysis$n_rats                <- as.integer(cfg$analysis$n_rats)
  cfg$analysis$n_regions             <- as.integer(cfg$analysis$n_regions)
  cfg$analysis$hemisphere_label_shift <- as.integer(
    cfg$analysis$hemisphere_label_shift
  )
  cfg$visualization$n_color_breaks   <- as.integer(cfg$visualization$n_color_breaks)
  cfg$visualization$figure_dpi       <- as.integer(cfg$visualization$figure_dpi)

  # --- Validate numeric ranges -----------------------------------------------
  if (cfg$analysis$n_rats < 1L) {
    stop("[config_loader] 'n_rats' must be a positive integer.")
  }
  if (cfg$analysis$n_regions < 1L) {
    stop("[config_loader] 'n_regions' must be a positive integer.")
  }
  if (!cfg$logging$level %in% c("DEBUG", "INFO", "WARN", "ERROR")) {
    stop(sprintf(
      "[config_loader] Invalid log level '%s'. Must be one of: DEBUG, INFO, WARN, ERROR.",
      cfg$logging$level
    ))
  }

  message(sprintf(
    "[config_loader] Configuration loaded successfully from '%s'.", config_path
  ))
  cfg
}

#' Resolve relative paths in the configuration against a project root.
#'
#' Every entry in \code{cfg$paths} that is a relative path is prepended with
#' \code{root} to form an absolute path.  Absolute paths are left unchanged.
#'
#' @param cfg   Config list returned by \code{load_config()}.
#' @param root  Project root directory.  Defaults to \code{getwd()}.
#'
#' @return The same \code{cfg} list with all path entries resolved to absolute
#'   paths.
#' @export
resolve_paths <- function(cfg, root = getwd()) {
  if (!is.list(cfg) || is.null(cfg$paths)) {
    stop("[config_loader] 'cfg' must be a list with a 'paths' element.")
  }
  if (!is.character(root) || nchar(trimws(root)) == 0L) {
    stop("[config_loader] 'root' must be a non-empty character string.")
  }

  for (field in names(cfg$paths)) {
    raw <- cfg$paths[[field]]
    if (is.character(raw) && !startsWith(raw, "/")) {
      cfg$paths[[field]] <- normalizePath(file.path(root, raw),
                                          mustWork = FALSE)
    }
  }

  # Resolve log file path as well
  if (!startsWith(cfg$logging$log_file, "/")) {
    cfg$logging$log_file <- normalizePath(
      file.path(root, cfg$logging$log_file), mustWork = FALSE
    )
  }

  cfg
}
