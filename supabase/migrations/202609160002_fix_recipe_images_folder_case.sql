-- Swift's UUID.uuidString is uppercase while auth.uid()::text is lowercase.
-- Compare normalized values so Storage RLS accepts both existing and new paths.

drop policy if exists "recipe images insert own folder" on storage.objects;
create policy "recipe images insert own folder"
on storage.objects for insert to authenticated
with check (
  bucket_id = 'recipe-images'
  and lower((storage.foldername(name))[1]) = (select auth.uid()::text)
);

drop policy if exists "recipe images update own folder" on storage.objects;
create policy "recipe images update own folder"
on storage.objects for update to authenticated
using (
  bucket_id = 'recipe-images'
  and lower((storage.foldername(name))[1]) = (select auth.uid()::text)
)
with check (
  bucket_id = 'recipe-images'
  and lower((storage.foldername(name))[1]) = (select auth.uid()::text)
);

drop policy if exists "recipe images delete own folder" on storage.objects;
create policy "recipe images delete own folder"
on storage.objects for delete to authenticated
using (
  bucket_id = 'recipe-images'
  and lower((storage.foldername(name))[1]) = (select auth.uid()::text)
);
