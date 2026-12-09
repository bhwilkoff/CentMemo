-- Decision 073: Sign in with Apple is the only way in, for everyone. The exceptions are
-- three named accounts that are no one's: two for tests and one for directory reviewers.
-- They use a password, never a link, and hold made-up data.
create function private.is_synthetic(e text) returns boolean
language sql immutable set search_path = '' as $$
  select coalesce(lower(e), '') in ('test-owner@centmemo.com', 'test-stranger@centmemo.com', 'review@centmemo.com');
$$;
create function private.may_enter(claims jsonb) returns boolean
language sql immutable set search_path = '' as $$
  select coalesce(claims ->> 'client_id', '') <> ''
    or coalesce(claims -> 'amr', '[]'::jsonb) @> '[{"method": "oauth"}]'::jsonb
    or (private.is_synthetic(claims ->> 'email') and coalesce(claims -> 'amr', '[]'::jsonb) @> '[{"method": "password"}]'::jsonb);
$$;
grant execute on function private.is_synthetic(text), private.may_enter(jsonb) to authenticated, supabase_auth_admin;

-- The policies of 20261209010000 now ask this of every session, not only an Apple person's.
create or replace function private.came_through_apple() returns boolean
language sql stable set search_path = '' as $$ select private.may_enter(auth.jwt()); $$;
create or replace function private.may_hold_wallet() returns boolean
language sql stable set search_path = '' as $$
  select coalesce(auth.jwt() ->> 'client_id', '') = '' and private.may_enter(auth.jwt());
$$;

-- Auth hooks (turned on in the dashboard: Authentication, Hooks). The first refuses a new
-- account that isn't Apple's; the second refuses the session itself.
create function private.only_apple_accounts(event jsonb) returns jsonb
language sql stable set search_path = '' as $$
  select case when event -> 'user' -> 'app_metadata' ->> 'provider' = 'apple' then '{}'::jsonb
    else '{"error": {"http_code": 403, "message": "CentMemo accounts are made with Sign in with Apple."}}'::jsonb end;
$$;
create function private.only_apple_sessions(event jsonb) returns jsonb
language sql stable set search_path = '' as $$
  select case when private.may_enter(event -> 'claims') then jsonb_build_object('claims', event -> 'claims')
    else '{"error": {"http_code": 403, "message": "Use Sign in with Apple."}}'::jsonb end;
$$;
grant usage on schema private to supabase_auth_admin;
revoke execute on function private.only_apple_accounts(jsonb), private.only_apple_sessions(jsonb) from public, anon, authenticated;
grant execute on function private.only_apple_accounts(jsonb), private.only_apple_sessions(jsonb) to supabase_auth_admin;
