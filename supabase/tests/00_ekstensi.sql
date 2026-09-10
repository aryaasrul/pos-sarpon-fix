begin;
select plan(3);

select has_schema('privat', 'schema privat ada');

select ok(
  not has_schema_privilege('anon', 'privat', 'usage'),
  'anon tidak punya USAGE di schema privat'
);

select ok(
  not has_schema_privilege('authenticated', 'privat', 'usage'),
  'authenticated tidak punya USAGE di schema privat'
);

select * from finish();
rollback;
