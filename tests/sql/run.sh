#!/usr/bin/env bash
# Lance les tests SQL dans des bases PostgreSQL jetables. Aucun accès à Supabase.
set -euo pipefail
cd "$(dirname "$0")/../.."
B=$(ls -d /usr/lib/postgresql/*/bin | tail -1); D=$(mktemp -d)
"$B/initdb" -D "$D/d" >/dev/null 2>&1
"$B/pg_ctl" -D "$D/d" -o "-k $D -c listen_addresses=''" -l "$D/log" -w start >/dev/null
trap '"$B/pg_ctl" -D "$D/d" -m immediate stop >/dev/null; rm -rf "$D"' EXIT
"$B/psql" -q -h "$D" -d postgres -f tests/sql/closure-guard.test.sql 2>&1 | grep -E 'OK |ECHEC|ERROR' | sed 's/^.*NOTICE: *//'
"$B/createdb" -h "$D" teacher_assignments
"$B/psql" -q -h "$D" -d teacher_assignments -f tests/sql/teacher-assignments.test.sql 2>&1 | grep -E 'OK |ECHEC|ERROR' | sed 's/^.*NOTICE: *//'
"$B/createdb" -h "$D" payment_migrations
"$B/psql" -q -h "$D" -d payment_migrations -f tests/sql/payment-migrations.test.sql 2>&1 | grep -E 'OK |ECHEC|ERROR' | sed 's/^.*NOTICE: *//'
