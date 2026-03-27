# Quick Start — atlas-neuro

Get the pipeline running in under 10 minutes.

---

## Prerequisites

Choose **one** of the three options below.

| Option | Requirements |
|--------|-------------|
| A — Docker | Docker ≥ 24, Docker Compose ≥ 2 |
| B — Conda  | Conda ≥ 23 (Miniconda or Anaconda) |
| C — Bare R | R ≥ 4.3, Python ≥ 3.11 |

---

## Option A: Docker (recommended)

Docker bundles every dependency; no local R or Python installation is needed.

```bash
# 1. Clone the repository
git clone https://github.com/your-org/atlas-neuro.git
cd atlas-neuro

# 2. Lay out your data (see "Data Layout" below)
mkdir -p data/atlas_ratas_v2 data/structural_connectivity

# 3. Build and run the full workflow
docker-compose up --build
```

Figures are written to `./results/` and logs to `./logs/`.

To run **only** the Python masking step:

```bash
docker-compose run --rm masks
```

To run a **single threshold** without the batch driver:

```bash
docker-compose run --rm pipeline \
  Rscript main.R \
    /app/data/structural_connectivity_group_mask_fa_15/ \
    /app/results/figures_group_mask_fa_15/
```

See [Docker.md](Docker.md) for a complete reference.

---

## Option B: Conda

The `environment.yml` file at the project root captures all dependencies.

```bash
# 1. Clone the repository
git clone https://github.com/your-org/atlas-neuro.git
cd atlas-neuro

# 2. Create the conda environment (takes ~5–10 minutes on first run)
conda env create -f config/environment.yml

# 3. Activate
conda activate atlas-neuro_env

# 4. Install Bioconductor packages (one-time; not available on conda-forge)
Rscript -e "BiocManager::install(c('oro.nifti', 'neurobase'), ask = FALSE)"

# 5. Run the Python masking step
python masks_structural_connectivity.py --config config/config.json --group t1
python masks_structural_connectivity.py --config config/config.json --group t2

# 6. Run the full batch analysis
./run_analysis.sh

# — or run a single threshold —
Rscript main.R \
  "$(pwd)/data/structural_connectivity_group_mask_fa_15/" \
  "$(pwd)/results/figures_group_mask_fa_15/"
```

---

## Option C: Bare R + Python

Use this if you manage your own R and Python installations.

```bash
# 1. Install R packages (one-time)
Rscript -e "
  install.packages(
    c('jsonlite','corrplot','magrittr','reshape2','ggplot2',
      'gridExtra','dplyr','recipes','arules','igraph','rgl',
      'BiocManager'),
    repos = 'https://cloud.r-project.org'
  )
  BiocManager::install(c('oro.nifti', 'neurobase'))
"

# 2. Install Python packages
pip install numpy

# 3. Edit config/config.json — set paths under "paths" to your data locations.

# 4. Apply group masks
python masks_structural_connectivity.py --config config/config.json

# 5. Run the full batch
./run_analysis.sh

# — or a single threshold —
Rscript main.R \
  "$(pwd)/data/structural_connectivity_group_mask_fa_15/" \
  "$(pwd)/results/figures_group_mask_fa_15/"
```

---

## Scatter Plots

After the pipeline has run and produced `nmean_all/_avg.rds`:

```bash
conda activate atlas-neuro_env

# Single-dataset scatter plot
Rscript source/analysis/scatter_plot.R \
  "$(pwd)/results/figures_group_mask_fa_15/nmean_all_avg.rds" \
  "$(pwd)/results/figures_group_mask_fa_15/scatter_plot_avg.png" \
  "_avg_vt1"

# Comparative scatter plot (two datasets, one colour each)
var="vt1"
Rscript source/analysis/scatter_plot.R \
  "$(pwd)/results/figures_group_mask_fa_15/nmean_all.rds" \
  "$(pwd)/results/figures_group_mask_fa_15/scatter_plot_ext_${var}.png" \
  "_${var}" \
  "$(pwd)/results/figures_group_mask_fa_15/nmean_all_avg.rds" \
  "_avg_${var}"

var="taujt1"
Rscript source/analysis/scatter_plot.R \
  "$(pwd)/results/figures_group_mask_fa_15/nmean_all.rds" \
  "$(pwd)/results/figures_group_mask_fa_15/scatter_plot_ext_${var}.png" \
  "_${var}" \
  "$(pwd)/results/figures_group_mask_fa_15/nmean_all_avg.rds" \
  "_${var}"
```

---

## Render

After the pipeline has run and produced `mean_R_code/_avg.rds`:

```bash
conda activate atlas-neuro_env

# Single-dataset render average rat
Rscript source/analysis/render.R \
  "$(pwd)/results/figures_group_mask_fa_15/mean_R_code_avg.rds" \
  "$(pwd)/results/figures_group_mask_fa_15/" \
  "AVG"

# Single-dataset render all rats
Rscript source/analysis/render.R \
  "$(pwd)/results/figures_group_mask_fa_15/mean_R_code.rds" \
  "$(pwd)/results/figures_group_mask_fa_15/" \
  "STD"

```

---

## Data Layout

The pipeline expects data organised as follows:

```
data/
├── atlas_cg_3d5_list.txt              # Unified atlas code list
├── atlas_cg_3d5_names.txt             # One region name per line (158 regions)
├── atlas_ratas_v2/
│   ├── R01.nii.gz
│   ├── R02.nii.gz
│   └── ...
└── structural_connectivity/
    ├── t1/
    │   └── filter_kick_out/
    │       ├── R01/
    │       │   ├── th-0.0_R01_w.txt
    │       │   ├── th-0.0_R01_v.txt
    │       │   ├── th-0.0_R01_d.txt
    │       │   └── th-0.0_R01_tau.txt
    │       └── ...
    └── t2/
        └── filter_kick_out/
            └── ...
```

---

## Outputs

| Path | Contents |
|------|----------|
| `results/figures/mean/` | Per-rat mean-weight heatmaps (sequential palette) |
| `results/figures_group_mask_fa_*/` | Per-threshold output trees |
| `results/*/nmean_all_avg.rds` | Saved mean-weight metrics (R list) |
| `logs/run.log` | Timestamped pipeline log |
| `logs/run_analysis_*.log` | Batch shell log |
| `logs/masks.log` | Python masking log |
