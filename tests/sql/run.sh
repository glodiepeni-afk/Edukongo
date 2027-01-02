#!/usr/bin/env bash
# Lance les tests SQL dans des bases PostgreSQL jetables. Aucun accès à Supabase.
set -euo pipefail
cd "$(dirname "$0")/../.."
B=$(ls -d /usr/lib/postgresql/*/bin | tail -1); D=$(mktemp -d)
"$B/initdb" -D "$D/d" >/dev/null 2>&1
"$B/pg_ctl" -D "$D/d" -o "-k $D -c listen_addresses=''" -l "$D/log" -w start >/dev/null
trap '"$B/pg_ctl" -D "$D/d" -m immediate stop >/dev/null; rm -rf "$D"' EXIT
"$B/psql" -q -h "$D" -d postgres -v ON_ERROR_STOP=1 -f tests/sql/closure-guard.test.sql 2>&1 | grep -E 'OK |ECHEC|ERROR' | sed 's/^.*NOTICE: *//'
"$B/createdb" -h "$D" teacher_assignments
"$B/psql" -q -h "$D" -d teacher_assignments -v ON_ERROR_STOP=1 -f tests/sql/teacher-assignments.test.sql 2>&1 | grep -E 'OK |ECHEC|ERROR' | sed 's/^.*NOTICE: *//'
"$B/createdb" -h "$D" payment_migrations
"$B/psql" -q -h "$D" -d payment_migrations -v ON_ERROR_STOP=1 -f tests/sql/payment-migrations.test.sql 2>&1 | grep -E 'OK |ECHEC|ERROR' | sed 's/^.*NOTICE: *//'
"$B/createdb" -h "$D" cashier_concurrency
"$B/psql" -q -h "$D" -d cashier_concurrency -v ON_ERROR_STOP=1 -f tests/sql/cashier-concurrency-setup.sql >/dev/null

cat > "$D/cashier-a.sql" <<'SQL'
begin;
set role authenticated;
select set_config('t.uid','00000000-0000-0000-0000-0000000000c1',false);
select public.edukongo_cashier_payment_confirm('10000000-0000-0000-0000-0000000000c1',
  '{"id":"parallel-a","sid":"student-a","amount":100,"date":"2027-01-01","status":"local_unverified"}');
commit;
SQL
cat > "$D/cashier-b.sql" <<'SQL'
begin;
set role authenticated;
select set_config('t.uid','00000000-0000-0000-0000-0000000000c2',false);
select public.edukongo_cashier_payment_confirm('10000000-0000-0000-0000-0000000000c1',
  '{"id":"parallel-b","sid":"student-b","amount":200,"date":"2027-01-01","status":"local_unverified"}');
commit;
SQL
"$B/psql" -q -h "$D" -d cashier_concurrency -v ON_ERROR_STOP=1 -f "$D/cashier-a.sql" >"$D/cashier-a.log" 2>&1 &
PA=$!
"$B/psql" -q -h "$D" -d cashier_concurrency -v ON_ERROR_STOP=1 -f "$D/cashier-b.sql" >"$D/cashier-b.log" 2>&1 &
PB=$!
if ! wait "$PA"; then cat "$D/cashier-a.log"; cat "$D/cashier-b.log"; exit 1; fi
if ! wait "$PB"; then cat "$D/cashier-a.log"; cat "$D/cashier-b.log"; exit 1; fi
result=$("$B/psql" -qAt -h "$D" -d cashier_concurrency -c "
select count(*)=2
  and count(distinct p->>'no')=2
  and min((p->>'no')::bigint)=1
  and max((p->>'no')::bigint)=2
  and bool_and(p->>'status'='server_confirmed')
from public.edukongo_schools s
cross join lateral jsonb_array_elements(s.data->'payments') p
where s.id='10000000-0000-0000-0000-0000000000c1';")
if [[ "$result" != "t" ]]; then
  echo "ECHEC : deux caissiers concurrents ont reçu des numéros incohérents."
  cat "$D/cashier-a.log"; cat "$D/cashier-b.log"; exit 1
fi

cat > "$D/cashier-c.sql" <<'SQL'
begin;
set role authenticated;
select set_config('t.uid','00000000-0000-0000-0000-0000000000c1',false);
select public.edukongo_cashier_payment_confirm('10000000-0000-0000-0000-0000000000c1',
  '{"id":"same-parallel-id","sid":"student-a","amount":300,"date":"2027-01-01","status":"local_unverified"}');
commit;
SQL
cat > "$D/cashier-d.sql" <<'SQL'
begin;
set role authenticated;
select set_config('t.uid','00000000-0000-0000-0000-0000000000c2',false);
select public.edukongo_cashier_payment_confirm('10000000-0000-0000-0000-0000000000c1',
  '{"id":"same-parallel-id","sid":"student-a","amount":300,"date":"2027-01-01","status":"local_unverified"}');
commit;
SQL
"$B/psql" -q -h "$D" -d cashier_concurrency -v ON_ERROR_STOP=1 -f "$D/cashier-c.sql" >"$D/cashier-c.log" 2>&1 &
PC=$!
"$B/psql" -q -h "$D" -d cashier_concurrency -v ON_ERROR_STOP=1 -f "$D/cashier-d.sql" >"$D/cashier-d.log" 2>&1 &
PD=$!
if ! wait "$PC"; then cat "$D/cashier-c.log"; cat "$D/cashier-d.log"; exit 1; fi
if ! wait "$PD"; then cat "$D/cashier-c.log"; cat "$D/cashier-d.log"; exit 1; fi
result=$("$B/psql" -qAt -h "$D" -d cashier_concurrency -c "
select count(*)=3
  and count(*) filter (where p->>'id'='same-parallel-id')=1
  and count(distinct p->>'no')=3
  and max((p->>'no')::bigint)=3
from public.edukongo_schools s
cross join lateral jsonb_array_elements(s.data->'payments') p
where s.id='10000000-0000-0000-0000-0000000000c1';")
if [[ "$result" != "t" ]]; then
  echo "ECHEC : la reprise simultanée du même identifiant a créé un doublon."
  cat "$D/cashier-c.log"; cat "$D/cashier-d.log"; exit 1
fi
echo "OK : numérotation atomique sous concurrence et idempotence multi-caissiers"
