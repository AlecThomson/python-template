#!/usr/bin/env bash
# Check that `copier update` brings in a template change and keeps local edits.
# Usage: scripts/check-update.sh WORKDIR
set -euo pipefail

root=$(cd "$(dirname "$0")/.." && pwd)
work=$1
rm -rf "$work"
mkdir -p "$work"

# A throwaway copy of the template that we can commit to
git clone -q "$root" "$work/template"
cd "$work/template"
git checkout -q --detach "$(git -C "$root" rev-parse HEAD)"
# Drop real release tags so the test's own versions are the newest
git tag -l | xargs -r git tag -d >/dev/null
git tag v0.0.1

uvx copier copy --defaults -d project_name=update-test -d "description=Update test" \
  "$work/template" "$work/project"
cd "$work/project"
git init -q -b main
# A local edit, as a project would make
sed -i 's/^dependencies = \[\]$/dependencies = ["numpy"]/' pyproject.toml
printf '\n## Local notes\n\nKeep me.\n' >> CLAUDE.md
git add -A
git commit -qm "Project with local edits"

# A template change
cd "$work/template"
sed -i 's/^    "PLR2004",  # Magic value used in comparison$/&\n    "PLW2901",  # Loop variable overwritten/' template/pyproject.toml.jinja
grep -q PLW2901 template/pyproject.toml.jinja
git commit -qam "Template change"
git tag v0.0.2

cd "$work/project"
uvx copier update --defaults --conflict inline
grep -q '"PLW2901"' pyproject.toml || { echo "template change missing"; exit 1; }
grep -q 'dependencies = \["numpy"\]' pyproject.toml || { echo "local dependency lost"; exit 1; }
grep -q 'Keep me.' CLAUDE.md || { echo "local CLAUDE.md edit lost"; exit 1; }
grep -q '_commit: v0.0.2' .copier-answers.yml || { echo "answers not bumped"; exit 1; }
if grep -rq '^<<<<<<<' --exclude-dir=.git .; then echo "unexpected conflict"; exit 1; fi
echo "OK: update kept local edits and applied the template change"
