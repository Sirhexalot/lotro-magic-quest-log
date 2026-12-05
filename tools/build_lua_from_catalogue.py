#!/usr/bin/env python3
"""Write the plugin's Lua catalogue from the neutral `catalogue.json`.

Thin entry point; the writer itself lives in `catalogue_lua.py` so the builder
can call the same code path it is verified against.
"""
from __future__ import annotations

import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from catalogue_lua import main  # noqa: E402

if __name__ == '__main__':
    raise SystemExit(main())
