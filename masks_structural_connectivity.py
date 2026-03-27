"""
masks_structural_connectivity.py
Apply group-level presence masks to structural connectivity matrices.

For each combination of subject-count threshold defined in ``NUM_SUBJ_MASKS``,
the script:
  1. Computes a binary presence mask from the streamline-count (w) matrices:
     a connection is kept only if it is present in at least ``mask`` subjects.
  2. Applies that mask to every variable matrix (d, fa, tau, v, w) for every
     subject.
  3. Writes the masked matrices to a new directory tree under ``data/``.

Usage
-----
    conda activate brain_networks
    python masks_structural_connectivity.py [--config config/config.json]

or with explicit overrides:
    python masks_structural_connectivity.py \\
        --root /path/to/project \\
        --group t2 \\
        --model filter_kick_out

Logging
-------
All messages are written to stdout **and** to ``logs/masks.log``.
"""

from __future__ import annotations

import argparse
import json
import logging
import sys
from datetime import datetime
from pathlib import Path

import numpy as np

# ---------------------------------------------------------------------------
# Logging setup
# ---------------------------------------------------------------------------

LOG_FILE = Path("logs/masks.log")


def _setup_logger(log_file: Path = LOG_FILE) -> logging.Logger:
    """Configure and return the module-level logger.

    The logger writes to both the console (stdout) and ``log_file``.
    """
    log_file.parent.mkdir(parents=True, exist_ok=True)

    fmt = "%(asctime)s [%(levelname)-5s] %(message)s"
    datefmt = "%Y-%m-%d %H:%M:%S"

    logger = logging.getLogger("masks_structural_connectivity")
    logger.setLevel(logging.DEBUG)

    if logger.handlers:
        logger.handlers.clear()

    # Console handler
    ch = logging.StreamHandler(sys.stdout)
    ch.setLevel(logging.INFO)
    ch.setFormatter(logging.Formatter(fmt, datefmt=datefmt))
    logger.addHandler(ch)

    # File handler
    fh = logging.FileHandler(log_file, mode="a", encoding="utf-8")
    fh.setLevel(logging.DEBUG)
    fh.setFormatter(logging.Formatter(fmt, datefmt=datefmt))
    logger.addHandler(fh)

    return logger


logger = _setup_logger()


# ---------------------------------------------------------------------------
# I/O helpers
# ---------------------------------------------------------------------------

def file_to_matrix(data_dir: Path, file_name: str) -> np.ndarray:
    """Load a square connectivity matrix from a whitespace-delimited text file.

    Parameters
    ----------
    data_dir:
        Directory containing ``file_name``.
    file_name:
        Name of the text file.

    Returns
    -------
    numpy.ndarray
        2-D float array.

    Raises
    ------
    FileNotFoundError
        If the constructed path does not exist.
    ValueError
        If the file cannot be parsed as a numeric matrix.
    """
    file_path = data_dir / file_name
    if not file_path.exists():
        raise FileNotFoundError(f"Matrix file not found: {file_path}")

    try:
        matrix = np.loadtxt(str(file_path))
    except Exception as exc:
        raise ValueError(
            f"Failed to parse matrix from '{file_path}': {exc}"
        ) from exc

    if matrix.ndim != 2:
        raise ValueError(
            f"Expected a 2-D matrix in '{file_path}', got shape {matrix.shape}."
        )
    if matrix.shape[0] != matrix.shape[1]:
        raise ValueError(
            f"Non-square matrix ({matrix.shape}) in '{file_path}'."
        )
    return matrix


def save_matrix_to_txt(matrix: np.ndarray, output_path: Path) -> None:
    """Save a 2-D numpy array to a whitespace-delimited text file.

    Parameters
    ----------
    matrix:
        2-D array to write.
    output_path:
        Destination file path.  The parent directory must already exist.
    """
    if matrix.ndim != 2:
        raise ValueError(
            f"Expected a 2-D array to save, got shape {matrix.shape}."
        )
    try:
        with output_path.open("w", encoding="utf-8") as fh:
            for row in matrix:
                fh.write(" ".join(map(str, row)) + "\n")
    except OSError as exc:
        raise OSError(
            f"Failed to write matrix to '{output_path}': {exc}"
        ) from exc


# ---------------------------------------------------------------------------
# Core logic
# ---------------------------------------------------------------------------

def apply_mask(matrix: np.ndarray, mask: np.ndarray) -> np.ndarray:
    """Apply a binary upper-triangular mask to a connectivity matrix.

    Only upper-triangular entries (j > i) are affected; the mask sets them to
    zero where ``mask[i, j] == 0``.

    Parameters
    ----------
    matrix:
        Square float array (modified in-place).
    mask:
        Binary upper-triangular array of the same shape.

    Returns
    -------
    numpy.ndarray
        The (modified) matrix.
    """
    if matrix.shape != mask.shape:
        raise ValueError(
            f"Shape mismatch: matrix {matrix.shape} vs mask {mask.shape}."
        )
    n = matrix.shape[0]
    for i in range(n):
        for j in range(i + 1, n):
            matrix[i, j] *= mask[i, j]
    return matrix


