# Docker Guide — atlas-neuro

This document covers all Docker and Docker Compose workflows for atlas-neuro.

---

## Prerequisites

- Docker ≥ 24
- Docker Compose ≥ 2 (`docker compose` or `docker-compose`)

---

## Building the Image

```bash
# Build from the project root
docker build -t atlas-neuro:latest .

# With build progress visible
docker build --progress=plain -t atlas-neuro:latest .
```

The image uses a multi-stage build:
- **Stage 1 (`r-deps`)**: Compiles all R packages.
- **Stage 2 (`final`)**: Copies compiled packages into a clean runtime image.

Build time: ~10–20 minutes on first run.

---

## Running with Docker Compose

`docker-compose.yml` defines three services:

| Service | Command | Description |
|---------|---------|-------------|
| `masks` | `python3 masks_structural_connectivity.py` | Apply group masks |
| `pipeline` | `bash run_analysis.sh` | Full batch R analysis |
| `pipeline_single` | `Rscript main.R …` | Single-threshold run (profile: `single`) |

### Full workflow (masks → pipeline)

```bash
docker-compose up --build
```

### Only the masking step

```bash
docker-compose run --rm masks
```

### Single threshold (using the `single` profile)

```bash
docker-compose --profile single run --rm pipeline_single
```

### Custom threshold via environment variables

```bash
ATLAS_NEURO_START=15 ATLAS_NEURO_END=15 ATLAS_NEURO_STEP=3 \
  docker-compose run --rm pipeline
```

---

## Volume Mounts

The compose file mounts four host directories into `/app`:

| Host path | Container path | Mode |
|-----------|---------------|------|
| `./data` | `/app/data` | read-write |
| `./results` | `/app/results` | read-write |
| `./logs` | `/app/logs` | read-write |
| `./config` | `/app/config` | read-only |

To use a custom data directory:

```bash
docker run --rm \
  -v /path/to/my_data:/app/data \
  -v /path/to/my_results:/app/results \
  -v "$(pwd)/logs:/app/logs" \
  atlas-neuro:latest \
  Rscript main.R /app/data/structural_connectivity_group_mask_fa_15/ \
                 /app/results/figures_group_mask_fa_15/
```

---

## Running a Shell Inside the Container

```bash
docker run --rm -it \
  -v "$(pwd)/data:/app/data" \
  -v "$(pwd)/results:/app/results" \
  -v "$(pwd)/logs:/app/logs" \
  atlas-neuro:latest bash
```

Inside the container:

```bash
Rscript main.R data/structural_connectivity/ results/figures/
python3 masks_structural_connectivity.py
```

---

## Inspecting Logs

Logs are written to `./logs/` on the host via the bind mount:

```bash
# Follow the main pipeline log
tail -f logs/run.log

# Follow the masking log
tail -f logs/masks.log

# Follow the most recent shell batch log
tail -f logs/run_analysis_*.log
```

---

## Cleaning Up

```bash
# Stop all running containers
docker-compose down

# Remove containers, networks, and volumes
docker-compose down -v

# Remove the built image
docker rmi atlas-neuro:latest

# Full cleanup (ALL unused Docker resources)
docker system prune -a
```

---

## Troubleshooting

### `rgl` errors on headless systems

The container uses Mesa for headless OpenGL. If you see rgl-related errors:

```bash
# Verify Mesa is available inside the container
docker run --rm atlas-neuro:latest ldconfig -p | grep libGL
```

### Permission errors on mounted volumes (Linux)

Docker runs as root by default. If output files are owned by root on the host:

```bash
# Fix permissions after the run
sudo chown -R "$(id -u):$(id -g)" results/ logs/
```

Or run with explicit user mapping:

```bash
docker run --rm --user "$(id -u):$(id -g)" \
  -v "$(pwd)/results:/app/results" \
  atlas-neuro:latest bash run_analysis.sh
```

### Out-of-memory errors

Increase Docker Desktop memory allocation (Settings → Resources) to at least 8 GB.
