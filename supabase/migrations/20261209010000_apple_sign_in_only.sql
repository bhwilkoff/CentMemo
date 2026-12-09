-- FinanceKit Addendum 3.7 (Decision 072): a person who signs in with Apple is let in by
-- Apple's two-factor sign-in and nothing else. The auth server also offers email links
-- (the synthetic and reviewer accounts need its email provider), and a link to someone's
-- inbox is one factor. Such a session reads and writes nothing of theirs.
-- An agent's token (client_id) keeps its own rules: agents_never_read_wallet.
create function private.came_through_apple() returns boolean
language sql stable set search_path = '' as $$
  select coalesce(auth.jwt() ->> 'client_id', '') <> ''
    or not (coalesce(auth.jwt() -> 'app_metadata' ->> 'provider', '') = 'apple'
            or coalesce(auth.jwt() -> 'app_metadata' -> 'providers', '[]'::jsonb) ? 'apple')
    or coalesce(auth.jwt() -> 'amr', '[]'::jsonb) @> '[{"method": "oauth"}]'::jsonb;
$$;
grant execute on function private.came_through_apple() to authenticated;

do $$
declare t text;
begin
  foreach t in array array['accounts', 'balances', 'import_batches', 'transactions', 'memos', 'life_values', 'memo_values',
                           'attachments', 'profiles', 'setting_names', 'setting_places', 'shares'] loop
    execute format('create policy apple_sign_in_only on public.%I as restrictive for all to authenticated using ((select private.came_through_apple())) with check ((select private.came_through_apple()))', t);
  end loop;
end $$;
create policy apple_sign_in_only on storage.objects as restrictive for all to authenticated
  using (bucket_id not in ('attachments', 'shared') or (select private.came_through_apple()))
  with check (bucket_id not in ('attachments', 'shared') or (select private.came_through_apple()));

-- Wallet rows belong only to people who came through Apple, or to the synthetic accounts.
create function private.may_hold_wallet() returns boolean
language sql stable set search_path = '' as $$
  select coalesce(auth.jwt() -> 'amr', '[]'::jsonb) @> '[{"method": "oauth"}]'::jsonb
    or coalesce(auth.jwt() ->> 'email', '') ~ '^(review|test-[a-z0-9-]+)@centmemo\.com$';
$$;
grant execute on function private.may_hold_wallet() to authenticated;
create policy wallet_needs_apple on public.accounts as restrictive for insert to authenticated
  with check (source <> 'financekit' or (select private.may_hold_wallet()));
create policy wallet_needs_apple on public.transactions as restrictive for insert to authenticated
  with check (source <> 'financekit' or (select private.may_hold_wallet()));

-- These two run with the owner's rights, past the policies above, so they ask for themselves.
create or replace function public.delete_my_account() returns void
language plpgsql security definer set search_path = '' as $$
begin
  if not private.not_an_agent() then
    raise exception 'Deleting an account is done by the person, in CentMemo.';
  end if;
  if not private.came_through_apple() then
    raise exception 'Sign in with Apple to delete this account.';
  end if;
  delete from auth.users where id = auth.uid();
end;
$$;
create function private.link_needs_apple() returns trigger
language plpgsql set search_path = '' as $$
begin
  if not private.came_through_apple() then raise exception 'Sign in with Apple to make a link.'; end if;
  return new;
end;
$$;
create trigger shares_need_apple before insert on public.shares for each row execute function private.link_needs_apple();