def compute_group_mask(
    subjects: list[str],
    data_path: Path,
    fiber_threshold: float,
    subject_threshold: int,
) -> np.ndarray:
    """Compute a binary group-level presence mask.

    A connection (i, j) is set to 1 in the mask if and only if it exceeds
    ``fiber_threshold`` streamlines in at least ``subject_threshold`` subjects.

    Parameters
    ----------
    subjects:
        List of subject identifiers (e.g. ``["R01", "R02", …]``).
    data_path:
        Path to the directory containing one sub-directory per subject.
    fiber_threshold:
        Minimum number of streamlines for a connection to be considered
        present in a subject.
    subject_threshold:
        Minimum number of subjects that must show the connection.

    Returns
    -------
    numpy.ndarray
        Binary upper-triangular 2-D array.
    """
    if not data_path.exists():
        raise FileNotFoundError(f"Data path does not exist: '{data_path}'")
    if subject_threshold < 1:
        raise ValueError(
            f"'subject_threshold' must be ≥ 1, got {subject_threshold}."
        )
    if subject_threshold > len(subjects):
        raise ValueError(
            f"'subject_threshold' ({subject_threshold}) cannot exceed the "
            f"number of subjects ({len(subjects)})."
        )

    # Load per-subject streamline (w) matrices and binarise
    per_subject_masks: dict[str, np.ndarray] = {}
    n_size: int | None = None

    for rat in subjects:
        file_name = f"th-0.0_{rat}_w.txt"
        try:
            mat = file_to_matrix(data_path / rat, file_name)
        except (FileNotFoundError, ValueError) as exc:
            logger.warning("Skipping subject '%s': %s", rat, exc)
            continue

        if n_size is None:
            n_size = mat.shape[0]
        elif mat.shape[0] != n_size:
            logger.warning(
                "Subject '%s' matrix size (%d) differs from expected (%d); skipping.",
                rat, mat.shape[0], n_size,
            )
            continue

        subj_mask = np.zeros((n_size, n_size), dtype=float)
        for i in range(n_size):
            for j in range(i + 1, n_size):
                if mat[i, j] > fiber_threshold:
                    subj_mask[i, j] = 1.0
        per_subject_masks[rat] = subj_mask
        logger.debug("Subject '%s' mask computed.", rat)

    if n_size is None:
        raise RuntimeError("No valid subject matrices could be loaded.")

    # Aggregate into a group mask
    final_mask = np.zeros((n_size, n_size), dtype=float)
    for i in range(n_size):
        for j in range(i + 1, n_size):
            count = sum(
                per_subject_masks[rat][i, j]
                for rat in per_subject_masks
            )
            if count >= subject_threshold:
                final_mask[i, j] = 1.0

    present = int(final_mask.sum())
    total   = n_size * (n_size - 1) // 2
    logger.info(
        "Group mask (threshold=%d): %d / %d connections retained (%.1f%%).",
        subject_threshold, present, total, 100.0 * present / total if total else 0,
    )
    return final_mask


def apply_connectome_masks(
    subjects: list[str],
    variable_names: list[str],
    root_path: Path,
    output_dir_name: str,
    model_name: str,
    group_name: str,
    subject_threshold: int,
    fiber_threshold: float = 0.0,
) -> None:
    """Apply group masks to all variable matrices for all subjects.

    Parameters
    ----------
    subjects:
        List of subject identifiers.
    variable_names:
        Matrix types to process (e.g. ``["d", "fa", "tau", "v", "w"]``).
    root_path:
        Project root directory.
    output_dir_name:
        Base name of the output directory (threshold value is appended).
    model_name:
        Sub-directory name for the tractography model.
    group_name:
        Sub-directory name for the imaging group (e.g. ``"t2"``).
    subject_threshold:
        Minimum number of subjects required for a connection to be retained.
    fiber_threshold:
        Minimum streamline count for a connection to count per subject.
    """
    output_dir = root_path / "data" / f"{output_dir_name}{subject_threshold}"
    output_dir.mkdir(parents=True, exist_ok=True)

    data_path = root_path / "data" / "structural_connectivity" / group_name / model_name

    logger.info(
        "Computing group mask for '%s/%s' (threshold=%d) ...",
        group_name, model_name, subject_threshold,
    )
    group_mask = compute_group_mask(
        subjects, data_path,
        fiber_threshold=fiber_threshold,
        subject_threshold=subject_threshold,
    )

    n_processed = 0
    n_errors    = 0

    for rat in subjects:
        for var_name in variable_names:
            file_name = f"th-0.0_{rat}_{var_name}.txt"
            try:
                mat = file_to_matrix(data_path / rat, file_name)
            except (FileNotFoundError, ValueError) as exc:
                logger.error("Cannot load '%s' for rat '%s': %s",
                             var_name, rat, exc)
                n_errors += 1
                continue

            masked = apply_mask(mat, group_mask)

            out_rat_dir = output_dir / group_name / model_name / rat
            out_rat_dir.mkdir(parents=True, exist_ok=True)
            out_path = out_rat_dir / file_name

            try:
                save_matrix_to_txt(masked, out_path)
            except OSError as exc:
                logger.error("Failed to save '%s': %s", out_path, exc)
                n_errors += 1
                continue

            logger.debug("Saved: %s", out_path)
            n_processed += 1

    logger.info(
        "Mask threshold=%d complete: %d files written, %d errors.",
        subject_threshold, n_processed, n_errors,
    )


