# API Reference — atlas-neuro

Complete function-level reference for all R modules and the Python masking script.

---

## R Modules

### `source/utils/logger.R`

Centralised levelled logging to file and console.

#### `init_logger(log_file, level)`

Initialise the pipeline logger.

| Parameter | Type | Default | Description |
|-----------|------|---------|-------------|
| `log_file` | character | `"logs/run.log"` | Output log file path. Parent directories are created automatically. |
| `level` | character | `"INFO"` | Minimum level to record. One of `"DEBUG"`, `"INFO"`, `"WARN"`, `"ERROR"`. |

**Returns:** Invisibly `TRUE`.

---

#### `log_msg(msg, level, console)`

Write a message to the log file.

| Parameter | Type | Default | Description |
|-----------|------|---------|-------------|
| `msg` | character | — | Message text. |
| `level` | character | `"INFO"` | Log level for this message. |
| `console` | logical | `TRUE` | Also print to stdout. |

**Returns:** Invisibly `NULL`.

---

#### `log_stop(msg)`

Log an error then stop execution.

---

#### `log_warn(msg)`

Log a warning and call `warning()`.

---

### `source/utils/config_loader.R`

#### `load_config(config_path)`

Load and validate `config.json`.

| Parameter | Type | Default | Description |
|-----------|------|---------|-------------|
| `config_path` | character | `"config/config.json"` | Path to the JSON configuration file. |

**Returns:** Named list with sections `project`, `paths`, `analysis`, `visualization`, `logging`.

**Throws:** On missing file, malformed JSON, missing required sections or keys, invalid parameter values.

---

#### `resolve_paths(cfg, root)`

Resolve all relative paths in `cfg$paths` against `root`.

| Parameter | Type | Default | Description |
|-----------|------|---------|-------------|
| `cfg` | list | — | Config list from `load_config()`. |
| `root` | character | `getwd()` | Project root directory. |

**Returns:** Modified `cfg` with absolute paths.

---

### `source/utils/io_helpers.R`

#### `parse_atlas_list(file_path)`

Parse the unified atlas code-list file.

**Returns:** Named numeric list; one element per brain region.

---

#### `read_region_names(file_path)`

Read region names from a plain-text file (one per line).

**Returns:** Character vector of region names.

---

#### `load_nifti_atlases(dir_path, strip_ext)`

Load all `.nii.gz` files from a directory.

**Returns:** Named list of `nifti` objects.

---

#### `build_matrix_path(base_dir, modality, ratname, matrix, threshold)`

Construct the canonical path to a connectivity matrix text file.

**Returns:** Character file path.

---

#### `read_connectivity_matrix(file_path)`

Read a square connectivity matrix from a whitespace-delimited text file.

**Returns:** Numeric `n × n` matrix.

---

#### `ensure_dir(path)`

Create a directory (and parents) if it does not exist.

**Returns:** Invisibly `TRUE`.

---

### `source/core/atlas_mapping.R`

#### `align_atlas(nifti_obj, numeric_segments, excluded_regions, hemisphere_shift)`

Full atlas alignment pipeline for a single rat.

| Parameter | Type | Default | Description |
|-----------|------|---------|-------------|
| `nifti_obj` | nifti | — | Input NIfTI atlas. |
| `numeric_segments` | list | — | Named list of voxel-code sets per region. |
| `excluded_regions` | character | Five standard exclusions | Region names to mask out. |
| `hemisphere_shift` | integer | `79L` | Offset added to right-hemisphere indices. |

**Returns:** List with elements `remapped_arr`, `lr_arr`, `nifti_remapped`, `nifti_lr`.

---

#### Lower-level helpers

| Function | Description |
|----------|-------------|
| `collapse_right_hemisphere(x)` | Subtract 1000 from codes ≥ 1000. |
| `collapse_hemisphere_array(arr)` | Apply collapse to a 3-D array. |
| `mask_unregistered_voxels(arr, unified_codes)` | Set unrecognised codes to `NA`. |
| `mask_excluded_regions(arr, excluded_codes)` | Set excluded codes to `NA`. |
| `remap_to_region_indices(arr, numeric_segments)` | Replace codes with 1-based indices. |
| `restore_hemisphere_labels(remapped_arr, original_arr, hemisphere_shift)` | Add offset to right-hemisphere indices. |

---

### `source/core/connectivity.R`

#### `build_rat_names(n_rats)`

Build canonical rat-name strings (`R01`–`R19`, skipping `R11`).

**Returns:** Character vector.

---

#### `load_modality_matrices(base_dir, ratnames, modality, threshold)`

Load `w`, `v`, `d`, `tau` matrices for all rats and a given modality.

**Returns:** Named list with elements `w`, `v`, `d`, `tau`, each a named list of matrices.

---

#### `average_modality_matrices(modality_mats)`

Compute element-wise mean across subjects.

**Returns:** Named list of averaged matrices.

---

#### `replicate_average_with_names(avg_mats, ratnames, threshold, modality)`

Replicate averaged matrices under the original per-rat naming convention.

**Returns:** Named list mirroring `load_modality_matrices()` output.

---

#### `compute_mean_velocity(v_mats, ratnames, modality, threshold)`

Replace non-zero velocity entries with the scalar mean of non-zero values.

---

#### `compute_joanna_tau(v_mats, d_mats, ratnames, modality, threshold)`

