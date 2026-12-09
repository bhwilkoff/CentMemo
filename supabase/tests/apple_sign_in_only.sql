-- Decision 072: the same Apple person, by session kind. Counts only, and rolled back.
-- Before the migration email_link equals through_apple (seen 2026-12-09); after it, 0.
begin;
create temp table seen (session text, purchases bigint, wallet bigint) on commit drop;
grant all on seen to authenticated;
create function pg_temp.as_session(kind text, claims jsonb) returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claims', (select (jsonb_build_object('sub', u.id, 'role', 'authenticated', 'email', u.email, 'app_metadata', u.raw_app_meta_data) || claims)::text
    from auth.users u where u.raw_app_meta_data ->> 'provider' = 'apple' order by u.created_at limit 1), true);
  set local role authenticated;
  insert into seen select kind, count(*), count(*) filter (where source = 'financekit') from public.transactions;
  reset role;
end $$;
select pg_temp.as_session('through_apple', '{"amr": [{"method": "oauth", "timestamp": 1}]}');
select pg_temp.as_session('email_link', '{"amr": [{"method": "otp", "timestamp": 1}]}');
select pg_temp.as_session('password', '{"amr": [{"method": "password", "timestamp": 1}]}');
select pg_temp.as_session('no_method', '{}');
select pg_temp.as_session('agent', '{"client_id": "x", "amr": [{"method": "oauth_provider/authorization_code", "timestamp": 1}]}');
select * from seen;
rollback;
