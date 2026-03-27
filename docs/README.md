# atlas-neuro

**Brain atlas alignment and structural connectivity analysis pipeline for rat neuroimaging data.**

[![CI](https://github.com/your-org/atlas-neuro/actions/workflows/ci.yml/badge.svg)](https://github.com/your-org/atlas-neuro/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](LICENSE)

---

## Overview

`atlas-neuro` is a reproducible, containerised pipeline that:

1. **Aligns** individual rat NIfTI atlases to a unified reference atlas.
2. **Loads** structural connectivity matrices (streamlines, velocity, distance, tau) for two imaging time-points (t1, t2).
3. **Computes** group-average matrices and secondary derived metrics (mean velocity, Joanna tau).
4. **Builds** weighted and unweighted brain graphs and extracts degree, strength, and mean-weight metrics.
5. **Maps** scalar graph metrics back to 3-D NIfTI space.
6. **Renders** multi-slice heatmaps with fixed or automatic colour scales.
7. **Exports** scatter plots comparing left- and right-hemisphere values.

---

## Repository Structure

```
atlas-neuro/
├── main.R                              # Pipeline entry point
├── masks_structural_connectivity.py    # Python pre-processing (group masks)
├── run_analysis.sh                     # Batch shell driver
├── Dockerfile
├── docker-compose.yml
├── environment.yml                     # Conda environment specification
├── config/
│   └── config.json                     # All pipeline settings
├── source/
│   ├── utils/
│   │   ├── logger.R
│   │   ├── config_loader.R
│   │   └── io_helpers.R
│   ├── core/
│   │   ├── atlas_mapping.R
│   │   └── connectivity.R
│   └── analysis/
│       ├── graph_metrics.R
│       ├── visualization.R
│       └── scatter_plot.R
├── validations/
│   └── validate_inputs.R
├── data/                               # Input data (not tracked by git)
├── results/                            # Output figures and RDS files
├── logs/                               # Runtime logs
├── docs/
│   ├── README.md                       # This file
│   ├── QUICKSTART.md
│   ├── installation.md
│   ├── api.md
│   ├── Docker.md
│   └── GitHub.md
└── .github/
    └── workflows/
        └── ci.yml
```

---

## Quick Start

### Docker (recommended)

```bash
git clone https://github.com/your-org/atlas-neuro.git
cd atlas-neuro
# Place your data under data/
docker-compose up --build
```

### Local R

```bash
conda env create -f environment.yml
conda activate atlas-neuro
Rscript -e "BiocManager::install(c('oro.nifti', 'neurobase'))"

Rscript main.R data/structural_connectivity/ results/figures/
```

See [docs/QUICKSTART.md](docs/QUICKSTART.md) for the full step-by-step guide.

---

## Documentation

| Document | Description |
|---|---|
| [QUICKSTART.md](docs/QUICKSTART.md) | Get up and running in under 10 minutes |
| [installation.md](docs/installation.md) | Detailed installation instructions |
| [api.md](docs/api.md) | Function-level API reference |
| [Docker.md](docs/Docker.md) | Docker and Docker Compose usage |
| [GitHub.md](docs/GitHub.md) | Contributing, branching, and CI/CD |

---

## Requirements

| Tool | Version |
|---|---|
| R | ≥ 4.3 |
| Python | ≥ 3.11 |
| Docker | ≥ 24 (optional) |

### R packages
`jsonlite`, `oro.nifti`, `neurobase`, `igraph`, `arules`, `reshape2`

### Python packages
`numpy` ≥ 1.26

---

## License

This project is licensed under the MIT License. See [LICENSE](LICENSE) for details.
