#!/usr/bin/env bash
# Render the template into a fresh project and run its full verify gate.
# Usage: scripts/check-render.sh OUTDIR [copier --data args...]
set -euo pipefail

template=$(cd "$(dirname "$0")/.." && pwd)
out=$1
shift

rm -rf "$out"
uvx copier copy --defaults --trust --vcs-ref HEAD "$@" "$template" "$out"
cd "$out"

git init -q -b main
git add -A
git -c user.name=ci -c user.email=ci@example.com commit -qm "Initial commit from python-template"
git tag v0.1.0

uv lock
uv sync --locked

echo "::group::prek"
uv run prek run --hook-stage manual --all-files --show-diff-on-failure
echo "::endgroup::"

echo "::group::pytest"
uv run pytest -n auto --cov
echo "::endgroup::"

if [ -f docs/conf.py ]; then
  echo "::group::docs"
  # Sandboxes without access to docs.python.org can skip intersphinx
  if [ -n "${SKIP_INTERSPHINX:-}" ]; then
    sed -i 's/^    "sphinx.ext.intersphinx",$//' docs/conf.py
  fi
  uv run --group docs sphinx-build -W --keep-going -b html docs docs/_build/html
  git checkout -- docs/conf.py
  echo "::endgroup::"
fi

echo "::group::build"
uv build
ls dist
compgen -G 'dist/*-0.1.0*' >/dev/null || { echo "hatch-vcs did not pick up the v0.1.0 tag"; exit 1; }
echo "::endgroup::"

echo "::group::copier update is a no-op"
git add -A
git -c user.name=ci -c user.email=ci@example.com commit -qm "Lock" --allow-empty
uvx copier update --defaults --trust --vcs-ref HEAD --skip-tasks
git status --porcelain
test -z "$(git status --porcelain)" || { git diff; echo "copier update changed files"; exit 1; }
echo "::endgroup::"

[ -L AGENTS.md ] && [ "$(readlink AGENTS.md)" = CLAUDE.md ] || { echo "AGENTS.md is not a symlink to CLAUDE.md"; exit 1; }
echo "OK: $out"
