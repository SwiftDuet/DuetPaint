#!/usr/bin/env python3
"""Compiles the frontend, from FrontendSource into Sources/DuetPaint/Frontend, which the Swift package copies into its
resources.

It generates the TypeScript of the windows with sd-cli generate, installs the frontend's dependencies if they're missing,
empties the destination, keeping its .gitignore, and builds the pages with Vite.
"""

import shutil
import subprocess
import sys
from pathlib import Path

root = Path(__file__).resolve().parent.parent
source = root / "FrontendSource"
npm = shutil.which("npm")
destination = root / "Sources/DuetPaint/Frontend"


def run(command, cwd):
    """Runs a command, and stops the script if it fails."""
    if subprocess.run(command, cwd=cwd).returncode != 0:
        sys.exit(1)


run(["swift", "run", "sd-cli", "generate", "Sources/DuetPaint", "-e", "ts", "-r", "."], root)
if not (source / "node_modules").is_dir():
    run([npm, "ci"], source)

destination.mkdir(parents=True, exist_ok=True)
for item in destination.iterdir():
    if item.name != ".gitignore":
        shutil.rmtree(item) if item.is_dir() else item.unlink()

run([npm, "run", "build"], source)
