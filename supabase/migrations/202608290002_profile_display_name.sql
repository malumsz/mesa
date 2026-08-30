-- Copy the display name sent during sign-up into the public author profile.
-- Existing accounts can set it from Mesa's profile editor.
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.profiles (id, display_name, avatar_seed)
  values (
    new.id,
    nullif(trim(new.raw_user_meta_data ->> 'display_name'), ''),
    new.id::text
  )
  on conflict (id) do update
  set display_name = coalesce(excluded.display_name, profiles.display_name);
  return new;
end;
$$;
