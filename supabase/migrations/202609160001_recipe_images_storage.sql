-- Persistent recipe covers. Objects are private and scoped to their author.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('recipe-images', 'recipe-images', false, 5242880, array['image/jpeg', 'image/png', 'image/webp'])
on conflict (id) do update set
  public = excluded.public,
  file_size_limit = excluded.file_size_limit,
  allowed_mime_types = excluded.allowed_mime_types;

create policy "recipe images insert own folder"
on storage.objects for insert to authenticated
with check (
  bucket_id = 'recipe-images'
  and lower((storage.foldername(name))[1]) = (select auth.uid()::text)
);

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

create policy "recipe images read authenticated"
on storage.objects for select to authenticated
using (bucket_id = 'recipe-images');

create policy "recipe images delete own folder"
on storage.objects for delete to authenticated
using (
  bucket_id = 'recipe-images'
  and lower((storage.foldername(name))[1]) = (select auth.uid()::text)
);
