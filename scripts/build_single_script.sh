#!/usr/bin/env bash
# Builds the all-in-one submission file ecommerce_management.sql from the modular files.
set -euo pipefail
cd "$(dirname "$0")/.."

OUT="ecommerce_management.sql"
{
  echo "-- ============================================================================="
  echo "-- ecommerce_management.sql  |  E-Commerce Order Management System (MySQL 8.0+)"
  echo "-- ALL-IN-ONE script: schema + sample data + routines + required queries."
  echo "-- AUTO-BUILT from sql/01..04 by scripts/build_single_script.sh - edit the files in sql/."
  echo "-- Run:  mysql -u <user> -p < ecommerce_management.sql"
  echo "-- ============================================================================="
  echo
  for f in sql/01_schema.sql sql/02_seed_data.sql sql/03_routines.sql sql/04_queries.sql; do
    echo "-- >>>>>>>>>> $f"
    cat "$f"
    echo
  done
} > "$OUT"
echo "Built $OUT ($(wc -l < "$OUT") lines)"
