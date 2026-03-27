# atlas-neuro

**Brain atlas alignment and structural connectivity analysis pipeline for rat neuroimaging data.**

[![CI](https://github.com/your-org/atlas-neuro/actions/workflows/ci.yml/badge.svg)](https://github.com/your-org/atlas-neuro/actions/workflows/ci.yml)

---

## What it does

1. Aligns individual rat NIfTI atlases to a unified reference atlas.
2. Loads and averages structural connectivity matrices across subjects.
3. Derives secondary metrics (mean velocity, Joanna tau).
4. Builds brain graphs and computes degree, strength, and mean-weight metrics.
5. Maps metrics back to 3-D NIfTI space and renders multi-slice heatmaps.

## 30-second start

```bash
git clone https://github.com/your-org/atlas-neuro.git
cd atlas-neuro
docker-compose up --build
```

Results appear in `results/`; logs in `logs/`.

## Documentation

Full documentation lives in [`docs/`](docs/):

- [QUICKSTART.md](docs/QUICKSTART.md) — Docker, Conda, and bare-R quick starts
- [installation.md](docs/installation.md) — Detailed installation guide
- [api.md](docs/api.md) — Complete function reference
- [Docker.md](docs/Docker.md) — Docker and Compose workflows
- [GitHub.md](docs/GitHub.md) — Contributing and CI/CD

## Project layout

```
atlas-neuro/
├── main.R                              # Entry point
├── masks_structural_connectivity.py    # Python pre-processing
├── run_analysis.sh                     # Batch shell driver
├── config/config.json                  # All settings
├── source/{utils,core,analysis}/       # R source modules
├── validations/                        # Input validation
├── docs/                               # Documentation
├── data/                               # Input data (git-ignored)
├── results/                            # Outputs (git-ignored)
└── logs/                               # Runtime logs (git-ignored)
```

## License

MIT — see [LICENSE](LICENSE).