Compute tau = distance / velocity element-wise.

---

#### `weight_by_inverse_tau(w_mats, tau_mats, ratnames, label, threshold)`

Compute weighted matrices: w / tau.

---

#### `get_region_indices(region_names, excluded_names)`

Return `list(remove, keep)` integer index vectors.

---

#### `filter_matrix(mat, remove_idx)` · `build_unweighted_graph(mat)` · `build_weighted_graph(mat)`

Standard matrix filtering and igraph construction.

---

### `source/analysis/graph_metrics.R`

#### `compute_degree(graphs)` · `compute_strength(graphs)`

Compute unweighted degree / weighted strength for a list of igraph objects.

---

#### `compute_pairwise_diff(metric_list, ratnames, suffix_t1, suffix_t2, out_suffix, threshold)`

Return t1 − t2 for each rat.

---

#### `compute_pairwise_diff_norm(...)`

Return (t1 − t2) / max(t1, t2) for each rat.

---

#### `expand_to_full_regions(metric_list, keep_idx, n_regions)`

Insert kept-region values into a zero-filled vector of length `n_regions`.

---

#### `compute_mean_from_strength(strength_list, degree_list)`

Return strength / degree (NA where degree == 0).

---

#### `map_metric_to_nifti(atlas_lr, region_vec)` · `map_metrics_to_atlas_list(atlas_lr_list, metric_list)`

Map scalar per-region vectors onto NIfTI atlas voxels.

---

### `source/analysis/visualization.R`

#### `render_brain_heatmap(nifti_obj, plot_path, plot_type, fixed_breaks, ...)`

Render a multi-slice axial heatmap and save as PNG.

| Parameter | Default | Description |
|-----------|---------|-------------|
| `plot_type` | `"sequential"` | `"sequential"` or `"divergent"`. |
| `fixed_breaks` | `NULL` | Numeric break vector; overrides auto-discretization. |
| `n_slices` | `16L` | Number of axial slices. |
| `width_cm` / `height_cm` | `30` | PNG dimensions in cm. |
| `dpi` | `600L` | PNG resolution. |

---

#### `batch_render_heatmaps(nifti_list, output_dir, ratnames, prefix, plot_type, breaks_list, ...)`

Iterate over a list of mapped NIfTI objects and render each.

---

#### `expand_my_ranges(input_list, reps)`

Replicate named break vectors `reps` times with per-rat suffixes.

---

### `source/analysis/scatter_plot.R`

CLI script; see [QUICKSTART.md](QUICKSTART.md) for usage examples.

#### Internal functions

| Function | Description |
|----------|-------------|
| `load_nmean_data(file_path)` | Load and validate an RDS file. |
| `filter_names_by_suffix(data_list, suffix)` | Return matching list names. |
| `extract_hemisphere_values(data_list, target_names)` | Split into left (1–79) / right (80–158) values. |
| `plot_and_save_nmean_scatter(...)` | Single-dataset PNG. |
| `plot_and_save_nmean_scatter_ext(...)` | Two-dataset comparative PNG. |

---

### `validations/validate_inputs.R`

#### `run_all_validations(cfg)`

Entry point; calls all checks below.

| Function | Description |
|----------|-------------|
| `validate_atlas_alignment(numeric_segments, region_names)` | Segment/name count match, no empty names. |
| `validate_voxel_range(remapped_arr, rat_label, n_max)` | Voxel values in `[1, n_max]` or `NA`. |
| `validate_config_paths(cfg)` | Required paths exist on disk. |
| `validate_config_params(cfg)` | Numeric parameters in valid ranges. |

---

## Python Module

### `masks_structural_connectivity.py`

#### `compute_group_mask(subjects, data_path, fiber_threshold, subject_threshold)`

Compute a binary upper-triangular group mask.

| Parameter | Type | Description |
|-----------|------|-------------|
| `subjects` | list[str] | Subject identifiers. |
| `data_path` | Path | Directory containing per-subject sub-directories. |
| `fiber_threshold` | float | Minimum streamlines for a connection to count per subject. |
| `subject_threshold` | int | Minimum subjects required to retain a connection. |

**Returns:** `numpy.ndarray` binary 2-D array.

---

#### `apply_connectome_masks(subjects, variable_names, root_path, output_dir_name, model_name, group_name, subject_threshold, fiber_threshold)`

Apply the group mask to all variable matrices for all subjects and write results.

---

#### `file_to_matrix(data_dir, file_name)` · `save_matrix_to_txt(matrix, output_path)`

Low-level I/O helpers.

---

## Configuration Reference

See [config/config.json](../config/config.json) for the full schema.

| Key path | Type | Description |
|----------|------|-------------|
| `analysis.n_rats` | int | Number of subjects. |
| `analysis.n_regions` | int | Total regions (both hemispheres). |
| `analysis.filter_threshold` | string | Streamline threshold (e.g. `"0.0"`). |
| `analysis.hemisphere_label_shift` | int | Offset for right hemisphere indices. |
| `analysis.excluded_regions` | array | Region names to remove before graph construction. |
| `visualization.n_color_breaks` | int | Number of colour bins. |
| `visualization.figure_dpi` | int | PNG resolution. |
| `logging.level` | string | One of `DEBUG`, `INFO`, `WARN`, `ERROR`. |
