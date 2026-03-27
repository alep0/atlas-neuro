# Installation — atlas-neuro

This document covers all supported installation paths in detail.

---

## System Requirements

| Component | Minimum | Recommended |
|-----------|---------|-------------|
| OS | Ubuntu 20.04 / macOS 12 / Windows 10 (WSL2) | Ubuntu 22.04 LTS |
| RAM | 8 GB | 16 GB |
| Disk | 10 GB free | 50 GB free |
| CPU | 4 cores | 8+ cores |
| R | 4.3.0 | 4.3.3 |
| Python | 3.9 | 3.11 |
| Docker | 24.0 | latest |
| Conda | 23.0 | latest |

---

## 1. Clone the Repository

```bash
git clone https://github.com/your-org/atlas-neuro.git
cd atlas-neuro
```

---

## 2. Docker Installation (recommended)

Docker ensures a fully reproducible environment.

### 2.1 Install Docker

- **Linux**: Follow [docs.docker.com/engine/install/ubuntu](https://docs.docker.com/engine/install/ubuntu/)
- **macOS**: Install [Docker Desktop](https://www.docker.com/products/docker-desktop)
- **Windows**: Install Docker Desktop with WSL2 backend

### 2.2 Build the image

```bash
docker build -t atlas-neuro:latest .
```

Build time is approximately 10–20 minutes on first run (R package compilation).

### 2.3 Verify the image

```bash
docker run --rm atlas-neuro:latest Rscript -e "library(igraph); cat('R OK\n')"
docker run --rm atlas-neuro:latest python3 -c "import numpy; print('Python OK')"
```

---

## 3. Conda Installation

```bash
# Create the environment from the specification file
conda env create -f environment.yml

# Activate
conda activate atlas-neuro

# Install Bioconductor packages (not available on conda-forge)
Rscript -e "BiocManager::install(c('oro.nifti', 'neurobase'), ask = FALSE)"
```

### Verify

```bash
conda activate atlas-neuro
Rscript -e "library(oro.nifti); library(igraph); cat('R packages OK\n')"
python -c "import numpy; print('Python OK')"
```

### Updating the environment

```bash
conda activate atlas-neuro
conda env update -f environment.yml --prune
```

---

## 4. Manual R Installation

### 4.1 Install R ≥ 4.3

- **Ubuntu/Debian**:
  ```bash
  sudo apt-get install -y r-base r-base-dev
  ```
- **macOS** (Homebrew):
  ```bash
  brew install r
  ```
- **Windows**: Download the installer from [cran.r-project.org](https://cran.r-project.org/).

### 4.2 Install system libraries (Linux only)

```bash
sudo apt-get install -y \
  libssl-dev libcurl4-openssl-dev libxml2-dev \
  libglu1-mesa-dev libgl1-mesa-dev libxt-dev \
  libfontconfig1-dev libfreetype6-dev
```

### 4.3 Install R packages

```bash
Rscript -e "
  install.packages(
    c('jsonlite', 'corrplot', 'magrittr', 'reshape2', 'ggplot2',
      'gridExtra', 'dplyr', 'recipes', 'arules', 'igraph', 'rgl',
      'BiocManager'),
    repos = 'https://cloud.r-project.org',
    dependencies = TRUE
  )
  BiocManager::install(c('oro.nifti', 'neurobase'), ask = FALSE)
"
```

---

## 5. Python Installation

### 5.1 Install Python ≥ 3.9

- **Ubuntu**: `sudo apt-get install python3 python3-pip`
- **macOS**: `brew install python@3.11`

### 5.2 Install Python dependencies

```bash
pip install numpy
```

---

## 6. Verify the Full Installation

```bash
# Check R modules load correctly
Rscript -e "
  pkgs <- c('jsonlite','oro.nifti','neurobase','igraph','arules','reshape2')
  invisible(lapply(pkgs, function(p) {
    if (!requireNamespace(p, quietly=TRUE))
      stop('Missing package: ', p)
    cat(p, 'OK\n')
  }))
"

# Check Python
python3 -c "import numpy; print('numpy', numpy.__version__, 'OK')"

# Check the pipeline entry point
Rscript main.R 2>&1 | head -5
```

---

## 7. Troubleshooting

### `rgl` fails to install on headless Linux

`rgl` requires OpenGL libraries. On headless servers:

```bash
sudo apt-get install -y libglu1-mesa-dev libgl1-mesa-dev libxt-dev xvfb
# Then retry the R package installation
```

### Bioconductor version mismatch

```r
BiocManager::valid()          # Check compatibility
BiocManager::install()        # Update all Bioconductor packages
```

### Docker: insufficient disk space

```bash
docker system prune -a        # Remove unused images and build cache
```

### R package compilation errors on macOS

Install Xcode command-line tools:

```bash
xcode-select --install
```
