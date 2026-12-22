# -*- coding: utf-8 -*-
"""Root convenience wrapper: python download_models.py [--check] [--target DIR]."""

import os
import runpy

runpy.run_path(os.path.join(os.path.dirname(os.path.abspath(__file__)), "scripts", "download_models.py"), run_name="__main__")