# =============================================================================
# Dockerfile
# Multi-stage build for the atlas-neuro pipeline.
#
# Stage 1 (r-deps): Install R and its package dependencies.
# Stage 2 (final):  Copy the installed packages and project source.
#
# Build:
#   docker build -t atlas-neuro:latest .
#
# Run (interactive shell):
#   docker run --rm -it \
#     -v "$(pwd)/data:/app/data:ro" \
#     -v "$(pwd)/results:/app/results" \
#     -v "$(pwd)/logs:/app/logs" \
#     atlas-neuro:latest bash
#
# Run (full pipeline with Docker Compose):
#   docker-compose up --build
# =============================================================================

# ─── Stage 1: R and package dependencies ─────────────────────────────────────
FROM rocker/r-ver:4.3.3 AS r-deps

# System libraries required by R neuroimaging and graph packages
RUN apt-get update && apt-get install -y --no-install-recommends \
        libssl-dev \
        libcurl4-openssl-dev \
        libxml2-dev \
        libfontconfig1-dev \
        libfreetype6-dev \
        libpng-dev \
        libtiff5-dev \
        libjpeg-dev \
        libglu1-mesa-dev \
        libgl1-mesa-dev \
        libxt-dev \
        python3 \
        python3-pip \
        python3-numpy \
    && rm -rf /var/lib/apt/lists/*

# Install CRAN packages
RUN Rscript -e "\
    options(repos = c(CRAN = 'https://cloud.r-project.org')); \
    install.packages(c( \
        'jsonlite','corrplot','magrittr','reshape2','ggplot2', \
        'gridExtra','dplyr','recipes','arules','igraph','rgl', \
        'BiocManager' \
    ), dependencies = TRUE) \
"

# Install Bioconductor packages
RUN Rscript -e "\
    BiocManager::install(c('oro.nifti', 'neurobase'), ask = FALSE, update = FALSE) \
"

# ─── Stage 2: Final image ────────────────────────────────────────────────────
FROM rocker/r-ver:4.3.3 AS final

LABEL maintainer="atlas-neuro"
LABEL description="Brain atlas alignment and structural connectivity analysis pipeline"
LABEL version="1.0.0"

# Copy system libraries and installed R packages from the build stage
COPY --from=r-deps /usr/local/lib/R/library /usr/local/lib/R/library
COPY --from=r-deps /usr/lib/x86_64-linux-gnu/ /usr/lib/x86_64-linux-gnu/

# Runtime system dependencies
RUN apt-get update && apt-get install -y --no-install-recommends \
        libgl1-mesa-glx \
        libglu1-mesa \
        libxt6 \
        python3 \
        python3-numpy \
    && rm -rf /var/lib/apt/lists/*

# Set up working directory
WORKDIR /app

# Copy project source
COPY main.R                         ./
COPY masks_structural_connectivity.py ./
COPY run_analysis.sh                ./
COPY config/                        config/
COPY source/                        source/
COPY validations/                   validations/

# Ensure directories expected by the pipeline exist
RUN mkdir -p data results logs

# Make the shell script executable
RUN chmod +x run_analysis.sh

# Default: display usage
CMD ["Rscript", "main.R", "--help"]
