"""Bump the prek hook revisions in the template's pre-commit config.

The template config is Jinja, so prek cannot update it in place. This renders
a project, runs `prek update` there, then copies the new revisions back.
"""

from __future__ import annotations

import re
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
CONFIG = ROOT / "template" / ".pre-commit-config.yaml.jinja"
REPO_RE = re.compile(r"^\s*- repo: (\S+)\s*$")
REV_RE = re.compile(r"^(\s*rev: )(\S+)(\s*)$")


def revisions(text: str) -> dict[str, str]:
    """Map each hook repo URL to its rev"""
    out: dict[str, str] = {}
    repo = None
    for line in text.splitlines():
        if m := REPO_RE.match(line):
            repo = m.group(1)
        elif (m := REV_RE.match(line)) and repo:
            out[repo] = m.group(2)
    return out


def main() -> int:
    with tempfile.TemporaryDirectory() as tmp:
        dst = Path(tmp) / "project"
        subprocess.run(
            [
                "uvx",
                "copier",
                "copy",
                "--defaults",
                "--vcs-ref",
                "HEAD",
                "-d",
                "project_name=hook-update",
                "-d",
                "description=Hook update",
                "-d",
                "docs=true",
                "-d",
                "notebooks=true",
                str(ROOT),
                str(dst),
            ],
            check=True,
        )
        subprocess.run(["git", "init", "-q"], cwd=dst, check=True)
        subprocess.run(["uvx", "prek", "update"], cwd=dst, check=True)
        new = revisions((dst / ".pre-commit-config.yaml").read_text())

    lines = CONFIG.read_text().splitlines(keepends=True)
    repo = None
    changed = []
    for i, line in enumerate(lines):
        if m := REPO_RE.match(line):
            repo = m.group(1)
        elif (m := REV_RE.match(line)) and repo in new and m.group(2) != new[repo]:
            changed.append(f"{repo}: {m.group(2)} -> {new[repo]}")
            lines[i] = f"{m.group(1)}{new[repo]}{m.group(3)}"
    CONFIG.write_text("".join(lines))
    print("\n".join(changed) or "All hooks up to date")
    return 0


if __name__ == "__main__":
    sys.exit(main())
