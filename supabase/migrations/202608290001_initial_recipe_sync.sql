-- Mesa cloud data model
-- Run through the Supabase CLI migrations or paste once into the SQL Editor.

create extension if not exists pgcrypto;

create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  display_name text check (char_length(display_name) between 1 and 50),
  avatar_provider text not null default 'dicebear',
  avatar_style text not null default 'lorelei',
  avatar_preset text not null default 'close-up',
  avatar_seed text not null,
  avatar_hair text not null default 'variant01',
  avatar_eyes text not null default 'variant01',
  avatar_eyebrows text not null default 'variant01',
  avatar_mouth text not null default 'happy01',
  avatar_nose text not null default 'variant01',
  avatar_head text not null default 'variant01',
  avatar_glasses text,
  avatar_earrings text,
  avatar_beard text,
  avatar_freckles boolean not null default false,
  avatar_hair_accessory boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.recipes (
  id uuid primary key default gen_random_uuid(),
  author_id uuid not null references public.profiles(id) on delete cascade,
  title text not null check (char_length(title) between 1 and 200),
  summary text not null default '',
  source text not null default '',
  tags text[] not null default '{}',
  prep_time_minutes integer not null default 0 check (prep_time_minutes >= 0),
  servings integer not null default 1 check (servings > 0),
  ingredients jsonb not null default '[]'::jsonb check (jsonb_typeof(ingredients) = 'array'),
  instructions jsonb not null default '[]'::jsonb check (jsonb_typeof(instructions) = 'array'),
  image_path text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- A saved recipe references the original instead of copying it. This preserves
-- authorship and lets the recipient see the original author's profile/avatar.
create table if not exists public.recipe_saves (
  user_id uuid not null references public.profiles(id) on delete cascade,
  recipe_id uuid not null references public.recipes(id) on delete cascade,
  is_favorite boolean not null default false,
  saved_at timestamptz not null default now(),
  primary key (user_id, recipe_id)
);

-- Sharing is prepared now, but links and RPCs will be implemented in a later migration.
-- A UUID is an unguessable token that can be revoked or given an expiration date.
create table if not exists public.recipe_shares (
  id uuid primary key default gen_random_uuid(),
  recipe_id uuid not null references public.recipes(id) on delete cascade,
  created_by uuid not null references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  expires_at timestamptz,
  revoked_at timestamptz,
  check (expires_at is null or expires_at > created_at)
);

create index if not exists recipes_author_id_idx on public.recipes(author_id);
create index if not exists recipes_updated_at_idx on public.recipes(updated_at desc);
create index if not exists recipe_saves_recipe_id_idx on public.recipe_saves(recipe_id);
create index if not exists recipe_shares_recipe_id_idx on public.recipe_shares(recipe_id);

create or replace function public.set_updated_at()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

drop trigger if exists profiles_set_updated_at on public.profiles;
create trigger profiles_set_updated_at
before update on public.profiles
for each row execute function public.set_updated_at();

drop trigger if exists recipes_set_updated_at on public.recipes;
create trigger recipes_set_updated_at
before update on public.recipes
for each row execute function public.set_updated_at();

-- Every Auth user receives a matching public profile. No email is exposed here.
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.profiles (id, avatar_seed)
  values (new.id, new.id::text)
  on conflict (id) do nothing;
  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
after insert on auth.users
for each row execute function public.handle_new_user();

-- Backfill accounts created before this migration.
insert into public.profiles (id, avatar_seed)
select id, id::text from auth.users
on conflict (id) do nothing;

-- The author automatically saves a newly created recipe in their own collection.
create or replace function public.save_recipe_for_author()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.recipe_saves (user_id, recipe_id)
  values (new.author_id, new.id)
  on conflict (user_id, recipe_id) do nothing;
  return new;
end;
$$;

drop trigger if exists on_recipe_created on public.recipes;
create trigger on_recipe_created
after insert on public.recipes
for each row execute function public.save_recipe_for_author();

alter table public.profiles enable row level security;
alter table public.recipes enable row level security;
alter table public.recipe_saves enable row level security;
alter table public.recipe_shares enable row level security;

revoke all on table public.profiles from anon, authenticated;
revoke all on table public.recipes from anon, authenticated;
revoke all on table public.recipe_saves from anon, authenticated;
revoke all on table public.recipe_shares from anon, authenticated;

grant select, insert, update on table public.profiles to authenticated;
grant select, insert, update, delete on table public.recipes to authenticated;
grant select, update, delete on table public.recipe_saves to authenticated;
grant select, insert, update, delete on table public.recipe_shares to authenticated;

create policy "Authenticated users can view profiles"
on public.profiles for select
to authenticated
using (true);

create policy "Users can create their own profile"
on public.profiles for insert
to authenticated
with check ((select auth.uid()) = id);

create policy "Users can update their own profile"
on public.profiles for update
to authenticated
using ((select auth.uid()) = id)
with check ((select auth.uid()) = id);

create policy "Users can view authored or saved recipes"
on public.recipes for select
to authenticated
using (
  author_id = (select auth.uid())
  or exists (
    select 1
    from public.recipe_saves
    where recipe_saves.recipe_id = recipes.id
      and recipe_saves.user_id = (select auth.uid())
  )
);

create policy "Users can create their own recipes"
on public.recipes for insert
to authenticated
with check (author_id = (select auth.uid()));

create policy "Authors can update their recipes"
on public.recipes for update
to authenticated
using (author_id = (select auth.uid()))
with check (author_id = (select auth.uid()));

create policy "Authors can delete their recipes"
on public.recipes for delete
to authenticated
using (author_id = (select auth.uid()));

create policy "Users can view their saved recipe links"
on public.recipe_saves for select
to authenticated
using (user_id = (select auth.uid()));

create policy "Users can remove recipes from their collection"
on public.recipe_saves for delete
to authenticated
using (user_id = (select auth.uid()));

create policy "Users can update their saved recipe preferences"
on public.recipe_saves for update
to authenticated
using (user_id = (select auth.uid()))
with check (user_id = (select auth.uid()));

create policy "Authors can view their share links"
on public.recipe_shares for select
to authenticated
using (created_by = (select auth.uid()));

create policy "Authors can create share links"
on public.recipe_shares for insert
to authenticated
with check (
  created_by = (select auth.uid())
  and exists (
    select 1 from public.recipes
    where recipes.id = recipe_shares.recipe_id
      and recipes.author_id = (select auth.uid())
  )
);

create policy "Authors can revoke their share links"
on public.recipe_shares for update
to authenticated
using (created_by = (select auth.uid()))
with check (created_by = (select auth.uid()));

create policy "Authors can delete their share links"
on public.recipe_shares for delete
to authenticated
using (created_by = (select auth.uid()));
