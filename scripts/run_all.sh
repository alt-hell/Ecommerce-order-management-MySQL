#!/usr/bin/env bash
# Loads the whole project into MySQL.
# Usage:  DB_USER=root ./scripts/run_all.sh        (asks for the password)
#         DB_HOST=127.0.0.1 DB_PORT=3306 DB_USER=app ./scripts/run_all.sh
set -euo pipefail
cd "$(dirname "$0")/.."

DB_USER="${DB_USER:-root}"
DB_HOST="${DB_HOST:-127.0.0.1}"
DB_PORT="${DB_PORT:-3306}"

command -v mysql >/dev/null || { echo "mysql client not found - install MySQL 8.0+ client first."; exit 1; }

echo "Creating schema, loading data and routines (queries are NOT run here)..."
for f in sql/01_schema.sql sql/02_seed_data.sql sql/03_routines.sql; do
  echo "  -> $f"
  mysql -h "$DB_HOST" -P "$DB_PORT" -u "$DB_USER" -p < "$f"
done
echo "Done. Now run the queries:  mysql -u $DB_USER -p < sql/04_queries.sql"