# ---------------------------------------------------------------------------
# Configuration
# ---------------------------------------------------------------------------

def load_config(config_path: Path) -> dict:
    """Load and validate the JSON configuration file.

    Parameters
    ----------
    config_path:
        Path to ``config.json``.

    Returns
    -------
    dict
        Parsed configuration dictionary.
    """
    if not config_path.exists():
        raise FileNotFoundError(
            f"Configuration file not found: '{config_path}'"
        )
    with config_path.open(encoding="utf-8") as fh:
        cfg = json.load(fh)

    required = {"project", "paths", "analysis"}
    missing  = required - set(cfg.keys())
    if missing:
        raise KeyError(
            f"config.json is missing required sections: {', '.join(sorted(missing))}"
        )
    return cfg


# ---------------------------------------------------------------------------
# CLI
# ---------------------------------------------------------------------------

def _parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        description="Apply group-level presence masks to structural connectivity matrices."
    )
    parser.add_argument(
        "--config",
        default="config/config.json",
        help="Path to config.json (default: config/config.json).",
    )
    parser.add_argument(
        "--root",
        default=None,
        help="Project root directory (default: directory of this script).",
    )
    parser.add_argument(
        "--group",
        default=None,
        help="Override imaging group from config (e.g. 't1').",
    )
    parser.add_argument(
        "--model",
        default=None,
        help="Override tractography model from config (e.g. 'filter_kick_out').",
    )
    return parser.parse_args()


# ---------------------------------------------------------------------------
# Entry point
# ---------------------------------------------------------------------------

def main() -> None:
    args = _parse_args()

    script_dir = Path(__file__).resolve().parent
    root_path  = Path(args.root).resolve() if args.root else script_dir

    config_path = Path(args.config)
    if not config_path.is_absolute():
        config_path = root_path / config_path

    logger.info("=" * 72)
    logger.info("  atlas-neuro masks | started: %s",
                datetime.now().strftime("%Y-%m-%d %H:%M:%S"))
    logger.info("  Root path   : %s", root_path)
    logger.info("  Config path : %s", config_path)
    logger.info("=" * 72)

    try:
        cfg = load_config(config_path)
    except (FileNotFoundError, KeyError) as exc:
        logger.error("Configuration error: %s", exc)
        sys.exit(1)

    # Derive settings from config (with CLI overrides)
    rats         = cfg["analysis"].get("rat_ids", [
        "R01","R02","R03","R04","R05","R06","R07","R08","R09",
        "R10","R12","R13","R14","R15","R16","R17","R18","R19"
    ])
    var_names        = cfg["analysis"].get("variable_names",
                                           ["d", "fa", "tau", "v", "w"])
    mask_thresholds  = cfg["analysis"].get("mask_thresholds", [9, 12, 15, 18])
    output_dir_name  = cfg["analysis"].get("mask_output_dir_name",
                                           "structural_connectivity_group_mask_fa_")
    model_name       = args.model or cfg["analysis"].get("model_name",
                                                          "filter_kick_out")
    group_name       = args.group or cfg["analysis"].get("group_name", "t1")
    fiber_threshold  = float(cfg["analysis"].get("fiber_threshold", 0.0))

    logger.info("Subjects        : %s", ", ".join(rats))
    logger.info("Variable names  : %s", ", ".join(var_names))
    logger.info("Mask thresholds : %s", mask_thresholds)
    logger.info("Group / model   : %s / %s", group_name, model_name)

    for threshold in mask_thresholds:
        logger.info("-" * 50)
        logger.info("Processing mask threshold: %d", threshold)
        try:
            apply_connectome_masks(
                subjects          = rats,
                variable_names    = var_names,
                root_path         = root_path,
                output_dir_name   = output_dir_name,
                model_name        = model_name,
                group_name        = group_name,
                subject_threshold = threshold,
                fiber_threshold   = fiber_threshold,
            )
        except Exception as exc:  # noqa: BLE001
            logger.error("Threshold %d failed: %s", threshold, exc)

    logger.info("=" * 72)
    logger.info("  atlas-neuro masks | finished: %s",
                datetime.now().strftime("%Y-%m-%d %H:%M:%S"))
    logger.info("=" * 72)


if __name__ == "__main__":
    main()
