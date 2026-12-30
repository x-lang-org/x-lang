#!/usr/bin/env python3
"""Compatibility entry point for the stage1 bootstrap check.

The canonical script lives at compiler/stage1/tools/bootstrap_check.py; this
thin wrapper delegates to it so both paths work.
"""

from __future__ import annotations

import pathlib
import runpy
import sys

SCRIPT = pathlib.Path(__file__).resolve().parent.parent / "stage1" / "tools" / "bootstrap_check.py"
sys.argv[0] = str(SCRIPT)
runpy.run_path(str(SCRIPT), run_name="__main__")
