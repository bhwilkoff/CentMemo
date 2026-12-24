-- A link's pictures sit in a folder named by the link's code, and the code opens the
-- link's page, which can hold a memo on a Wallet purchase (Addendum 3.2, Decision 068).
-- The list of links is already the person's alone (20261124030000); so is the list of
-- their folders. The person's own token is unchanged, and the pictures stay public to
-- anyone who holds the link.
create policy shared_agents_cannot_read on storage.objects as restrictive for select to authenticated
  using (bucket_id <> 'shared' or (select private.not_an_agent()));
