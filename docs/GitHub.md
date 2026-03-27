# GitHub Guide — atlas-neuro

Contributing, branching strategy, CI/CD, and release workflow.

## Repository

```
https://github.com/aaaguado/atlas-neuro
```

Contact: aaaguado@ifisc.uib-csic.es

---

## Uploading to GitHub for the first time

```bash
cd atlas-neuro

git init
git branch -M main
git remote add origin https://github.com/alep0/atlas-neuro.git
git add .
#git reset
git status
git remote -v
git commit -m "Initial commit: atlas-neuro pipeline"
git remote set-url origin git@github.com:alep0/atlas-neuro.git
git push -u origin main

eval "$(ssh-agent -s)"
ssh-add ~/.ssh/id_ed25519
git clone git@github.com:alep0/atlas-neuro.git
```

---

## Branching Strategy

We follow a simplified **Git Flow** model.

| Branch | Purpose |
|--------|---------|
| `main` | Stable, production-ready releases only |
| `develop` | Integration branch for completed features |
| `feature/<name>` | Individual feature or bugfix branches |
| `hotfix/<name>` | Critical fixes targeting `main` directly |

### Starting a new feature

```bash
git checkout develop
git pull origin develop
git checkout -b feature/my-new-feature
```

### Finishing a feature

```bash
# Push and open a Pull Request to `develop`
git push origin feature/my-new-feature
```

Open a PR on GitHub: `feature/my-new-feature` → `develop`.

### Merging to main (release)

```bash
git checkout main
git merge --no-ff develop
git tag -a v1.1.0 -m "Release 1.1.0"
git push origin main --tags
```

---

## Commit Message Convention

We use [Conventional Commits](https://www.conventionalcommits.org/):

```
<type>(<scope>): <short summary>

[optional body]

[optional footer]
```

**Types:**

| Type | When to use |
|------|-------------|
| `feat` | New feature |
| `fix` | Bug fix |
| `docs` | Documentation only |
| `refactor` | Code change without new feature or fix |
| `test` | Adding or fixing tests |
| `chore` | Build, CI, config changes |
| `perf` | Performance improvement |

**Examples:**

```
feat(connectivity): add weight_by_inverse_tau function
fix(visualization): handle constant-value NIfTI maps
docs(api): document validate_inputs functions
chore(ci): add Python linting job
```

---

## Pull Request Guidelines

1. All PRs must target `develop` (or `main` for hotfixes).
2. All CI checks must pass before merging.
3. At least one reviewer approval is required.
4. Squash-merge feature branches to keep `develop` history clean.
5. Delete the feature branch after merging.

### PR template

When opening a PR, describe:
- **What** was changed.
- **Why** it was changed.
- **How** to test the change.
- Any breaking changes.

---

## Continuous Integration

CI runs on every push and pull request via GitHub Actions (`.github/workflows/ci.yml`).

### Jobs

| Job | Trigger | Description |
|-----|---------|-------------|
| `lint-r` | Every push/PR | `lintr` style checks on all `.R` files |
| `lint-python` | Every push/PR | `flake8` and `black` on Python files |
| `test-r` | After `lint-r` | `testthat` unit tests |
| `test-python` | After `lint-python` | `pytest` unit tests |
| `docker-build` | After tests pass | Verify `docker build` succeeds |

### Running CI checks locally

```bash
# R linting
Rscript -e "
  files <- list.files(c('source','validations'), pattern='\\\\.R$',
                      recursive=TRUE, full.names=TRUE)
  lintr::lint_files(c(files, 'main.R'))
"

# Python linting
flake8 masks_structural_connectivity.py --max-line-length=100
black --check --line-length=100 masks_structural_connectivity.py

# R tests (if tests/ directory exists)
Rscript -e "testthat::test_dir('tests')"

# Python tests
pytest tests/ -v
```

---

## Versioning

atlas-neuro uses [Semantic Versioning](https://semver.org/): `MAJOR.MINOR.PATCH`.

| Increment | When |
|-----------|------|
| `MAJOR` | Breaking API change |
| `MINOR` | New backward-compatible feature |
| `PATCH` | Bug fix |

The current version is stored in `config/config.json` under `project.version`.

---

## Issue Reporting

Use GitHub Issues. Please include:

- OS and R/Python version.
- Full error message and stack trace.
- Minimal reproducible example or the command that failed.
- Relevant lines from `logs/run.log`.

---

## Licence

This project is licensed under the MIT Licence. By contributing you agree that your contributions will be licensed under the same terms.
