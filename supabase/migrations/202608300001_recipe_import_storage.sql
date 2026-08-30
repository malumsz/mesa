-- Vídeos usados somente durante a importação. O backend apaga o objeto ao terminar.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'recipe-imports', 'recipe-imports', false, 104857600,
  array['video/mp4', 'video/quicktime', 'video/x-m4v']
)
on conflict (id) do update set
  public = excluded.public,
  file_size_limit = excluded.file_size_limit,
  allowed_mime_types = excluded.allowed_mime_types;

create policy "Authenticated users upload their own recipe imports"
on storage.objects for insert to authenticated
with check (bucket_id = 'recipe-imports' and (storage.foldername(name))[1] = (select auth.uid()::text));

create policy "Authenticated users read their own recipe imports"
on storage.objects for select to authenticated
using (bucket_id = 'recipe-imports' and (storage.foldername(name))[1] = (select auth.uid()::text));

create policy "Authenticated users delete their own recipe imports"
on storage.objects for delete to authenticated
using (bucket_id = 'recipe-imports' and (storage.foldername(name))[1] = (select auth.uid()::text));
