"""
example_usage.py
================
Demonstrates run_grid_analysis() and validates outputs against the Excel sheets.

Usage:
    python example_usage.py
"""

import sys
sys.path.insert(0, ".")

import pandas as pd
from data_inputs import load_data
from analysis   import run_grid_analysis

EXCEL_PATH = "./inputs/GRID_Master_Yemen_U2.xlsx"

# Define globals
country_code = "PER"
benchmark     = "region" # "income_group" or "region"

# Load data
ds   = load_data(EXCEL_PATH)
data = ds["data"]
ref  = ds["ref"]

# Compute results for plotting and tables
results = run_grid_analysis(data, ref, country_code=country_code, benchmark=benchmark)

# Tables output 

results["tables"].head()
results["bar_chart"].head()
results["bar_chart_sector_means"].head()
results["graphs"].head()


