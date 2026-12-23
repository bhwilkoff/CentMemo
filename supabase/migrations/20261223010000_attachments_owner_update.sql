-- A drawing drawn on again, or a copy tried again, saves over the same path (x-upsert),
-- which storage allows only with an UPDATE policy. Without one, every redraw was refused.
create policy attachments_owner_update on storage.objects for update to authenticated
  using (bucket_id = 'attachments' and (storage.foldername(name))[1] = (select auth.uid())::text)
  with check (bucket_id = 'attachments' and (storage.foldername(name))[1] = (select auth.uid())::text);
create policy attachments_agents_cannot_update on storage.objects as restrictive for update to authenticated
  using (bucket_id <> 'attachments' or (select private.not_an_agent()));
