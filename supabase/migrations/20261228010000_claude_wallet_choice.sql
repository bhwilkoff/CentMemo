-- Decision 077: a person may let their own Claude read what CentMemo holds from Apple
-- Wallet. Off for everyone, connections made before today included, until that person
-- turns it on. Two locks: the switch below, and the person's own choice.

-- THE SWITCH. If Apple objects, this one line ends it for everyone at once, on the
-- server, in every copy of the app, and on the web:
--   create or replace function private.wallet_sharing_open() returns boolean language sql immutable set search_path = '' as 'select false';
create function private.wallet_sharing_open() returns boolean
language sql immutable set search_path = '' as 'select true';
revoke execute on function private.wallet_sharing_open() from public;
grant execute on function private.wallet_sharing_open() to authenticated;

-- When the person agreed. Agents already cannot write this table (agents_cannot_update).
alter table public.profiles add column claude_wallet_at timestamptz;

create function private.claude_wallet_on() returns boolean
language sql stable set search_path = '' as $$
  select private.wallet_sharing_open()
    and exists (select 1 from public.profiles p where p.user_id = (select auth.uid()) and p.claude_wallet_at is not null);
$$;
revoke execute on function private.claude_wallet_on() from public;
grant execute on function private.claude_wallet_on() to authenticated;

-- What the apps, the web, and the connector ask: is the choice offered, and is it on.
create function public.claude_wallet() returns table (offered boolean, allowed boolean)
language sql stable security invoker set search_path = '' as $$
  select private.wallet_sharing_open(), private.claude_wallet_on();
$$;
revoke execute on function public.claude_wallet() from public, anon;
grant execute on function public.claude_wallet() to authenticated;

-- The person's yes or no, dated here. It runs as them, so an agent's token is refused
-- by the table's own agents_cannot_insert and agents_cannot_update.
create function public.set_claude_wallet(p_on boolean) returns void
language sql security invoker set search_path = '' as $$
  insert into public.profiles (claude_wallet_at) values (case when p_on then now() end)
  on conflict (user_id) do update set claude_wallet_at = excluded.claude_wallet_at;
$$;
revoke execute on function public.set_claude_wallet(boolean) from public, anon;
grant execute on function public.set_claude_wallet(boolean) to authenticated;

-- The same policies as 20261124040000, each with the person's choice as one more way in.
alter policy agents_never_read_wallet on public.accounts
  using ((select private.not_an_agent()) or source <> 'financekit' or (select private.claude_wallet_on()));
alter policy agents_never_read_wallet on public.transactions
  using ((select private.not_an_agent()) or source <> 'financekit' or (select private.claude_wallet_on()));
alter policy agents_never_read_wallet on public.balances
  using ((select private.not_an_agent()) or (select private.claude_wallet_on())
    or exists (select 1 from public.accounts a where a.id = balances.account_id and a.source <> 'financekit'));
alter policy agents_never_read_wallet on public.memos
  using ((select private.not_an_agent()) or (select private.claude_wallet_on())
    or exists (select 1 from public.transactions t where t.id = memos.transaction_id and t.source <> 'financekit'));
alter policy agents_never_read_wallet on public.memo_values
  using ((select private.not_an_agent()) or (select private.claude_wallet_on())
    or exists (select 1 from public.transactions t where t.id = memo_values.transaction_id and t.source <> 'financekit'));
alter policy agents_never_read_wallet on public.setting_names
  using ((select private.not_an_agent()) or (select private.claude_wallet_on()) or exists (select 1 from public.transactions t where t.source <> 'financekit'
    and position(regexp_replace(lower(setting_names.setting), '[^a-z0-9]', '', 'g') in regexp_replace(lower(t.merchant || ' ' || t.description), '[^a-z0-9]', '', 'g')) > 0));
do $$ declare t text; begin
  foreach t in array array['accounts','transactions','balances','memos','memo_values','setting_names'] loop
    execute format('alter policy agents_never_read_wallet on public.%I rename to agents_read_wallet_by_choice', t);
  end loop;
end $$;
-- Photos, files, drawings, places, imports, and links stay closed to every agent.

-- Taking Wallet away takes the choice with it: connecting Wallet again asks again.
create function private.forget_claude_wallet() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  update public.profiles p set claude_wallet_at = null
   where p.claude_wallet_at is not null
     and p.user_id in (select g.user_id from gone g where g.source = 'financekit')
     and not exists (select 1 from public.accounts a where a.user_id = p.user_id and a.source = 'financekit');
  return null;
end $$;
revoke execute on function private.forget_claude_wallet() from public;
create trigger accounts_forget_claude_wallet after delete on public.accounts
  referencing old table as gone for each statement execute function private.forget_claude_wallet();
