# python-template

One shared setup for my Python projects, kept in sync as tooling improves.

It has two halves:

- A [Copier](https://copier.readthedocs.io) template (`template/`) for the files
  each project needs: `pyproject.toml` tool config, prek hooks, CD, Dependabot,
  CLAUDE.md and friends. Projects pull template changes through a weekly
  "Template sync" PR.
- A shared CI workflow (`.github/workflows/python-ci.yml`) that every project
  calls. Changing it and moving the `v1` tag rolls the change out to every
  project on its next run.

## Tooling

| Area | Tool |
| --- | --- |
| Environments and lockfile | [uv](https://docs.astral.sh/uv/) with `[dependency-groups]` |
| Build and versioning | hatchling + hatch-vcs (version from git tags) |
| Hooks | [prek](https://prek.j178.dev) |
| Lint and format | ruff (wide rule set, including `PL`) |
| Type checking | mypy (strict) and ty |
| Tests | pytest with pytest-cov, pytest-xdist, pytest-randomly |
| Spelling | typos |
| Markdown | rumdl |
| Config checks | validate-pyproject, check-jsonschema, sp-repo-review |
| Actions security | zizmor, actions pinned to commit SHAs |
| Docs (optional) | Sphinx, furo, sphinx-autoapi, MyST (myst-nb with notebooks) |
| Publishing | Trusted Publishing to PyPI with attestations |
| Updates | Dependabot (uv), template sync PRs (everything else) |

ruff, mypy and ty run inside prek through `uv run`, so their versions come from
each project's `uv.lock`. There is no second copy of the tools pinned in the
hook config.

The project follows the
[Scientific Python development guide](https://learn.scientific-python.org/development/)
and its repo-review checks, with the exceptions listed under
`[tool.repo-review]` in the generated `pyproject.toml`. New projects default
to the oldest Python allowed by [SPEC 0](https://scientific-python.org/specs/spec-0000/).

## New project

```bash
uvx copier copy --trust gh:AlecThomson/python-template my-project
cd my-project
git init -b main && git add -A && git commit -m "Initial commit from python-template"
uv lock && uv run prek install
uv run prek run --all-files && uv run pytest
```

Then on GitHub and PyPI:

1. Create the repo and push.
2. Add the repo as a Trusted Publisher on PyPI, with environment `pypi`.
3. Set the `TEMPLATE_APP_CLIENT_ID` variable and `TEMPLATE_APP_PRIVATE_KEY`
   secret (see [GitHub App](#github-app)).
4. Add `CODECOV_TOKEN` if Codecov is on.
5. Releases: publish a GitHub release `vX.Y.Z` and CD uploads to PyPI.

## How projects stay current

| What changed | How it reaches projects |
| --- | --- |
| CI logic | Projects call `python-ci.yml@v1`. Releasing moves the `v1` branch; every project picks it up on its next run |
| Template files | Weekly "Template sync" PR in each project runs `copier update`, a three-way merge that keeps local edits. Conflicts are left inline and fail the merge-conflict hook |
| Hook revisions | The "Update hooks" workflow here bumps them weekly; projects receive them in their next sync PR |
| Action versions | Dependabot here bumps them; projects receive them in their next sync PR |
| Python packages | Dependabot in each project bumps `uv.lock`, grouped, with a 7 day cooldown |

Projects don't let Dependabot touch GitHub Actions, so action versions never
drift from the template and never conflict in a sync PR.

## Releasing the template

Copier updates to the newest `vX.Y.Z` tag, so a change reaches projects only
once it is released:

1. Merge to `main` with Template CI green.
2. Publish a GitHub release `vX.Y.Z`. The Release workflow moves the `vX`
   branch to it.

`vX` is a branch rather than a tag on purpose. Copier records the template
version with `git describe --tags`, so a moving tag on the same commit would be
recorded instead of `vX.Y.Z`, and would point somewhere else once it moves.
Don't create `vX` tags.

Breaking changes to the shared CI inputs get a new major version. Projects move
by changing `@v1` to `@v2` in `ci.yml` (or by bumping `ci_ref` in `copier.yml`
and letting the sync PR do it).

When a new Python is released, bump `max_python` in `copier.yml`. Until then
the "latest" canary in CI covers it.

## Shared CI inputs

```yaml
jobs:
  ci:
    uses: AlecThomson/python-template/.github/workflows/python-ci.yml@v1
    with:
      python-versions: '["3.11", "3.12", "3.13", "3.14", "3.15"]'
      sync-args: --all-extras
      pre-test-command: NUMBA_DISABLE_JIT=1 uv run --no-sync pytest tests/test_kernels.py
    secrets:
      CODECOV_TOKEN: ${{ secrets.CODECOV_TOKEN }}
```

| Input | Default | Use |
| --- | --- | --- |
| `python-versions` | required | JSON list that must pass |
| `runs-on` | `["ubuntu-latest"]` | JSON list of runners |
| `latest-canary` | `true` | Newest stable Python uv knows, allowed to fail. Skipped when already in the list |
| `free-threaded-canary` | `3.14t` | Free-threaded build, allowed to fail. Empty to skip |
| `sync-args` | | Extra `uv sync` arguments, such as extras |
| `apt-packages` | | System packages to install first |
| `pre-test-command` | | Run before the tests |
| `test-command` | pytest with coverage and JUnit XML | Override the test run |
| `prek-args` | `--hook-stage manual --all-files` | Arguments for `prek run` |
| `codecov` | `true` | Upload coverage and test results |
| `timeout-minutes` | `60` | Time limit for each test job |

Anything truly specific to one project goes in an extra job next to the shared
one in its `ci.yml`.

## Migrating an existing repo

Copier has no earlier version to merge against the first time, so adoption is a
one-off manual merge:

```bash
git switch -c python-template
uvx copier copy --trust --overwrite gh:AlecThomson/python-template . \
  -d project_name=... -d package_name=... -d "description=..." \
  -d layout=flat -d min_python=3.11 -d default_branch=main
```

1. Answer `layout=flat` if the package sits at the repo root.
2. Review the diff and restore what belongs to the project: dependencies,
   extras, scripts, mypy overrides, ruff ignores, pytest markers, CLAUDE.md
   content. README, LICENSE, the package `__init__.py` and
   `tests/test_package.py` are only written when missing.
3. Delete files the template replaces (old hook config bits, `noxfile.py`, long
   `ci.yml` files) and move any special CI steps into shared CI inputs.
4. `uv lock`, `uv run prek run --all-files`, `uv run pytest`. Fix new findings
   or add a short, commented ignore list.
5. Commit, including `.copier-answers.yml`, and open a PR.

Repos already on `scientific-python/cookie` go through the same steps: their
answers file points at a commit that doesn't exist in this template.

## GitHub App

PRs opened with the default `GITHUB_TOKEN` don't trigger CI and can't change
workflow files. The sync and hook update workflows use a private GitHub App
instead:

1. Create a GitHub App (Settings, Developer settings, GitHub Apps) with
   repository permissions Contents, Pull requests and Workflows set to read and
   write. No webhook.
2. Install it on your account (and organisations such as flint-crew) for the
   repos that use the template.
3. Generate a private key.
4. In each repo, or once per organisation: variable `TEMPLATE_APP_CLIENT_ID`
   and secret `TEMPLATE_APP_PRIVATE_KEY`.

Without them the workflows fall back to `GITHUB_TOKEN`: PRs still open, but CI
must be started by hand and sync PRs that touch workflows fail to push.

## Developing the template

```bash
scripts/check-render.sh out/demo -d project_name=demo -d "description=Demo"
scripts/check-update.sh out/update
uv run --no-project python scripts/update-hooks.py
```

`check-render.sh` renders a project and runs its full verify gate (prek, pytest,
docs, build, version from tag, a no-op `copier update`). Template CI runs it
over several answer sets, plus `check-update.sh`, which checks that an update
applies a template change and keeps local edits.
