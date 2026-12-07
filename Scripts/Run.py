#!/usr/bin/env python3
"""Compiles the frontend with BuildFrontend.py, and runs the debug build, which has no bundle."""

import subprocess
import sys
from pathlib import Path

root = Path(__file__).resolve().parent.parent

for command in (
    [sys.executable, "Scripts/BuildFrontend.py"],
    ["swift", "run", "DuetPaint"],
):
    if subprocess.run(command, cwd=root).returncode != 0:
        sys.exit(1)
