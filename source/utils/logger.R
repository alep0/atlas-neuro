# =============================================================================
# source/utils/logger.R
# Centralised logging utilities for the atlas-neuro pipeline.
#
# Provides levelled, timestamped logging to both file and console,
# with automatic directory creation and session headers.
# =============================================================================

# Valid log levels and their numeric priorities
.LOG_LEVELS <- c(DEBUG = 1L, INFO = 2L, WARN = 3L, ERROR = 4L)

#' Initialise the pipeline logger.
#'
#' Creates the log directory and file if absent, writes a session header,
#' and stores configuration in the global environment for subsequent calls
#' to \code{log_msg()}.
#'
#' @param log_file  Path to the log file. Parent directories are created
#'   automatically. Defaults to \code{"logs/run.log"}.
#' @param level     Minimum log level to record: one of \code{"DEBUG"},
#'   \code{"INFO"}, \code{"WARN"}, or \code{"ERROR"}.
#'   Messages below this level are silently discarded. Defaults to
#'   \code{"INFO"}.
#'
#' @return Invisibly \code{TRUE} on success.
#' @export
#'
#' @examples
#' \dontrun{
#'   init_logger("logs/run.log", level = "DEBUG")
#' }
init_logger <- function(log_file = "logs/run.log", level = "INFO") {
  # --- Validate inputs -------------------------------------------------------
  if (!is.character(log_file) || nchar(trimws(log_file)) == 0L) {
    stop("[logger] 'log_file' must be a non-empty character string.")
  }
  level <- toupper(trimws(level))
  if (!level %in% names(.LOG_LEVELS)) {
    stop(sprintf(
      "[logger] Invalid log level '%s'. Must be one of: %s",
      level, paste(names(.LOG_LEVELS), collapse = ", ")
    ))
  }

  # --- Create directory if needed --------------------------------------------
  log_dir <- dirname(log_file)
  if (!dir.exists(log_dir)) {
    dir.create(log_dir, recursive = TRUE, showWarnings = FALSE)
  }

  # --- Write session header --------------------------------------------------
  header <- paste0(
    "\n", strrep("=", 72), "\n",
    "  atlas-neuro | Session started : ",
    format(Sys.time(), "%Y-%m-%d %H:%M:%S"), "\n",
    "  R version            : ", R.version$version.string, "\n",
    "  Platform             : ", R.version$platform, "\n",
    "  Working directory    : ", getwd(), "\n",
    "  Minimum log level    : ", level, "\n",
    strrep("=", 72), "\n"
  )
  cat(header, file = log_file, append = TRUE)

  # --- Persist configuration -------------------------------------------------
  assign(".log_file",  log_file, envir = .GlobalEnv)
  assign(".log_level", level,    envir = .GlobalEnv)

  invisible(TRUE)
}

#' Write a message to the log file (and optionally to the console).
#'
#' The message is only written when \code{level} is at or above the minimum
#' level set by \code{init_logger()}.  If the logger has not been initialised,
#' the function falls back to writing to \code{stderr()} only.
#'
#' @param msg     Character string to log.
#' @param level   Log level of this message: \code{"DEBUG"}, \code{"INFO"},
#'   \code{"WARN"}, or \code{"ERROR"}.
#' @param console Logical; also print to \code{stdout()}? Defaults to
#'   \code{TRUE}.
#'
#' @return Invisibly \code{NULL}.
#' @export
log_msg <- function(msg, level = "INFO", console = TRUE) {
  # --- Validate level --------------------------------------------------------
  level <- toupper(trimws(level))
  if (!level %in% names(.LOG_LEVELS)) {
    level <- "INFO"
  }

  # --- Retrieve logger configuration with graceful fallback -----------------
  log_file <- tryCatch(
    get(".log_file",  envir = .GlobalEnv),
    error = function(e) NULL
  )
  log_lvl <- tryCatch(
    get(".log_level", envir = .GlobalEnv),
    error = function(e) "INFO"
  )

  # --- Check minimum level ---------------------------------------------------
  if (.LOG_LEVELS[[level]] < .LOG_LEVELS[[log_lvl]]) {
    return(invisible(NULL))
  }

  # --- Format and write entry ------------------------------------------------
  timestamp <- format(Sys.time(), "%Y-%m-%d %H:%M:%S")
  entry     <- sprintf("[%s] [%-5s] %s\n", timestamp, level, msg)

  if (!is.null(log_file)) {
    tryCatch(
      cat(entry, file = log_file, append = TRUE),
      error = function(e) {
        message(sprintf("[logger] Failed to write to log file '%s': %s",
                        log_file, conditionMessage(e)))
      }
    )
  } else {
    # Fallback: write to stderr
    message(entry)
  }

  if (console) cat(entry)
  invisible(NULL)
}

#' Log an error message and then stop execution.
#'
#' Convenience wrapper that logs at \code{"ERROR"} level before calling
#' \code{stop()}, ensuring the error is captured in the log file.
#'
#' @param msg Character string describing the error.
#' @param call. Passed to \code{stop()}; defaults to \code{FALSE} to suppress
#'   the call expression from the error message.
#'
#' @return Does not return; always throws an error.
#' @export
log_stop <- function(msg, call. = FALSE) {
  log_msg(msg, level = "ERROR")
  stop(msg, call. = call.)
}

#' Log a warning message.
#'
#' Convenience wrapper that logs at \code{"WARN"} level and additionally
#' calls \code{warning()} so R's standard warning machinery is invoked.
#'
#' @param msg Character string describing the warning.
#'
#' @return Invisibly \code{NULL}.
#' @export
log_warn <- function(msg) {
  log_msg(msg, level = "WARN")
  warning(msg, call. = FALSE)
  invisible(NULL)
}
